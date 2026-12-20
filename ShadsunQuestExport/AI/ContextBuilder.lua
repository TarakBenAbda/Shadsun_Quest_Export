-- =============================================================================
-- Shadsun Quest Export — AI/ContextBuilder.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Export contextualisé pour une IA (#SQE-EXPORT v2, JSON strict).
--      - Instantané daté (snapshotId) : personnage, position typée, foyer,
--        vols vus sur une carte, quêtes et objectifs avec leur source,
--        objets cités par les étapes.
--      - Guide actif : étapes passées et à venir avec état, raison, preuve,
--        coordonnées typées ; objectifs parallèles ; fermeture transitive des
--        prérequis (même hors fenêtre) ; transitions et guides liés.
--      - Trois niveaux : rapide (fenêtre réglable), étendu (guide complet),
--        complet ciblé (guide + guides liés). Les fenêtres sont des valeurs
--        par défaut, jamais une limite sur la taille des guides.
--      - Une donnée absente est null et listée dans coverage.unknownFields :
--        false, null et liste vide ont des sens différents.
--      - Aucune clé, aucun identifiant de connexion, aucun contenu de
--        sac complet : seulement ce qui sert à la demande.
-- EN : Contextual AI export (#SQE-EXPORT v2): dated snapshot, active guide
--      window with states and evidence, transitive prerequisite closure,
--      three levels, explicit unknowns, no secrets.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Json = addon.Json
local read, public = addon.read, addon.public
local AI = {}
addon.AIContext = AI

local NULL = Json.null
local function arr(t) return Json.NewArray(t or {}) end
local function obj(t) return Json.NewObject(t or {}) end
local function orNull(v) if v == nil then return NULL end return v end

AI.SCHEMA_VERSION = 2
AI.HEADER = "#SQE-EXPORT v2"
AI.REQUESTS = {
    {"whereAmI", "Où en suis-je ?"},
    {"resync", "Me réaligner sur mon guide"},
    {"optimize", "Optimiser la suite"},
    {"enrich", "Ajouter métiers, recettes, vols ou équipement"},
    {"chooseGuide", "Choisir un guide mieux adapté"},
    {"explain", "Expliquer les étapes"},
    {"createGuide", "Créer un guide"},
}
AI.MODES = {{"quick", "Rapide"}, {"extended", "Étendu"}, {"full", "Complet ciblé"}}
local REQUEST_SET, MODE_SET = {}, {}
for _, r in ipairs(AI.REQUESTS) do REQUEST_SET[r[1]] = r[2] end
for _, m in ipairs(AI.MODES) do MODE_SET[m[1]] = true end

-- -----------------------------------------------------------------------------
-- Couverture : champs inconnus et sections exclues / coverage tracking
-- -----------------------------------------------------------------------------
local Coverage = {}
Coverage.__index = Coverage
local function newCoverage() return setmetatable({unknown = {}, excluded = {}, notes = {}, seen = {}}, Coverage) end
function Coverage:missing(path) if not self.seen[path] then self.seen[path] = true; self.unknown[#self.unknown + 1] = path end end
function Coverage:exclude(path) self.excluded[#self.excluded + 1] = path end
function Coverage:note(text) self.notes[#self.notes + 1] = text end

-- -----------------------------------------------------------------------------
-- Instantané du personnage / character snapshot (shared with Resync)
-- -----------------------------------------------------------------------------
local function round2(v) return math.floor(v * 100 + 0.5) / 100 end

local function position(cov)
    local mapID = C_Map and read(C_Map.GetBestMapForUnit, "player")
    if not public(mapID, "number") then cov:missing("world.position"); return NULL end
    local point = read(C_Map.GetPlayerMapPosition, mapID, "player")
    local x, y
    if point then x, y = read(point.GetXY, point) end
    local info = addon.mapInfo(mapID)
    if not (public(x, "number") and public(y, "number") and (x > 0 or y > 0) and x <= 1 and y <= 1) then
        cov:missing("world.position.x")
        return obj({mapId = mapID, mapName = orNull(info and info.name), x = NULL, y = NULL, kind = "map_percent"})
    end
    return obj({mapId = mapID, mapName = orNull(info and info.name), x = round2(x * 100), y = round2(y * 100),
        kind = "map_percent", source = "C_Map.GetPlayerMapPosition"})
end

local function hearthstone(cov)
    local destination = addon.text(read(GetBindLocation))
    if not destination then cov:missing("world.hearthstone.destination") end
    local cooldownFn = C_Container and C_Container.GetItemCooldown or rawget(_G, "GetItemCooldown")
    local seconds
    if cooldownFn then
        local start, duration, enabled = read(cooldownFn, 6948)
        local now = read(GetTime)
        if public(start, "number") and public(duration, "number") and public(now, "number") and (enabled == 1 or enabled == true) then
            seconds = math.max(0, math.ceil(start + duration - now))
        end
    end
    if seconds == nil then cov:missing("world.hearthstone.cooldownSeconds") end
    return obj({destination = orNull(destination), cooldownSeconds = orNull(seconds), itemId = 6948})
end

local function flights(cov)
    local continents = addon.characterData().flightContinents
    local known = {}
    if type(continents) == "table" then
        for _, group in pairs(continents) do
            for _, point in pairs(type(group.points) == "table" and group.points or {}) do
                known[#known + 1] = obj({name = point.name, nodeId = orNull(point.id), continent = orNull(group.name)})
            end
        end
    end
    table.sort(known, function(a, b) return tostring(a.name) < tostring(b.name) end)
    if #known == 0 then
        cov:missing("world.flightPaths.known")
        return obj({known = arr(), coverage = "unknown",
            note = "Aucune carte de vol ouverte : un point absent n'est pas un point inconnu du personnage."})
    end
    return obj({known = arr(known), coverage = "observed_flight_maps",
        note = "Points vus sur une carte de maître de vol ; un point absent reste à vérifier."})
end

local function activeQuests(cov)
    local log = C_QuestLog
    if not (log and log.GetNumQuestLogEntries and log.GetInfo) then
        cov:missing("quests.active")
        return NULL
    end
    local list = {}
    local count = read(log.GetNumQuestLogEntries) or 0
    for index = 1, count do
        local entry = read(log.GetInfo, index)
        if type(entry) == "table" and not entry.isHeader and not entry.isHidden and public(entry.questID, "number") and entry.questID > 0 then
            local id = entry.questID
            local objectives = log.GetQuestObjectives and read(log.GetQuestObjectives, id)
            local outObjectives
            if type(objectives) ~= "table" then
                outObjectives = NULL
                cov:missing(("quests.active[%d].objectives"):format(id))
            else
                outObjectives = {}
                for i, o in ipairs(objectives) do
                    outObjectives[#outObjectives + 1] = obj({index = i, type = orNull(addon.text(o.type)), text = orNull(addon.text(o.text)),
                        required = orNull(public(o.numRequired, "number") and o.numRequired or nil),
                        observed = orNull(public(o.numFulfilled, "number") and o.numFulfilled or nil),
                        finished = o.finished == true, source = "C_QuestLog.GetQuestObjectives"})
                end
                outObjectives = arr(outObjectives)
            end
            local complete = log.IsComplete and read(log.IsComplete, id)
            local failed = log.IsFailed and read(log.IsFailed, id)
            list[#list + 1] = obj({questId = id, title = orNull(addon.text(entry.title)), level = orNull(entry.level),
                readyToTurnIn = complete == nil and NULL or complete == true, failed = failed == nil and NULL or failed == true,
                objectives = outObjectives})
        end
    end
    return arr(list)
end

local function completedQuests(cov, referenced)
    local ids, seen = {}, {}
    for id in pairs(type(ShadsunQuestExportTurnIns) == "table" and ShadsunQuestExportTurnIns or {}) do
        if type(id) == "number" and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
    end
    local checked, flagged = 0, (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) ~= nil
    local notTurnedIn = {}
    for id in pairs(referenced) do
        if flagged then
            checked = checked + 1
            local done = read(C_QuestLog.IsQuestFlaggedCompleted, id)
            if done == true and not seen[id] then seen[id] = true; ids[#ids + 1] = id
            elseif done == false then notTurnedIn[#notTurnedIn + 1] = id end
        end
    end
    table.sort(ids)
    table.sort(notTurnedIn)
    if not flagged then cov:missing("quests.completedIds (API IsQuestFlaggedCompleted absente)") end
    return arr(ids), arr(notTurnedIn), flagged and "observed_turnins_and_referenced_ids" or "observed_turnins_only"
end

local function inventory(cov, referencedItems)
    local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
    local list = {}
    for id in pairs(referencedItems) do
        local count = fn and read(fn, id)
        if not public(count, "number") then cov:missing(("inventory.relevantItems[%d]"):format(id)) end
        list[#list + 1] = obj({itemId = id, name = orNull(addon.itemName and addon.itemName(id) or nil),
            count = orNull(public(count, "number") and count or nil)})
    end
    table.sort(list, function(a, b) return a.itemId < b.itemId end)
    -- Banque : dernier relevé (lisible seulement banque ouverte). / Bank: last capture.
    local snapshot = addon.characterData().bank
    local bank = NULL
    if type(snapshot) == "table" and type(snapshot.containers) == "table" then
        local items = {}
        for _, entry in ipairs(addon.Bank.Totals(snapshot)) do
            items[#items + 1] = obj({itemId = entry.id, name = orNull(entry.name), count = entry.count})
        end
        bank = obj({capturedAt = date and date("!%Y-%m-%dT%H:%M:%SZ", snapshot.at or 0) or NULL, items = arr(items),
            coverage = "snapshot_at_last_bank_visit"})
    else
        cov:missing("inventory.bank")
    end
    return obj({relevantItems = arr(list), coverage = fn and "items_referenced_by_context" or "unknown", bank = bank})
end

-- Instantané complet (utilisé aussi par le réalignement).
-- Full snapshot (also used by realignment).
function AI.Snapshot(referenced, cov)
    cov = cov or newCoverage()
    referenced = referenced or {quests = {}, items = {}}
    local name = addon.text(read(UnitName, "player"))
    local _, class = read(UnitClass, "player")
    local _, race = read(UnitRace, "player")
    local faction = read(UnitFactionGroup, "player")
    local level = read(UnitLevel, "player")
    local xp, xpMax = read(UnitXP, "player"), read(UnitXPMax, "player")
    local xpOut = NULL
    if public(xp, "number") and public(xpMax, "number") then xpOut = obj({current = xp, max = xpMax}) else cov:missing("character.xp") end
    for field, value in pairs({class = class, race = race, faction = faction, level = level}) do
        if value == nil then cov:missing("character." .. field) end
    end
    local completed, notTurnedIn, history = completedQuests(cov, referenced.quests)
    local subzone = addon.text(read(GetSubZoneText))
    return {
        character = obj({name = orNull(name), class = orNull(class), race = orNull(race), faction = orNull(faction),
            level = orNull(level), xp = xpOut}),
        world = obj({position = position(cov), zone = orNull(addon.text(read(GetZoneText))), subzone = orNull(subzone),
            hearthstone = hearthstone(cov), flightPaths = flights(cov), transportEvidence = arr()}),
        quests = obj({active = activeQuests(cov), completedIds = completed, checkedNotTurnedIn = notTurnedIn,
            historyCoverage = history}),
        inventory = inventory(cov, referenced.items),
        coverage = cov,
    }
end

-- -----------------------------------------------------------------------------
-- Étapes du guide / guide steps
-- -----------------------------------------------------------------------------
local function collectRefs(value, referenced, depth)
    if type(value) ~= "table" or (depth or 0) > 40 then return end
    if type(value.questId) == "number" then referenced.quests[value.questId] = true end
    if type(value.itemId) == "number" then referenced.items[value.itemId] = true end
    for _, item in pairs(value) do if type(item) == "table" then collectRefs(item, referenced, (depth or 0) + 1) end end
end

local function coordsOut(c)
    if type(c) ~= "table" then return NULL end
    return obj({mapId = orNull(c.mapId), x = orNull(c.x), y = orNull(c.y), kind = orNull(c.kind),
        verification = c.verification or "unknown", radius = orNull(c.radius), radiusUnit = orNull(c.radiusUnit)})
end

local function stepOut(state, step, position, memo, ctx, extra)
    local view, record = state.view, state.record
    local computed = addon.Engine.StepState(view, record, ctx, step.id, memo)
    local actions = {}
    for _, action in ipairs(step.actions or {}) do
        local a = computed.actions and computed.actions[action.id] or {}
        local npcNames = {}
        local npcs = type(action.targets) == "table" and action.targets or (type(action.npc) == "table" and {action.npc} or {})
        for _, npc in ipairs(npcs) do
            npcNames[#npcNames + 1] = obj({npcId = orNull(npc.npcId), name = orNull(addon.Texts.NpcName(state.pack, npc, state.overlay))})
        end
        actions[#actions + 1] = obj({id = action.id, type = action.type,
            text = addon.GuideRuntime.TextFor(state, action, step),
            questId = orNull(action.questId), objectiveIndex = orNull(action.objectiveIndex), itemId = orNull(action.itemId),
            count = orNull(action.count), toMapId = orNull(action.toMapId), targets = arr(npcNames), coords = coordsOut(action.coords),
            completion = addon.Engine.CompletionMode(action), optional = action.optional == true,
            state = orNull(a.state), reason = orNull(a.reason), evidence = orNull(a.evidence)})
    end
    local out = obj({id = step.id, position = position, order = orNull(step.order), state = orNull(computed.state),
        reason = orNull(computed.reason), evidence = orNull(computed.evidence), actions = arr(actions),
        prerequisites = step.prerequisites and Json.Copy(step.prerequisites) or arr(),
        eligibility = step.eligibility and Json.Copy(step.eligibility) or NULL,
        completionRule = step.completion and Json.Copy(step.completion) or NULL,
        optional = step.optional == true, parallel = step.parallel and Json.Copy(step.parallel) or NULL,
        loop = step.loop and Json.Copy(step.loop) or NULL, labels = step.labels and Json.Copy(step.labels) or arr(),
        zoneMapId = orNull(step.zoneMapId), level = step.level and Json.Copy(step.level) or NULL,
        patch = orNull(step.__patch)})
    for k, v in pairs(extra or {}) do out[k] = v end
    return out
end

-- Fermeture transitive des prérequis d'un ensemble d'étapes.
-- Transitive prerequisite closure of a set of steps.
local function closure(view, startIds)
    local inGuide, external, order = {}, {}, {}
    local queue = {}
    for _, id in ipairs(startIds) do queue[#queue + 1] = id end
    local seen = {}
    while #queue > 0 do
        local id = table.remove(queue)
        local step = view.steps[view.index[id] or 0]
        for _, ref in ipairs(step and type(step.prerequisites) == "table" and step.prerequisites or {}) do
            local targets = {}
            if type(ref) == "string" then
                local label = ref:match("^label:(.+)$")
                if label then for _, sid in ipairs(view.labels[label] or {}) do targets[#targets + 1] = sid end
                else targets[1] = ref end
            elseif type(ref) == "table" then
                local packId = ref.packId or view.meta.packId
                if packId == view.meta.packId and ref.guideId == view.guide.guideId and ref.stepId then targets[1] = ref.stepId
                else
                    local key = ("%s/%s/%s"):format(packId, tostring(ref.guideId), tostring(ref.stepId or ref.label or ""))
                    if not external[key] then
                        external[key] = true
                        order[#order + 1] = {packId = packId, guideId = ref.guideId, stepId = ref.stepId, label = ref.label}
                    end
                end
            end
            for _, sid in ipairs(targets) do
                if not seen[sid] then seen[sid] = true; inGuide[#inGuide + 1] = sid; queue[#queue + 1] = sid end
            end
        end
    end
    return inGuide, order
end

local function guideSection(state, mode, cov, referenced)
    local view, record = state.view, state.record
    local ctx = addon.Conditions.NewContext()
    local memo = {}
    local selection = state.selection or addon.Engine.Select(view, record, ctx, memo)
    local current = selection.current or #view.steps
    local settings = addon.settings()
    local before, after = settings.aiPrevious or 20, settings.aiUpcoming or 60
    local first, last = math.max(1, current - before), math.min(#view.steps, current + after)
    if mode ~= "quick" then first, last = 1, #view.steps end
    if mode == "quick" and (first > 1 or last < #view.steps) then
        cov:note(("Fenêtre rapide : étapes %d à %d sur %d (réglable dans les options) ; prérequis hors fenêtre inclus."):format(first, last, #view.steps))
    end
    local previous, upcoming, included = {}, {}, {}
    for position = first, last do
        local step = view.steps[position]
        collectRefs(step, referenced)
        included[step.id] = true
        local out = stepOut(state, step, position, memo, ctx)
        if position < current then previous[#previous + 1] = out else upcoming[#upcoming + 1] = out end
    end
    local parallel = {}
    for _, position in ipairs(selection.parallel or {}) do
        local step = view.steps[position]
        if step then
            collectRefs(step, referenced)
            parallel[#parallel + 1] = obj({stepId = step.id, position = position, state = orNull(addon.Engine.StepState(view, record, ctx, step.id, memo).state)})
        end
    end
    local startIds = {}
    for id in pairs(included) do startIds[#startIds + 1] = id end
    table.sort(startIds)
    local inGuide, external = closure(view, startIds)
    local deps = {}
    for _, id in ipairs(inGuide) do
        local position = view.index[id]
        if position and not included[id] then
            collectRefs(view.steps[position], referenced)
            deps[#deps + 1] = stepOut(state, view.steps[position], position, memo, ctx, {outsideWindow = true})
        end
    end
    for _, ref in ipairs(external) do
        local value, why = addon.Engine.ResolveRef(view, record, ctx, {packId = ref.packId, guideId = ref.guideId, stepId = ref.stepId, label = ref.label}, memo, 0)
        deps[#deps + 1] = obj({packId = ref.packId, guideId = ref.guideId, stepId = orNull(ref.stepId), label = orNull(ref.label),
            external = true, satisfied = value == nil and NULL or value, reason = orNull(why),
            inLibrary = addon.Registry.PackEntry(ref.packId) ~= nil})
    end
    local transitions, related = {}, {}
    for _, t in ipairs(addon.Engine.Transitions(view, record, ctx)) do
        transitions[#transitions + 1] = obj({packId = t.packId, guideId = t.guideId, stepId = orNull(t.stepId), title = orNull(t.title),
            condition = t.when == nil and NULL or t.when, reason = orNull(t.reason), inLibrary = t.resolvable})
    end
    if mode == "full" then
        local wanted = {}
        for _, t in ipairs(transitions) do wanted[#wanted + 1] = {t.packId, t.guideId} end
        for _, ref in ipairs(external) do wanted[#wanted + 1] = {ref.packId, ref.guideId} end
        local seenGuide = {}
        for _, pair in ipairs(wanted) do
            local key = pair[1] .. "/" .. pair[2]
            if not seenGuide[key] then
                seenGuide[key] = true
                local loaded = addon.GuideRuntime.Load(pair[1], pair[2])
                if loaded then
                    local otherState = {pack = loaded.pack, overlay = loaded.overlay, view = loaded.view,
                        record = addon.Progress.Get(pair[1], pair[2], loaded.revision) or {steps = {}, actions = {}, loops = {}}}
                    local steps, otherMemo = {}, {}
                    for position, step in ipairs(loaded.view.steps) do
                        collectRefs(step, referenced)
                        steps[#steps + 1] = stepOut(otherState, step, position, otherMemo, ctx)
                    end
                    related[#related + 1] = obj({packId = pair[1], guideId = pair[2], revision = loaded.revision, steps = arr(steps)})
                else
                    related[#related + 1] = obj({packId = pair[1], guideId = pair[2], inLibrary = false, steps = NULL})
                    cov:missing(("context.relatedGuides[%s]"):format(key))
                end
            end
        end
    end
    local entry = addon.Registry.PackEntry(state.packId, state.revision) or {}
    local hashes = entry.hashes or {}
    local states = {}
    for id, s in pairs(record.steps) do states[#states + 1] = obj({stepId = id, state = s.s, reason = orNull(s.r)}) end
    table.sort(states, function(a, b) return a.stepId < b.stepId end)
    local patches = {}
    for _, p in ipairs(addon.PatchEngine and addon.PatchEngine.Applied(state.gkey) or {}) do
        patches[#patches + 1] = obj({patchId = p.patchId, title = orNull(p.title)})
    end
    local currentStep = view.steps[current]
    local guide = obj({kind = "pack", packId = state.packId, guideId = state.guideId, revision = state.revision,
        title = orNull(state.route and state.route.title), contentHash = orNull(hashes.content), topologyHash = orNull(hashes.topology),
        currentStepId = orNull(currentStep and currentStep.id), stepCount = #view.steps, finished = selection.finished == true,
        states = arr(states), activePatches = arr(patches)})
    local nextGuide = transitions[1] or NULL
    return guide, obj({previousSteps = arr(previous), upcomingSteps = arr(upcoming), parallelObjectives = arr(parallel),
        dependencyClosure = arr(deps), transitions = arr(transitions), relatedGuides = arr(related), nextGuide = nextGuide})
end

local V1_FIELDS = {"action", "mapID", "x", "y", "text", "quest", "target", "level", "source", "zone", "done"}
local function personalSection(route, mode, cov, referenced)
    local current = route.current or 1
    local settings = addon.settings()
    local first, last = math.max(1, current - (settings.aiPrevious or 20)), math.min(#route.steps, current + (settings.aiUpcoming or 60))
    if mode ~= "quick" then first, last = 1, #route.steps end
    local previous, upcoming = {}, {}
    for position = first, last do
        local step = route.steps[position]
        local out = obj({position = position})
        for _, field in ipairs(V1_FIELDS) do
            local value = step[field]
            if type(value) == "string" or type(value) == "number" or type(value) == "boolean" then out[field] = value end
        end
        if type(step.quest) == "number" then referenced.quests[step.quest] = true end
        if out.x then out.coordKind = "map_percent" end
        if position < current then previous[#previous + 1] = out else upcoming[#upcoming + 1] = out end
    end
    cov:note("Guide personnel (format itinéraire v1) : pas d'état par action ni de dépendances déclarées.")
    return obj({kind = "personal", title = orNull(route.title), currentPosition = current, stepCount = #route.steps,
        paused = addon.characterData().routePaused == true}),
        obj({previousSteps = arr(previous), upcomingSteps = arr(upcoming), parallelObjectives = arr(), dependencyClosure = arr(),
            transitions = arr(), relatedGuides = arr(), nextGuide = NULL})
end

-- -----------------------------------------------------------------------------
-- Construction / build
-- -----------------------------------------------------------------------------
local function snapshotId()
    local stamp = time and time() or 0
    return ("snap-%d-%04d"):format(stamp, math.random(0, 9999))
end

-- opts : {type, mode, question, diagnostics (liste)} → document (table), info
function AI.Build(opts)
    opts = opts or {}
    local requestType = REQUEST_SET[opts.type] and opts.type or "whereAmI"
    local mode = MODE_SET[opts.mode] and opts.mode or "quick"
    local cov = newCoverage()
    local referenced = {quests = {}, items = {}}
    local guide, context = NULL, obj({previousSteps = arr(), upcomingSteps = arr(), parallelObjectives = arr(),
        dependencyClosure = arr(), transitions = arr(), relatedGuides = arr(), nextGuide = NULL})
    local state = addon.GuideRuntime.Current()
    local route = addon.Nav.Active()
    if state then
        guide, context = guideSection(state, mode, cov, referenced)
    elseif route and route.steps then
        guide, context = personalSection(route, mode, cov, referenced)
    else
        cov:note("Aucun guide suivi : l'export contient seulement l'état du personnage.")
    end
    local snapshot = AI.Snapshot(referenced, cov)
    local settings = addon.settings()
    local modes = type(settings.guideModes) == "table" and settings.guideModes or {}
    local diagnostics = {}
    local source = opts.diagnostics
    if source == nil and requestType == "resync" and state and addon.Resync then
        local ok, result = pcall(addon.Resync.Analyze)
        if ok and result.ok then source = addon.Resync.Diagnostics(result) end
    end
    for _, d in ipairs(source or {}) do diagnostics[#diagnostics + 1] = d end
    local version, build = read(GetBuildInfo)
    local id = snapshotId()
    local catalogue = {}
    if requestType == "chooseGuide" then
        local items = addon.Registry.Query({folder = "*"})
        for _, item in ipairs(items) do
            catalogue[#catalogue + 1] = obj({key = item.key, title = orNull(item.title), kind = item.kind,
                levelMin = orNull(item.levelMin), levelMax = orNull(item.levelMax), factions = item.factions and Json.Copy(item.factions) or NULL})
        end
    end
    local unknown = {}
    for _, path in ipairs(cov.unknown) do unknown[#unknown + 1] = path end
    local document = obj({
        schemaVersion = AI.SCHEMA_VERSION, snapshotId = id,
        capturedAt = date and date("!%Y-%m-%dT%H:%M:%SZ") or NULL,
        addonVersion = addon.version or NULL, game = "FOREVER",
        gameBuild = orNull(version and (tostring(version) .. (build and ("." .. tostring(build)) or "")) or nil),
        clientLocale = orNull(addon.Texts.ClientLocale()), displayLocale = orNull(addon.Texts.DisplayLocale()),
        request = obj({type = requestType, label = T(REQUEST_SET[requestType]), mode = mode,
            question = orNull(opts.question ~= "" and opts.question or nil),
            window = obj({previous = settings.aiPrevious or 20, upcoming = settings.aiUpcoming or 60})}),
        character = snapshot.character, world = snapshot.world, quests = snapshot.quests, inventory = snapshot.inventory,
        guide = guide, context = context, catalogue = requestType == "chooseGuide" and arr(catalogue) or NULL,
        diagnostics = arr(diagnostics),
        preferences = obj({strategy = settings.guideStrategy or "realign", solo = orNull(modes.solo), dungeons = orNull(modes.dungeons),
            professions = orNull(modes.professions), shortTravelSegments = true, concreteLandmarks = true,
            includeOptionalObjectives = true, foreverVerifiedOnly = true}),
        coverage = obj({excludedSections = arr({"equipment", "talents", "bags", "macros", "bindings", "addons"}),
            unknownFields = arr(unknown), notes = arr(cov.notes),
            coordinateUnits = "map_percent = 0-100 sur la carte mapId ; map_normalized = 0-1"}),
        outputContract = obj({preferred = "#SQE-GUIDE-PATCH v1", alternatives = arr({"#SQE-ITINERAIRE v1", "#SQE-GUIDE-PACK v1"}),
            rules = arr({"explication lisible d'abord, puis un seul bloc importable",
                "jamais de code Lua ni de commande", "ne jamais inventer coordonnées, liaisons ou PNJ ; marquer non vérifié",
                "un prérequis obligatoire ne se saute pas"})}),
    })
    local text = AI.HEADER .. "\n" .. Json.Encode(document) .. "\n#END"
    local data = addon.characterData()
    data.lastAIExport = {snapshotId = id, at = time and time() or 0, type = requestType, mode = mode,
        guideKey = state and state.gkey or nil, contentHash = state and guide ~= NULL and guide.contentHash or nil,
        stepId = state and guide ~= NULL and guide.currentStepId or nil}
    local info = {snapshotId = id, bytes = #text, mode = mode, type = requestType, unknown = #unknown,
        previous = #context.previousSteps, upcoming = #context.upcomingSteps, dependencies = #context.dependencyClosure,
        related = #context.relatedGuides, guideKind = guide ~= NULL and guide.kind or nil, notes = cov.notes}
    return document, text, info
end

-- -----------------------------------------------------------------------------
-- Consigne v2 (à coller avant l'export) / v2 instruction
-- -----------------------------------------------------------------------------
local PROMPT_FR = [[CONSIGNE — Shadsun Quest Export 2.0 (export #SQE-EXPORT v2)

Je joue à World of Warcraft: Forever. L'export JSON ci-dessous décrit mon personnage et le guide que je suis. Règles :
1. Appuie-toi d'abord sur l'export. null = inconnu, [] = liste vide observée, false = observé faux. Les champs de coverage.unknownFields sont inconnus : signale-les et dis comment les obtenir dans le jeu, sans inventer.
2. N'invente jamais de coordonnées, de PNJ, de bateau ou de liaison. Donnée non confirmée : verification "unverified" et étape à confirmer à la main.
3. Ne saute jamais une quête prérequise, même si le niveau est supérieur. Une étape contournée n'est pas « faite ».
4. Réponds d'abord par une explication courte, puis par UN seul bloc importable :
   - de préférence un patch #SQE-GUIDE-PATCH v1 (JSON strict, base = packId, guideId, revision, contentHash et snapshotId de l'export, opérations CHECKPOINT, INSERT_BEFORE, INSERT_AFTER, REPLACE, SKIP, MOVE, OPTIONAL, WAYPOINT, REQUIRE, NOTE, RESUME), terminé par #END ;
   - ou un itinéraire #SQE-ITINERAIRE v1 ;
   - ou un nouveau guide #SQE-GUIDE-PACK v1.
5. Étapes courtes (moins de 60 caractères) ; les détails (repères concrets, où trouver le PNJ, pièges) vont dans desc: (itinéraire) ou details (étape de patch ou de pack).
6. Jamais de code Lua, de macro ni de commande.

Ma demande :]]

local PROMPT_EN = [[INSTRUCTION — Shadsun Quest Export 2.0 (#SQE-EXPORT v2 export)

I play World of Warcraft: Forever. The JSON export below describes my character and the guide I follow. Rules:
1. Rely on the export first. null = unknown, [] = observed empty list, false = observed false. Fields in coverage.unknownFields are unknown: say so and explain how to obtain them in game, without inventing.
2. Never invent coordinates, NPCs, boats or connections. Unconfirmed data: verification "unverified" and a step to confirm by hand.
3. Never skip a prerequisite quest, even at a higher level. A bypassed step is not "done".
4. Answer first with a short explanation, then with ONE importable block:
   - preferably a #SQE-GUIDE-PATCH v1 patch (strict JSON, base = the export's packId, guideId, revision, contentHash and snapshotId, operations CHECKPOINT, INSERT_BEFORE, INSERT_AFTER, REPLACE, SKIP, MOVE, OPTIONAL, WAYPOINT, REQUIRE, NOTE, RESUME), ending with #END;
   - or a #SQE-ROUTE v1 route;
   - or a new #SQE-GUIDE-PACK v1 guide.
5. Short steps (under 60 characters); details (concrete landmarks, where to find the NPC, pitfalls) go in desc: (route) or details (patch or pack step).
6. Never Lua code, macros or commands.

My request:]]

function AI.PromptText()
    return addon.Lang() == "en" and PROMPT_EN or PROMPT_FR
end

function AI.RequestLabel(kind) return T(REQUEST_SET[kind] or REQUEST_SET.whereAmI) end
