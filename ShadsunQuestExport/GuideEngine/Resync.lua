-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Resync.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Réalignement intelligent, local et déterministe.
--      1. Instantané daté du personnage et du guide.
--      2. Écarts constatés sur des faits (pas sur un numéro d'étape) :
--         wrong_hearth, wrong_zone, missing_quest, already_done,
--         level_mismatch, unavailable_flight, unknown_data, inapplicable,
--         missing_item, dependency_blocked ; chacun avec sa preuve et son
--         statut de vérification.
--      3. Candidats de reprise dans le guide (identifiants stables) et guide
--         suivant ; un prérequis obligatoire non rempli rend le candidat
--         infaisable, un prérequis inconnu est signalé, jamais validé.
--      4. Trajets : uniquement des liaisons confirmées (liaisons vérifiées du
--         pack, pierre de foyer prête vers une zone connue) ; un vol non
--         confirmé reste « inconnu ». Aucune liaison, aucun bateau inventé.
--      5. Score explicable et versionné (points par critère, réglables) ;
--         une dépendance obligatoire ne se compense jamais par le score ;
--         durées inconnues = inconnues. Trois meilleures options.
--      6. Reprise à une étape, trajet de rattrapage temporaire (patch local)
--         ou guide suivant, avec point de reprise ; rien n'est marqué fait.
--      L'IA peut proposer des variantes ; la validation locale fait autorité.
-- EN : Local deterministic realignment: snapshot, factual gaps with
--      evidence, feasible resume candidates, verified-only transport,
--      explainable versioned score, checkpointed proposals.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Json = addon.Json
local Resync = {}
addon.Resync = Resync

Resync.SCORE_VERSION = "resync-score-1"
-- Points (plus bas = meilleur). / Points (lower is better).
Resync.DEFAULT_WEIGHTS = {
    sameZonePer10 = 1,      -- par tranche de 10 % de carte / per 10 % of map distance
    hearth = 8,             -- trajet par la pierre de foyer prête / ready hearthstone trip
    linkHop = 12,           -- par liaison vérifiée / per verified link
    unknownTravel = 30,     -- trajet sans liaison vérifiée connue / no verified route known
    skippedObjective = 6,   -- par étape de quête laissée de côté / per bypassed quest step
    backtrack = 2,          -- par étape de retour en arrière / per step back
    levelGap = 5,           -- par niveau hors de la plage / per level outside the range
    unknownPrereq = 10,     -- par prérequis inconnu / per unknown prerequisite
    excludedMode = 20,      -- contenu exclu des préférences / content excluded by preferences
}
local LOOK_BACK, LOOK_AHEAD, MAX_CANDIDATES = 30, 150, 3

local function weights()
    local w = {}
    for k, v in pairs(Resync.DEFAULT_WEIGHTS) do w[k] = v end
    local custom = addon.settings().resyncWeights
    if type(custom) == "table" then
        for k, v in pairs(custom) do if w[k] ~= nil and type(v) == "number" and v >= 0 then w[k] = v end end
    end
    return w
end

local function norm(text) return addon.Import.Normalize(text or "") end

local MODE_LABELS = {boat = "bateau", zeppelin = "zeppelin", tram = "tram", portal = "portail", other = "autre liaison",
    walk = "à pied", flight = "vol"}
local function modeLabel(mode) return T(MODE_LABELS[mode or ""] or "autre liaison") end

-- -----------------------------------------------------------------------------
-- Données d'une étape / step facts
-- -----------------------------------------------------------------------------
local function primaryPlace(state, step, position)
    local display = addon.GuideRuntime.DisplayStepFor(state, step, position)
    return display
end

local function questIds(step)
    local list = {}
    for _, action in ipairs(step.actions or {}) do
        if type(action.questId) == "number" then list[#list + 1] = {id = action.questId, type = action.type} end
    end
    return list
end

local function isQuestStep(step)
    for _, action in ipairs(step.actions or {}) do
        if action.type == "acceptQuest" or action.type == "turnInQuest" or action.type == "questObjective" then return true end
    end
    return false
end

-- Correspondance nom du foyer → carte, d'après les données du pack.
-- Hearth name → map, from the pack's own data.
local function hearthMap(pack, name)
    if not name then return nil end
    local wanted = norm(name)
    for _, guide in ipairs(pack.guides or {}) do
        for _, step in ipairs(guide.steps or {}) do
            for _, action in ipairs(step.actions or {}) do
                if (action.type == "useHearthstone" or action.type == "bindHearthstone") and type(action.destination) == "string"
                    and norm(action.destination) == wanted then
                    local mapId = action.toMapId or (type(action.coords) == "table" and action.coords.mapId) or step.zoneMapId
                    if mapId then return mapId end
                end
            end
        end
    end
end

-- -----------------------------------------------------------------------------
-- Graphe de trajets (liaisons vérifiées seulement) / verified transport graph
-- -----------------------------------------------------------------------------
function Resync.TransportGraph(pack, faction)
    local graph, unverified = {}, {}
    for _, link in ipairs(type(pack.transport) == "table" and pack.transport or {}) do
        if type(link) == "table" and type(link.fromMapId) == "number" and type(link.toMapId) == "number" then
            local allowed = link.faction == nil or link.faction == faction or link.faction == "Neutral"
            if allowed and link.verification == "verified" then
                graph[link.fromMapId] = graph[link.fromMapId] or {}
                table.insert(graph[link.fromMapId], link)
                if link.bidirectional == true then
                    graph[link.toMapId] = graph[link.toMapId] or {}
                    table.insert(graph[link.toMapId], {id = link.id, fromMapId = link.toMapId, toMapId = link.fromMapId,
                        mode = link.mode, durationSeconds = link.durationSeconds, verification = "verified", reverse = true})
                end
            elseif allowed then
                unverified[#unverified + 1] = link
            end
        end
    end
    return graph, unverified
end

-- Plus court chemin en nombre de liaisons (largeur d'abord, borné).
-- Shortest path by hop count (bounded breadth-first search).
local function findPath(graph, fromMaps, toMap)
    local queue, seen = {}, {}
    for _, m in ipairs(fromMaps) do queue[#queue + 1] = {map = m, path = {}}; seen[m] = true end
    local head = 1
    while head <= #queue and head <= 500 do
        local node = queue[head]
        head = head + 1
        if node.map == toMap then return node.path end
        for _, link in ipairs(graph[node.map] or {}) do
            if not seen[link.toMapId] and #node.path < 6 then
                seen[link.toMapId] = true
                local path = {}
                for i, l in ipairs(node.path) do path[i] = l end
                path[#path + 1] = link
                queue[#queue + 1] = {map = link.toMapId, path = path}
            end
        end
    end
end

-- -----------------------------------------------------------------------------
-- Instantané / snapshot
-- -----------------------------------------------------------------------------
local function snapshot(ctx)
    local chain = ctx:mapChain()
    local mapID = chain[1]
    local x, y
    if mapID and C_Map and C_Map.GetPlayerMapPosition then
        local point = addon.read(C_Map.GetPlayerMapPosition, mapID, "player")
        if point then x, y = addon.read(point.GetXY, point) end
    end
    local cooldown
    local fn = C_Container and C_Container.GetItemCooldown or rawget(_G, "GetItemCooldown")
    if fn then
        local start, duration, enabled = addon.read(fn, 6948)
        local now = addon.read(GetTime)
        if type(start) == "number" and type(duration) == "number" and type(now) == "number" and (enabled == 1 or enabled == true) then
            cooldown = math.max(0, math.ceil(start + duration - now))
        end
    end
    return {at = time and time() or 0, mapChain = chain, mapID = mapID,
        x = type(x) == "number" and x > 0 and x * 100 or nil, y = type(y) == "number" and y > 0 and y * 100 or nil,
        level = ctx:level(), faction = ctx:faction(), class = ctx:class(), hearth = ctx:hearth(), hearthCooldown = cooldown,
        flightsKnown = type(addon.characterData().flightContinents) == "table" and next(addon.characterData().flightContinents) ~= nil}
end

-- -----------------------------------------------------------------------------
-- Trajet vers une étape / travel to a step
-- -----------------------------------------------------------------------------
local function travelTo(snap, place, pack, graph, w)
    local target = place.mapID
    if not target then return {kind = "unknown", points = w.unknownTravel, uncertain = true, text = T("étape sans lieu connu")} end
    local inChain = false
    for _, m in ipairs(snap.mapChain) do if m == target then inChain = true end end
    if inChain then
        if snap.mapID == target and snap.x and place.x then
            local d = math.sqrt((snap.x - place.x) ^ 2 + (snap.y - place.y) ^ 2)
            return {kind = "same_zone", points = math.floor(d / 10) * w.sameZonePer10, distance = d,
                text = T("même zone, environ %d %% de la carte", math.floor(d + 0.5))}
        end
        return {kind = "same_zone", points = w.sameZonePer10 * 3, text = T("même zone")}
    end
    local hearthTarget = hearthMap(pack, snap.hearth)
    if hearthTarget == target then
        if snap.hearthCooldown == 0 then
            return {kind = "hearth", points = w.hearth, text = T("pierre de foyer prête vers %s", snap.hearth)}
        elseif snap.hearthCooldown then
            return {kind = "hearth_cooldown", points = w.hearth + 10, text = T("pierre de foyer vers %s, en recharge (%d min)", snap.hearth, math.ceil(snap.hearthCooldown / 60))}
        end
    end
    local path = findPath(graph, snap.mapChain, target)
    if path and #path > 0 then
        local duration, known = 0, true
        local parts = {}
        for _, link in ipairs(path) do
            if type(link.durationSeconds) == "number" then duration = duration + link.durationSeconds else known = false end
            local info = addon.mapInfo(link.toMapId)
            parts[#parts + 1] = ("%s #%d"):format(modeLabel(link.mode), link.toMapId) .. (info and info.name and (" " .. info.name) or "")
        end
        return {kind = "links", points = #path * w.linkHop, path = path, duration = known and duration or nil,
            text = T("liaisons vérifiées : %s", table.concat(parts, " > ")) .. (known and (" " .. T("(environ %d min)", math.ceil(duration / 60))) or (" " .. T("(durée inconnue)")))}
    end
    local info = addon.mapInfo(target)
    return {kind = "unknown", points = w.unknownTravel, uncertain = true,
        text = T("aucune liaison vérifiée connue vers %s", info and info.name or ("#" .. target))
            .. (snap.flightsKnown and "" or (" " .. T("(vols non relevés : ouvre la carte d'un maître de vol)")))}
end

-- -----------------------------------------------------------------------------
-- Analyse / analysis
-- -----------------------------------------------------------------------------
local function gap(list, code, status, stepId, evidence)
    list[#list + 1] = {code = code, verificationStatus = status, stepId = stepId, evidence = evidence}
end

Resync.GAP_LABELS = {
    wrong_hearth = "Pierre de foyer liée ailleurs que prévu", wrong_zone = "Pas dans la zone de l'étape",
    missing_quest = "Quête nécessaire absente du journal", already_done = "Déjà fait",
    level_mismatch = "Niveau décalé par rapport au guide", unavailable_flight = "Point de vol non confirmé",
    unknown_data = "Donnée inconnue", inapplicable = "Non applicable à ce personnage",
    missing_item = "Objet nécessaire manquant", dependency_blocked = "Bloqué par un prérequis",
}

function Resync.Analyze()
    local state = addon.GuideRuntime.Current()
    if not state then return {ok = false, message = T("Aucun guide de pack suivi : le réalignement porte sur un guide de pack.")} end
    local ctx = addon.Conditions.NewContext()
    local view, record = state.view, state.record
    local w = weights()
    local snap = snapshot(ctx)
    local memo = {}
    local selection = addon.Engine.Select(view, record, ctx, memo)
    local cursor = selection.current or addon.Engine.CursorIndex(view, record)
    local gaps = {}
    local graph, unverifiedLinks = Resync.TransportGraph(state.pack, snap.faction)

    -- Écarts sur l'étape en cours et les suivantes. / Gaps on current and next steps.
    local current = view.steps[cursor]
    if current then
        local s = addon.Engine.StepState(view, record, ctx, current.id, memo)
        if s.state == "blocked" then gap(gaps, "dependency_blocked", "verified", current.id, {s.reason})
        elseif s.state == "unknown" then gap(gaps, "unknown_data", "unknown", current.id, {s.reason})
        elseif s.state == "skipped_inapplicable" then gap(gaps, "inapplicable", "verified", current.id, {s.reason}) end
        local place = primaryPlace(state, current, cursor)
        if place.mapID and not place.arrivalZone then
            local inZone = ctx:inZone(place.mapID)
            if inZone == false then
                local info = addon.mapInfo(place.mapID)
                local here = snap.mapID and addon.mapInfo(snap.mapID)
                gap(gaps, "wrong_zone", "verified", current.id, {T("étape : %s (#%d)", info and info.name or "?", place.mapID),
                    T("toi : %s (#%s)", here and here.name or "?", tostring(snap.mapID or "?"))})
            elseif inZone == nil then
                gap(gaps, "unknown_data", "unknown", current.id, {T("position du personnage illisible")})
            end
        end
    end
    local level = snap.level
    local range = type(view.guide.level) == "table" and view.guide.level or nil
    if type(level) == "number" and range then
        if (range.max and level > range.max + 2) or (range.min and level < range.min - 2) then
            gap(gaps, "level_mismatch", "verified", nil, {T("niveau %d, guide prévu pour %s-%s", level, tostring(range.min or "?"), tostring(range.max or "?"))})
        end
    elseif level == nil then
        gap(gaps, "unknown_data", "unknown", nil, {T("niveau inconnu")})
    end
    local hearthChecked, doneSeen = false, {}
    local scanFrom = math.min(cursor, addon.Engine.CursorIndex(view, record))
    for position = scanFrom, math.min(#view.steps, cursor + 40) do
        local step = view.steps[position]
        for _, action in ipairs(step.actions or {}) do
            if action.type == "useHearthstone" and not hearthChecked then
                hearthChecked = true
                local expected = action.destination
                if expected then
                    if not snap.hearth then gap(gaps, "unknown_data", "unknown", step.id, {T("destination du foyer inconnue")})
                    elseif norm(snap.hearth) ~= norm(expected) then
                        gap(gaps, "wrong_hearth", "verified", step.id, {T("prévu : %s", expected), T("actuel : %s", snap.hearth)})
                    end
                end
            elseif action.type == "fly" and action.to then
                local known = ctx:flightKnown(action.to)
                if known == nil then gap(gaps, "unavailable_flight", "unknown", step.id, {T("point de vol « %s » non confirmé", action.to)}) end
            elseif (action.type == "useItem" or action.type == "inventoryCheck") and type(action.itemId) == "number" then
                local count = ctx:itemCount(action.itemId)
                if count == 0 then gap(gaps, "missing_item", "verified", step.id, {T("objet %d : 0 en sac", action.itemId)}) end
            end
        end
        for _, q in ipairs(questIds(step)) do
            local turned = ctx:questTurnedIn(q.id)
            if turned and (q.type == "acceptQuest" or q.type == "turnInQuest" or q.type == "questObjective") and not doneSeen[q.id] then
                local s = record.steps[step.id]
                if not (s and addon.Engine.TERMINAL[s.s]) then
                    doneSeen[q.id] = true
                    gap(gaps, "already_done", "verified", step.id, {T("quête %d déjà rendue", q.id)})
                end
            elseif (q.type == "turnInQuest" or q.type == "questObjective") and turned == false and ctx:questInLog(q.id) == false then
                -- La quête doit être acceptée avant : ne se saute pas. / Must be accepted first.
                local acceptedBefore = false
                for back = 1, position - 1 do
                    for _, a in ipairs(view.steps[back].actions or {}) do
                        if a.type == "acceptQuest" and a.questId == q.id then acceptedBefore = view.steps[back].id end
                    end
                end
                local s = acceptedBefore and record.steps[acceptedBefore]
                if position == cursor or (s and addon.Engine.SATISFIED[s.s]) then
                    gap(gaps, "missing_quest", "verified", step.id, {T("quête %d absente du journal et non rendue", q.id)})
                end
            end
        end
    end

    -- Candidats de reprise / resume candidates
    local candidates, infeasible = {}, {}
    local modes = type(addon.settings().guideModes) == "table" and addon.settings().guideModes or {}
    for position = math.max(1, cursor - LOOK_BACK), math.min(#view.steps, cursor + LOOK_AHEAD) do
        local step = view.steps[position]
        local latched = record.steps[step.id]
        if not (latched and addon.Engine.TERMINAL[latched.s]) and not step.optional then
            local s = addon.Engine.StepState(view, record, ctx, step.id, memo)
            if s.state == "blocked" then
                if #infeasible < 5 then infeasible[#infeasible + 1] = {stepId = step.id, position = position, reason = s.reason} end
            elseif s.state ~= "skipped_inapplicable" and not addon.Engine.TERMINAL[s.state] then
                local place = primaryPlace(state, step, position)
                local travel = travelTo(snap, place, state.pack, graph, w)
                local parts = {{label = T("trajet"), points = travel.points, text = travel.text}}
                local total = travel.points
                local skipped, required = 0, nil
                for between = cursor, position - 1 do
                    local other = view.steps[between]
                    local os = addon.Engine.StepState(view, record, ctx, other.id, memo)
                    if not addon.Engine.TERMINAL[os.state] and os.state ~= "skipped_inapplicable" and isQuestStep(other) and not other.optional then
                        skipped = skipped + 1
                    end
                end
                -- Prérequis obligatoires des étapes à partir du candidat.
                -- Required prerequisites of steps from the candidate on.
                local unknownPrereq = s.state == "unknown" and s.dependency and 1 or 0
                for ahead = position, math.min(#view.steps, position + 10) do
                    local other = view.steps[ahead]
                    for _, ref in ipairs(type(other.prerequisites) == "table" and other.prerequisites or {}) do
                        local ok, why = addon.Engine.ResolveRef(view, record, ctx, ref, memo, 0)
                        local refPos = type(ref) == "string" and view.index[ref] or nil
                        if ok == false and refPos and refPos < position then required = required or {stepId = other.id, need = ref, reason = why} end
                    end
                end
                if required then
                    if #infeasible < 5 then infeasible[#infeasible + 1] = {stepId = step.id, position = position,
                        reason = T("prérequis obligatoire non fait : %s (pour %s)", tostring(required.need), required.stepId)} end
                else
                    if skipped > 0 then
                        parts[#parts + 1] = {label = T("objectifs laissés de côté"), points = skipped * w.skippedObjective, text = T("%d étape(s) de quête", skipped)}
                        total = total + skipped * w.skippedObjective
                    end
                    if position < cursor then
                        parts[#parts + 1] = {label = T("retour en arrière"), points = (cursor - position) * w.backtrack, text = T("%d étape(s)", cursor - position)}
                        total = total + (cursor - position) * w.backtrack
                    end
                    local stepLevel = type(step.level) == "table" and step.level or nil
                    if stepLevel and type(level) == "number" then
                        local gapLevel = 0
                        if stepLevel.min and level < stepLevel.min then gapLevel = stepLevel.min - level end
                        if stepLevel.max and level > stepLevel.max then gapLevel = level - stepLevel.max end
                        if gapLevel > 0 then
                            parts[#parts + 1] = {label = T("niveau"), points = gapLevel * w.levelGap, text = T("%d niveau(x) hors plage", gapLevel)}
                            total = total + gapLevel * w.levelGap
                        end
                    end
                    if unknownPrereq > 0 then
                        parts[#parts + 1] = {label = T("prérequis inconnu"), points = w.unknownPrereq, text = s.reason or "?"}
                        total = total + w.unknownPrereq
                    end
                    for _, action in ipairs(step.actions or {}) do
                        if action.type == "dungeonHint" and modes.dungeons == false then
                            parts[#parts + 1] = {label = T("préférences"), points = w.excludedMode, text = T("donjon exclu de tes préférences")}
                            total = total + w.excludedMode
                        end
                    end
                    candidates[#candidates + 1] = {kind = "step", stepId = step.id, position = position, score = total, parts = parts,
                        travel = travel, uncertain = travel.uncertain or unknownPrereq > 0, place = place, isCurrent = position == cursor,
                        text = place.text}
                end
            end
        end
    end
    table.sort(candidates, function(a, b)
        if a.score ~= b.score then return a.score < b.score end
        return math.abs(a.position - cursor) < math.abs(b.position - cursor)
    end)
    local top = {}
    for _, c in ipairs(candidates) do
        local distinct = true
        for _, t in ipairs(top) do if math.abs(t.position - c.position) <= 3 then distinct = false end end
        if distinct then top[#top + 1] = c end
        if #top >= MAX_CANDIDATES then break end
    end
    -- Guide suivant / next guide
    for _, t in ipairs(addon.Engine.Transitions(view, record, ctx)) do
        local overLevel = range and range.max and type(level) == "number" and level > range.max
        if t.resolvable and t.when ~= false and (selection.finished or overLevel or cursor >= #view.steps - 2) then
            top[#top + 1] = {kind = "nextGuide", packId = t.packId, guideId = t.guideId, stepId = t.stepId, title = t.title,
                score = nil, parts = {{label = T("guide suivant"), points = 0, text = overLevel and T("niveau au-dessus du guide") or T("fin du guide proche")}},
                uncertain = t.when == nil}
        end
    end
    local unknowns = {}
    if not snap.hearth then unknowns[#unknowns + 1] = T("destination du foyer") end
    if not snap.flightsKnown then unknowns[#unknowns + 1] = T("points de vol connus (aucune carte de vol relevée)") end
    if #unverifiedLinks > 0 then unknowns[#unknowns + 1] = T("%d liaison(s) du pack non vérifiée(s), non utilisée(s)", #unverifiedLinks) end
    if not snap.x then unknowns[#unknowns + 1] = T("coordonnées du personnage") end
    local result = {ok = true, snapshot = snap, gaps = gaps, candidates = top, infeasible = infeasible, unknowns = unknowns,
        cursor = cursor, scoreVersion = Resync.SCORE_VERSION, weights = w, packId = state.packId, guideId = state.guideId,
        revision = state.revision, gkey = state.gkey}
    Resync.last = result
    return result
end

-- Diagnostics au format de l'export IA v2. / Diagnostics in AI export format.
function Resync.Diagnostics(result)
    local list = {}
    for _, g in ipairs(result and result.gaps or {}) do
        local evidence = {}
        for _, e in ipairs(g.evidence or {}) do evidence[#evidence + 1] = tostring(e) end
        list[#list + 1] = Json.NewObject({code = g.code, verificationStatus = g.verificationStatus, stepId = g.stepId or Json.null,
            evidence = Json.NewArray(evidence)})
    end
    return list
end

-- -----------------------------------------------------------------------------
-- Propositions / proposals
-- -----------------------------------------------------------------------------
local function checkpoint(label)
    local state = addon.GuideRuntime.Current()
    if not state then return nil end
    return addon.Progress.Checkpoint(state.record, label or "resync")
end

function Resync.ResumeAt(stepId)
    local state = addon.GuideRuntime.Current()
    if not state or not state.view.index[stepId] then return {ok = false, message = T("Étape introuvable.")} end
    checkpoint("resync")
    addon.Engine.GoTo(state.view, state.record, stepId)
    addon.Progress.Log(state.record, "resync", stepId, T("Réalignement : reprise choisie"))
    addon.GuideRuntime.Evaluate(true)
    addon.Nav.Refresh()
    return {ok = true, message = T("Reprise à l'étape %d. Les étapes laissées de côté ne sont pas marquées faites ; « Restaurer » revient en arrière.", state.view.index[stepId])}
end

-- Trajet de rattrapage temporaire : patch local, mêmes contrôles qu'un patch d'IA.
-- Temporary catch-up route: local patch, same checks as an AI patch.
function Resync.BuildCatchUp(candidate)
    local state = addon.GuideRuntime.Current()
    if not state or not candidate or candidate.kind ~= "step" then return nil end
    local J = Json
    local entry = addon.Registry.PackEntry(state.packId, state.revision) or {}
    local steps, n = {}, 0
    local function add(action, textValue)
        n = n + 1
        local id = ("resync-%d-%d"):format(time and time() or 0, n)
        action.id = id .. "-a"
        action.text = textValue
        steps[#steps + 1] = J.NewObject({id = id, actions = J.NewArray({J.NewObject(action)})})
    end
    local travel = candidate.travel or {}
    local place = candidate.place or {}
    if travel.kind == "hearth" or travel.kind == "hearth_cooldown" then
        add({type = "useHearthstone", destination = Resync.last and Resync.last.snapshot.hearth or nil, toMapId = place.mapID},
            T("Utiliser la pierre de foyer (%s)", Resync.last and Resync.last.snapshot.hearth or "?"))
    elseif travel.kind == "links" then
        for _, link in ipairs(travel.path or {}) do
            local info = addon.mapInfo(link.toMapId)
            add({type = "transport", mode = (link.mode == "walk" or link.mode == "flight") and "other" or link.mode, toMapId = link.toMapId,
                connectionId = link.id}, T("Liaison vérifiée (%s) vers %s", modeLabel(link.mode), info and info.name or ("#" .. link.toMapId)))
        end
    elseif travel.kind == "unknown" then
        local info = place.mapID and addon.mapInfo(place.mapID)
        add({type = "note", completion = "manual"}, T("Rejoindre %s : aucune liaison vérifiée connue. Trajet à choisir toi-même (ou demande un trajet découpé à ton IA : Export IA > Me réaligner).",
            info and info.name or "?"))
    end
    local target = state.view.steps[candidate.position]
    if place.mapID and place.x and target then
        local coords
        for _, action in ipairs(target.actions or {}) do
            if type(action.coords) == "table" and action.coords.mapId == place.mapID then coords = Json.Copy(action.coords) end
        end
        if coords then
            add({type = "navigate", coords = coords, completion = coords.verification == "verified" and nil or "manual"},
                T("Aller au point de l'étape %d", candidate.position))
        end
    end
    if #steps == 0 then return nil end
    return J.NewObject({schemaVersion = 1, patchId = ("resync-%d"):format(time and time() or 0),
        base = J.NewObject({packId = state.packId, guideId = state.guideId, revision = entry.revision or state.revision,
            contentHash = entry.hashes and entry.hashes.content or nil, stepId = candidate.stepId}),
        title = T("Rattrapage vers l'étape %d", candidate.position), reason = T("Réalignement local"),
        operations = J.NewArray({J.NewObject({op = "CHECKPOINT", stepId = candidate.stepId}),
            J.NewObject({op = "INSERT_BEFORE", anchorStepId = candidate.stepId, steps = J.NewArray(steps)}),
            J.NewObject({op = "RESUME", guideId = state.guideId, stepId = candidate.stepId})})})
end

function Resync.ApplyCatchUp(candidate)
    local patch = Resync.BuildCatchUp(candidate)
    if not patch then return {ok = false, message = T("Aucun trajet de rattrapage à proposer : reprends simplement à cette étape.")} end
    local report = addon.PatchValidator.Validate(patch, {localPlan = true})
    if not report.ok then
        return {ok = false, message = T("Rattrapage refusé par la validation : %s", report.errors[1] and report.errors[1].message or "?")}
    end
    checkpoint("resync")
    local result = addon.PatchEngine.Apply(report)
    if not result.ok then return result end
    local state = addon.GuideRuntime.Current()
    local first = patch.operations[2].steps[1].id
    if state and state.view.index[first] then
        addon.Engine.GoTo(state.view, state.record, first)
        addon.GuideRuntime.Evaluate(true)
        addon.Nav.Refresh()
    end
    return {ok = true, message = T("Trajet de rattrapage ajouté (%d étape(s) temporaire(s)), puis reprise à l'étape %d. « Annuler le dernier patch » ou « Restaurer » le retire.",
        #patch.operations[2].steps, candidate.position)}
end

function Resync.SwitchGuide(candidate)
    checkpoint("resync")
    local ok = addon.GuideRuntime.Activate(candidate.packId, candidate.guideId)
    if ok and candidate.stepId then addon.GuideRuntime.GoTo(candidate.stepId) end
    return {ok = ok and true or false, message = ok and T("Guide suivant activé : %s.", candidate.title or candidate.guideId) or T("Guide introuvable.")}
end

-- Annule le dernier réalignement (patch local retiré, progression restaurée).
-- Undoes the last realignment (local patch removed, progress restored).
function Resync.Restore()
    local state = addon.GuideRuntime.Current()
    if not state then return {ok = false, message = T("Aucun guide de pack suivi.")} end
    local info = addon.PatchEngine.Info(state.gkey)
    local last = info.list and info.list[#info.list]
    if last and tostring(last.patchId):match("^resync%-") then
        return addon.PatchEngine.Rollback(state.gkey)
    end
    for _, cp in ipairs(state.record.checkpoints) do
        if cp.label == "resync" then
            addon.Progress.Restore(state.record, cp)
            addon.GuideRuntime.Evaluate(true)
            addon.Nav.Refresh()
            return {ok = true, message = T("Position d'avant le réalignement restaurée.")}
        end
    end
    return {ok = false, message = T("Aucun réalignement à restaurer.")}
end

-- -----------------------------------------------------------------------------
-- Écart détecté pendant le jeu (stratégie « réalignement » ou « IA »)
-- Drift detected while playing ("realign" or "ai" strategy)
-- -----------------------------------------------------------------------------
function Resync.CheckDrift()
    local strategy = addon.settings().guideStrategy or "realign"
    if strategy == "strict" then return end
    local state = addon.GuideRuntime.Current()
    if not state or not state.route then return end
    local display = state.route.steps[state.route.current]
    if not display or not display.mapID or display.arrivalZone then return end
    if state.record.driftWarned == display.stepId then return end
    local ctx = addon.Conditions.NewContext()
    if ctx:inZone(display.mapID) == false then
        state.record.driftWarned = display.stepId
        if strategy == "ai" then
            addon.message(T("Tu sembles t'écarter du guide. Guides > Réalignement (/shadsun realigner) propose une reprise ; Export IA > « Me réaligner » prépare la demande pour ton IA."))
        else
            addon.message(T("Tu sembles t'écarter du guide. Guides > Réalignement (/shadsun realigner) propose une reprise."))
        end
    end
end
