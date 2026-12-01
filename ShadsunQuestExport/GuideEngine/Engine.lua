-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Engine.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Moteur d'exécution des guides de packs.
--      - Une étape (bloc) peut porter plusieurs actions, cibles, repères,
--        conditions et objectifs en parallèle.
--      - Conditions séparées : éligibilité (step.eligibility), prérequis
--        (prerequisites), fin (completion), navigation (coordonnées).
--      - États : pending, active, complete_observed, complete_manual,
--        skipped_inapplicable, skipped_manual, blocked, unknown,
--        optional_pending, failed ; chaque état a une raison et une preuve.
--      - « Inconnu » n'est jamais « terminé » ; l'arrivée à un repère ne
--        valide que le déplacement, jamais une acceptation ou une remise de
--        quête ; une quête aux objectifs remplis n'est pas « rendue ».
--      - Objectifs persistants (parallel.kind = persistent) et groupes
--        (parallel.kind = group) restent suivis sans bloquer l'avancée, mais
--        empêchent la fin du guide tant qu'ils sont requis.
--      - Boucles explicites et bornées (loop.backTo / while / maxIterations).
--      - Évaluation paresseuse : seules les étapes utiles sont calculées
--        (pas de balayage complet du guide à chaque événement).
--      - Un état observé est figé quand le curseur dépasse l'étape : vendre
--        un objet ou changer de zone ne fait pas reculer le guide.
-- EN : Pack guide execution engine: multi-action blocks, separate
--      eligibility/prerequisite/completion conditions, explicit states with
--      reasons, persistent objectives, bounded loops, lazy evaluation,
--      latched observed states.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Engine = {}
addon.Engine = Engine

local Conditions = addon.Conditions
local REG = addon.REGISTRY

local TERMINAL = {complete_observed = true, complete_manual = true, skipped_inapplicable = true, skipped_manual = true, failed = true}
local SATISFIED = {complete_observed = true, complete_manual = true, skipped_inapplicable = true}
Engine.TERMINAL, Engine.SATISFIED = TERMINAL, SATISFIED

