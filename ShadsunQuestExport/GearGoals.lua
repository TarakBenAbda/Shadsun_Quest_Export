-- =============================================================================
-- Shadsun Quest Export — GearGoals.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Objectifs d'équipement (3.0) : ensembles (T0, T0.5, BiS, pré-raid,
--      Vindicte, Protection, personnalisé…) définis par le guide actif
--      (@equipement) ou à la main. Pour chaque objet : lien natif, icône,
--      emplacement, source, boss, donjon, et où il se trouve : porté, dans les
--      sacs ou à la banque (avec la date du relevé de la banque, qui n'est
--      lisible qu'ouverte). Absent partout = « manquant », jamais « à acheter »
--      d'office : la source dit comment l'obtenir.
-- EN : Equipment goals: sets from the active guide (@gear) or manual. Each
--      item: native link, icon, slot, source, boss, dungeon, and where it is
--      (equipped, bags, bank with its capture date). Missing never implies
--      buying.
-- =============================================================================

local _, addon = ...
local T = addon.T
local G = {}
addon.GearGoals = G

local EQUIP_SLOTS = 19

local function manualSets()
    local data = addon.characterData()
    data.gearSets = type(data.gearSets) == "table" and data.gearSets or {}
    return data.gearSets
end

-- Tous les objectifs : guide puis manuels. / All goals: guide then manual.
function G.Goals()
    local list = {}
    local route = addon.Nav and addon.Nav.Active()
    for _, goal in ipairs(route and not route.engine and route.gear or {}) do
        local copy = {}
        for k, v in pairs(goal) do copy[k] = v end
        copy.origin = "guide"
        list[#list + 1] = copy
    end
    for set, items in pairs(manualSets()) do
        for _, goal in ipairs(items) do
            local copy = {}
            for k, v in pairs(goal) do copy[k] = v end
            copy.set, copy.origin = set, "manual"
            list[#list + 1] = copy
        end
    end
    table.sort(list, function(a, b)
        if a.set ~= b.set then return tostring(a.set) < tostring(b.set) end
        return tostring(a.slot or "") < tostring(b.slot or "")
    end)
    return list
end

function G.Sets()
    local seen, sets = {}, {}
    for _, goal in ipairs(G.Goals()) do
        if not seen[goal.set] then seen[goal.set] = true; sets[#sets + 1] = goal.set end
    end
    return sets
end

local function bankCount(id)
    local snapshot = addon.Bank and addon.Bank.Snapshot()
    if not snapshot then return nil, nil end
    local count = 0
    for _, container in ipairs(snapshot.containers or {}) do
        for _, item in ipairs(container.items or {}) do
            if item.id == id then count = count + (item.count or 1) end
        end
    end
    return count, snapshot.at
end

-- Où est l'objet. / Where the item is.
function G.Status(id)
    local equipped = false
    if GetInventoryItemID then
        for slot = 1, EQUIP_SLOTS do
            if addon.read(GetInventoryItemID, "player", slot) == id then equipped = true end
        end
    end
    local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
    local bags = fn and addon.read(fn, id)
    if type(bags) == "number" and equipped then bags = math.max(0, bags - 1) end
    local bank, at = bankCount(id)
    local state
    if equipped then state = "equipped"
    elseif type(bags) == "number" and bags > 0 then state = "bags"
    elseif bank and bank > 0 then state = "bank"
    elseif bags == nil then state = "unknown"
    else state = "missing" end
    return {state = state, equipped = equipped, bags = bags, bank = bank, bankAt = at}
end

G.LABELS = {equipped = "porté", bags = "dans les sacs", bank = "à la banque", missing = "manquant", unknown = "inconnu"}
G.COLORS = {equipped = "|cff5fd35f", bags = "|cff5fd35f", bank = "|cffffd24a", missing = "|cffff5f5f", unknown = "|cff9a9a9a"}

function G.Link(id)
    local _, link = addon.read(rawget(_G, "GetItemInfo") or (C_Item and C_Item.GetItemInfo), id)
    if type(link) == "string" and link:find("|Hitem:", 1, true) then return link end
    return "[" .. ((addon.itemName and addon.itemName(id)) or T("Objet %d", id)) .. "]"
end

function G.Icon(id)
    return (C_Item and C_Item.GetItemIconByID and addon.read(C_Item.GetItemIconByID, id))
        or (rawget(_G, "GetItemIcon") and addon.read(GetItemIcon, id))
end

-- Ajout manuel : ID ou lien. / Manual add: ID or link.
function G.Add(set, input, slot)
    set = addon.text and addon.text(set) or set
    if not set or set == "" then return false, T("Nom d'ensemble manquant.") end
    local id = tonumber(tostring(input or ""):match("item:(%d+)") or tostring(input or ""):match("^%s*(%d+)%s*$"))
    if not id then return false, T("Identifiant ou lien d'objet invalide.") end
    local sets = manualSets()
    sets[set] = sets[set] or {}
    for _, goal in ipairs(sets[set]) do if goal.id == id then return false, T("Déjà dans l'ensemble.") end end
    sets[set][#sets[set] + 1] = {id = id, slot = slot ~= "" and slot or nil}
    G.Refresh()
    return true
end

function G.Remove(set, id)
    local items = manualSets()[set]
    if not items then return false end
    for index, goal in ipairs(items) do
        if goal.id == id then
            table.remove(items, index)
            if #items == 0 then manualSets()[set] = nil end
            G.Refresh()
            return true
        end
    end
    return false
end

-- Section d'export. / Export section.
function addon.appendGearGoals(lines)
    local goals = G.Goals()
    if #goals == 0 then
        lines[#lines + 1] = T("Aucun objectif d'équipement (ni dans le guide, ni à la main).")
        return
    end
    local _, at = bankCount(0)
    lines[#lines + 1] = at and T("Banque relevée le %s (lisible seulement quand elle est ouverte).", addon.read(date, "%Y-%m-%d %H:%M", at) or "?")
        or T("Banque jamais relevée : un objet rangé à la banque peut apparaître « manquant ».")
    local current
    for _, goal in ipairs(goals) do
        if goal.set ~= current then
            current = goal.set
            lines[#lines + 1] = "== " .. tostring(goal.set) .. " =="
        end
        local status = G.Status(goal.id)
        local name = (addon.itemName and addon.itemName(goal.id)) or ("?")
        local parts = {("- %s (ID %d)"):format(name, goal.id), T(G.LABELS[status.state] or status.state)}
        if goal.slot then parts[#parts + 1] = T("emplacement : %s", goal.slot) end
        if goal.tier then parts[#parts + 1] = goal.tier end
        if goal.boss then parts[#parts + 1] = T("boss : %s", goal.boss) end
        if goal.dungeon then parts[#parts + 1] = T("donjon : %s", goal.dungeon) end
        if goal.source then parts[#parts + 1] = T("source : %s", goal.source) end
        parts[#parts + 1] = goal.origin == "guide" and T("(guide)") or T("(manuel)")
        lines[#lines + 1] = table.concat(parts, " · ")
    end
end

function G.Refresh()
    if addon.GearFrame and addon.GearFrame() and addon.GearFrame():IsShown() then addon.GearFrame():Refresh() end
end
