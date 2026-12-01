-- =============================================================================
-- Shadsun Quest Export — Questie.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Lecture seule de QuestieDB (add-on facultatif, GPL-3.0) par son API
--      publique : LibQuestieDB, QuestDB, NpcDB, ObjectDB, ItemDB. Donne la
--      position du donneur, du destinataire et des objectifs d'une quête, en
--      coordonnées Forever (0–100) sur une carte UiMapID. Rien n'est copié ni
--      modifié. Sans QuestieDB, toutes les fonctions renvoient nil.
-- EN : Read-only QuestieDB access through its public API. Gives quest giver,
--      turn-in and objective positions (Forever coordinates, UiMapID).
-- =============================================================================

local _, addon = ...
local Q = {}
addon.Questie = Q

local areaToMap        -- AreaID → UiMapID (chargé à la première demande)
local pointCache = {}  -- "npc:123" → point

local function lib()
    local root = rawget(_G, "LibQuestieDB")
    if type(root) == "table" and type(rawget(_G, "QuestDB")) == "table" and type(rawget(_G, "NpcDB")) == "table" then
        return root
    end
end

function Q.Available()
    return lib() ~= nil
end

function Q.Version()
    local root = lib()
    if not root then return end
    local status = root.ModeIndicator and addon.read(root.ModeIndicator.GetStatus)
    local version = addon.read(C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata, "QuestieDB", "Version")
    return tostring(version or "?"), status and status.mode or root.readMode
end

-- Les tables de zones sont publiées sous forme de chaînes Lua (« return {…} »).
-- Zone tables are published as Lua source strings.
local function loadMapping()
    areaToMap = {}
    local root = lib()
    local zoneDB = root and root.Support and addon.read(root.Support.Get, "ZoneDB")
    local private = type(zoneDB) == "table" and zoneDB.private
    if type(private) ~= "table" then return end
    for _, key in ipairs({"areaIdToUiMapId", "areaIdToUiMapIdOverride"}) do
        local source = private[key]
        local mapping = source
        if type(source) == "string" and loadstring then
            local chunk = loadstring(source)
            mapping = chunk and addon.read(chunk)
        end
        if type(mapping) == "table" then
            for area, uiMap in pairs(mapping) do
                if type(area) == "number" and type(uiMap) == "number" then areaToMap[area] = uiMap end
            end
        end
    end
end

function Q.MapForArea(area)
    if not areaToMap then loadMapping() end
    local mapID = areaToMap[area]
    if mapID and mapID > 0 then return mapID end
end

-- Point représentatif d'une liste de positions : la carte qui en compte le
-- plus, puis le centre de ces positions. Representative point of spawns.
local function summarize(spawns)
    if type(spawns) ~= "table" then return end
    local best, bestCount
    for area, list in pairs(spawns) do
        local mapID = type(area) == "number" and Q.MapForArea(area)
        if mapID and type(list) == "table" then
            local count = 0
            for _, coords in ipairs(list) do
                if type(coords) == "table" and type(coords[1]) == "number" and coords[1] >= 0 then count = count + 1 end
            end
            if count > 0 and (not bestCount or count > bestCount) then best, bestCount = {mapID, list}, count end
        end
    end
    if not best then return end
    local sumX, sumY = 0, 0
    for _, coords in ipairs(best[2]) do
        if type(coords) == "table" and type(coords[1]) == "number" and coords[1] >= 0 then
            sumX, sumY = sumX + coords[1], sumY + (coords[2] or 0)
        end
    end
    return {mapID = best[1], x = sumX / bestCount, y = sumY / bestCount, count = bestCount}
end

local function entityPoint(kind, id)
    if type(id) ~= "number" or id <= 0 then return end
    local key = kind .. ":" .. id
    if pointCache[key] ~= nil then return pointCache[key] or nil end
    local entity = kind == "npc" and rawget(_G, "NpcDB") or rawget(_G, "ObjectDB")
    local point
    if type(entity) == "table" then
        point = summarize(addon.read(entity.spawns, id))
        if point then point.name = addon.text(addon.read(entity.name, id)) end
    end
    pointCache[key] = point or false
    return point
end

-- Premier PNJ (ou objet) d'un groupe startedBy / finishedBy : {npcs, objets, objets d'inventaire}.
-- First NPC (or object) of a startedBy / finishedBy group.
local function giverPoint(group)
    if type(group) ~= "table" then return end
    for _, npc in ipairs(group[1] or {}) do
        local point = entityPoint("npc", npc)
        if point then return point end
    end
    for _, object in ipairs(group[2] or {}) do
        local point = entityPoint("object", object)
        if point then return point end
    end
end