-- -----------------------------------------------------------------------------
-- Vue d'un guide (étapes triées, index, éventuels patchs)
-- Guide view (sorted steps, indexes, optional patches)
-- -----------------------------------------------------------------------------
function Engine.BuildView(pack, guide, meta)
    local view = {pack = pack, guide = guide, meta = meta or {}, steps = {}, index = {}, labels = {}, actions = {},
        persistent = {}, groups = {}, origin = {}}
    for _, step in ipairs(guide.steps or {}) do view.steps[#view.steps + 1] = step end
    table.sort(view.steps, function(a, b) return (a.order or 0) < (b.order or 0) end)
    if addon.PatchEngine and meta and meta.patches then
        addon.PatchEngine.ApplyToView(view, meta.patches)
    end
    Engine.Reindex(view)
    return view
end

function Engine.Reindex(view)
    view.index, view.labels, view.actions, view.persistent, view.groups = {}, {}, {}, {}, {}
    for position, step in ipairs(view.steps) do
        view.index[step.id] = position
        for _, label in ipairs(type(step.labels) == "table" and step.labels or {}) do
            view.labels[label] = view.labels[label] or {}
            table.insert(view.labels[label], step.id)
        end
        for _, action in ipairs(step.actions or {}) do view.actions[action.id] = {action = action, step = step} end
        local parallel = type(step.parallel) == "table" and step.parallel or nil
        if parallel and parallel.kind == "persistent" then view.persistent[#view.persistent + 1] = position end
        if parallel and parallel.kind == "group" and parallel.group then
            view.groups[parallel.group] = view.groups[parallel.group] or {}
            table.insert(view.groups[parallel.group], position)
        end
    end
end

-- -----------------------------------------------------------------------------
-- Actions / actions
-- -----------------------------------------------------------------------------
local function completionMode(action)
    local spec = REG.actions[action.type]
    if type(action.completion) == "string" then return action.completion end
    if type(action.completion) == "table" then return "condition" end
    return spec and spec.completion or "manual"
end
Engine.CompletionMode = completionMode

local function reputationAtLeast(factionId, standing)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = addon.read(C_Reputation.GetFactionDataByID, factionId)
        if type(data) == "table" and type(data.reaction) == "number" then return data.reaction >= standing end
    end
    if type(GetFactionInfoByID) == "function" then
        local _, _, standingId = addon.read(GetFactionInfoByID, factionId)
        if type(standingId) == "number" then return standingId >= standing end
    end
    return nil
end

-- Observation propre à chaque type d'action. / Per-type observation.
local observers = {
    acceptQuest = function(a, ctx)
        local inLog, turned = ctx:questInLog(a.questId), ctx:questTurnedIn(a.questId)
        if inLog or turned then return true, T("quête %d acceptée", a.questId) end
        if inLog == false and turned == false then return false, T("quête %d pas encore acceptée", a.questId) end
        return nil, T("journal de quêtes illisible")
    end,
    questObjective = function(a, ctx)
        if a.objectiveIndex then
            local objective = ctx:objective(a.questId, a.objectiveIndex)
            return objective.complete, objective.evidence, objective.counter
        end
        local value = ctx:questComplete(a.questId)
        return value, value and T("objectifs de la quête %d remplis", a.questId) or T("objectifs de la quête %d en cours", a.questId)
    end,
    turnInQuest = function(a, ctx)
        local turned = ctx:questTurnedIn(a.questId)
        if turned == nil then return nil, T("historique des quêtes illisible") end
        if turned then return true, T("quête %d rendue", a.questId) end
        if ctx:questComplete(a.questId) then return false, T("quête %d prête, pas encore rendue", a.questId) end
        return false, T("quête %d non rendue", a.questId)
    end,
    enterZone = function(a, ctx)
        local value = ctx:inZone(a.mapId)
        return value, value == nil and T("position inconnue") or nil
    end,
    discoverFlight = function(a, ctx)
        local value = ctx:flightKnown(a.node)
        return value, value and T("point de vol connu") or T("non confirmé : ouvre la carte d'un maître de vol")
    end,
    bindHearthstone = function(a, ctx)
        return Conditions.Eval({op = "hearthDestinationIs", destination = a.destination}, ctx)
    end,
    collectItem = function(a, ctx)
        return Conditions.Eval({op = "itemCountAtLeast", itemId = a.itemId, count = a.count or 1}, ctx)
    end,
    inventoryCheck = function(a, ctx)
        return Conditions.Eval({op = "itemCountAtLeast", itemId = a.itemId, count = a.count or 1}, ctx)
    end,
    reputation = function(a)
        local value = reputationAtLeast(a.factionId, a.standing)
        return value, value == nil and T("réputation illisible") or nil
    end,
    xp = function(a, ctx) return Conditions.Eval({op = "levelAtLeast", level = a.level}, ctx) end,
    trainSkill = function(a, ctx)
        if a.spellId then
            local known = ctx:spellKnown(a.spellId)
            if known ~= nil then return known, known and T("sort appris") or T("sort non appris") end
        end
        return "manual"
    end,
}

function Engine.ActionState(view, record, ctx, action)
    local latched = record.actions[action.id]
    if latched and latched.s and latched.s ~= "arrived_unverified" then
        return {state = latched.s, reason = latched.r, evidence = latched.e, latched = true}
    end
    if not REG.actions[action.type] then
        return {state = "blocked", reason = T("action non prise en charge (%s) : à confirmer à la main", action.type), unsupported = true}
    end
    if action.eligibility then
        local ok, why = Conditions.Eval(action.eligibility, ctx)
        if ok == false then return {state = "skipped_inapplicable", reason = why or T("non applicable")} end
        if ok == nil then return {state = "unknown", reason = why or T("applicabilité inconnue")} end
    end
    local mode = completionMode(action)
    if mode == "condition" then
        local value, why = Conditions.Eval(action.completion, ctx)
        if value == true then return {state = "complete_observed", evidence = why} end
        if value == false then return {state = "pending", reason = why} end
        return {state = "unknown", reason = why or T("fin non vérifiable")}
    end
    if mode == "arrival" or mode == "arrival_zone" then
        if latched and latched.s == "arrived_unverified" then
            return {state = "pending", reason = T("arrivé sur un point non vérifié : confirme l'étape"), arrived = true}
        end
        return {state = "pending", reason = mode == "arrival" and T("pas encore arrivé") or T("pas encore dans la zone")}
    end
    if mode == "observed" or mode == "observed_or_manual" then
        local observer = observers[action.type]
        if observer then
            local value, why, counter = observer(action, ctx)
            if value == "manual" then return {state = "pending", reason = T("à confirmer à la main"), manual = true} end
            if value == true then return {state = "complete_observed", evidence = why, counter = counter} end
            if value == false then return {state = "pending", reason = why, counter = counter, observable = true} end
            return {state = "unknown", reason = why or T("état non vérifiable"), observable = true}
        end
    end
    return {state = "pending", reason = T("à confirmer à la main"), manual = true}
end

-- -----------------------------------------------------------------------------
-- Étapes / steps
-- -----------------------------------------------------------------------------
local function stepLabel(view, id)
    local position = view.index[id]
    return position and T("étape %d", position) or id
end

-- Référence satisfaite ? → true | false | nil, raison
function Engine.ResolveRef(view, record, ctx, ref, memo, depth)
    if type(ref) == "string" then
        local label = ref:match("^label:(.+)$")
        local ids = label and (view.labels[label] or {}) or {ref}
        if label and #ids == 0 then return nil, T("label inconnu : %s", label) end
        for _, id in ipairs(ids) do
            if not view.index[id] then return nil, T("étape inconnue : %s", id) end
            local state = Engine.StepState(view, record, ctx, id, memo, (depth or 0) + 1)
            if not SATISFIED[state.state] then
                if state.state == "unknown" then return nil, T("%s : état inconnu", stepLabel(view, id)) end
                return false, T("en attente de %s", stepLabel(view, id))
            end
        end
        return true
    end
    if type(ref) == "table" then
        local packId = ref.packId or view.meta.packId
        if packId == view.meta.packId and ref.guideId == view.guide.guideId then
            if ref.stepId then return Engine.ResolveRef(view, record, ctx, ref.stepId, memo, depth) end
            if ref.label then return Engine.ResolveRef(view, record, ctx, "label:" .. ref.label, memo, depth) end
        end
        local entry, revisionKey = addon.Registry.PackEntry(packId)
        if not entry then return nil, T("guide « %s » absent de la bibliothèque", ref.guideId) end
        local other = addon.Progress.Get(packId, ref.guideId, revisionKey)
        if not other then return false, T("guide « %s » pas encore commencé", ref.guideId) end
        if ref.stepId then
            local state = other.steps[ref.stepId]
            if state and SATISFIED[state.s] then return true end
            return false, T("guide « %s » : étape %s non terminée", ref.guideId, ref.stepId)
        end
        if other.finished then return true end
        return false, T("guide « %s » non terminé", ref.guideId)
    end
    return nil, T("référence illisible")
end

function Engine.StepState(view, record, ctx, id, memo, depth)
    memo = memo or {}
    if memo[id] then return memo[id] end
    if (depth or 0) > 200 then return {state = "unknown", reason = T("dépendances trop profondes")} end
    local step = view.steps[view.index[id] or 0]
    if not step then return {state = "unknown", reason = T("étape inconnue")} end
    memo[id] = {state = "unknown", reason = T("évaluation en cours")} -- garde-fou de récursion / recursion guard
    local result = Engine.ComputeStep(view, record, ctx, step, memo, depth or 0)
    memo[id] = result
    return result
end

function Engine.ComputeStep(view, record, ctx, step, memo, depth)
    local latched = record.steps[step.id]
    local actions = {}
    for _, action in ipairs(step.actions or {}) do actions[action.id] = Engine.ActionState(view, record, ctx, action) end
    if latched and TERMINAL[latched.s] then
        return {state = latched.s, reason = latched.r, evidence = latched.e, latched = true, actions = actions}
    end
    local result = {actions = actions}
    -- Conditions ajoutées par un patch (REQUIRE). / Patch REQUIRE conditions.
    for _, req in ipairs(step.__requires or {}) do
        local ok, why = Conditions.Eval(req.condition, ctx)
        if ok == false then
            result.state, result.reason, result.dependency = "blocked", T("condition du patch : %s", why or "?"), true
            return result
        elseif ok == nil and req.onUnknown ~= "warn" then
            result.state, result.reason = "unknown", T("condition du patch à vérifier : %s", why or "?")
            return result
        end
    end
    -- Saut motivé d'un patch (SKIP) : jamais « fait ». / Patch SKIP: never "done".
    if step.__skip then
        local ok = true
        if step.__skip.condition then ok = Conditions.Eval(step.__skip.condition, ctx) end
        if ok == true then
            result.state, result.reason = "skipped_manual", T("passée par le patch : %s", step.__skip.reason or "?")
            return result
        end
    end
    if step.eligibility then
        local ok, why = Conditions.Eval(step.eligibility, ctx, {resolveRef = function(ref) return Engine.ResolveRef(view, record, ctx, ref, memo, depth) end})
        if ok == false then result.state, result.reason = "skipped_inapplicable", why or T("non applicable à ce personnage"); return result end
        if ok == nil then result.state, result.reason = "unknown", why or T("applicabilité inconnue"); return result end
    end
    for _, ref in ipairs(type(step.prerequisites) == "table" and step.prerequisites or {}) do
        local ok, why = Engine.ResolveRef(view, record, ctx, ref, memo, depth)
        if ok == false then result.state, result.reason, result.dependency = "blocked", why, true; return result end
        if ok == nil then result.state, result.reason, result.dependency = "unknown", why, true; return result end
    end
    local parallel = type(step.parallel) == "table" and step.parallel or {}
    if parallel["until"] then
        local ok, why = Conditions.Eval(parallel["until"], ctx)
        if ok == true then result.state, result.evidence = "complete_observed", why; return result end
    end
    local completion = type(step.completion) == "table" and step.completion or {}
    if completion.op == "condition" then
        local ok, why = Conditions.Eval(completion.condition, ctx)
        if ok == true then result.state, result.evidence = "complete_observed", why
        elseif ok == nil then result.state, result.reason = "unknown", why or T("fin non vérifiable")
        else result.state, result.reason = step.optional and "optional_pending" or "pending", why end
        return result
    end
    local ids = {}
    if type(completion.actionIds) == "table" and #completion.actionIds > 0 then
        for _, actionId in ipairs(completion.actionIds) do ids[#ids + 1] = actionId end
    else
        for _, action in ipairs(step.actions or {}) do if not action.optional then ids[#ids + 1] = action.id end end
        if #ids == 0 then for _, action in ipairs(step.actions or {}) do ids[#ids + 1] = action.id end end
    end
    local satisfied, blocked, unknown, pending, manual = 0, 0, 0, 0, false
    local firstReason
    for _, actionId in ipairs(ids) do
        local state = actions[actionId] or {state = "unknown", reason = T("action inconnue : %s", actionId)}
        if SATISFIED[state.state] then
            satisfied = satisfied + 1
            if state.state == "complete_manual" then manual = true end
        elseif state.state == "blocked" then blocked = blocked + 1; firstReason = firstReason or state.reason
        elseif state.state == "unknown" then unknown = unknown + 1; firstReason = firstReason or state.reason
        else pending = pending + 1; firstReason = firstReason or state.reason end
    end
    local complete
    if completion.op == "any" then complete = satisfied > 0 else complete = satisfied == #ids end
    if complete then
        result.state = manual and "complete_manual" or "complete_observed"
        return result
    end
    if completion.op == "any" then
        if pending > 0 then result.state = "pending"
        elseif unknown > 0 then result.state = "unknown"
        else result.state = "blocked" end
    else
        if blocked > 0 then result.state = "blocked"
        elseif unknown > 0 then result.state = "unknown"
        else result.state = "pending" end
    end
    result.reason = firstReason
    if step.optional and result.state == "pending" then result.state = "optional_pending" end
    return result
end

local function isPersistent(step) return type(step.parallel) == "table" and step.parallel.kind == "persistent" end

-- -----------------------------------------------------------------------------
-- Sélection et avancée / selection and advance
-- -----------------------------------------------------------------------------
function Engine.CursorIndex(view, record)
    local index = record.cursor and view.index[record.cursor]
    return index or 1
end

function Engine.Select(view, record, ctx, memo)
    memo = memo or {}
    local selection = {memo = memo, parallel = {}, optional = {}, ignored = {}}
    local cursor = Engine.CursorIndex(view, record)
    if record.review and view.steps[cursor] then
        selection.current = cursor
    else
        for position = cursor, #view.steps do
            local step = view.steps[position]
            local state = Engine.StepState(view, record, ctx, step.id, memo)
            if not TERMINAL[state.state] then
                if step.optional then
                    selection.optional[#selection.optional + 1] = position
                elseif isPersistent(step) then
                    selection.parallel[#selection.parallel + 1] = position
                else
                    selection.current = position
                    break
                end
            end
        end
    end
    local limit = selection.current or #view.steps
    for _, position in ipairs(view.persistent) do
        if position < cursor and position <= limit then
            local state = Engine.StepState(view, record, ctx, view.steps[position].id, memo)
            if not TERMINAL[state.state] then table.insert(selection.parallel, 1, position) end
        end
    end
    local current = selection.current and view.steps[selection.current]
    local group = current and type(current.parallel) == "table" and current.parallel.kind == "group" and current.parallel.group
    if group then
        for _, position in ipairs(view.groups[group] or {}) do
            if position ~= selection.current then
                local state = Engine.StepState(view, record, ctx, view.steps[position].id, memo)
                if not TERMINAL[state.state] then selection.parallel[#selection.parallel + 1] = position end
            end
        end
    end
    -- Étapes laissées derrière le curseur : facultatives (toujours visibles)
    -- et requises ignorées (signalées). / Steps behind the cursor.
    local behind = {}
    for position = 1, cursor - 1 do
        local step = view.steps[position]
        local latched = record.steps[step.id]
        if not (latched and TERMINAL[latched.s]) and not isPersistent(step) then
            if step.optional then
                if #behind < 20 then
                    local state = Engine.StepState(view, record, ctx, step.id, memo)
                    if not TERMINAL[state.state] then behind[#behind + 1] = position end
                end
            elseif #selection.ignored < 50 then
                selection.ignored[#selection.ignored + 1] = position
            end
        end
    end
    for index = #behind, 1, -1 do table.insert(selection.optional, 1, behind[index]) end
    local requiredLeft = #selection.ignored > 0
    for _, position in ipairs(selection.parallel) do
        if not view.steps[position].optional then requiredLeft = true end
    end
    selection.finished = selection.current == nil and not requiredLeft
    selection.endWithGaps = selection.current == nil and requiredLeft
    return selection
end

local function resetRange(record, view, fromIndex, toIndex)
    for position = fromIndex, toIndex do
        local step = view.steps[position]
        record.steps[step.id] = nil
        for _, action in ipairs(step.actions or {}) do record.actions[action.id] = nil end
    end
end

-- Fige les étapes terminées depuis le curseur et avance. Gère les boucles.
-- Latches finished steps from the cursor and advances; handles loops.
function Engine.Advance(view, record, ctx, budget)
    budget = budget or 2000
    local memo = {}
    local position = Engine.CursorIndex(view, record)
    if record.review then return Engine.Select(view, record, ctx, memo) end
    local moved = false
    while position <= #view.steps and budget > 0 do
        budget = budget - 1
        local step = view.steps[position]
        local state = Engine.StepState(view, record, ctx, step.id, memo)
        if TERMINAL[state.state] then
            local loop = type(step.loop) == "table" and step.loop or nil
            local looped = false
            if loop and SATISFIED[state.state] and not state.latched then
                local again, why = true, nil
                if loop["while"] then again, why = Conditions.Eval(loop["while"], ctx) end
                local count = record.loops[step.id] or 0
                if again == nil then
                    record.loopPending = step.id
                    record.cursor = step.id
                    return Engine.Select(view, record, ctx, {}), {loopUnknown = step.id, reason = why}
                end
                if again == true and count < (loop.maxIterations or 1) then
                    local back = view.index[loop.backTo] or position
                    resetRange(record, view, back, position)
                    record.loops[step.id] = count + 1
                    addon.Progress.Log(record, "loop", step.id, T("Boucle : tour %d/%d", count + 1, loop.maxIterations or 1))
                    position = back
                    record.cursor = view.steps[back].id
                    memo = {}
                    looped = true
                elseif again == true then
                    addon.Progress.Log(record, "loop_limit", step.id, T("Boucle arrêtée : limite de %d tours atteinte", loop.maxIterations or 1))
                end
            end
            if not looped then
                if not state.latched then addon.Progress.SetStep(record, step.id, state.state, state.reason, state.evidence) end
                position = position + 1
                moved = true
            end
        elseif step.optional or isPersistent(step) then
            position = position + 1
        else
            break
        end
    end
    -- Objectifs persistants et facultatifs déjà dépassés : figés s'ils sont
    -- terminés. / Persistent and optional steps behind: latched when done.
    for index = 1, math.min(position, #view.steps) - 1 do
        local step = view.steps[index]
        if (step.optional or isPersistent(step)) and not (record.steps[step.id] and TERMINAL[record.steps[step.id].s]) then
            local state = Engine.StepState(view, record, ctx, step.id, memo)
            if TERMINAL[state.state] then addon.Progress.SetStep(record, step.id, state.state, state.reason, state.evidence) end
        end
    end
    if position > #view.steps then
        record.cursor = view.steps[#view.steps] and view.steps[#view.steps].id
        local selection = Engine.Select(view, record, ctx, {})
        if selection.finished and not record.finished then
            record.finished = true
            addon.Progress.Log(record, "finished", nil, T("Guide terminé"))
        end
        return selection, {moved = moved}
    end
    record.cursor = view.steps[position].id
    record.loopPending = nil
    return Engine.Select(view, record, ctx, {}), {moved = moved}
end

-- -----------------------------------------------------------------------------
-- Actions du joueur / player actions
-- -----------------------------------------------------------------------------
-- Marquer fait : les actions non observables sont confirmées ; si une action
-- observable (quête…) n'est pas terminée, une confirmation est demandée.
function Engine.MarkDone(view, record, ctx, stepId, confirmed)
    local step = view.steps[view.index[stepId] or 0]
    if not step then return {ok = false} end
    local state = Engine.StepState(view, record, ctx, stepId, {})
    local pendingObservable = {}
    for _, action in ipairs(step.actions or {}) do
        local a = state.actions[action.id]
        if a and not SATISFIED[a.state] and (a.observable or completionMode(action) == "observed") and not a.unsupported then
            pendingObservable[#pendingObservable + 1] = a.reason or action.type
        end
    end
    if #pendingObservable > 0 and not confirmed then
        return {ok = false, needsConfirm = true, reasons = pendingObservable}
    end
    for _, action in ipairs(step.actions or {}) do
        local a = state.actions[action.id]
        if a and not SATISFIED[a.state] then
            addon.Progress.SetAction(record, action.id, "complete_manual", T("confirmé par le joueur"))
        end
    end
    -- Une étape en boucle n'est pas figée ici : l'avancée décide du tour
    -- suivant (sauf condition de boucle inconnue : la confirmation en sort).
    -- Looping steps are latched by Advance, unless the loop is pending.
    local loopStep = type(step.loop) == "table" and record.loopPending ~= stepId
    local after = loopStep and Engine.StepState(view, record, ctx, stepId, {}) or nil
    if not loopStep or not SATISFIED[after.state] then
        addon.Progress.SetStep(record, stepId, "complete_manual",
            #pendingObservable > 0 and T("confirmé par le joueur malgré : %s", table.concat(pendingObservable, ", ")) or T("confirmé par le joueur"))
    end
    addon.Progress.Log(record, "done", stepId, T("Marquée faite"))
    if record.loopPending == stepId then record.loopPending = nil end
    record.review = nil
    return {ok = true}
end

function Engine.MarkActionDone(view, record, actionId)
    if not view.actions[actionId] then return false end
    addon.Progress.SetAction(record, actionId, "complete_manual", T("confirmé par le joueur"))
    return true
end

-- Passer avec motif : jamais un « fait » ; les étapes qui en dépendent
-- restent bloquées. / Skip with reason: never "done".
function Engine.Skip(view, record, stepId, reason)
    if not view.index[stepId] then return false end
    addon.Progress.SetStep(record, stepId, "skipped_manual", reason or T("passée par le joueur"))
    addon.Progress.Log(record, "skip", stepId, reason or T("passée"))
    record.review = nil
    return true
end

function Engine.Unmark(view, record, stepId)
    local step = view.steps[view.index[stepId] or 0]
    if not step then return false end
    record.steps[stepId] = nil
    for _, action in ipairs(step.actions or {}) do record.actions[action.id] = nil end
    record.finished = nil
    addon.Progress.Log(record, "unmark", stepId, T("État annulé"))
    return true
end

-- Suivant : avance la position sans rien valider (l'étape quittée est
-- journalisée « ignorée » si elle n'est pas terminée).
function Engine.Next(view, record, ctx)
    local selection = Engine.Select(view, record, ctx, {})
    local position = selection.current or Engine.CursorIndex(view, record)
    local step = view.steps[position]
    if step then
        local state = selection.memo[step.id] or Engine.StepState(view, record, ctx, step.id, {})
        if not TERMINAL[state.state] then addon.Progress.Log(record, "ignored", step.id, T("Étape laissée de côté (non validée)")) end
    end
    record.review = nil
    if view.steps[position + 1] then record.cursor = view.steps[position + 1].id; return true end
    return false
end

-- Précédent : affiche l'étape d'avant (relecture), sans changer d'état.
-- Previous: shows the step before (review mode), no state change.
function Engine.Prev(view, record, shownIndex)
    local target = math.max(1, (shownIndex or Engine.CursorIndex(view, record)) - 1)
    if not view.steps[target] then return false end
    record.cursor = view.steps[target].id
    record.review = true
    return true
end

function Engine.GoTo(view, record, stepId, review)
    if not view.index[stepId] then return false end
    record.cursor = stepId
    record.review = review or nil
    addon.Progress.Log(record, "goto", stepId, T("Reprise choisie"))
    return true
end

-- Guides suivants possibles. / Possible next guides.
function Engine.Transitions(view, record, ctx)
    local list = {}
    for _, transition in ipairs(type(view.guide.transitions) == "table" and view.guide.transitions or {}) do
        local to = transition.to or {}
        local packId = to.packId or view.meta.packId
        local value, why = true, nil
        if transition.when then value, why = Conditions.Eval(transition.when, ctx) end
        local entry = addon.Registry.PackEntry(packId)
        local resolvable = false
        local title = to.guideId
        if entry then
            for _, guide in ipairs(entry.index and entry.index.guides or {}) do
                if guide.guideId == to.guideId then
                    resolvable = true
                    title = (guide.titles and (guide.titles[addon.Texts.DisplayLocale()] or guide.titles.enUS or guide.titles.frFR)) or title
                end
            end
        end
        list[#list + 1] = {packId = packId, guideId = to.guideId, stepId = to.stepId, when = value, reason = why,
            resolvable = resolvable, title = title}
    end
    return list
end
