-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Schema.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Validation du contrat #SQE-GUIDE-PACK v1 (voir docs et
--      schemas/guide-pack-v1.schema.json) à partir du registre partagé.
--      Rapport précis par chemin JSON : erreurs (bloquantes, l'import est
--      refusé en entier) et avertissements (données conservées : action ou
--      condition inconnue → bloquée ou manuelle, jamais validée en silence).
--      Statut de chaque guide : « jouable » (tout est interprété par le
--      moteur) ou « partiel » (actions manuelles, inconnues ou coordonnées non
--      vérifiées). Aucun guide n'est dit « vérifié en jeu » par ce module.
--      Empreintes : topologie (pack sans texts/integrity/localizationRevision)
--      et textes, sur la forme canonique (identique à tools/sqe_pack.py).
-- EN : Validates the pack contract against the shared registry; per-path
--      errors (blocking) and warnings (kept data); per-guide status;
--      topology and text hashes on the canonical form.
-- =============================================================================

local _, addon = ...
local Schema = {}
addon.Schema = Schema

local REG = addon.REGISTRY
local Json = addon.Json

local function isArray(v) return type(v) == "table" and Json.IsArray(v) and v ~= Json.null end
local function isEmptyArray(v) return type(v) == "table" and getmetatable(v) == Json.ARRAY and #v == 0 end
local function isList(v) return isArray(v) or isEmptyArray(v) end
local function isObject(v) return type(v) == "table" and v ~= Json.null and not isList(v) end
local function isInt(v) return type(v) == "number" and v == math.floor(v) end
local function isString(v) return type(v) == "string" end

local ID_PATTERN = "^[%w][%w%._%-]*$"
local LOCALE_PATTERN = "^%l%l%u%u$"

Schema.LIMITS = REG.limits
Schema.ID_PATTERN = ID_PATTERN

local function inList(list, value)
    for _, item in ipairs(list or {}) do if item == value then return true end end
    return false
end

-- -----------------------------------------------------------------------------
-- Rapport / report
-- -----------------------------------------------------------------------------
local Report = {}
Report.__index = Report

local function newReport()
    return setmetatable({ok = true, errors = {}, warnings = {}, guides = {}, textKeys = {}, externalRefs = {},
        counts = {guides = 0, steps = 0, actions = 0, playable = 0, partial = 0, manual = 0, unsupported = 0,
            unverified = 0}}, Report)
end

