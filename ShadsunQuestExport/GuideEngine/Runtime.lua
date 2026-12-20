-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Runtime.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Pont entre le moteur 2.0 et la navigation existante (une seule
--      navigation : jamais deux moteurs qui avancent en même temps).
--      Le guide de pack actif est présenté à Nav, au cadre de suivi, à TomTom
--      et aux boutons « Cibler » comme un itinéraire v1 (étapes d'affichage),
--      construit une fois à l'activation. Les événements du jeu déclenchent
--      une réévaluation regroupée du seul guide actif ; l'arrivée à un point
--      ou dans une zone est transmise au moteur, qui décide de l'avancée.
-- EN : Bridge between the 2.0 engine and the existing navigation: the
--      active pack guide is exposed as a v1-shaped route (display steps);
--      events trigger a coalesced re-evaluation of the active guide only.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Runtime = {}
addon.GuideRuntime = Runtime

local Engine = addon.Engine
local active -- {packId, guideId, revision, view, record, route, pack, overlay}
local pending = false

local function data() return addon.characterData() end

local STATE_LABELS = {
    pending = "à faire", active = "en cours", complete_observed = "fait (observé)", complete_manual = "fait (confirmé)",
    skipped_inapplicable = "non applicable", skipped_manual = "passée", blocked = "bloquée", unknown = "à vérifier",
    optional_pending = "facultative", failed = "échouée",
}
function Runtime.StateLabel(state) return T(STATE_LABELS[state] or state or "?") end

-- -----------------------------------------------------------------------------
-- Étapes d'affichage (forme v1) / display steps (v1 shape)
-- -----------------------------------------------------------------------------
local function text(action, step)
    local pack, overlay = active.pack, active.overlay
    local value = action and action.textKey and addon.Texts.Resolve(pack, action.textKey, nil, overlay)
    value = value or (action and type(action.text) == "string" and action.text)
    value = value or (step.textKey and addon.Texts.Resolve(pack, step.textKey, nil, overlay))
    value = value or (type(step.text) == "string" and step.text)
    if not value and action then
        local v1 = addon.REGISTRY.actions[action.type] and addon.REGISTRY.actions[action.type].v1 or "note"
        value = addon.Route.ActionLabel(v1)
    end
    return addon.Texts.Sanitize(value or "")
end
Runtime.Text = function(action, step) return text(action, step) end

local function coordsOf(action)
    local c = type(action.coords) == "table" and action.coords or nil
    if not c then return end
    if c.kind == "map_percent" then return c.mapId, c.x, c.y, c.verification == "verified", c end
    if c.kind == "map_normalized" then return c.mapId, c.x * 100, c.y * 100, c.verification == "verified", c end
end

local function targetNames(step)
    local names, seen = {}, {}
    for _, action in ipairs(step.actions or {}) do
        local list = {}
        if type(action.targets) == "table" then list = action.targets elseif type(action.npc) == "table" then list = {action.npc} end
        for _, npc in ipairs(list) do
            local name = addon.Texts.NpcName(active.pack, npc, active.overlay)
            if name and not seen[name] then seen[name] = true; names[#names + 1] = name end
        end
    end
    return #names > 0 and table.concat(names, ", ") or nil
end

function Runtime.DisplayStep(step, position, states)
    local primary, coordAction
    for _, action in ipairs(step.actions or {}) do
        local state = states and states[action.id]
        local open = not (state and Engine.SATISFIED[state.state])
        if open and not primary then primary = action end
        if open and not coordAction and coordsOf(action) then coordAction = action end
    end
    primary = primary or (step.actions or {})[1]
    coordAction = coordAction or primary
    local spec = primary and addon.REGISTRY.actions[primary.type]
    local display = {engine = true, stepId = step.id, position = position, action = spec and spec.v1 or "note",
        text = primary and text(primary, step) or "", target = targetNames(step), questId = primary and primary.questId,
        quest = primary and primary.questId}
    local extra = #(step.actions or {}) - 1
    if extra > 0 then display.text = display.text .. " " .. T("(+%d action(s))", extra) end
    -- Description détaillée (facultative) : l'étape reste courte.
    -- Optional detailed description: the step text stays short.
    local details = step.detailsKey and addon.Texts.Resolve(active.pack, step.detailsKey, nil, active.overlay)
    details = details or (type(step.details) == "string" and step.details) or nil
    if details and details ~= "" then display.details = addon.Texts.Sanitize(details) end
    local mapID, x, y, verified, raw = nil, nil, nil, false, nil
    if coordAction then mapID, x, y, verified, raw = coordsOf(coordAction) end
    if mapID then
        display.mapID, display.x, display.y, display.verified = mapID, x, y, verified
        if raw and raw.radius and raw.radiusUnit == "yards" then display.radiusYards = raw.radius end
        local mode = coordAction and Engine.CompletionMode(coordAction)
        display.arrivalPoint = mode == "arrival"
        display.arrivalActionId = coordAction and coordAction.id
        if not verified then display.text = display.text .. " " .. T("(point non vérifié)") end
    elseif primary and primary.toMapId then
        display.mapID = primary.toMapId
        display.arrivalZone = true
        display.arrivalActionId = primary.id
    elseif step.zoneMapId then
        display.mapID = step.zoneMapId
    end
    if primary and primary.type == "useHearthstone" and not display.mapID then display.arrivalZone = false end
    local level = step.level or active.view.guide.level
    if type(level) == "table" then
        display.level = level.min and level.max and (level.min .. "-" .. level.max) or tostring(level.recommended or level.min or "")
    end
    return display
end

-- Texte d'une action pour un guide chargé (export IA). / Action text for a loaded guide.
function Runtime.TextFor(state, action, step)
    local saved = active
    active = state
    local ok, value = pcall(text, action, step)
    active = saved
    if not ok then addon.recordError("TextFor", value); return "" end
    return value
end

-- Étape d'affichage pour un guide chargé mais non actif (adaptation, aperçu).
-- Display step for a loaded, non-active guide (adaptation, preview).
function Runtime.DisplayStepFor(state, step, position, states)
    local saved = active
    active = state
    local ok, display = pcall(Runtime.DisplayStep, step, position, states)
    active = saved
    if not ok then addon.recordError("DisplayStepFor", display); return {text = "?", action = "note"} end
    return display
end

local function buildRoute()
    local view = active.view
    local steps = {}
    for position, step in ipairs(view.steps) do steps[position] = Runtime.DisplayStep(step, position) end
    local entry = addon.Registry.PackEntry(active.packId, active.revision)
    local titleKey = view.guide.titleKey
    local title = (titleKey and addon.Texts.Resolve(active.pack, titleKey, nil, active.overlay)) or view.guide.guideId
    active.route = {engine = true, title = addon.Texts.Sanitize(title), steps = steps, current = 1,
        packId = active.packId, guideId = active.guideId, revision = active.revision, packTitle = entry and entry.title,
        key = addon.Store.PackKey(active.packId, active.guideId)}
end

-- -----------------------------------------------------------------------------
-- Activation / activation
-- -----------------------------------------------------------------------------
function Runtime.Load(packId, guideId, revision)
    local pack, overlay, entry, key = addon.Registry.Load(packId, revision)
    if not pack then return nil, overlay end
    local guide = addon.Registry.FindGuide(pack, guideId)
    if not guide then return nil, T("Guide introuvable dans ce pack.") end
    local gkey = addon.Progress.Key(packId, guideId, key)
    local patches = addon.PatchEngine and addon.PatchEngine.Applied(gkey) or nil
    local view = Engine.BuildView(pack, guide, {packId = packId, revision = key, patches = patches, guideKey = gkey})
    return {pack = pack, overlay = overlay, entry = entry, view = view, revision = key, guide = guide, gkey = gkey}
end

function Runtime.Activate(packId, guideId, revision, silent)
    local loaded, err = Runtime.Load(packId, guideId, revision)
    if not loaded then
        if not silent then addon.message(err or T("Guide introuvable.")) end
        return false, err
    end
    if active and active.record then active.record.suspended = true end
    local record = addon.Progress.Get(packId, guideId, loaded.revision, true)
    record.suspended = nil
    active = {packId = packId, guideId = guideId, revision = loaded.revision, view = loaded.view, record = record,
        pack = loaded.pack, overlay = loaded.overlay, gkey = loaded.gkey}
    buildRoute()
    local character = data()
    character.activeGuide = {kind = "pack", packId = packId, guideId = guideId, revision = loaded.revision}
    character.activeRoute = nil
    if not silent then character.routePaused = nil end
    addon.Store.Touch(addon.Store.PackKey(packId, guideId))
    Runtime.Evaluate(true)
    if not silent then
        addon.Nav.Refresh()
        local route = active.route
        addon.message(T("Guide suivi : %s", route.title or "?"))
    end
    return true
end

-- Rechargement de l'interface : le guide actif est rechargé à la demande.
-- After a reload, the active guide is reloaded on demand.
function Runtime.Ensure()
    local guide = data().activeGuide
    if type(guide) ~= "table" or guide.kind ~= "pack" then return nil end
    if active and active.packId == guide.packId and active.guideId == guide.guideId and active.revision == guide.revision then
        return active
    end
    local ok = Runtime.Activate(guide.packId, guide.guideId, guide.revision, true)
    if not ok then
        data().activeGuide = nil
        addon.message(T("Le guide suivi n'est plus dans la bibliothèque (pack supprimé ?) : suivi arrêté, progression conservée."))
        return nil
    end
    return active
end

function Runtime.Suspend()
    if active and active.record then active.record.suspended = true end
    active = nil
end

function Runtime.Current() return Runtime.Ensure() end
function Runtime.ActiveRoute()
    local state = Runtime.Ensure()
    return state and state.route or nil
end

-- Après un patch ou une traduction : vue reconstruite, progression gardée.
-- Rebuild after a patch or translation; progress kept.
function Runtime.Rebuild()
    if not active then return end
    local packId, guideId, revision = active.packId, active.guideId, active.revision
    active = nil
    addon.Registry.Invalidate(packId)
    Runtime.Activate(packId, guideId, revision, true)
    addon.Nav.Refresh()
end

-- -----------------------------------------------------------------------------
-- Évaluation / evaluation
-- -----------------------------------------------------------------------------
function Runtime.Evaluate(advance)
    if not active then return end
    local ctx = addon.Conditions.NewContext()
    local view, record, route = active.view, active.record, active.route
    local selection, info
    if advance then selection, info = Engine.Advance(view, record, ctx)
    else selection = Engine.Select(view, record, ctx, {}) end
    -- Reprise prévue par un patch (revalidée). / Patch resume (revalidated).
    if advance and view.resume and #view.resume > 0 and addon.PatchEngine.CheckResume(active, ctx) then
        selection, info = Engine.Advance(view, record, addon.Conditions.NewContext())
    end
    active.selection, active.info = selection, info
    local memo = selection.memo
    -- Fin de guide avec objectifs persistants ouverts : dernière étape APPLICABLE au personnage
    -- (comme la source, qui retire au chargement les étapes filtrées), jamais une étape non applicable.
    -- End of guide with open persistent objectives: last step applicable to this character.
    local index = selection.current
    if not index then
        index = #view.steps
        for position = #view.steps, 1, -1 do
            local state = Engine.StepState(view, record, ctx, view.steps[position].id, memo)
            if state.state ~= "skipped_inapplicable" then index = position; break end
        end
    end
    route.current = index
    record.lastShown = index
    route.finished = selection.finished
    route.endWithGaps = selection.endWithGaps
    route.review = record.review
    -- Mise à jour de l'étape affichée et de l'aperçu. / Current + preview update.
    local window = (addon.settings().previewCount or 3) + 1
    for position = math.max(1, index - 1), math.min(#view.steps, index + window) do
        local step = view.steps[position]
        local state = Engine.StepState(view, record, ctx, step.id, memo)
        local display = Runtime.DisplayStep(step, position, state.actions)
        display.state, display.stateLabel = state.state, Runtime.StateLabel(state.state)
        display.done = Engine.TERMINAL[state.state] or nil
        if state.state == "blocked" or state.state == "unknown" then display.blockedReason = state.reason end
        local counters = {}
        for _, action in ipairs(step.actions or {}) do
            local a = state.actions[action.id]
            if a and a.counter then counters[#counters + 1] = a.counter end
        end
        display.counters = #counters > 0 and table.concat(counters, " · ") or nil
        local lines = {}
        if #(step.actions or {}) > 1 then
            for _, action in ipairs(step.actions) do
                local a = state.actions[action.id] or {}
                lines[#lines + 1] = ("%s %s%s"):format(Engine.SATISFIED[a.state] and "[x]" or "[ ]", text(action, step),
                    a.counter and (" (" .. a.counter .. ")") or "")
            end
        end
        display.actionLines = lines
        route.steps[position] = display
    end
    local parallel = {}
    for _, position in ipairs(selection.parallel) do
        local step = view.steps[position]
        local state = Engine.StepState(view, record, ctx, step.id, memo)
        parallel[#parallel + 1] = {stepId = step.id, position = position, text = text(step.actions[1], step),
            state = state.state, reason = state.reason}
    end
    for _, position in ipairs(selection.optional) do
        local step = view.steps[position]
        parallel[#parallel + 1] = {stepId = step.id, position = position, text = text(step.actions[1], step),
            state = "optional_pending", optional = true}
    end
    route.parallel = parallel
    route.ignored = #selection.ignored
    route.loopPending = info and info.loopUnknown or record.loopPending
    route.transitions = selection.finished and Engine.Transitions(view, record, ctx) or nil
    return selection
end

local function afterChange(announce)
    local before = active and active.route and active.route.current
    Runtime.Evaluate(true)
    addon.Nav.Refresh()
    if announce ~= false and addon.Nav.Announce and active and active.route.current ~= before then addon.Nav.Announce() end
    if active and active.route.finished then
        local route = active.route
        local next = route.transitions and route.transitions[1]
        if next and next.resolvable and next.when ~= false then
            addon.message(T("Guide terminé. Guide suivant proposé : %s (Guides > Bibliothèque).", next.title or next.guideId))
        elseif next and not next.resolvable then
            addon.message(T("Guide terminé. Le guide suivant (%s) n'est pas dans la bibliothèque.", next.guideId or "?"))
        else
            addon.message(T("Guide terminé : %s", route.title or ""))
        end
    elseif active and active.route.endWithGaps then
        addon.message(T("Fin du guide atteinte, mais %d étape(s) requise(s) restent à faire (Guides > Réalignement).", active.route.ignored or 0))
    end
end

-- Regroupe les événements en rafale. / Coalesces bursts of events.
local zoneChanged = false
function Runtime.OnEvent(event)
    if not data().activeGuide or data().activeGuide.kind ~= "pack" then return end
    if event == "ZONE_CHANGED_NEW_AREA" then zoneChanged = true end
    if addon.Nav.IsPaused() or pending then return end
    pending = true
    local function run()
        pending = false
        if Runtime.Ensure() then
            afterChange()
            -- Écart au guide après un changement de zone. / Drift after a zone change.
            if zoneChanged and addon.Resync then
                local ok, err = pcall(addon.Resync.CheckDrift)
                if not ok then addon.recordError("Resync", err) end
            end
        end
        zoneChanged = false
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.3, run) else run() end
end

-- -----------------------------------------------------------------------------
-- Commandes du joueur / player commands
-- -----------------------------------------------------------------------------
local function currentStepId()
    if not Runtime.Ensure() then return end
    local display = active.route.steps[active.route.current]
    return display and display.stepId
end
Runtime.CurrentStepId = currentStepId

function Runtime.Next()
    if not Runtime.Ensure() then return end
    local moved = Engine.Next(active.view, active.record, addon.Conditions.NewContext())
    if not moved then addon.message(T("Dernière étape du guide.")) end
    afterChange()
end

function Runtime.Prev()
    if not Runtime.Ensure() then return end
    Engine.Prev(active.view, active.record, active.route.current)
    Runtime.Evaluate(false)
    addon.Nav.Refresh()
end

-- Marquer fait (avec confirmation si une quête n'est pas observée terminée).
function Runtime.Done(confirmed)
    local id = currentStepId()
    if not id then return end
    local result = Engine.MarkDone(active.view, active.record, addon.Conditions.NewContext(), id, confirmed)
    if result.needsConfirm then return result end
    afterChange()
    return result
end

function Runtime.Skip(reason)
    local id = currentStepId()
    if not id then return end
    Engine.Skip(active.view, active.record, id, reason)
    afterChange()
end

function Runtime.GoTo(stepId)
    if not Runtime.Ensure() then return false end
    if not Engine.GoTo(active.view, active.record, stepId) then return false end
    afterChange()
    return true
end

function Runtime.GoToIndex(index)
    if not Runtime.Ensure() then return end
    local step = active.view.steps[index]
    if step then Runtime.GoTo(step.id) end
end

function Runtime.Unmark(stepId)
    if not Runtime.Ensure() then return end
    Engine.Unmark(active.view, active.record, stepId or currentStepId())
    afterChange(false)
end

-- Arrivée signalée par la navigation : seul le déplacement est validé.
-- Arrival from navigation: only the movement part is validated.
function Runtime.OnArrival(kind, display)
    if not Runtime.Ensure() or not display or not display.arrivalActionId then return end
    local view, record = active.view, active.record
    local entry = view.actions[display.arrivalActionId]
    if not entry then return end
    local mode = Engine.CompletionMode(entry.action)
    if kind == "point" and mode == "arrival" then
        if display.verified then
            addon.Progress.SetAction(record, entry.action.id, "complete_observed", T("arrivé au point"))
        elseif (addon.settings().unverifiedArrival or "auto") ~= "confirm" then
            -- Réglage par défaut : validation à l'arrivée, comme la source (point non vérifié en jeu).
            -- Default: validate on arrival like the source (point not verified in game).
            addon.Progress.SetAction(record, entry.action.id, "complete_observed", T("arrivé au point (non vérifié)"))
        else
            addon.Progress.SetAction(record, entry.action.id, "arrived_unverified", T("arrivé sur un point non vérifié"))
        end
    elseif kind == "zone" and mode == "arrival_zone" then
        addon.Progress.SetAction(record, entry.action.id, "complete_observed", T("arrivé dans la zone"))
    else
        return
    end
    afterChange()
end

-- Diagnostic / diagnostics
function Runtime.Info()
    local state = Runtime.Ensure()
    if not state then return nil end
    return {packId = state.packId, guideId = state.guideId, revision = state.revision, steps = #state.view.steps,
        cursor = state.record.cursor, current = state.route.current, finished = state.route.finished,
        parallel = #(state.route.parallel or {}), ignored = state.route.ignored}
end

function Runtime.State() return active end
