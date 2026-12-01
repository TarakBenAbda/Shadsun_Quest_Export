-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Progress.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Progression par personnage et par guide de pack, clé
--      « packId/guideId@révision ». Seules les différences utiles sont
--      enregistrées : position (curseur), états figés des étapes et actions
--      (fait, passé avec motif, arrivée…), boucles, points de reprise,
--      journal borné, suspension. Le contenu du pack n'est jamais copié.
--      Une progression ne dépend pas de la langue (identifiants stables).
--      Migration vers une autre révision : explicite, par identifiants
--      d'étapes communs, avec la liste de ce qui n'a pas pu être repris.
-- EN : Per-character progress per pack guide (only useful diffs). Explicit
--      revision migration by shared step IDs.
-- =============================================================================

local _, addon = ...
local Progress = {}
addon.Progress = Progress

local LOG_SIZE = 200

function Progress.Key(packId, guideId, revision)
    return ("%s/%s@%s"):format(packId, guideId, revision or "?")
end

local function root()
    local data = addon.characterData()
    if type(data.progress) ~= "table" then data.progress = {} end
    return data.progress
end

function Progress.Get(packId, guideId, revision, create)
    local all = root()
    local key = Progress.Key(packId, guideId, revision)
    local record = all[key]
    if type(record) ~= "table" then
        if not create then return nil, key end
        record = {packId = packId, guideId = guideId, revision = revision, started = time(), steps = {}, actions = {},
            loops = {}, checkpoints = {}, log = {}}
        all[key] = record
    end
    record.steps = type(record.steps) == "table" and record.steps or {}
    record.actions = type(record.actions) == "table" and record.actions or {}
    record.loops = type(record.loops) == "table" and record.loops or {}
    record.checkpoints = type(record.checkpoints) == "table" and record.checkpoints or {}
    record.log = type(record.log) == "table" and record.log or {}
    return record, key
end

function Progress.Log(record, kind, stepId, text)
    table.insert(record.log, 1, {kind = kind, step = stepId, text = text, at = time()})
    while #record.log > LOG_SIZE do record.log[#record.log] = nil end
    record.updated = time()
end

function Progress.SetStep(record, stepId, state, reason, evidence)
    record.steps[stepId] = state and {s = state, r = reason, e = evidence, t = time()} or nil
    record.updated = time()
end

function Progress.SetAction(record, actionId, state, reason, evidence)
    record.actions[actionId] = state and {s = state, r = reason, e = evidence, t = time()} or nil
    record.updated = time()
end

-- Point de reprise : copie de la position et des états figés.
-- Checkpoint: copy of cursor and latched states.
function Progress.Checkpoint(record, label)
    local copy = {label = label, at = time(), cursor = record.cursor, steps = {}, actions = {}, loops = {}}
    for k, v in pairs(record.steps) do copy.steps[k] = {s = v.s, r = v.r, e = v.e, t = v.t} end
    for k, v in pairs(record.actions) do copy.actions[k] = {s = v.s, r = v.r, e = v.e, t = v.t} end
    for k, v in pairs(record.loops) do copy.loops[k] = v end
    table.insert(record.checkpoints, 1, copy)
    while #record.checkpoints > 20 do record.checkpoints[#record.checkpoints] = nil end
    return copy
end

function Progress.Restore(record, checkpoint)
    if type(checkpoint) ~= "table" then return false end
    record.cursor = checkpoint.cursor
    record.steps, record.actions, record.loops = {}, {}, {}
    for k, v in pairs(checkpoint.steps or {}) do record.steps[k] = {s = v.s, r = v.r, e = v.e, t = v.t} end
    for k, v in pairs(checkpoint.actions or {}) do record.actions[k] = {s = v.s, r = v.r, e = v.e, t = v.t} end
    for k, v in pairs(checkpoint.loops or {}) do record.loops[k] = v end
    record.updated = time()
    return true
end

-- Résumé pour la bibliothèque (sans décoder le pack). / Library summary.
function Progress.Summary(packId, guideId, revision)
    local record = Progress.Get(packId, guideId, revision)
    if not record then return nil end
    local done = 0
    for _, state in pairs(record.steps) do
        if state.s == "complete_observed" or state.s == "complete_manual" or state.s == "skipped_inapplicable" then done = done + 1 end
    end
    return {done = done, finished = record.finished == true, cursor = record.cursor, updated = record.updated}
end

-- Migration explicite vers une autre révision. / Explicit revision migration.
function Progress.Migrate(packId, guideId, fromRevision, toRevision, newGuide)
    local source = Progress.Get(packId, guideId, fromRevision)
    if not source then return nil, addon.T("Aucune progression à reprendre.") end
    local stepIds, actionIds = {}, {}
    for _, step in ipairs(newGuide.steps or {}) do
        stepIds[step.id] = true
        for _, action in ipairs(step.actions or {}) do actionIds[action.id] = true end
    end
    local target = Progress.Get(packId, guideId, toRevision, true)
    local kept, lost = 0, {}
    for id, state in pairs(source.steps) do
        if stepIds[id] then target.steps[id] = state; kept = kept + 1 else lost[#lost + 1] = id end
    end
    for id, state in pairs(source.actions) do
        if actionIds[id] then target.actions[id] = state end
    end
    if source.cursor and stepIds[source.cursor] then target.cursor = source.cursor end
    Progress.Log(target, "migrate", nil, addon.T("Progression reprise de la révision %s : %d étape(s), %d non retrouvée(s).",
        fromRevision, kept, #lost))
    return {kept = kept, lost = lost}
end

function Progress.Reset(packId, guideId, revision)
    root()[Progress.Key(packId, guideId, revision)] = nil
end
