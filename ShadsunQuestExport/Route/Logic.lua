-- =============================================================================
-- Shadsun Quest Export — Route/Logic.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Logique des itinéraires personnels (3.0) : conditions (si:), branches
--      et variantes, étapes facultatives, plusieurs quêtes et objets par
--      étape, validation automatique (y compris des étapes faites en avance),
--      disponibilité non confirmée, étapes à vérifier. Logique à trois
--      états : vrai, faux, inconnu ; une donnée absente n'est jamais prise
--      pour une validation.
-- EN : Personal route logic: conditions, branches and variants, optional
--      steps, multiple quests and items, auto-validation (including steps
--      done ahead), unconfirmed availability. Ternary: unknown never counts
--      as done.
-- =============================================================================

local _, addon = ...
local T = addon.T
local L = {}
addon.RouteLogic = L

-- -----------------------------------------------------------------------------
-- Faits du jeu / game facts
-- -----------------------------------------------------------------------------
-- Événements vus pendant la session (le journal du jeu peut être en retard
-- d'un instant sur l'événement). / Events seen this session (the game log
-- may lag a moment behind the event).
L.seenAccepted, L.seenTurnedIn = {}, {}

function L.QuestState(id)
    local log = C_QuestLog
    if not id then return nil, nil, nil end
    if L.seenTurnedIn[id] then return true, false, true end
    if not log then return nil, nil, nil end
    local completed = addon.read(log.IsQuestFlaggedCompleted, id)
    local index = addon.read(log.GetLogIndexForQuestID, id)
    local inLog = type(index) == "number" and index > 0
    if not inLog and log.IsOnQuest then inLog = addon.read(log.IsOnQuest, id) == true end
    if not inLog and L.seenAccepted[id] and completed ~= true then inLog = true end
    local ready = inLog and addon.read(log.IsComplete, id) == true
    if completed == nil and not inLog then return nil, false, false end
    return completed == true, inLog, ready
end

local EQUIP_SLOTS = 19
-- Exemplaires possédés : sacs + équipement porté (la banque est à part).
-- Owned copies: bags + equipped (the bank is separate).
function L.Owned(id)
    if not id then return nil end
    local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
    local count = fn and addon.read(fn, id)
    if type(count) ~= "number" then return nil end
    local equipped = 0
    if GetInventoryItemID then
        for slot = 1, EQUIP_SLOTS do
            if addon.read(GetInventoryItemID, "player", slot) == id then equipped = equipped + 1 end
        end
    end
    return count + equipped, count, equipped
end

local function inZone(id)
    local map = C_Map and addon.read(C_Map.GetBestMapForUnit, "player")
    if not map then return nil end
    for _ = 1, 10 do
        if map == id then return true end
        local info = addon.mapInfo(map)
        map = info and info.parentMapID
        if not map or map == 0 then break end
    end
    return false
end

local function term(entry)
    local kind = entry.kind
    local value
    if kind == "quest" or kind == "active" or kind == "ready" or kind == "done" then
        local completed, inLog, ready = L.QuestState(entry.id)
        if completed == nil and inLog == nil then return nil end
        if kind == "quest" then value = completed or inLog
        elseif kind == "active" then value = inLog and not completed
        elseif kind == "ready" then value = ready
        else value = completed end
        if completed == nil and not value then return nil end
    elseif kind == "level" then
        local level = addon.read(UnitLevel, "player")
        if type(level) ~= "number" then return nil end
        if entry.op == ">=" then value = level >= entry.value
        elseif entry.op == "<=" then value = level <= entry.value
        elseif entry.op == ">" then value = level > entry.value
        else value = level < entry.value end
    elseif kind == "class" then
        local _, class = addon.read(UnitClass, "player")
        if not class then return nil end
        value = class:upper() == entry.value
    elseif kind == "race" then
        local _, race = addon.read(UnitRace, "player")
        if not race then return nil end
        value = race:upper():gsub("%s", "") == entry.value
    elseif kind == "faction" then
        local faction = addon.read(UnitFactionGroup, "player")
        if not faction then return nil end
        value = faction:upper() == entry.value
    elseif kind == "item" then
        local owned = L.Owned(entry.id)
        if owned == nil then return nil end
        value = owned >= (entry.count or 1)
    elseif kind == "zone" then
        value = inZone(entry.id)
        if value == nil then return nil end
    else
        return nil
    end
    if entry.negate then value = not value end
    return value and true or false
