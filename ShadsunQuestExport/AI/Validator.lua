-- =============================================================================
-- Shadsun Quest Export — AI/Validator.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Validation d'un patch avant toute application.
--      - Refus (erreurs bloquantes) : champ ou opération inconnus,
--        identifiant absent ou en double, référence obsolète (empreinte du
--        guide différente), condition impossible, carte ou coordonnées
--        invalides, incohérence de faction ou de classe, saut d'une étape
--        dont dépend une autre, déplacement qui casse l'ordre des
--        dépendances, tentative de code, patch trop volumineux.
--      - Avertissements : instantané différent du dernier export, position
--        du joueur changée, donnée géographique non vérifiée (confirmation
--        manuelle imposée), étapes temporaires sans reprise.
--      - Aperçu : ajouts, sauts, remplacements, déplacements, conditions et
--        reprise, calculés sur une copie ; rien n'est appliqué ici.
--      - La validation locale fait autorité : l'avis de l'IA ne suffit pas.
-- EN : Patch validation (blocking errors vs warnings) and preview diff,
--      computed on a copy; local validation is the authority.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Json = addon.Json
local Schema = addon.Schema
local V = {}
addon.PatchValidator = V

local isObject, isList, isString, isInt = Schema.isObject, Schema.isList, Schema.isString, Schema.isInt
local ID = Schema.ID_PATTERN
local MAX_OPERATIONS, MAX_NEW_STEPS = 200, 500

local TOP = {schemaVersion = true, patchId = true, base = true, title = true, reason = true, operations = true,
    warnings = true, sources = true, author = true, createdAt = true, extensions = true}
local BASE = {packId = true, guideId = true, revision = true, contentHash = true, snapshotId = true, stepId = true}
local OPS = {
    CHECKPOINT = {fields = {stepId = "step?"}},
    INSERT_BEFORE = {fields = {anchorStepId = "step", steps = "steps"}},
    INSERT_AFTER = {fields = {anchorStepId = "step", steps = "steps"}},
    REPLACE = {fields = {stepId = "step?", step = "stepSpec?", actionId = "action?", action = "actionSpec?"}},
    SKIP = {fields = {stepId = "step", reason = "string", condition = "condition?"}},
    MOVE = {fields = {stepId = "step", beforeStepId = "step?", afterStepId = "step?"}},
    OPTIONAL = {fields = {anchorStepId = "step", step = "stepSpec", ["until"] = "condition", position = "position?"}},
    WAYPOINT = {fields = {id = "newId", anchorStepId = "step", coords = "coords", label = "string", source = "string?", position = "position?"}},
    REQUIRE = {fields = {condition = "condition", onUnknown = "onUnknown?", stepId = "step?"}},
    NOTE = {fields = {id = "newId", anchorStepId = "step", text = "string", position = "position?"}},
    RESUME = {fields = {guideId = "string", stepId = "string", revision = "string?"}},
}
V.OPERATIONS = OPS

-- -----------------------------------------------------------------------------
-- Cible : pack, révision et guide / target resolution
-- -----------------------------------------------------------------------------
local function resolveTarget(report, base)
    local library = addon.Store.Library()
    local pack = library.packs[base.packId]
    if not pack or type(pack.revisions) ~= "table" then
        report:error("$.base.packId", "missing_target", T("Pack « %s » absent de la bibliothèque.", tostring(base.packId)))
        return nil
    end
    local sameRevision, exact
    for key, entry in pairs(pack.revisions) do
        if entry.revision == base.revision then
            sameRevision = sameRevision or key
            if base.contentHash and entry.hashes and entry.hashes.content == base.contentHash then exact = key end
        end
    end
    if not sameRevision then
        report:error("$.base.revision", "stale_reference", T("Révision %s du pack absente : le patch vise une autre version du guide.", tostring(base.revision)))
        return nil
    end
    if base.contentHash and not exact then
        report:error("$.base.contentHash", "stale_reference", T("Empreinte du guide différente : le patch a été préparé pour un autre contenu (référence obsolète)."))
        return nil
    end
    local key = exact or sameRevision
    local loaded = addon.GuideRuntime.Load(base.packId, base.guideId, key)
    if not loaded then
        report:error("$.base.guideId", "missing_target", T("Guide « %s » absent de ce pack.", tostring(base.guideId)))
        return nil
    end
    return {packId = base.packId, guideId = base.guideId, revision = key, gkey = loaded.gkey, loaded = loaded}