function Report:error(path, code, message)
    self.ok = false
    self.errors[#self.errors + 1] = {path = path, code = code, message = message}
end

function Report:warn(path, code, message)
    self.warnings[#self.warnings + 1] = {path = path, code = code, message = message}
end
Schema.NewReport = function() return newReport() end

-- -----------------------------------------------------------------------------
-- Types de paramètres / parameter types
-- -----------------------------------------------------------------------------
local checkCondition, checkRef

local function checkCoords(report, value, path, ctx)
    if not isObject(value) then report:error(path, "invalid_coordinates", "objet de coordonnées attendu"); return end
    local kind = value.kind
    local spec = REG.coordinateKinds[kind or ""]
    if not spec then report:error(path .. ".kind", "invalid_coordinates", "type de coordonnées inconnu : " .. tostring(kind)); return end
    for _, field in ipairs(spec.requires) do
        if value[field] == nil then report:error(path .. "." .. field, "missing_field", "champ obligatoire absent") end
    end
    if spec.range then
        for _, axis in ipairs({"x", "y"}) do
            local n = value[axis]
            if type(n) ~= "number" or n < spec.range[1] or n > spec.range[2] then
                report:error(path .. "." .. axis, "invalid_coordinates",
                    ("valeur hors de l'intervalle %s–%s"):format(spec.range[1], spec.range[2]))
            end
        end
        if value.mapId ~= nil and not (isInt(value.mapId) and value.mapId > 0) then
            report:error(path .. ".mapId", "invalid_coordinates", "numéro de carte invalide")
        end
    end
    if (kind == "world" or kind == "instance") then
        for _, field in ipairs({"system", "unit"}) do
            if value[field] ~= nil and not isString(value[field]) then report:error(path .. "." .. field, "bad_type", "texte attendu") end
        end
    end
    if value.radius ~= nil then
        if type(value.radius) ~= "number" or value.radius <= 0 then report:error(path .. ".radius", "invalid_coordinates", "rayon invalide") end
        if not inList(REG.radiusUnits, value.radiusUnit) then report:error(path .. ".radiusUnit", "invalid_coordinates", "unité de rayon absente ou inconnue") end
    end
    if value.verification ~= nil and not inList(REG.verification, value.verification) then
        report:error(path .. ".verification", "bad_value", "statut de vérification inconnu")
    end
    if value.verification ~= "verified" and kind ~= "unknown" then
        report.counts.unverified = report.counts.unverified + 1
        if ctx and ctx.guide then ctx.guide.unverified = ctx.guide.unverified + 1 end
    end
    if value.landmarkKey ~= nil then ctx.useKey(value.landmarkKey, path .. ".landmarkKey") end
end

local function checkNpc(report, value, path, ctx)
    if not isObject(value) then report:error(path, "bad_type", "objet PNJ attendu"); return end
    if value.npcId == nil and value.nameKey == nil and value.names == nil then
        report:error(path, "missing_field", "npcId, nameKey ou names attendu")
    end
    if value.npcId ~= nil and not (isInt(value.npcId) and value.npcId > 0) then report:error(path .. ".npcId", "bad_type", "identifiant de PNJ invalide") end
    if value.nameKey ~= nil then ctx.useKey(value.nameKey, path .. ".nameKey") end
    if value.names ~= nil then
        if not isObject(value.names) then report:error(path .. ".names", "bad_type", "objet locale → nom attendu")
        else
            for locale, name in pairs(value.names) do
                if not locale:match(LOCALE_PATTERN) or not isString(name) then
                    report:error(path .. ".names." .. locale, "bad_type", "nom par locale invalide")
                end
            end
        end
    end
end

local function checkParam(report, kind, value, path, ctx)
    if kind == "string" or kind == "textKey" then
        if not isString(value) then report:error(path, "bad_type", "texte attendu")
        elseif kind == "textKey" then ctx.useKey(value, path) end
    elseif kind == "int" then
        if not isInt(value) then report:error(path, "bad_type", "entier attendu") end
    elseif kind == "number" then
        if type(value) ~= "number" then report:error(path, "bad_type", "nombre attendu") end
    elseif kind == "bool" then
        if type(value) ~= "boolean" then report:error(path, "bad_type", "booléen attendu") end
    elseif kind == "mapId" or kind == "questId" or kind == "itemId" then
        if not (isInt(value) and value > 0) then report:error(path, "bad_type", "identifiant positif attendu") end
    elseif kind == "coords" then checkCoords(report, value, path, ctx)
    elseif kind == "coordsList" then
        if not isList(value) then report:error(path, "bad_type", "liste attendue")
        else for index, item in ipairs(value) do checkCoords(report, item, path .. "[" .. (index - 1) .. "]", ctx) end end
    elseif kind == "npc" then checkNpc(report, value, path, ctx)
    elseif kind == "npcList" then
        if not isList(value) or #value == 0 then report:error(path, "bad_type", "liste de PNJ attendue")
        else
            if #value > REG.limits.maxTargets then report:warn(path, "too_many_targets", "seules les premières cibles auront un bouton") end
            for index, item in ipairs(value) do checkNpc(report, item, path .. "[" .. (index - 1) .. "]", ctx) end
        end
    elseif kind == "condition" then checkCondition(report, value, path, ctx, 1)
    elseif kind == "conditionList" then
        if not isList(value) then report:error(path, "bad_type", "liste de conditions attendue")
        else for index, item in ipairs(value) do checkCondition(report, item, path .. "[" .. (index - 1) .. "]", ctx, 1) end end
    elseif kind == "stringList" then
        if not isList(value) then report:error(path, "bad_type", "liste de textes attendue")
        else for index, item in ipairs(value) do if not isString(item) then report:error(path .. "[" .. (index - 1) .. "]", "bad_type", "texte attendu") end end end
    elseif kind == "faction" then
        if not inList(REG.factions, value) then report:error(path, "bad_value", "faction inconnue") end
    elseif kind == "transportMode" then
        if not inList(REG.transportModes, value) then report:error(path, "bad_value", "mode de transport inconnu") end
    elseif kind == "ref" then checkRef(report, value, path, ctx)
    elseif kind == "object" then
        if not isObject(value) then report:error(path, "bad_type", "objet attendu") end
    end
end

-- Références : "stepId", "label:nom" ou {packId?, guideId, stepId? | label?}.
function checkRef(report, ref, path, ctx)
    if isString(ref) then
        local label = ref:match("^label:(.+)$")
        if label then
            if not ctx.labels[label] then report:error(path, "missing_reference", "label inconnu : " .. label) end
        elseif not ctx.steps[ref] then
            report:error(path, "missing_reference", "étape inconnue : " .. ref)
        end
        return
    end
    if not isObject(ref) or not isString(ref.guideId) then report:error(path, "bad_type", "référence invalide"); return end
    local local_ = (ref.packId == nil or ref.packId == ctx.packId)
    local guide = local_ and ctx.guideIndex[ref.guideId]
    if guide then
        if ref.stepId ~= nil and not guide.steps[ref.stepId] then report:error(path, "missing_reference", "étape inconnue : " .. tostring(ref.stepId)) end
        if ref.label ~= nil and not guide.labels[ref.label] then report:error(path, "missing_reference", "label inconnu : " .. tostring(ref.label)) end
    elseif local_ and ref.packId ~= nil then
        report:error(path, "missing_reference", "guide inconnu : " .. ref.guideId)
    elseif local_ then
        report:error(path, "missing_reference", "guide inconnu : " .. ref.guideId)
    else
        report.externalRefs[#report.externalRefs + 1] = {path = path, packId = ref.packId, guideId = ref.guideId, stepId = ref.stepId}
        report:warn(path, "external_reference", "référence vers un autre pack : résolue en jeu si ce pack est importé")
    end
end

function checkCondition(report, cond, path, ctx, depth)
    if depth > 32 then report:error(path, "too_deep", "condition trop imbriquée"); return end
    if not isObject(cond) or not isString(cond.op) then report:error(path, "bad_type", "condition {op: …} attendue"); return end
    local spec = REG.conditions[cond.op]
    if not spec then
        report:warn(path, "unsupported_condition", "condition inconnue « " .. cond.op .. " » : évaluée « inconnue » (bloque)")
        if ctx.guide then ctx.guide.unsupported = ctx.guide.unsupported + 1 end
        return
    end
    for _, field in ipairs(spec.required) do
        if cond[field] == nil then report:error(path .. "." .. field, "missing_field", "champ obligatoire absent") end
    end
    for field, value in pairs(cond) do
        if field ~= "op" then
            local kind = spec.params[field]
            if kind == "conditionList" then
                if not isList(value) then report:error(path .. "." .. field, "bad_type", "liste de conditions attendue")
                else for index, item in ipairs(value) do checkCondition(report, item, path .. "." .. field .. "[" .. (index - 1) .. "]", ctx, depth + 1) end end
            elseif kind == "condition" then
                checkCondition(report, value, path .. "." .. field, ctx, depth + 1)
            elseif kind then
                checkParam(report, kind, value, path .. "." .. field, ctx)
            elseif not field:match("^x%-") then
                report:warn(path .. "." .. field, "unknown_field", "champ inconnu conservé")
            end
        end
    end
end
Schema.CheckCondition = checkCondition

-- -----------------------------------------------------------------------------
-- Actions et étapes / actions and steps
-- -----------------------------------------------------------------------------
local COMMON = REG.actionCommon

local function checkAction(report, action, path, ctx)
    if not isObject(action) then report:error(path, "bad_type", "action attendue"); return end
    if not isString(action.id) or not action.id:match(ID_PATTERN) then report:error(path .. ".id", "bad_id", "identifiant d'action invalide")
    elseif ctx.actionIds[action.id] then report:error(path .. ".id", "duplicate_id", "identifiant d'action en double : " .. action.id)
    else ctx.actionIds[action.id] = true end
    if not isString(action.type) then report:error(path .. ".type", "missing_field", "type d'action absent"); return end
    report.counts.actions = report.counts.actions + 1
    local spec = REG.actions[action.type]
    if not spec then
        report:warn(path .. ".type", "unsupported_action", "action inconnue « " .. action.type .. " » : conservée, bloquée jusqu'à confirmation manuelle")
        ctx.guide.unsupported = ctx.guide.unsupported + 1
        report.counts.unsupported = report.counts.unsupported + 1
        return
    end
    for _, field in ipairs(spec.required) do
        if action[field] == nil then report:error(path .. "." .. field, "missing_field", "paramètre obligatoire absent") end
    end
    for field, value in pairs(action) do
        local kind = spec.params[field] or COMMON[field]
        local fpath = path .. "." .. field
        if field == "completion" then
            if isString(value) then
                if not inList(REG.completionModes, value) then report:error(fpath, "bad_value", "mode de fin inconnu") end
                if value == "observed" and spec.completion == "manual" then
                    report:warn(fpath, "completion_not_observable", "cette action ne s'observe pas : confirmation manuelle")
                end
            else
                checkCondition(report, value, fpath, ctx, 1)
            end
        elseif field == "id" or field == "type" or field == "extensions" or field:match("^x%-") then
            -- déjà vérifié ou extension libre / checked or free extension
        elseif kind then
            checkParam(report, kind, value, fpath, ctx)
        else
            report:warn(fpath, "unknown_field", "paramètre inconnu conservé")
        end
    end
    if action.textKey == nil and action.text == nil then
        report:warn(path, "missing_text", "aucun texte : le type d'action sera affiché")
    end
    local mode = isString(action.completion) and action.completion or spec.completion
    if mode == "manual" or (isString(action.completion) and action.completion == "manual") then
        report.counts.manual = report.counts.manual + 1
    end
end

local function checkStep(report, step, path, ctx)
    if not isObject(step) then report:error(path, "bad_type", "étape attendue"); return end
    report.counts.steps = report.counts.steps + 1
    if not isList(step.actions) or #step.actions == 0 then report:error(path .. ".actions", "missing_field", "au moins une action attendue")
    else
        local local_ = {}
        for index, action in ipairs(step.actions) do
            checkAction(report, action, path .. ".actions[" .. (index - 1) .. "]", ctx)
            if isObject(action) and isString(action.id) then local_[action.id] = true end
        end
        ctx.stepActions[step.id or ""] = local_
    end
    if step.eligibility ~= nil then checkCondition(report, step.eligibility, path .. ".eligibility", ctx, 1) end
    if step.prerequisites ~= nil then
        if not isList(step.prerequisites) then report:error(path .. ".prerequisites", "bad_type", "liste attendue")
        else
            if #step.prerequisites > REG.limits.maxPrerequisites then report:error(path .. ".prerequisites", "too_many", "trop de prérequis") end
            for index, ref in ipairs(step.prerequisites) do checkRef(report, ref, path .. ".prerequisites[" .. (index - 1) .. "]", ctx) end
        end
    end
    if step.parallel ~= nil then
        if not isObject(step.parallel) or not inList(REG.parallelKinds, step.parallel.kind) then
            report:error(path .. ".parallel", "bad_value", "parallel.kind attendu : none, persistent ou group")
        else
            if step.parallel.kind == "group" and not isString(step.parallel.group) then report:error(path .. ".parallel.group", "missing_field", "nom de groupe attendu") end
            if step.parallel["until"] ~= nil then checkCondition(report, step.parallel["until"], path .. ".parallel.until", ctx, 1) end
        end
    end
    if step.optional ~= nil and type(step.optional) ~= "boolean" then report:error(path .. ".optional", "bad_type", "booléen attendu") end
    if step.completion ~= nil then
        local c = step.completion
        if not isObject(c) or (c.op ~= "all" and c.op ~= "any" and c.op ~= "condition") then
            report:error(path .. ".completion", "bad_value", "completion.op attendu : all, any ou condition")
        elseif c.op == "condition" then
            checkCondition(report, c.condition, path .. ".completion.condition", ctx, 1)
        elseif c.actionIds ~= nil then
            if not isList(c.actionIds) then report:error(path .. ".completion.actionIds", "bad_type", "liste attendue")
            else
                for index, id in ipairs(c.actionIds) do
                    if not (ctx.stepActions[step.id or ""] or {})[id] then
                        report:error(path .. ".completion.actionIds[" .. (index - 1) .. "]", "missing_reference", "action absente de l'étape : " .. tostring(id))
                    end
                end
            end
        end
    end
    if step.loop ~= nil then
        local loop = step.loop
        if not isObject(loop) then report:error(path .. ".loop", "bad_type", "objet attendu")
        else
            local target = ctx.stepOrder[loop.backTo or ""]
            if not target then report:error(path .. ".loop.backTo", "missing_reference", "étape de reprise inconnue")
            elseif not isInt(step.order) or target >= step.order then report:error(path .. ".loop.backTo", "invalid_loop", "la boucle doit revenir à une étape antérieure") end
            if not (isInt(loop.maxIterations) and loop.maxIterations >= 1 and loop.maxIterations <= REG.limits.maxLoopIterations) then
                report:error(path .. ".loop.maxIterations", "invalid_loop", "boucle non bornée : maxIterations de 1 à " .. REG.limits.maxLoopIterations)
            end
            if loop["while"] ~= nil then checkCondition(report, loop["while"], path .. ".loop.while", ctx, 1) end
        end
    end
    if step.textKey ~= nil then checkParam(report, "textKey", step.textKey, path .. ".textKey", ctx) end
    if step.detailsKey ~= nil then checkParam(report, "textKey", step.detailsKey, path .. ".detailsKey", ctx) end
    if step.details ~= nil and not isString(step.details) then report:error(path .. ".details", "bad_type", "texte attendu") end
    if step.zoneMapId ~= nil then checkParam(report, "mapId", step.zoneMapId, path .. ".zoneMapId", ctx) end
    if step.labels ~= nil then checkParam(report, "stringList", step.labels, path .. ".labels", ctx) end
    local known = {id = true, order = true, eligibility = true, prerequisites = true, labels = true, parallel = true,
        optional = true, completion = true, loop = true, actions = true, textKey = true, zoneMapId = true, level = true,
        extensions = true, text = true, detailsKey = true, details = true}
    for field in pairs(step) do
        if not known[field] and not field:match("^x%-") then report:warn(path .. "." .. field, "unknown_field", "champ inconnu conservé") end
    end
end
Schema.CheckStep = checkStep

-- Cycle de dépendances (hors boucles explicites). / Dependency cycle check.
local function findCycle(guide, labels)
    local edges = {}
    for _, step in ipairs(guide.steps) do
        local list = {}
        for _, ref in ipairs(isList(step.prerequisites) and step.prerequisites or {}) do
            if isString(ref) then
                local label = ref:match("^label:(.+)$")
                if label then for _, id in ipairs(labels[label] or {}) do list[#list + 1] = id end
                else list[#list + 1] = ref end
            elseif isObject(ref) and ref.guideId == guide.guideId and (ref.packId == nil) then
                if ref.stepId then list[#list + 1] = ref.stepId end
                if ref.label then for _, id in ipairs(labels[ref.label] or {}) do list[#list + 1] = id end end
            end
        end
        if isString(step.id) then edges[step.id] = list end
    end
    local color, stack = {}, {}
    local function visit(id)
        color[id] = 1
        stack[#stack + 1] = id
        for _, nextId in ipairs(edges[id] or {}) do
            if color[nextId] == 1 then
                local cycle, started = {}, false
                for _, item in ipairs(stack) do
                    if item == nextId then started = true end
                    if started then cycle[#cycle + 1] = item end
                end
                cycle[#cycle + 1] = nextId
                return cycle
            elseif color[nextId] == nil and edges[nextId] then
                local found = visit(nextId)
                if found then return found end
            end
        end
        stack[#stack] = nil
        color[id] = 2
    end
    for id in pairs(edges) do
        if not color[id] then
            local found = visit(id)
            if found then return found end
        end
    end
end

-- -----------------------------------------------------------------------------
-- Pack complet / whole pack
-- -----------------------------------------------------------------------------
-- yieldEvery : pause toutes les N étapes (analyse découpée, dans une coroutine).
function Schema.ValidatePack(pack, yieldEvery)
    local report = newReport()
    if yieldEvery and coroutine.running() then report.yieldEvery = yieldEvery end
    if not isObject(pack) then report:error("$", "bad_type", "objet JSON attendu"); return report end
    if pack.schemaVersion ~= 1 then report:error("$.schemaVersion", "unsupported_version", "schemaVersion 1 attendu") end
    if not isString(pack.packId) or not pack.packId:match(ID_PATTERN) or #pack.packId > 128 then report:error("$.packId", "bad_id", "packId invalide") end
    if not isString(pack.revision) or pack.revision == "" or #pack.revision > 64 then report:error("$.revision", "bad_value", "revision (texte) attendue") end
    if not isString(pack.game) then report:error("$.game", "missing_field", "game attendu")
    elseif pack.game ~= "FOREVER" then report:warn("$.game", "game_mismatch", "jeu déclaré « " .. pack.game .. " » : ce moteur vise WoW Forever") end
    if not isString(pack.sourceLocale) or not pack.sourceLocale:match(LOCALE_PATTERN) then report:error("$.sourceLocale", "bad_value", "sourceLocale attendue (ex. frFR)") end
    if pack.localizationRevision ~= nil and not isString(pack.localizationRevision) then report:error("$.localizationRevision", "bad_type", "texte attendu") end
    if pack.metadata ~= nil and not isObject(pack.metadata) then report:error("$.metadata", "bad_type", "objet attendu") end
    report.locales = {}
    if not isObject(pack.texts) then report:error("$.texts", "missing_field", "texts attendu (objet locale → clé → texte)")
    else
        for locale, map in pairs(pack.texts) do
            if not locale:match(LOCALE_PATTERN) then report:error("$.texts." .. locale, "bad_value", "locale invalide")
            elseif not isObject(map) then report:error("$.texts." .. locale, "bad_type", "objet clé → texte attendu")
            else
                report.locales[#report.locales + 1] = locale
                for key, text in pairs(map) do
                    if not isString(text) then report:error("$.texts." .. locale .. "." .. key, "bad_type", "texte attendu") end
                end
            end
        end
        table.sort(report.locales)
    end
    if pack.integrity ~= nil and not isObject(pack.integrity) then report:error("$.integrity", "bad_type", "objet attendu") end
    local knownTop = {schemaVersion = true, packId = true, revision = true, localizationRevision = true, game = true,
        sourceLocale = true, metadata = true, texts = true, guides = true, transport = true, integrity = true, extensions = true}
    for field in pairs(pack) do
        if not knownTop[field] and not field:match("^x%-") then report:warn("$." .. field, "unknown_field", "champ inconnu conservé") end
    end
    if not isList(pack.guides) then report:error("$.guides", "missing_field", "liste de guides attendue"); return report end
    if #pack.guides == 0 then report:error("$.guides", "empty_pack", "pack vide : aucun guide à importer"); return report end

    -- Pré-index des guides, étapes et labels (pour les références).
    local guideIndex = {}
    for _, guide in ipairs(pack.guides) do
        if isObject(guide) and isString(guide.guideId) and not guideIndex[guide.guideId] then
            local steps, labels = {}, {}
            for _, step in ipairs(isList(guide.steps) and guide.steps or {}) do
                if isObject(step) and isString(step.id) then
                    steps[step.id] = true
                    for _, label in ipairs(isList(step.labels) and step.labels or {}) do labels[label] = true end
                end
            end
            guideIndex[guide.guideId] = {steps = steps, labels = labels, internal = guide.internal == true}
        end
    end

    local usedKeys = {}
    local referencedGuides = {}
    local seenGuides = {}
    for g, guide in ipairs(pack.guides) do
        local gpath = "$.guides[" .. (g - 1) .. "]"
        if not isObject(guide) then report:error(gpath, "bad_type", "guide attendu")
        else
            local info = {guideId = guide.guideId, steps = 0, actions = 0, unsupported = 0, unverified = 0, status = "playable"}
            if not isString(guide.guideId) or not guide.guideId:match(ID_PATTERN) then report:error(gpath .. ".guideId", "bad_id", "guideId invalide")
            elseif seenGuides[guide.guideId] then report:error(gpath .. ".guideId", "duplicate_id", "guideId en double : " .. guide.guideId)
            else seenGuides[guide.guideId] = true end
            local ctx = {packId = pack.packId, guide = info, guideIndex = guideIndex, steps = {}, labels = {}, stepOrder = {},
                actionIds = {}, stepActions = {},
                useKey = function(key, path)
                    if not isString(key) then return end
                    usedKeys[key] = usedKeys[key] or path
                end}
            if guide.titleKey == nil then report:error(gpath .. ".titleKey", "missing_field", "titleKey attendu")
            else checkParam(report, "textKey", guide.titleKey, gpath .. ".titleKey", ctx) end
            for _, field in ipairs({"categories", "tags", "folder", "classes", "races"}) do
                if guide[field] ~= nil then checkParam(report, "stringList", guide[field], gpath .. "." .. field, ctx) end
            end
            if guide.factions ~= nil then
                if not isList(guide.factions) then report:error(gpath .. ".factions", "bad_type", "liste attendue")
                else for i, f in ipairs(guide.factions) do checkParam(report, "faction", f, gpath .. ".factions[" .. (i - 1) .. "]", ctx) end end
            end
            if guide.level ~= nil then
                local level = guide.level
                if not isObject(level) then report:error(gpath .. ".level", "bad_type", "objet attendu")
                else
                    for _, f in ipairs({"min", "max", "recommended"}) do
                        if level[f] ~= nil and not (isInt(level[f]) and level[f] >= 1 and level[f] <= 200) then report:error(gpath .. ".level." .. f, "bad_value", "niveau invalide") end
                    end
                    if isInt(level.min) and isInt(level.max) and level.min > level.max then report:error(gpath .. ".level", "bad_value", "min supérieur à max") end
                end
            end
            if guide.eligibility ~= nil then checkCondition(report, guide.eligibility, gpath .. ".eligibility", ctx, 1) end
            if guide.internal ~= nil and type(guide.internal) ~= "boolean" then report:error(gpath .. ".internal", "bad_type", "booléen attendu") end
            if guide.descriptionKey ~= nil then checkParam(report, "textKey", guide.descriptionKey, gpath .. ".descriptionKey", ctx) end
            if not isList(guide.steps) or #guide.steps == 0 then report:error(gpath .. ".steps", "missing_field", "au moins une étape attendue")
            else
                local orders = {}
                local labelsToSteps = {}
                for s, step in ipairs(guide.steps) do
                    local spath = gpath .. ".steps[" .. (s - 1) .. "]"
                    if isObject(step) then
                        if not isString(step.id) or not step.id:match(ID_PATTERN) then report:error(spath .. ".id", "bad_id", "identifiant d'étape invalide")
                        elseif ctx.steps[step.id] then report:error(spath .. ".id", "duplicate_id", "identifiant d'étape en double : " .. step.id)
                        else ctx.steps[step.id] = true end
                        if not (isInt(step.order) and step.order >= 1) then report:error(spath .. ".order", "bad_value", "order entier ≥ 1 attendu")
                        elseif orders[step.order] then report:error(spath .. ".order", "duplicate_order", "order en double : " .. step.order)
                        else orders[step.order] = true; if isString(step.id) then ctx.stepOrder[step.id] = step.order end end
                        for _, label in ipairs(isList(step.labels) and step.labels or {}) do
                            if isString(label) then
                                ctx.labels[label] = true
                                labelsToSteps[label] = labelsToSteps[label] or {}
                                table.insert(labelsToSteps[label], step.id)
                            end
                        end
                    end
                end
                for s, step in ipairs(guide.steps) do
                    checkStep(report, step, gpath .. ".steps[" .. (s - 1) .. "]", ctx)
                    if report.yieldEvery and s % report.yieldEvery == 0 then coroutine.yield() end
                end
                info.steps = #guide.steps
                local cycle = findCycle(guide, labelsToSteps)
                if cycle then report:error(gpath .. ".steps", "dependency_cycle", "cycle de dépendances : " .. table.concat(cycle, " > ")) end
            end
            if guide.transitions ~= nil then
                if not isList(guide.transitions) then report:error(gpath .. ".transitions", "bad_type", "liste attendue")
                else
                    for t, transition in ipairs(guide.transitions) do
                        local tpath = gpath .. ".transitions[" .. (t - 1) .. "]"
                        if not isObject(transition) or not isObject(transition.to) then report:error(tpath, "bad_type", "{to: {guideId, stepId?}} attendu")
                        else
                            checkRef(report, transition.to, tpath .. ".to", ctx)
                            if transition.to.packId == nil or transition.to.packId == pack.packId then referencedGuides[transition.to.guideId or ""] = true end
                            if transition.when ~= nil then checkCondition(report, transition.when, tpath .. ".when", ctx, 1) end
                            if transition.labelKey ~= nil then checkParam(report, "textKey", transition.labelKey, tpath .. ".labelKey", ctx) end
                        end
                    end
                end
            end
            local knownGuide = {guideId = true, titleKey = true, descriptionKey = true, categories = true, tags = true,
                folder = true, factions = true, classes = true, races = true, level = true, eligibility = true,
                internal = true, transitions = true, steps = true, extensions = true}
            for field in pairs(guide) do
                if not knownGuide[field] and not field:match("^x%-") then report:warn(gpath .. "." .. field, "unknown_field", "champ inconnu conservé") end
            end
            info.actions = 0
            for _ in pairs(ctx.actionIds) do info.actions = info.actions + 1 end
            if info.unsupported > 0 or info.unverified > 0 then info.status = "partial" end
            info.internal = guide.internal == true
            report.guides[#report.guides + 1] = info
            report.counts.guides = report.counts.guides + 1
            if info.status == "playable" then report.counts.playable = report.counts.playable + 1
            else report.counts.partial = report.counts.partial + 1 end
        end
    end
    for _, info in ipairs(report.guides) do
        if info.internal and not referencedGuides[info.guideId or ""] then
            report:warn("$.guides", "unreferenced_internal", "guide interne jamais référencé : " .. tostring(info.guideId))
        end
    end
    if pack.transport ~= nil then
        if not isList(pack.transport) then report:error("$.transport", "bad_type", "liste attendue")
        else
            local ctx = {useKey = function() end, guide = {unverified = 0, unsupported = 0}}
            for i, link in ipairs(pack.transport) do
                local p = "$.transport[" .. (i - 1) .. "]"
                if not isObject(link) or not isString(link.id) then report:error(p, "bad_type", "liaison {id, fromMapId, toMapId, mode} attendue")
                else
                    for _, f in ipairs({"fromMapId", "toMapId"}) do checkParam(report, "mapId", link[f], p .. "." .. f, ctx) end
                    if not inList(REG.transportModes, link.mode) and link.mode ~= "walk" and link.mode ~= "flight" then report:error(p .. ".mode", "bad_value", "mode inconnu") end
                    if link.verification ~= nil and not inList(REG.verification, link.verification) then report:error(p .. ".verification", "bad_value", "statut inconnu") end
                    if link.faction ~= nil then checkParam(report, "faction", link.faction, p .. ".faction", ctx) end
                    if link.durationSeconds ~= nil and not (isInt(link.durationSeconds) and link.durationSeconds >= 0) then report:error(p .. ".durationSeconds", "bad_value", "durée invalide") end
                end
            end
        end
    end
    -- Couverture des textes / text coverage
    report.coverage = {}
    local total = 0
    for _ in pairs(usedKeys) do total = total + 1 end
    for _, locale in ipairs(report.locales) do
        local map, present = pack.texts[locale], 0
        for key in pairs(usedKeys) do if map[key] ~= nil then present = present + 1 end end
        report.coverage[locale] = {present = present, total = total}
    end
    local source = isObject(pack.texts) and isString(pack.sourceLocale) and pack.texts[pack.sourceLocale] or nil
    local missing = 0
    for key, path in pairs(usedKeys) do
        local found = false
        for _, locale in ipairs(report.locales) do if pack.texts[locale][key] ~= nil then found = true end end
        if not found then
            missing = missing + 1
            if missing <= 50 then report:warn(path, "missing_text", "clé de texte absente de toutes les langues : " .. key) end
        elseif source and source[key] == nil then
            report:warn(path, "missing_source_text", "clé absente de la langue source : " .. key)
        end
    end
    report.missingTexts = missing
    report.textKeys = usedKeys
    return report
end

-- -----------------------------------------------------------------------------
-- Empreintes / hashes
-- -----------------------------------------------------------------------------
Schema.TOPOLOGY_OMIT = {texts = true, integrity = true, localizationRevision = true}

-- yieldEvery : rend la main pendant le calcul (analyse découpée). / Chunked hashing.
function Schema.Hashes(pack, yieldEvery)
    local items = yieldEvery and 3000 or nil
    local topology = Json.Encode(pack, Schema.TOPOLOGY_OMIT, items)
    local texts = Json.Encode(pack.texts or Json.NewObject(), nil, items)
    if not topology or not texts then return nil end
    local function sha(text) return addon.Sha256.Hex(text, yieldEvery) end
    local hashes = {topology = sha(topology), texts = sha(texts)}
    hashes.content = sha(hashes.topology .. hashes.texts)
    return hashes
end

-- Vérifie un champ integrity déclaré. / Checks a declared integrity block.
function Schema.CheckIntegrity(pack, hashes, report)
    local integrity = pack.integrity
    if not isObject(integrity) then return true end
    local ok = true
    if integrity.topologyHash ~= nil and integrity.topologyHash ~= hashes.topology then
        report:error("$.integrity.topologyHash", "checksum_mismatch", "empreinte de topologie incorrecte (données modifiées ?)")
        ok = false
    end
    if integrity.textsHash ~= nil and integrity.textsHash ~= hashes.texts then
        report:error("$.integrity.textsHash", "checksum_mismatch", "empreinte des textes incorrecte")
        ok = false
    end
    return ok
end

Schema.isList, Schema.isObject, Schema.isString, Schema.isInt = isList, isObject, isString, isInt
