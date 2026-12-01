-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Conditions.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Contexte du personnage (faits lus par les API, mis en cache le temps
--      d'une évaluation) et évaluation des conditions en logique ternaire :
--      vrai, faux ou inconnu (nil). « Inconnu » ne vaut jamais « terminé » ni
--      « inapplicable » : l'étape concernée reste bloquée et l'interface dit
--      pourquoi. Chaque résultat est accompagné d'une preuve lisible.
--      Les API absentes ou incertaines (selon le client Forever) donnent
--      « inconnu », jamais une valeur supposée.
-- EN : Character context (cached facts) and three-valued condition
--      evaluation (true / false / unknown=nil) with evidence. Missing APIs
--      yield unknown, never an assumed value.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Conditions = {}
addon.Conditions = Conditions

local read = function(...) return addon.read(...) end

-- -----------------------------------------------------------------------------
-- Contexte / context
-- -----------------------------------------------------------------------------
local Context = {}
Context.__index = Context

function Conditions.NewContext(extra)
    return setmetatable({cache = {}, extra = extra or {}}, Context)
end

function Context:memo(key, fn)
    local cached = self.cache[key]
    if cached ~= nil then
        if cached == "__nil" then return nil end
        return cached
    end
    local value = fn()
    self.cache[key] = value == nil and "__nil" or value
    return value
end

function Context:faction() return self:memo("faction", function() return read(UnitFactionGroup, "player") end) end
function Context:class() return self:memo("class", function() return select(2, read(UnitClass, "player")) end) end
function Context:race() return self:memo("race", function() return select(2, read(UnitRace, "player")) end) end
function Context:level() return self:memo("level", function() return read(UnitLevel, "player") end) end

function Context:questTurnedIn(id)
    return self:memo("turned" .. id, function()
        if not (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) then return nil end
        return read(C_QuestLog.IsQuestFlaggedCompleted, id) == true
    end)
end

function Context:questInLog(id)
    return self:memo("inlog" .. id, function()
        if not C_QuestLog then return nil end
        local index = C_QuestLog.GetLogIndexForQuestID and read(C_QuestLog.GetLogIndexForQuestID, id)
        if type(index) == "number" and index > 0 then return true end
        if C_QuestLog.IsOnQuest then return read(C_QuestLog.IsOnQuest, id) == true end
        if C_QuestLog.GetLogIndexForQuestID then return false end
        return nil
    end)
end

function Context:questComplete(id)
    local inLog = self:questInLog(id)
    if inLog == true then
        if not C_QuestLog.IsComplete then return nil end
        return read(C_QuestLog.IsComplete, id) == true
    end
    local turned = self:questTurnedIn(id)
    if turned then return true end
    if inLog == false and turned == false then return false end
    return nil
end

-- Objectif précis : jamais validé sur un indice inconnu.
-- Precise objective: never validated on an unknown index.
function Context:objective(id, index)
    return self:memo("obj" .. id .. ":" .. index, function()
        if self:questTurnedIn(id) then return {complete = true, evidence = T("quête rendue")} end
        local inLog = self:questInLog(id)
        if inLog == false then return {complete = false, evidence = T("quête absente du journal")} end
        if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return {complete = nil, evidence = T("objectifs illisibles (API absente)")} end
        local objectives = read(C_QuestLog.GetQuestObjectives, id)
        local objective = type(objectives) == "table" and objectives[index] or nil
        if type(objective) ~= "table" then return {complete = nil, evidence = T("objectif n° %d introuvable", index)} end
        local have, need = objective.numFulfilled, objective.numRequired
        local counter = (type(have) == "number" and type(need) == "number") and ("%d/%d"):format(have, need) or nil
        return {complete = objective.finished == true, have = have, need = need, counter = counter,
            evidence = counter and T("objectif %d : %s", index, counter) or T("objectif %d", index)}
    end)
end

function Context:itemCount(id)
    return self:memo("item" .. id, function()
        local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
        if not fn then return nil end
        local count = read(fn, id, false)
        return type(count) == "number" and count or nil
    end)
end

function Context:skill(name)
    return self:memo("skill" .. tostring(name), function()
        if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then return nil end
        local wanted = addon.Import.Normalize(name)
        local found = false
        for _, index in ipairs({read(GetProfessions)}) do
            if type(index) == "number" then
                local skillName, _, rank = read(GetProfessionInfo, index)
                if addon.Import.Normalize(skillName or "") == wanted then return rank end
                found = true
            end
        end
        return found and 0 or nil
    end)
end

function Context:hasAura(spellId)
    return self:memo("aura" .. spellId, function()
        if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
            return read(C_UnitAuras.GetPlayerAuraBySpellID, spellId) ~= nil
        end
        return nil
    end)
end

function Context:cooldownReady(itemId, spellId)
    if itemId then
        local fn = (C_Container and C_Container.GetItemCooldown) or rawget(_G, "GetItemCooldown")
        if not fn then return nil end
        local start, duration = read(fn, itemId)
        if type(start) ~= "number" then return nil end
        return duration == 0 or start + duration <= (read(GetTime) or 0)
    end
    if spellId then
        local fn = rawget(_G, "GetSpellCooldown")
        if C_Spell and C_Spell.GetSpellCooldown then
            local info = read(C_Spell.GetSpellCooldown, spellId)
            if type(info) == "table" then return (info.duration or 0) == 0 end
        end
        if not fn then return nil end
        local start, duration = read(fn, spellId)
        if type(start) ~= "number" then return nil end
        return duration == 0 or start + duration <= (read(GetTime) or 0)
    end
    return nil
end

function Context:mapChain()
    return self:memo("mapchain", function()
        local chain = {}
        local mapID = C_Map and read(C_Map.GetBestMapForUnit, "player")
        for _ = 1, 6 do
            if not mapID then break end
            chain[#chain + 1] = mapID
            local info = addon.mapInfo(mapID)
            mapID = info and info.parentMapID
        end
        return chain
    end)
end

function Context:inZone(mapId)
    local chain = self:mapChain()
    if #chain == 0 then return nil end
    for _, id in ipairs(chain) do if id == mapId then return true end end
    return false
end

-- Points de vol : connus seulement s'ils ont été vus sur une carte de vol.
-- Absent de la liste ≠ inconnu du personnage : on répond « inconnu ».
function Context:flightKnown(node)
    local continents = addon.characterData().flightContinents
    if type(continents) ~= "table" or next(continents) == nil then return nil end
    local wanted = addon.Import.Normalize(node)
    for _, group in pairs(continents) do
        for _, point in pairs(type(group.points) == "table" and group.points or {}) do
            local name = addon.Import.Normalize(point.name or "")
            if name == wanted or name:find(wanted, 1, true) then return true end
        end
    end
    return nil
end

function Context:hearth()
    return self:memo("hearth", function() return addon.text(read(GetBindLocation)) end)
end

function Context:modeEnabled(mode)
    local modes = addon.settings().guideModes
    if type(modes) ~= "table" then return nil end
    if modes[mode] == nil then return nil end
    return modes[mode] == true
end

function Context:spellKnown(spellId)
    if type(IsSpellKnown) ~= "function" then return nil end
    return read(IsSpellKnown, spellId) == true
end

-- -----------------------------------------------------------------------------
-- Évaluation / evaluation → valeur (true|false|nil), preuve
-- -----------------------------------------------------------------------------
local evaluators = {}

local function combine(op, values)
    local unknown = false
    for _, v in ipairs(values) do
        if op == "all" and v == false then return false end
        if op == "any" and v == true then return true end
        if v == nil then unknown = true end
    end
    if unknown then return nil end
    return op == "all"
end

function Conditions.Eval(cond, ctx, env)
    if type(cond) ~= "table" or type(cond.op) ~= "string" then return nil, T("condition illisible") end
    local fn = evaluators[cond.op]
    if not fn then return nil, T("condition non prise en charge : %s", cond.op) end
    local ok, value, evidence = pcall(fn, cond, ctx, env or {})
    if not ok then
        addon.recordError("Conditions", value)
        return nil, T("erreur d'évaluation")
    end
    return value, evidence
end

local function list(cond, ctx, env)
    local values, evidence = {}, {}
    for index, sub in ipairs(type(cond.args) == "table" and cond.args or {}) do
        local value, why = Conditions.Eval(sub, ctx, env)
        values[index] = value == nil and "nil" or value
        if why then evidence[#evidence + 1] = why end
    end
    for index, v in ipairs(values) do if v == "nil" then values[index] = nil end end
    return values, table.concat(evidence, " ; "), #(type(cond.args) == "table" and cond.args or {})
end

evaluators["all"] = function(cond, ctx, env)
    local values, evidence, count = list(cond, ctx, env)
    local padded = {}
    for i = 1, count do padded[i] = values[i] end
    local unknown, result = false, true
    for i = 1, count do
        if padded[i] == false then return false, evidence end
        if padded[i] == nil then unknown = true end
    end
    if unknown then return nil, evidence end
    return result, evidence
end
evaluators["any"] = function(cond, ctx, env)
    local values, evidence, count = list(cond, ctx, env)
    local unknown = false
    for i = 1, count do
        if values[i] == true then return true, evidence end
        if values[i] == nil then unknown = true end
    end
    if unknown then return nil, evidence end
    return false, evidence
end
evaluators["not"] = function(cond, ctx, env)
    local value, why = Conditions.Eval(cond.arg, ctx, env)
    if value == nil then return nil, why end
    return not value, why
end
evaluators["true"] = function() return true end
evaluators["false"] = function() return false end
evaluators.factionIs = function(cond, ctx)
    local faction = ctx:faction()
    if not faction then return nil, T("faction inconnue") end
    return faction == cond.faction, T("faction : %s", faction)
end
evaluators.classIs = function(cond, ctx)
    local class = ctx:class()
    if not class then return nil, T("classe inconnue") end
    if cond.class and class == cond.class then return true, class end
    for _, item in ipairs(type(cond.classes) == "table" and cond.classes or {}) do
        if item == class then return true, class end
    end
    return false, T("classe : %s", class)
end
evaluators.raceIs = function(cond, ctx)
    local race = ctx:race()
    if not race then return nil, T("race inconnue") end
    if cond.race and race == cond.race then return true, race end
    for _, item in ipairs(type(cond.races) == "table" and cond.races or {}) do
        if item == race then return true, race end
    end
    return false, race
end
evaluators.levelAtLeast = function(cond, ctx)
    local level = ctx:level()
    if type(level) ~= "number" then return nil, T("niveau inconnu") end
    return level >= cond.level, T("niveau %d", level)
end
evaluators.levelAtMost = function(cond, ctx)
    local level = ctx:level()
    if type(level) ~= "number" then return nil, T("niveau inconnu") end
    return level <= cond.level, T("niveau %d", level)
end
evaluators.questInLog = function(cond, ctx)
    local value = ctx:questInLog(cond.questId)
    return value, value == nil and T("journal de quêtes illisible") or (value and T("quête %d au journal", cond.questId) or T("quête %d absente du journal", cond.questId))
end
evaluators.questTurnedIn = function(cond, ctx)
    local value = ctx:questTurnedIn(cond.questId)
    return value, value == nil and T("historique des quêtes illisible") or (value and T("quête %d rendue", cond.questId) or T("quête %d non rendue", cond.questId))
end
evaluators.questComplete = function(cond, ctx)
    local value = ctx:questComplete(cond.questId)
    return value, value == nil and T("état de la quête %d inconnu", cond.questId) or (value and T("quête %d terminée", cond.questId) or T("quête %d non terminée", cond.questId))
end
evaluators.questObjectiveComplete = function(cond, ctx)
    local objective = ctx:objective(cond.questId, cond.objectiveIndex)
    return objective.complete, objective.evidence
end
evaluators.questAvailable = function(cond, ctx)
    if ctx:questTurnedIn(cond.questId) then return false, T("quête %d déjà rendue", cond.questId) end
    if ctx:questInLog(cond.questId) then return false, T("quête %d déjà au journal", cond.questId) end
    return nil, T("disponibilité de la quête %d non vérifiable", cond.questId)
end
evaluators.itemCountAtLeast = function(cond, ctx)
    local count = ctx:itemCount(cond.itemId)
    if count == nil then return nil, T("inventaire illisible") end
    return count >= (cond.count or 1), T("objet %d : %d/%d", cond.itemId, count, cond.count or 1)
end
evaluators.skillAtLeast = function(cond, ctx)
    local rank = ctx:skill(cond.skill)
    if rank == nil then return nil, T("compétence %s illisible", tostring(cond.skill)) end
    return rank >= cond.level, T("%s : %d/%d", tostring(cond.skill), rank, cond.level)
end
evaluators.hasAura = function(cond, ctx)
    local value = ctx:hasAura(cond.spellId)
    return value, value == nil and T("effets illisibles") or nil
end
evaluators.cooldownReady = function(cond, ctx)
    local value = ctx:cooldownReady(cond.itemId, cond.spellId)
    return value, value == nil and T("temps de recharge inconnu") or (value and T("disponible") or T("en recharge"))
end
evaluators.inZone = function(cond, ctx)
    local value = ctx:inZone(cond.mapId)
    return value, value == nil and T("position inconnue") or (value and T("dans la zone #%d", cond.mapId) or T("hors de la zone #%d", cond.mapId))
end
evaluators.flightKnown = function(cond, ctx)
    local value = ctx:flightKnown(cond.node)
    return value, value and T("point de vol connu : %s", cond.node) or T("point de vol « %s » non confirmé (ouvrir une carte de vol)", cond.node)
end
evaluators.hearthDestinationIs = function(cond, ctx)
    local hearth = ctx:hearth()
    if not hearth then return nil, T("destination du foyer inconnue") end
    local same = addon.Import.Normalize(hearth) == addon.Import.Normalize(cond.destination)
    return same, T("foyer : %s", hearth)
end
evaluators.hearthDestinationKnown = function(_, ctx)
    local hearth = ctx:hearth()
    if hearth then return true, T("foyer : %s", hearth) end
    return nil, T("destination du foyer inconnue")
end
evaluators.modeIs = function(cond, ctx)
    local value = ctx:modeEnabled(cond.mode)
    return value, value == nil and T("préférence « %s » non réglée", cond.mode) or nil
end
evaluators.dependencyComplete = function(cond, _, env)
    if type(env.resolveRef) ~= "function" then return nil, T("dépendance non vérifiable") end
    return env.resolveRef(cond.ref)
end

Conditions.Combine = combine