end

-- Vrai, faux ou nil (inconnu) ; « et » ternaire. / True, false or nil.
function L.Eval(condition)
    if not condition then return true end
    local unknown = false
    for _, entry in ipairs(condition) do
        local value = term(entry)
        if value == false then return false end
        if value == nil then unknown = true end
    end
    if unknown then return nil end
    return true
end

-- -----------------------------------------------------------------------------
-- Étapes / steps
-- -----------------------------------------------------------------------------
local function questList(step)
    if step.quests and #step.quests > 0 then return step.quests end
    if step.quest then return {step.quest} end
    return nil
end
L.QuestList = questList

-- Fin observée d'une étape : true, false ou nil (non vérifiable).
-- Observed completion: true, false or nil (cannot be checked).
function L.Observed(step)
    if step.verify or step.availability == "unconfirmed" then return nil end
    local quests = questList(step)
    local items = step.items
    if not quests and not items then return nil end
    if quests then
        local all = true
        for _, id in ipairs(quests) do
            local completed, inLog, ready = L.QuestState(id)
            local ok
            if completed then ok = true
            elseif step.action == "accept" then ok = inLog
            elseif step.action == "kill" or step.action == "loot" or step.action == "use" then ok = ready
            else ok = false end
            if completed == nil and inLog == nil then return nil end
            if not ok then all = false end
        end
        if not all then return false end
        if not items then return true end
    end
    for _, item in ipairs(items) do
        local owned = L.Owned(item.id)
        if owned == nil then return nil end
        if owned < (item.count or 1) then return false end
    end
    return true
end

-- État complet d'une étape pour l'affichage et l'avancement.
-- Full step status for display and advancing.
function L.Status(step)
    if step.skipped then return "skipped", step.skipped end
    local applies = L.Eval(step.condition)
    if applies == false then return "inapplicable", T("condition non remplie : %s", step.conditionText or "?") end
    if applies == nil then return "unknown", T("condition à vérifier : %s", step.conditionText or "?") end
    if step.done then return "done" end
    local observed = L.Observed(step)
    if observed then return "done" end
    if step.availability == "unconfirmed" then return "unconfirmed", T("disponibilité non confirmée sur Forever") end
    if step.verify then return "verify", T("à confirmer à la main") end
    if step.optional then return "optional" end
    return "todo"
end

-- Une étape franchissable sans action du joueur. / Passable without player action.
function L.Passable(step)
    local status = L.Status(step)
    return status == "done" or status == "inapplicable" or status == "skipped"
end

L.LABELS = {
    done = "fait", skipped = "passée", inapplicable = "non applicable", unknown = "à vérifier",
    unconfirmed = "disponibilité non confirmée", verify = "à confirmer", optional = "facultative", todo = "à faire",
}
function L.Label(status) return T(L.LABELS[status] or status) end

-- Branches « groupe/variante » : variante retenue ou inconnue.
-- "group/variant" branches: selected or unknown variant.
function L.Variants(route)
    local groups = {}
    for _, step in ipairs(route.steps or {}) do
        local group, variant = (step.branch or ""):match("^(.-)%s*/%s*(.+)$")
        if group and group ~= "" then
            groups[group] = groups[group] or {variants = {}, order = {}}
            local g = groups[group]
            if not g.variants[variant] then
                g.variants[variant] = {name = variant, state = false}
                g.order[#g.order + 1] = variant
            end
            local applies = L.Eval(step.condition)
            local entry = g.variants[variant]
            if applies == true then entry.state = true
            elseif applies == nil and entry.state ~= true then entry.state = nil end
        end
    end
    local result = {}
    for name, g in pairs(groups) do
        local chosen, unknown = {}, false
        for _, variant in ipairs(g.order) do
            local state = g.variants[variant].state
            if state == true then chosen[#chosen + 1] = variant elseif state == nil then unknown = true end
        end
        result[#result + 1] = {group = name, chosen = chosen, unknown = unknown and #chosen == 0,
            none = #chosen == 0 and not unknown, variants = g.order}
    end
    table.sort(result, function(a, b) return a.group < b.group end)
    return result
end