end

-- -----------------------------------------------------------------------------
-- Cohérence avec le personnage / character coherence
-- -----------------------------------------------------------------------------
local function coherence(report, cond, path, ctx, depth)
    if not isObject(cond) or (depth or 0) > 32 then return end
    if cond.op == "false" then report:error(path, "impossible_condition", T("Condition impossible (toujours fausse)."))
    elseif cond.op == "factionIs" then
        local faction = ctx:faction()
        if faction and cond.faction ~= faction and cond.faction ~= "Neutral" then
            report:error(path, "faction_mismatch", T("Condition de faction « %s » incompatible avec le personnage (%s).", tostring(cond.faction), faction))
        end
    elseif cond.op == "classIs" then
        local class = ctx:class()
        local wanted = cond.classes or (cond.class and {cond.class}) or {}
        local match = #wanted == 0
        for _, c in ipairs(wanted) do if c == class then match = true end end
        if class and not match then report:error(path, "class_mismatch", T("Condition de classe incompatible avec le personnage (%s).", class)) end
    end
    if cond.op == "all" then
        for i, sub in ipairs(isList(cond.args) and cond.args or {}) do coherence(report, sub, path .. ".args[" .. (i - 1) .. "]", ctx, (depth or 0) + 1) end
    end
end

-- -----------------------------------------------------------------------------
-- Validation / validation
-- -----------------------------------------------------------------------------
local function stepCtx(view, newIds)
    local steps, labels, order = {}, {}, {}
    for position, step in ipairs(view.steps) do
        steps[step.id] = true
        order[step.id] = position
        for _, label in ipairs(type(step.labels) == "table" and step.labels or {}) do labels[label] = true end
    end
    for id in pairs(newIds) do steps[id] = true end
    local guideIndex = {}
    for _, guide in ipairs(view.pack.guides or {}) do
        local gs, gl = {}, {}
        for _, step in ipairs(guide.steps or {}) do
            gs[step.id] = true
            for _, label in ipairs(type(step.labels) == "table" and step.labels or {}) do gl[label] = true end
        end
        guideIndex[guide.guideId] = {steps = gs, labels = gl}
    end
    local actionIds = {}
    for _, step in ipairs(view.steps) do for _, action in ipairs(step.actions or {}) do actionIds[action.id] = true end end
    return {packId = view.meta.packId, guide = {unsupported = 0, unverified = 0}, guideIndex = guideIndex, steps = steps,
        labels = labels, stepOrder = order, actionIds = actionIds, stepActions = {}, useKey = function() end}
end

local function checkNewStep(report, spec, path, sctx, seen, ctx, opts)
    if not isObject(spec) then report:error(path, "bad_type", T("Étape attendue.")); return end
    if not isString(spec.id) or not spec.id:match(ID) then report:error(path .. ".id", "bad_id", T("Identifiant d'étape invalide."))
    elseif (sctx.stepOrder[spec.id] and not (opts and opts.replace)) or seen[spec.id] then
        report:error(path .. ".id", "duplicate_id", T("Identifiant d'étape déjà utilisé : %s", spec.id))
    else seen[spec.id] = true end
    if spec.loop ~= nil then report:error(path .. ".loop", "not_allowed", T("Pas de boucle dans une étape de patch.")); return end
    local saveOrder = spec.order
    Schema.CheckStep(report, spec, path, sctx)
    if saveOrder == nil and spec.order ~= nil then spec.order = nil end
    if spec.eligibility then coherence(report, spec.eligibility, path .. ".eligibility", ctx) end
    for a, action in ipairs(isList(spec.actions) and spec.actions or {}) do
        local c = isObject(action) and action.coords
        if isObject(c) and c.verification ~= "verified" then
            report:warn(path .. ".actions[" .. (a - 1) .. "].coords", "unverified_coordinates",
                T("Point non vérifié : l'étape devra être confirmée à la main (le point n'est pas présenté comme certain)."))
        end
    end
end