-- Objectifs : {créatures, objets du décor, objets d'inventaire, …}.
-- Objectives: {creatures, objects, items, …}.
local function objectivePoints(objectives)
    local points = {}
    if type(objectives) ~= "table" then return points end
    for _, row in ipairs(objectives[1] or {}) do
        local point = type(row) == "table" and entityPoint("npc", row[1])
        if point then points[#points + 1] = point end
    end
    for _, row in ipairs(objectives[2] or {}) do
        local point = type(row) == "table" and entityPoint("object", row[1])
        if point then points[#points + 1] = point end
    end
    local items = rawget(_G, "ItemDB")
    for _, row in ipairs(objectives[3] or {}) do
        local itemID = type(row) == "table" and row[1]
        if type(items) == "table" and type(itemID) == "number" then
            local itemName = addon.text(addon.read(items.name, itemID))
            -- Source principale de l'objet : premier PNJ, sinon premier objet du décor.
            local source
            for _, npc in ipairs(addon.read(items.npcDrops, itemID) or {}) do
                source = entityPoint("npc", npc)
                if source then break end
            end
            if not source then
                for _, object in ipairs(addon.read(items.objectDrops, itemID) or {}) do
                    source = entityPoint("object", object)
                    if source then break end
                end
            end
            if source then
                points[#points + 1] = {mapID = source.mapID, x = source.x, y = source.y, count = source.count,
                    name = itemName, from = source.name}
            end
        end
    end
    return points
end

-- Résumé d'une quête / quest summary:
-- {level, requiredLevel, giver = point, ender = point, objectives = {point…}}
function Q.Quest(questID)
    if not lib() or type(questID) ~= "number" then return end
    local quests = rawget(_G, "QuestDB")
    if addon.read(quests.Exists, questID) == false then return end
    local level = addon.read(quests.questLevel, questID)
    local required = addon.read(quests.requiredLevel, questID)
    return {
        level = type(level) == "number" and level ~= 0 and level or nil,
        requiredLevel = type(required) == "number" and required ~= 0 and required or nil,
        giver = giverPoint(addon.read(quests.startedBy, questID)),
        ender = giverPoint(addon.read(quests.finishedBy, questID)),
        objectives = objectivePoints(addon.read(quests.objectives, questID)),
    }
end

-- Nom d'un PNJ par identifiant (langue du client de QuestieDB), ou nil.
-- NPC name by ID (QuestieDB client language), or nil.
function Q.NpcName(npcID)
    if not Q.Available() then return nil end
    local npcs = rawget(_G, "NpcDB")
    return npcs and addon.text(addon.read(npcs.name, npcID)) or nil
end

function Q.ClearCache()
    for key in pairs(pointCache) do pointCache[key] = nil end
end

-- -----------------------------------------------------------------------------
-- Maîtres de vol / flight masters
-- Index construit une seule fois : carte → maîtres de vol amicaux pour la
-- faction du joueur (drapeau FLIGHT_MASTER de QuestieDB, contrat 4).
-- Built once: map → flight masters friendly to the player's faction.
-- -----------------------------------------------------------------------------
local flightIndex

local function buildFlightIndex()
    flightIndex = {}
    local root = lib()
    local npcs = rawget(_G, "NpcDB")
    local flag = root and root.Enum and root.Enum.npcFlags and root.Enum.npcFlags.FLIGHT_MASTER
    local band = bit and bit.band
    if not flag or not band or type(npcs) ~= "table" then return end
    local ids = addon.read(npcs.GetAllIds)
    if type(ids) ~= "table" then return end
    local faction = addon.read(UnitFactionGroup, "player")
    local wanted = faction == "Horde" and "H" or "A"
    for _, id in ipairs(ids) do
        local flags = addon.read(npcs.npcFlags, id)
        if type(flags) == "number" and band(flags, flag) ~= 0 then
            local friendly = addon.read(npcs.friendlyToFaction, id)
            if friendly == nil or friendly == "AH" or friendly == wanted then
                local name = addon.text(addon.read(npcs.name, id))
                for area, list in pairs(addon.read(npcs.spawns, id) or {}) do
                    local mapID = type(area) == "number" and Q.MapForArea(area)
                    if mapID and type(list) == "table" then
                        flightIndex[mapID] = flightIndex[mapID] or {}
                        for _, coords in ipairs(list) do
                            if type(coords) == "table" and type(coords[1]) == "number" and coords[1] >= 0 then
                                table.insert(flightIndex[mapID], {mapID = mapID, x = coords[1], y = coords[2], name = name})
                            end
                        end
                    end
                end
            end
        end
    end
end

-- Maître de vol le plus proche sur une carte (x, y de 0 à 100).
-- Nearest flight master on a map.
function Q.NearestFlightMaster(mapID, x, y)
    if not lib() or type(mapID) ~= "number" then return end
    if not flightIndex then buildFlightIndex() end
    local best, bestDistance
    for _, point in ipairs(flightIndex[mapID] or {}) do
        local distance = (x and y) and ((point.x - x) ^ 2 + (point.y - y) ^ 2) or 0
        if not bestDistance or distance < bestDistance then best, bestDistance = point, distance end
    end
    return best
end
