-- =============================================================================
-- Shadsun Quest Export — Travel.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Relevés de la carte du maître de vol, position et pierre de foyer.
-- EN : Flight master map captures, position and hearthstone.
-- =============================================================================

local _, addon = ...
local read, public, clean = addon.read, addon.public, addon.text
local T = addon.T
local taxiVisit

local function currentMap()
    return C_Map and read(C_Map.GetBestMapForUnit, "player")
end

local function collectNodes(mapID)
    local nodes, hasOrigin = {}, false
    local states = Enum and Enum.FlightPathState or {Current = 0, Reachable = 1}
    local observed = C_TaxiMap and mapID and read(C_TaxiMap.GetAllTaxiNodes, mapID)
    if public(observed, "table") then
        for _, node in ipairs(observed) do
            local name = clean(node.name)
            local state = node.state
            if name and not node.isMapLayerTransition and not node.useSpecialIcon and public(state, "number")
                and (state == states.Current or state == states.Reachable) then
                local isOrigin = state == states.Current
                nodes[#nodes + 1] = {name = name, id = public(node.nodeID, "number") and node.nodeID or nil, origin = isOrigin}
                hasOrigin = hasOrigin or isOrigin
            end
        end
    end
    if hasOrigin then return nodes end

    -- API à indices en secours, uniquement sur la carte de vol ouverte.
    local legacy, count = {}, read(NumTaxiNodes)
    if public(count, "number") then
        for index = 1, count do
            local state = clean(read(TaxiNodeGetType, index))
            local name = clean(read(TaxiNodeName, index))
            if name and (state == "CURRENT" or state == "REACHABLE") then
                local isOrigin = state == "CURRENT"
                legacy[#legacy + 1] = {name = name, origin = isOrigin}
                hasOrigin = hasOrigin or isOrigin
            end
        end
    end
    if hasOrigin then return legacy end
    return nodes
end

local function capture(visit)
    if taxiVisit ~= visit then return end
    local mapID = read(GetTaxiMapID)
    if not public(mapID, "number") or mapID <= 0 then mapID = nil end
    local continentID, continentName = addon.continent(mapID)
    if not continentID then continentID, continentName = addon.continent(visit.playerMap) end
    visit.mapID, visit.continentID, visit.continent = mapID, continentID, continentName

    local nodes = collectNodes(mapID or continentID)
    local origin, destinations = nil, {}
    for _, node in ipairs(nodes) do
        if node.origin then
            origin = node.name
        else
            destinations[#destinations + 1] = node
        end
    end
    visit.origin, visit.destinations = origin, origin and destinations or nil

    local data = addon.characterData()
    data.lastFlight = visit
    if not origin then return end

    -- Une carte ouverte confirme le point actuel et les destinations
    -- atteignables. Une vue générale du monde ne suffit pas à les confirmer.
    data.flightContinents = data.flightContinents or {}
    local key = continentID or ("carte:" .. tostring(mapID or "?"))
    local group = data.flightContinents[key] or {points = {}}
    data.flightContinents[key] = group
    group.name = continentName or "Continent indéterminé"
    group.mapID = continentID or mapID
    for _, node in ipairs(nodes) do
        local fallbackKey = "nom:" .. node.name
        local nodeKey = node.id or fallbackKey
        if node.id then
            group.points[fallbackKey] = nil
        else
            for existingKey, existing in pairs(group.points) do
                if existing.name == node.name then
                    nodeKey = existingKey
                    break
                end
            end
        end
        group.points[nodeKey] = {name = node.name, id = node.id or (group.points[nodeKey] and group.points[nodeKey].id)}
    end
    return true
end

function addon.flightOpened()
    local visit = {
        npc = clean(read(UnitName, "npc")),
        zone = clean(read(GetZoneText)),
        playerMap = currentMap(),
        timestamp = time(),
    }
    taxiVisit = visit
    local captured = read(capture, visit)
    if not captured and C_Timer and C_Timer.After then
        -- Certains clients remplissent les nœuds après l'événement.
        C_Timer.After(0.15, function() read(capture, visit) end)
    end
end

function addon.flightClosed()
    taxiVisit = nil
end

local function listNodes(nodes)
    local names = {}
    for _, node in pairs(nodes) do
        names[#names + 1] = node.id and ("%s (#%d)"):format(node.name, node.id) or node.name
    end
    table.sort(names)
    return #names > 0 and table.concat(names, " · ") or T("Aucune")
end

function addon.appendFlights(lines)
    addon.section(lines, T("Points de vol"))
    local data = addon.characterData()
    local groups = {}
    for _, group in pairs(data.flightContinents or {}) do
        groups[#groups + 1] = group
    end
    table.sort(groups, function(a, b)
        local left, right = tostring(a.name or ""), tostring(b.name or "")
        if left == right then return (a.mapID or 0) < (b.mapID or 0) end
        return left < right
    end)
    if #groups == 0 then
        lines[#lines + 1] = T("Aucun point confirmé. Ouvre la carte chez un maître de vol.")
    end
    for _, group in ipairs(groups) do
        addon.cite(group.mapID)
        local mapLabel = group.mapID and (" [" .. T("carte") .. " #%d]"):format(group.mapID) or ""
        lines[#lines + 1] = T("%s%s — points confirmés (couverture partielle) : %s",
            T(tostring(group.name or "Continent indéterminé")), mapLabel, listNodes(group.points))
    end
    local last = data.lastFlight
    if last then
        lines[#lines + 1] = T("Dernier maître : %s | Point : %s | %s | %s",
            last.npc or T("nom indisponible"), last.origin or last.zone or T("indisponible"),
            last.continent or T("continent indéterminé"), addon.utc(last.timestamp))
        lines[#lines + 1] = T("Destinations accessibles depuis ce point : %s",
            last.destinations and listNodes(last.destinations) or T("données indisponibles pour cette ouverture"))
    end
    lines[#lines + 1] = T("Continent sans relevé : données indisponibles.")
end

function addon.appendPosition(lines)
    addon.section(lines, T("Position et pierre de foyer"))
    local zone = clean(read(GetZoneText)) or T("indisponible")
    local subzone = clean(read(GetSubZoneText))
    lines[#lines + 1] = T("Zone : %s", zone) .. (subzone and subzone ~= zone and " / " .. subzone or "")
    local mapID = currentMap()
    if public(mapID, "number") and mapID > 0 then
        local position = read(C_Map.GetPlayerMapPosition, mapID, "player")
        local x, y
        if position then x, y = read(position.GetXY, position) end
        addon.cite(mapID)
        lines[#lines + 1] = T("Carte : #%d", mapID)
        if public(x, "number") and public(y, "number") and x >= 0 and y >= 0
            and x <= 1 and y <= 1 and (x > 0 or y > 0) then
            local coords = ("%.2f %.2f"):format(100*x, 100*y):gsub(",", ".")
            lines[#lines + 1] = T("Coordonnées : %s | TomTom : /way #%d %s", coords, mapID, coords)
        else
            lines[#lines + 1] = T("Coordonnées indisponibles.")
        end
    else
        lines[#lines + 1] = T("Carte et coordonnées indisponibles.")
    end

    local bind = clean(read(GetBindLocation)) or T("indisponible")
    local cooldown = C_Container and C_Container.GetItemCooldown or GetItemCooldown
    local start, duration, enabled = read(cooldown, 6948)
    local now = read(GetTime)
    local remaining = T("indisponible")
    if public(start, "number") and public(duration, "number") and public(now, "number")
        and (enabled == 1 or enabled == true) then
        local seconds = math.max(0, math.ceil(start + duration - now))
        remaining = seconds == 0 and T("prête") or T("%d min %02d s", math.floor(seconds/60), seconds%60)
    end
    lines[#lines + 1] = T("Rappel : %s | Pierre de foyer : %s", bind, remaining)
end