local function stepRef(report, value, path, sctx, optional)
    if value == nil then
        if not optional then report:error(path, "missing_field", T("Champ obligatoire absent.")) end
        return
    end
    if not isString(value) or not sctx.steps[value] then report:error(path, "missing_reference", T("Étape inconnue : %s", tostring(value))) end
end

-- patch (table JSON) → rapport {ok, errors, warnings, preview, target, patch, needsRevalidation}
function V.Validate(patch, opts)
    opts = opts or {}
    local report = Schema.NewReport()
    report.preview = {}
    local ctx = addon.Conditions.NewContext()
    if not isObject(patch) then report:error("$", "bad_type", T("Objet JSON attendu.")); return report end
    local code = addon.PatchParser.ScanCode(patch)
    if code then report:error(code.path, code.code, code.message); return report end
    if patch.schemaVersion ~= 1 then report:error("$.schemaVersion", "unsupported_version", T("schemaVersion 1 attendu.")) end
    if not isString(patch.patchId) or not patch.patchId:match(ID) or #patch.patchId > 128 then report:error("$.patchId", "bad_id", T("patchId invalide.")) end
    for field in pairs(patch) do
        if not TOP[field] and not tostring(field):match("^x%-") then report:error("$." .. field, "unknown_field", T("Champ inconnu refusé : %s", tostring(field))) end
    end
    for _, field in ipairs({"title", "reason"}) do
        if patch[field] ~= nil and not isString(patch[field]) then report:error("$." .. field, "bad_type", T("Texte attendu.")) end
    end
    local base = patch.base
    if not isObject(base) then report:error("$.base", "missing_field", T("base attendue (packId, guideId, revision, contentHash).")); return report end
    for field in pairs(base) do
        if not BASE[field] then report:error("$.base." .. field, "unknown_field", T("Champ inconnu refusé : %s", tostring(field))) end
    end
    for _, field in ipairs({"packId", "guideId", "revision"}) do
        if not isString(base[field]) then report:error("$.base." .. field, "missing_field", T("Champ obligatoire absent.")) end
    end
    if base.contentHash == nil then report:warn("$.base.contentHash", "no_content_hash", T("Pas d'empreinte du guide : impossible de vérifier que le patch vise le bon contenu."))
    elseif not isString(base.contentHash) then report:error("$.base.contentHash", "bad_type", T("Texte attendu.")) end
    if not report.ok then return report end
    local target = resolveTarget(report, base)
    if not target then return report end
    report.target = target
    local view = target.loaded.view
    -- Instantané et position / snapshot and position
    local last = addon.characterData().lastAIExport
    if opts.localPlan then
        -- Plan calculé localement à l'instant : pas d'instantané d'IA. / Local plan.
    elseif base.snapshotId == nil then
        report:warn("$.base.snapshotId", "no_snapshot", T("Patch sans instantané : vérifie qu'il correspond à ta situation actuelle."))
        report.needsRevalidation = true
    elseif not last or last.snapshotId ~= base.snapshotId then
        report:warn("$.base.snapshotId", "snapshot_changed", T("Instantané différent du dernier export : la situation a pu changer, revalide avant d'appliquer."))
        report.needsRevalidation = true
    end
    local progress = addon.Progress.Get(target.packId, target.guideId, target.revision)
    if base.stepId ~= nil then
        stepRef(report, base.stepId, "$.base.stepId", {steps = view.index})
        local cursor = progress and progress.cursor
        if cursor and base.stepId ~= cursor and view.index[base.stepId] then
            report:warn("$.base.stepId", "position_changed", T("Ta position dans le guide a changé depuis l'export (étape %s au lieu de %s).", cursor, base.stepId))
            report.needsRevalidation = true
        end
    end
    -- Opérations / operations
    local ops = patch.operations
    if not isList(ops) or #ops == 0 then report:error("$.operations", "missing_field", T("Au moins une opération attendue.")); return report end
    if #ops > MAX_OPERATIONS then report:error("$.operations", "too_many", T("Trop d'opérations (%d, limite %d) : découpe le patch.", #ops, MAX_OPERATIONS)); return report end
    local newIds = {}
    for _, op in ipairs(ops) do
        if isObject(op) then
            for _, spec in ipairs(isList(op.steps) and op.steps or {}) do if isObject(spec) and isString(spec.id) then newIds[spec.id] = true end end
            if isObject(op.step) and isString(op.step.id) and op.op == "OPTIONAL" then newIds[op.step.id] = true end
            if isString(op.id) then newIds[op.id] = true end
        end
    end
    local sctx = stepCtx(view, newIds)
    local seen, newSteps, resumes, inserted = {}, 0, 0, 0
    for i, op in ipairs(ops) do
        local path = ("$.operations[%d]"):format(i - 1)
        local spec = isObject(op) and isString(op.op) and OPS[op.op]
        if not spec then
            report:error(path .. ".op", "unknown_operation", T("Opération inconnue refusée : %s", tostring(isObject(op) and op.op or "?")))
        else
            for field in pairs(op) do
                if field ~= "op" and not spec.fields[field] then report:error(path .. "." .. field, "unknown_field", T("Champ inconnu refusé : %s", tostring(field))) end
            end
            for field, kind in pairs(spec.fields) do
                local optional = kind:sub(-1) == "?"
                local k = optional and kind:sub(1, -2) or kind
                local value, fpath = op[field], path .. "." .. field
                if value == nil then
                    if not optional then report:error(fpath, "missing_field", T("Champ obligatoire absent.")) end
                elseif k == "step" then stepRef(report, value, fpath, sctx)
                elseif k == "string" then if not isString(value) or value == "" then report:error(fpath, "bad_type", T("Texte attendu.")) end
                elseif k == "condition" then
                    Schema.CheckCondition(report, value, fpath, sctx, 1)
                    coherence(report, value, fpath, ctx)
                elseif k == "coords" then
                    local sub = Schema.NewReport()
                    Schema.CheckStep(sub, {id = "x", actions = Json.NewArray({{id = "x-a", type = "waypoint", coords = value}})}, fpath, stepCtx(view, {}))
                    for _, e in ipairs(sub.errors) do report:error(fpath, e.code, e.message) end
                    if isObject(value) and value.verification ~= "verified" then
                        report:warn(fpath, "unverified_coordinates", T("Repère non vérifié : confirmation manuelle imposée, la flèche l'indique comme non vérifié."))
                    end
                elseif k == "newId" then
                    if not isString(value) or not value:match(ID) then report:error(fpath, "bad_id", T("Identifiant invalide."))
                    elseif sctx.stepOrder[value] or seen[value] then report:error(fpath, "duplicate_id", T("Identifiant d'étape déjà utilisé : %s", value))
                    else seen[value] = true; newSteps = newSteps + 1; inserted = inserted + 1 end
                elseif k == "steps" then
                    if not isList(value) or #value == 0 then report:error(fpath, "bad_type", T("Liste d'étapes attendue."))
                    else
                        for s, step in ipairs(value) do checkNewStep(report, step, fpath .. "[" .. (s - 1) .. "]", sctx, seen, ctx) end
                        newSteps = newSteps + #value
                        inserted = inserted + #value
                    end
                elseif k == "stepSpec" then
                    local replace = op.op == "REPLACE"
                    if replace and isObject(value) then value.id = op.stepId end
                    checkNewStep(report, value, fpath, sctx, seen, ctx, {replace = replace})
                    if not replace then newSteps = newSteps + 1; inserted = inserted + 1 end
                elseif k == "action" then
                    if not sctx.actionIds[value] then report:error(fpath, "missing_reference", T("Action inconnue : %s", tostring(value))) end
                elseif k == "actionSpec" then
                    if not isObject(value) then report:error(fpath, "bad_type", T("Action attendue."))
                    else
                        value.id = op.actionId
                        local sub = Schema.NewReport()
                        local actionCtx = stepCtx(view, {})
                        actionCtx.actionIds = {}
                        Schema.CheckStep(sub, {id = "x", actions = Json.NewArray({value})}, fpath, actionCtx)
                        for _, e in ipairs(sub.errors) do report:error(e.path, e.code, e.message) end
                    end
                elseif k == "position" then
                    if value ~= "before" and value ~= "after" then report:error(fpath, "bad_value", T("position : before ou after.")) end
                elseif k == "onUnknown" then
                    if value ~= "block" and value ~= "warn" and value ~= "manual" then report:error(fpath, "bad_value", T("onUnknown : block, warn ou manual.")) end
                end
            end
            if op.op == "REPLACE" and not ((op.stepId and op.step) or (op.actionId and op.action)) then
                report:error(path, "missing_field", T("REPLACE : stepId + step, ou actionId + action."))
            end
            if op.op == "MOVE" and (op.beforeStepId == nil) == (op.afterStepId == nil) then
                report:error(path, "missing_field", T("MOVE : beforeStepId ou afterStepId (un seul)."))
            end
            if op.op == "MOVE" and (op.beforeStepId == op.stepId or op.afterStepId == op.stepId) then
                report:error(path, "dependency_cycle", T("MOVE : une étape ne peut pas être placée par rapport à elle-même."))
            end
            if op.op == "SKIP" and isString(op.stepId) and view.index[op.stepId] then
                -- Une étape dont une autre dépend ne se saute pas. / No skip of a required step.
                local labels = {}
                for _, label in ipairs(type(view.steps[view.index[op.stepId]].labels) == "table" and view.steps[view.index[op.stepId]].labels or {}) do labels["label:" .. label] = true end
                for _, step in ipairs(view.steps) do
                    for _, ref in ipairs(type(step.prerequisites) == "table" and step.prerequisites or {}) do
                        local hit = ref == op.stepId or labels[ref] or (type(ref) == "table" and ref.stepId == op.stepId
                            and (ref.guideId == nil or ref.guideId == view.guide.guideId))
                        if hit and not (progress and progress.steps[step.id] and addon.Engine.TERMINAL[progress.steps[step.id].s]) then
                            report:error(path, "dependency_required", T("SKIP refusé : l'étape %s dépend de %s (prérequis obligatoire).", step.id, op.stepId))
                            break
                        end
                    end
                end
            end
            if op.op == "RESUME" then
                resumes = resumes + 1
                if resumes > 1 then report:error(path, "duplicate_resume", T("Une seule reprise (RESUME) par patch.")) end
                if isString(op.guideId) and isString(op.stepId) then
                    if op.guideId == view.guide.guideId then
                        if not view.index[op.stepId] and not newIds[op.stepId] then report:error(path .. ".stepId", "missing_reference", T("Étape de reprise inconnue : %s", op.stepId)) end
                    else
                        local guide = addon.Registry.FindGuide(view.pack, op.guideId)
                        if not guide then report:error(path .. ".guideId", "missing_reference", T("Guide de reprise absent de la bibliothèque : %s", op.guideId))
                        else
                            local found = false
                            for _, step in ipairs(guide.steps or {}) do if step.id == op.stepId then found = true end end
                            if not found then report:error(path .. ".stepId", "missing_reference", T("Étape de reprise inconnue : %s", op.stepId)) end
                        end
                    end
                end
            end
        end
    end
    if newSteps > MAX_NEW_STEPS then report:error("$.operations", "too_many", T("Trop d'étapes ajoutées (%d, limite %d).", newSteps, MAX_NEW_STEPS)) end
    if inserted > 0 and resumes == 0 then
        report:warn("$.operations", "no_resume", T("Étapes temporaires sans RESUME : le guide continue simplement après elles."))
    end
    if isList(patch.warnings) then
        for i, w in ipairs(patch.warnings) do
            if isString(w) then report:warn(("$.warnings[%d]"):format(i - 1), "author_warning", addon.Texts.Sanitize(w)) end
        end
    end
    if not report.ok then return report end
    -- Aperçu sur une copie et contrôle de l'ordre des dépendances.
    -- Preview on a copy and dependency order check.
    local after, resume = addon.PatchEngine.ApplyPatch(view.steps, patch)
    local position = {}
    for index, step in ipairs(after) do position[step.id] = index end
    for index, step in ipairs(after) do
        for _, ref in ipairs(type(step.prerequisites) == "table" and step.prerequisites or {}) do
            if type(ref) == "string" and not ref:match("^label:") and position[ref] and position[ref] > index then
                report:error("$.operations", "dependency_order", T("Ordre refusé : %s passerait avant son prérequis %s.", step.id, ref))
            end
        end
    end
    report.patch = patch
    report.preview = V.Preview(view, after, patch, resume)
    report.counts.newSteps = newSteps
    return report
