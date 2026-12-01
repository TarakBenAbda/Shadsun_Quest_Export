-- =============================================================================
-- Shadsun Quest Export — GuideEngine/PatchEngine.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Patchs réversibles (#SQE-GUIDE-PATCH v1) appliqués en surcouche.
--      - Le guide de référence n'est jamais modifié : la vue affichée est
--        recalculée à partir du guide et des patchs actifs, dans l'ordre.
--      - Opérations : CHECKPOINT, INSERT_BEFORE, INSERT_AFTER, REPLACE, SKIP,
--        MOVE, OPTIONAL, WAYPOINT, REQUIRE, NOTE, RESUME.
--      - Application après validation et confirmation : point de reprise de
--        la progression, journal, annuler / rétablir / revenir à l'état
--        d'avant le patch. Import idempotent (même patchId et même contenu).
--      - Reprise (RESUME) : revalidée au moment de reprendre ; une étape
--        contournée n'est jamais marquée faite.
-- EN : Reversible overlay patches: the reference guide is never modified;
--      checkpoint, journal, undo/redo/rollback, idempotent import,
--      revalidated resume.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Json = addon.Json
local PE = {}
addon.PatchEngine = PE

local JOURNAL_SIZE = 100
local decoded = {} -- cache : empreinte → patch décodé / hash → decoded patch

local function shallow(step)
    local copy = setmetatable({}, getmetatable(step))
    for k, v in pairs(step) do copy[k] = v end
    return copy
end

local function find(steps, id)
    for index, step in ipairs(steps) do if step.id == id then return index end end
end

local function tag(step, patchId)
    step.__patch = patchId
    return step
end

-- Une donnée géographique non vérifiée ne valide jamais seule une étape.
-- Unverified geography never completes a step by itself.
local function guardCoords(step)
    for _, action in ipairs(step.actions or {}) do
        local c = type(action.coords) == "table" and action.coords or nil
        if c and c.verification ~= "verified" and (action.completion == nil or action.completion == "arrival") then
            action.completion = "manual"
        end
    end
    return step
end

local function newStep(spec, patchId)
    return guardCoords(tag(Json.Copy(spec), patchId))
end

-- Applique un patch à une liste d'étapes (copie) ; renvoie liste et reprise.
-- Applies one patch to a step list (copy); returns list and resume info.
function PE.ApplyPatch(steps, patch)
    local list = {}
    for i, step in ipairs(steps) do list[i] = step end
    local patchId = patch.patchId
    local lastInserted, resume
    local function insert(index, step)
        table.insert(list, index, step)
        lastInserted = step.id
    end
    for _, op in ipairs(patch.operations or {}) do
        local kind = op.op
        if kind == "INSERT_BEFORE" or kind == "INSERT_AFTER" then
            local at = find(list, op.anchorStepId)
            if at then
                if kind == "INSERT_AFTER" then at = at + 1 end
                for _, spec in ipairs(op.steps or {}) do insert(at, newStep(spec, patchId)); at = at + 1 end
            end
        elseif kind == "REPLACE" then
            local at = find(list, op.stepId)
            if at and op.step then
                local replacement = newStep(op.step, patchId)
                replacement.id = list[at].id
                replacement.order = list[at].order
                replacement.__replaced = true
                list[at] = replacement
            elseif op.actionId and op.action then
                for index, step in ipairs(list) do
                    for a, action in ipairs(step.actions or {}) do
                        if action.id == op.actionId then
                            local copy = shallow(step)
                            copy.actions = Json.NewArray({})
                            for b, other in ipairs(step.actions) do copy.actions[b] = other end
                            local replacement = Json.Copy(op.action)
                            replacement.id = op.actionId
                            copy.actions[a] = replacement
                            list[index] = guardCoords(tag(copy, patchId))
                        end
                    end
                end
            end
        elseif kind == "SKIP" then
            local at = find(list, op.stepId)
            if at then
                local copy = shallow(list[at])
                copy.__skip = {reason = op.reason, condition = op.condition, patchId = patchId}
                list[at] = copy
            end
        elseif kind == "MOVE" then
            local from = find(list, op.stepId)
            if from then
                local step = table.remove(list, from)
                local target = find(list, op.beforeStepId or op.afterStepId)
                if target then
                    if op.afterStepId then target = target + 1 end
                    table.insert(list, target, step)
                else
                    table.insert(list, from, step)
                end
            end
        elseif kind == "OPTIONAL" then
            local at = find(list, op.anchorStepId)
            if at and op.step then
                local step = newStep(op.step, patchId)
                step.optional = true
                step.parallel = Json.NewObject({kind = "persistent", ["until"] = Json.Copy(op["until"])})
                insert(op.position == "before" and at or at + 1, step)
            end
        elseif kind == "WAYPOINT" or kind == "NOTE" then
            local at = find(list, op.anchorStepId)
            if at then
                local action
                if kind == "WAYPOINT" then
                    action = Json.NewObject({id = op.id .. "-a", type = "waypoint", coords = Json.Copy(op.coords), text = op.label,
                        source = op.source})
                else
                    action = Json.NewObject({id = op.id .. "-a", type = "note", text = op.text, completion = "manual"})
                end
                local step = guardCoords(tag(Json.NewObject({id = op.id, actions = Json.NewArray({action}),
                    optional = kind == "NOTE" or nil}), patchId))
                insert(op.position == "after" and at + 1 or at, step)
            end
        elseif kind == "REQUIRE" then
            local at = find(list, op.stepId or (patch.base and patch.base.stepId))
            if at then
                local copy = shallow(list[at])
                local requires = {}
                for _, r in ipairs(copy.__requires or {}) do requires[#requires + 1] = r end
                requires[#requires + 1] = {condition = op.condition, onUnknown = op.onUnknown or "block", patchId = patchId}
                copy.__requires = requires
                list[at] = copy
            end
        elseif kind == "RESUME" then
            resume = {patchId = patchId, guideId = op.guideId, stepId = op.stepId, revision = op.revision, afterStepId = lastInserted}
        end
    end
    return list, resume
end

function PE.ApplyToView(view, patches)
    view.resume = {}
    for _, p in ipairs(patches or {}) do
        local steps, resume = PE.ApplyPatch(view.steps, p.value)
        view.steps = steps
        if resume then view.resume[#view.resume + 1] = resume end
    end
    view.patched = #(patches or {}) > 0
end

-- -----------------------------------------------------------------------------
-- Stockage par personnage / per-character storage
-- -----------------------------------------------------------------------------
local function store(gkey, create)
    local data = addon.characterData()
    if type(data.patches) ~= "table" then data.patches = {} end
    local entry = data.patches[gkey]
    if type(entry) ~= "table" then
        if not create then return nil end
        entry = {active = {}, redo = {}, journal = {}, resumed = {}}
        data.patches[gkey] = entry
    end
    entry.active = type(entry.active) == "table" and entry.active or {}
    entry.redo = type(entry.redo) == "table" and entry.redo or {}
    entry.journal = type(entry.journal) == "table" and entry.journal or {}
    entry.resumed = type(entry.resumed) == "table" and entry.resumed or {}
    return entry
end
PE.Store = store

local function journal(entry, kind, record)
    table.insert(entry.journal, 1, {kind = kind, patchId = record.patchId, title = record.title, at = time and time() or 0})
    while #entry.journal > JOURNAL_SIZE do entry.journal[#entry.journal] = nil end
end

local function decode(record)
    if decoded[record.hash] then return decoded[record.hash] end
    local value = Json.Decode(record.json or "")
    if type(value) ~= "table" then return nil end
    decoded[record.hash] = value
    return value
end

-- Patchs actifs d'un guide (décodés). / Active patches for a guide.
function PE.Applied(gkey)
    local entry = gkey and store(gkey)
    if not entry then return nil end
    local list = {}
    for _, record in ipairs(entry.active) do
        local value = decode(record)
        if value then list[#list + 1] = {patchId = record.patchId, title = record.title, value = value} end
    end
    return #list > 0 and list or nil
end

local function rebuildIfActive(gkey)
    local state = addon.GuideRuntime.State()
    if state and state.gkey == gkey then addon.GuideRuntime.Rebuild() end
end

-- Application d'un patch validé (rapport du validateur).
-- Applies a validated patch (validator report).
function PE.Apply(report)
    if not report or not report.ok or not report.target then
        return {ok = false, message = T("Patch non valide : rien n'a été appliqué.")}
    end
    local target, patch = report.target, report.patch
    local json = Json.Encode(patch)
    local hash = addon.Sha256.Hex(json)
    local entry = store(target.gkey, true)
    for _, record in ipairs(entry.active) do
        if record.patchId == patch.patchId then
            if record.hash == hash then return {ok = true, unchanged = true, message = T("Ce patch est déjà appliqué : rien à faire.")} end
            return {ok = false, message = T("Un autre patch porte le même identifiant (%s) : refusé.", patch.patchId)}
        end
    end
    local progress = addon.Progress.Get(target.packId, target.guideId, target.revision, true)
    local checkpoint = addon.Progress.Checkpoint(progress, "patch:" .. patch.patchId)
    -- Étapes insérées juste avant l'étape en cours : elles deviennent l'étape
    -- en cours. / Steps inserted right before the current step become current.
    for _, op in ipairs(patch.operations or {}) do
        local first = op.op == "INSERT_BEFORE" and op.steps and op.steps[1] and op.steps[1].id
            or ((op.op == "NOTE" or op.op == "WAYPOINT") and op.position ~= "after" and op.id)
            or (op.op == "OPTIONAL" and op.position == "before" and nil)
        if first and op.anchorStepId and (progress.cursor == op.anchorStepId or (progress.cursor == nil and op.anchorStepId == (patch.base and patch.base.stepId))) then
            progress.cursor = first
            progress.review = nil
            break
        end
    end
    local record = {patchId = patch.patchId, title = type(patch.title) == "string" and patch.title or patch.patchId,
        reason = type(patch.reason) == "string" and patch.reason or nil, json = json, hash = hash,
        appliedAt = time and time() or 0, checkpoint = checkpoint, snapshotId = patch.base and patch.base.snapshotId,
        operations = #(patch.operations or {})}
    entry.active[#entry.active + 1] = record
    entry.redo = {}
    entry.resumed[patch.patchId] = nil
    journal(entry, "applied", record)
    addon.Progress.Log(progress, "patch", nil, T("Patch appliqué : %s", record.title))
    rebuildIfActive(target.gkey)
    return {ok = true, message = T("Patch appliqué : %s. Le guide d'origine n'est pas modifié ; « Annuler le dernier patch » le retire.", record.title)}
end

-- Le curseur ne doit pas pointer vers une étape disparue.
-- The cursor must not point at a removed step.
local function fixCursor(gkey, record)
    local packId, guideId, revision = gkey:match("^(.-)/(.-)@(.+)$")
    local progress = packId and addon.Progress.Get(packId, guideId, revision)
    if not progress then return end
    local loaded = addon.GuideRuntime.Load(packId, guideId, revision)
    if loaded and progress.cursor and not loaded.view.index[progress.cursor] then
        progress.cursor = record.checkpoint and record.checkpoint.cursor
        if progress.cursor and not loaded.view.index[progress.cursor] then progress.cursor = nil end
    end
    return progress
end

function PE.Undo(gkey)
    local entry = store(gkey)
    if not entry or #entry.active == 0 then return {ok = false, message = T("Aucun patch à annuler.")} end
    local record = table.remove(entry.active)
    entry.redo[#entry.redo + 1] = record
    journal(entry, "undone", record)
    local progress = fixCursor(gkey, record)
    if progress then addon.Progress.Log(progress, "patch_undo", nil, T("Patch annulé : %s", record.title)) end
    rebuildIfActive(gkey)
    return {ok = true, message = T("Patch annulé : %s (« Rétablir » le remet).", record.title)}
end

function PE.Redo(gkey)
    local entry = store(gkey)
    if not entry or #entry.redo == 0 then return {ok = false, message = T("Aucun patch à rétablir.")} end
    local record = table.remove(entry.redo)
    entry.active[#entry.active + 1] = record
    journal(entry, "redone", record)
    rebuildIfActive(gkey)
    return {ok = true, message = T("Patch rétabli : %s", record.title)}
end

-- Retour complet à l'état d'avant le dernier patch (surcouche et progression).
-- Full rollback to the state before the last patch (overlay and progress).
function PE.Rollback(gkey)
    local entry = store(gkey)
    if not entry or #entry.active == 0 then return {ok = false, message = T("Aucun patch à annuler.")} end
    local record = table.remove(entry.active)
    local packId, guideId, revision = gkey:match("^(.-)/(.-)@(.+)$")
    local progress = packId and addon.Progress.Get(packId, guideId, revision)
    if progress and record.checkpoint then addon.Progress.Restore(progress, record.checkpoint) end
    journal(entry, "rolled_back", record)
    if progress then addon.Progress.Log(progress, "patch_rollback", nil, T("Retour à l'état d'avant le patch : %s", record.title)) end
    rebuildIfActive(gkey)
    return {ok = true, message = T("Retour à l'état d'avant le patch « %s » : surcouche retirée, progression restaurée.", record.title)}
end

function PE.Journal(gkey)
    local entry = gkey and store(gkey)
    return entry and entry.journal or {}
end

function PE.Info(gkey)
    local entry = gkey and store(gkey)
    if not entry then return {active = 0, redo = 0} end
    return {active = #entry.active, redo = #entry.redo, list = entry.active}
end

-- -----------------------------------------------------------------------------
-- Reprise après les étapes temporaires / resume after temporary steps
-- -----------------------------------------------------------------------------
-- Appelée par le moteur après chaque évaluation. Renvoie true si le curseur
-- a été déplacé. / Called after each evaluation; true if the cursor moved.
function PE.CheckResume(state, ctx)
    local view, record = state.view, state.record
    if type(view.resume) ~= "table" or #view.resume == 0 then return false end
    local entry = store(state.gkey, true)
    for _, resume in ipairs(view.resume) do
        if not entry.resumed[resume.patchId] then
            local after = resume.afterStepId
            local ready = true
            if after then
                local s = addon.Engine.StepState(view, record, ctx, after, {})
                ready = addon.Engine.TERMINAL[s.state] or false
            end
            if ready then
                entry.resumed[resume.patchId] = true
                if resume.guideId == view.guide.guideId or resume.guideId == nil then
                    local position = view.index[resume.stepId or ""]
                    if not position then
                        addon.message(T("Reprise impossible : l'étape %s n'existe plus. Point de reprise conservé ; recalcule un réalignement.", tostring(resume.stepId)))
                        return false
                    end
                    -- Revalidation : prérequis de l'étape de reprise. / Revalidation.
                    local s = addon.Engine.StepState(view, record, ctx, resume.stepId, {})
                    if s.state == "blocked" then
                        entry.resumed[resume.patchId] = nil
                        addon.message(T("Reprise à l'étape %s bloquée : %s. Point de reprise conservé.", resume.stepId, s.reason or "?"))
                        return false
                    end
                    if position ~= addon.Engine.CursorIndex(view, record) then
                        addon.Engine.GoTo(view, record, resume.stepId)
                        addon.Progress.Log(record, "patch_resume", resume.stepId, T("Reprise du guide après le patch"))
                        addon.message(T("Étapes temporaires terminées : reprise du guide (étape %d). Les étapes contournées ne sont pas marquées faites.", position))
                        return true
                    end
                else
                    local packId = state.packId
                    if C_Timer and C_Timer.After then
                        C_Timer.After(0, function()
                            local ok, err = pcall(addon.GuideRuntime.Activate, packId, resume.guideId, resume.revision)
                            if ok and resume.stepId then pcall(addon.GuideRuntime.GoTo, resume.stepId) end
                            if not ok then addon.recordError("PatchResume", err) end
                        end)
                    end
                    addon.message(T("Étapes temporaires terminées : passage au guide %s.", resume.guideId))
                    return false
                end
            end
        end
    end
    return false
end