end

-- -----------------------------------------------------------------------------
-- Aperçu lisible / readable preview
-- -----------------------------------------------------------------------------
local function label(state, step)
    local action = step.actions and step.actions[1]
    local text = action and addon.GuideRuntime.TextFor(state, action, step) or ""
    if #text > 70 then text = text:sub(1, 67) .. "..." end
    return text
end

function V.Preview(view, after, patch, resume)
    local state = {pack = view.pack, view = view, overlay = nil}
    local lines = {}
    local before = {}
    for index, step in ipairs(view.steps) do before[step.id] = index end
    for index, step in ipairs(after) do
        if not before[step.id] then
            lines[#lines + 1] = ("+ %d. [%s] %s%s"):format(index, step.id, label(state, step), step.optional and (" " .. T("(facultative)")) or "")
        elseif step.__replaced and step.__patch == patch.patchId then
            lines[#lines + 1] = ("~ %d. [%s] %s : %s"):format(index, step.id, T("remplacée"), label(state, step))
        end
    end
    for _, op in ipairs(patch.operations or {}) do
        if op.op == "SKIP" then
            lines[#lines + 1] = ("- [%s] %s : %s%s"):format(op.stepId, T("passée (non marquée faite)"), op.reason or "",
                op.condition and (" " .. T("(si la condition est vraie)")) or "")
        elseif op.op == "MOVE" then
            lines[#lines + 1] = ("> [%s] %s %s"):format(op.stepId, op.beforeStepId and T("déplacée avant") or T("déplacée après"), op.beforeStepId or op.afterStepId)
        elseif op.op == "REQUIRE" then
            lines[#lines + 1] = ("? [%s] %s (%s : %s)"):format(op.stepId or (patch.base and patch.base.stepId) or "?", T("condition ajoutée"),
                T("si inconnue"), op.onUnknown == "warn" and T("avertit") or T("bloque"))
        elseif op.op == "REPLACE" and op.actionId then
            lines[#lines + 1] = ("~ [%s] %s"):format(op.actionId, T("action remplacée"))
        elseif op.op == "CHECKPOINT" then
            lines[#lines + 1] = ("= %s"):format(T("point de reprise enregistré avant application"))
        end
    end
    if resume then
        lines[#lines + 1] = ("@ %s : %s / %s%s"):format(T("reprise"), resume.guideId or "?", resume.stepId or "?",
            resume.afterStepId and (" " .. T("après %s", resume.afterStepId)) or "")
    end
    return lines
end

-- Texte d'un rapport pour l'interface. / Report text for the UI.
function V.ReportText(report, patch)
    local lines = {}
    if isObject(patch) then
        lines[#lines + 1] = T("Patch : %s", addon.Texts.Sanitize(isString(patch.title) and patch.title or tostring(patch.patchId)))
        if isString(patch.reason) then lines[#lines + 1] = T("Motif : %s", addon.Texts.Sanitize(patch.reason)) end
        if isObject(patch.base) then
            lines[#lines + 1] = T("Guide visé : %s / %s (révision %s)", tostring(patch.base.packId), tostring(patch.base.guideId), tostring(patch.base.revision))
        end
    end
    if report.ok then
        lines[#lines + 1] = T("Validation locale : patch valide (%d opération(s)).", #(patch.operations or {}))
    else
        lines[#lines + 1] = T("Patch REFUSÉ : %d erreur(s), rien ne sera appliqué.", #report.errors)
    end
    for i, e in ipairs(report.errors) do
        if i > 12 then lines[#lines + 1] = T("… et %d autre(s).", #report.errors - 12); break end
        lines[#lines + 1] = ("  %s : %s"):format(e.path or "$", e.message or e.code)
    end
    for i, w in ipairs(report.warnings) do
        if i > 8 then lines[#lines + 1] = T("… et %d autre(s).", #report.warnings - 8); break end
        lines[#lines + 1] = ("  ! %s"):format(w.message or w.code)
    end
    if report.ok and #report.preview > 0 then
        lines[#lines + 1] = T("Aperçu des changements (le guide d'origine reste intact) :")
        for i, line in ipairs(report.preview) do
            if i > 30 then lines[#lines + 1] = T("… et %d autre(s).", #report.preview - 30); break end
            lines[#lines + 1] = "  " .. line
        end
    end
    return table.concat(lines, "\n")
end
