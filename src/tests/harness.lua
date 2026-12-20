-- =============================================================================
-- Shadsun Quest Export — tests/harness.lua
-- Auteur : Tarak Ben Abda – novembre 2026 · Created by Tarak Ben Abda
-- FR : Banc de tests commun (client simulé, API simulées, utilitaires), partagé
--      par run_tests.lua (régression 1.x) et run_engine_tests.lua (moteur 2.0).
-- EN : Shared test harness (simulated client, mocked APIs, helpers).
-- =============================================================================
return function(HERE, ADDON, M)
local passed, failed, results = 0, 0, {}
local function check(name, cond, detail)
    if cond then passed = passed + 1; results[#results + 1] = "  OK    " .. name
    else failed = failed + 1; results[#results + 1] = "  ÉCHEC " .. name .. (detail and (" — " .. tostring(detail)) or "") end
end
local function note(text) results[#results + 1] = "  INFO  " .. text end
local function block(title) results[#results + 1] = ""; results[#results + 1] = "[" .. title .. "]" end

local function readToc()
    local files, version = {}, nil
    for line in io.lines(ADDON .. "/ShadsunQuestExport.toc") do
        line = line:gsub("\r", "")
        version = version or line:match("^## Version:%s*(.-)%s*$")
        if line ~= "" and not line:match("^##") then files[#files + 1] = (line:gsub("\\", "/")) end
    end
    return files, version
end
local _, TOC_VERSION = readToc()

-- -----------------------------------------------------------------------------
-- Environnement simulé / simulated environment
-- -----------------------------------------------------------------------------
local maps = {
    [2548] = { name = "Rives Claires", mapType = 3 }, [1429] = { name = "Forêt d'Elwynn", mapType = 3 },
    [1453] = { name = "Hurlevent", mapType = 3 }, [1434] = { name = "Vallée de Strangleronce", mapType = 3 },
    [1463] = { name = "Royaumes de l'est", mapType = 2 },
}

local function installBase(opts)
    opts = opts or {}
    M.ResetEvents(); M.timers = {}; M.printed = {}; M.allFrames = {}; M.requested = 0
    M.unknownEvents = opts.unknownEvents
    for k in pairs(_G) do
        if type(k) == "string" and (k:match("^C_") or k:match("^Shadsun") or k:match("^Get") or k:match("^Unit")
            or k:match("^Num") or k:match("^Taxi") or k:match("^Is") or k:match("^BINDING_") or k == "Enum"
            or k == "NUM_BAG_SLOTS" or k == "LibQuestieDB" or k == "QuestDB" or k == "NpcDB" or k == "ObjectDB"
            or k == "ItemDB" or k == "TomTom" or k == "UiMapPoint" or k == "CreateVector2D") then
            _G[k] = nil
        end
    end
    _G.CreateFrame = M.CreateFrame
    _G.tinsert = table.insert
    _G.loadstring = loadstring
    _G.C_Timer = { After = function(_, fn) table.insert(M.timers, fn) end }
    M.sounds = 0
    _G.PlaySound = function() M.sounds = M.sounds + 1 end
    _G.SOUNDKIT = { MAP_PING = 3175 }
    M.combat, M.instance = false, false
    _G.IsInInstance = function() return M.instance, M.instance and "party" or "none" end
    _G.hooksecurefunc = function(a, b, c)
        if type(a) == "table" then
            local orig = a[b]
            a[b] = function(...) local r = { orig(...) }; c(...); return unpack(r) end
        else
            local orig = _G[a]
            _G[a] = function(...) local r = { orig(...) }; b(...); return unpack(r) end
        end
    end
    _G.bit = { band = function(x, y)
        local result, bitValue = 0, 1
        while x > 0 and y > 0 do
            if x % 2 == 1 and y % 2 == 1 then result = result + bitValue end
            x, y, bitValue = math.floor(x / 2), math.floor(y / 2), bitValue * 2
        end
        return result
    end }
    _G.date = os.date
    _G.time = function() return 1764400000 end
    M.now = 5000
    _G.GetTime = function() return M.now end
    _G.debugprofilestop = function() return os.clock() * 1000 end
    _G.UIParent = M.CreateFrame("Frame")
    _G.Minimap = M.CreateFrame("Frame"); Minimap:SetSize(140, 140)
    _G.UISpecialFrames = {}
    _G.GameTooltip = M.CreateFrame("GameTooltip")
    _G.SlashCmdList = {}
    _G.UNKNOWNOBJECT = "Inconnu"
    _G.ReloadUI = function() M.reloaded = true end
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) M.printed[#M.printed + 1] = t end }
    _G.GetCursorPosition = function() return 600, 500 end
    _G.UnitName = function(u) if u == "player" then return "Aurelia" end end
    _G.UnitLevel = function() return 39 end
    _G.GetRealmName = function() return opts.emptyRealm and "" or "Forever" end
    _G.GetNormalizedRealmName = function() return "ForeverEU" end
    _G.GetZoneText = function() return "Rives Claires" end
    M.locale = opts.locale or "frFR"
    _G.GetLocale = function() return M.locale end
    _G.GetBuildInfo = function() return "1.60.1", "70291", "Nov 2026", 16001 end
    _G.InCombatLockdown = function() return M.combat end
    _G.C_Map = { GetMapInfo = function(id) return maps[id] end, GetBestMapForUnit = function() return 2548 end }
    local meta = function(_, k) if k == "Version" then return TOC_VERSION end end
    if opts.noAddOns then _G.GetAddOnMetadata = meta else _G.C_AddOns = { GetAddOnMetadata = meta } end
end

local function load(sv)
    _G.ShadsunQuestExportCharacter = sv and sv.char or nil
    _G.ShadsunQuestExportTurnIns = sv and sv.turnIns or nil
    _G.ShadsunQuestExportSettings = sv and sv.settings or nil
    _G.ShadsunQuestExportLibrary = sv and sv.library or nil
    local ns = {}
    for _, f in ipairs((readToc())) do
        if f:match("%.lua$") then
            local chunk = assert(loadfile(ADDON .. "/" .. f))
            local ok, err = pcall(chunk, "ShadsunQuestExport", ns)
            if not ok then return nil, f .. " : " .. tostring(err) end
        end
    end
    return ns
end

local function boot(opts, sv)
    opts = opts or {}
    installBase(opts)
    if opts.extra then opts.extra() end
    local ns, err = load(sv)
    if not ns then return nil, err end
    M.FireEvent("ADDON_LOADED", "ShadsunQuestExport")
    M.FireEvent("PLAYER_LOGIN")
    M.RunTimers()
    return ns
end

local function exportText() return ShadsunQuestExportWindow and ShadsunQuestExportWindow.text or "" end
local function count(s, pat) local n = 0; for _ in s:gmatch(pat) do n = n + 1 end; return n end
local function has(s, plain) return (s or ""):find(plain, 1, true) ~= nil end
local function errors(ns) return ns and ns.diag and ns.diag.errors or 0 end
local function lastError(ns) return ns and ns.diag and ns.diag.recent[1] end

local function overflowingButtons()
    local bad = {}
    for _, w in ipairs(M.allFrames) do
        local fs = rawget(w, "__fontstring")
        if w.__type == "Button" and fs and fs.__text and w.__w > 0 then
            if w.__w < fs:GetStringWidth() + 16 and not rawget(fs, "__w") then
                bad[#bad + 1] = ("« %s » (%d px pour %d px)"):format(fs.__text, w.__w, fs:GetStringWidth())
            end
        end
    end
    return bad
end
local function findButton(text)
    for _, w in ipairs(M.allFrames) do
        local fs = rawget(w, "__fontstring")
        if w.__type == "Button" and fs and fs.__text == text then return w end
    end
end

-- API réalistes / realistic APIs ---------------------------------------------------
local function richAPI(o)
    o = o or {}
    _G.UnitClass = function() return "Paladin", "PALADIN" end
    _G.UnitFactionGroup = function() return "Alliance" end
    _G.C_QuestLog = {
        GetNumQuestLogEntries = function() return 4, 3 end,
        GetInfo = function(i)
            return ({ { isHeader = true, title = "Rives Claires" },
                { title = "Démons d’eau douce", questID = 94614 },
                { title = "Les loups  d'Elwynn", questID = 33 },
                { title = "Livraison", questID = 60 } })[i]
        end,
        GetQuestObjectives = function(id)
            if id == 94614 then return { { text = "Guerrier aileron-fangeux : 0/8 |4personnage tué:personnages tués;", numFulfilled = 0, numRequired = 8, finished = false } } end
            if id == 33 then return { { text = "Loup tué : 4/10", numFulfilled = 4, numRequired = 10, finished = false } } end
            return {}
        end,
        IsComplete = function(id) return id == 60 or (M.completeQuests and M.completeQuests[id]) or false end,
        IsQuestFlaggedCompleted = function(id) return (M.flagged and M.flagged[id]) or false end,
        GetLogIndexForQuestID = function(id) local log = { [94614] = 2, [33] = 3, [60] = 4 }; return log[id] end,
        IsFailed = function() return false end,
        GetAllCompletedQuestIDs = function()
            local t = {}; for i = 1, (o.completed or 50) do t[i] = i * 3 end; return t
        end,
        GetTitleForQuestID = function(id) if id % 2 == 0 then return "Quête " .. id end end,
        RequestLoadQuestByID = function() M.requested = M.requested + 1 end,
    }
    _G.Enum = { BagIndex = { Keyring = -2 } }
    _G.NUM_BAG_SLOTS = 4
    _G.C_Container = {
        GetContainerNumSlots = function(bag) if bag == -1 then return 24 elseif bag == -2 then return 4 elseif bag == 0 then return 16 end return 0 end,
        GetContainerNumFreeSlots = function() return 10 end,
        GetBagName = function(bag) return o.bagNames and o.bagNames[bag] end,
        GetContainerItemInfo = function(_, slot) if slot == 1 then return { itemID = 6948, stackCount = 1, hyperlink = "|cffffffff|Hitem:6948::::|h[Pierre de foyer]|h|r" } end end,
        GetItemCooldown = function() return 0, 0, 1 end,
    }
    _G.GetProfessions = function() return 1, 2, nil, 3, 4, nil end
    _G.GetProfessionInfo = function(i)
        local p = { { "Minage", 185, 225, 186 }, { "Herboristerie", 255, 300, 182 }, { "Pêche", 225, 225, 356 }, { "Cuisine", 225, 225, 185 } }
        local r = p[i]
        return r[1], nil, r[2], r[3], nil, nil, r[4]
    end
    _G.GetCritChance = function() return 8.6951999664307 end
    _G.GetInventoryItemID = function(_, slot) if slot == 16 then return 271766 end end
    _G.GetInventoryItemLink = function(_, slot) if slot == 16 then return "|Hitem:271766|h[Marteau de soulèvement]|h" end end
    _G.C_TooltipInfo = { GetInventoryItem = function() return { lines = {
        { leftText = "Marteau de soulèvement" },
        { leftText = "40\194\160-\194\16051 Dégâts", rightText = "Vitesse 3,30" },
        { leftText = "(27,7 dégâts par seconde)" } } } end }
end

-- QuestieDB simulé (API publique documentée) / mocked QuestieDB ---------------------
local function questieAPI()
    _G.LibQuestieDB = {
        readMode = "baked",
        Enum = { npcFlags = { FLIGHT_MASTER = 8192 } },
        Support = { Get = function(name)
            if name == "ZoneDB" then return { private = {
                areaIdToUiMapId = "return {[16591] = 2548, [12] = 1429}",
                areaIdToUiMapIdOverride = "return {[0] = 0}",
            } } end
        end },
        ModeIndicator = { GetStatus = function() return { mode = "baked" } end },
    }
    _G.C_AddOns.GetAddOnMetadata = function(name, key)
        if key == "Version" then return name == "QuestieDB" and "1.1.7" or TOC_VERSION end
    end
    local quests = {
        [94614] = { level = 38, required = 36, startedBy = { { 258317 } }, finishedBy = { { 258317 } }, objectives = { { { 258574 }, { 258573 } } } },
        [33] = { level = 7, required = 5, startedBy = { { 197 } }, finishedBy = { { 197 } }, objectives = { nil, nil, { { 750 } } } },
    }
    _G.QuestDB = {
        Exists = function(id) return quests[id] ~= nil end,
        questLevel = function(id) return quests[id] and quests[id].level or 0 end,
        requiredLevel = function(id) return quests[id] and quests[id].required or 0 end,
        startedBy = function(id) return quests[id] and quests[id].startedBy or {} end,
        finishedBy = function(id) return quests[id] and quests[id].finishedBy or {} end,
        objectives = function(id) return quests[id] and quests[id].objectives or {} end,
    }
    local npcs = {
        [258317] = { name = "Benjy Wheeler", spawns = { [16591] = { { 55, 72.8 } } } },
        [258574] = { name = "Oracle aileron-fangeux", spawns = { [16591] = { { 50, 70 }, { 52, 72 }, { 54, 74 } } } },
        [258573] = { name = "Guerrier aileron-fangeux", spawns = { [16591] = { { 49, 69 } } } },
        [197] = { name = "Maréchal McBride", spawns = { [12] = { { 47.6, 41.6 } } } },
        [299] = { name = "Jeune loup", spawns = { [12] = { { 40, 50 }, { 42, 52 } } } },
        [3001] = { name = "Gretchen Maibaie", spawns = { [16591] = { { 60, 40 } } }, flags = 8192 + 2, friendly = "A" },
        [3002] = { name = "Maître de vol lointain", spawns = { [16591] = { { 10, 90 } } }, flags = 8192, friendly = "AH" },
        [3003] = { name = "Maître de vol de la Horde", spawns = { [16591] = { { 12, 12 } } }, flags = 8192, friendly = "H" },
    }
    _G.NpcDB = {
        spawns = function(id) return npcs[id] and npcs[id].spawns end,
        name = function(id) return npcs[id] and npcs[id].name end,
        npcFlags = function(id) return npcs[id] and npcs[id].flags or 0 end,
        friendlyToFaction = function(id) return npcs[id] and npcs[id].friendly end,
        GetAllIds = function() local t = {}; for id in pairs(npcs) do t[#t + 1] = id end; table.sort(t); return t end,
    }
    _G.ObjectDB = { spawns = function() end, name = function() end }
    _G.ItemDB = {
        name = function(id) if id == 750 then return "Fourrure de loup" end end,
        npcDrops = function(id) if id == 750 then return { 299 } end end,
        objectDrops = function() end,
    }
end

-- TomTom simulé / mocked TomTom
local function tomtomAPI()
    M.tomtom = { added = {}, removed = 0, arrow = nil, active = 0 }
    _G.TomTom = {
        AddWaypoint = function(_, mapID, x, y, opts)
            local uid = { mapID = mapID, x = x, y = y, title = opts and opts.title }
            table.insert(M.tomtom.added, uid)
            M.tomtom.active = M.tomtom.active + 1
            return uid
        end,
        RemoveWaypoint = function(_, uid)
            M.tomtom.removed = M.tomtom.removed + 1; M.tomtom.active = M.tomtom.active - 1
            if type(uid) == "table" then uid.gone = true end
            if M.tomtom.arrow == uid then M.tomtom.arrow = nil end
        end,
        IsValidWaypoint = function(_, uid) return type(uid) == "table" and not uid.gone end,
        SetCrazyArrow = function(_, uid) M.tomtom.arrow = uid end,
        AddWaypointOther = true,
    }
end

-- Position du joueur simulée en coordonnées de carte (0–1) ; 1 unité = 1000 m.
-- Simulated player position (0–1); 1 unit = 1000 yards.
local function movementAPI()
    M.player = { mapID = 2548, x = 0.10, y = 0.10 }
    local function vector(x, y) return { GetXY = function() return x, y end } end
    _G.CreateVector2D = vector
    _G.C_Map.GetPlayerMapPosition = function(mapID) if mapID == M.player.mapID then return vector(M.player.x, M.player.y) end end
    _G.C_Map.GetBestMapForUnit = function() return M.player.mapID end
    _G.C_Map.GetWorldPosFromMapPos = function(_, v) local x, y = v.GetXY(); return 0, vector(x * 1000, y * 1000) end
end

local nativeAPI = function()
    M.native = {}
    _G.UiMapPoint = { CreateFromCoordinates = function(mapID, x, y) return { mapID = mapID, x = x, y = y } end }
    _G.C_Map.SetUserWaypoint = function(point) M.native.point = point end
    _G.C_Map.ClearUserWaypoint = function() M.native.cleared = (M.native.cleared or 0) + 1 end
    _G.C_Map.CanSetUserWaypointOnMap = function() return true end
    _G.C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) M.native.tracked = v end }
end

local function tick() for _ = 1, 2 do ShadsunQuestExport_RouteNext = ShadsunQuestExport_RouteNext end; M.routeTick() end

local function summary()
    print("")
    for _, r in ipairs(results) do print(r) end
    print("")
    print(("Résultat : %d réussis, %d échoués (client simulé, à confirmer en jeu)"):format(passed, failed))
    return failed
end
return {check = check, note = note, block = block, readToc = readToc, TOC_VERSION = TOC_VERSION, maps = maps,
    installBase = installBase, load = load, boot = boot, exportText = exportText, count = count, has = has,
    errors = errors, lastError = lastError, overflowingButtons = overflowingButtons, findButton = findButton,
    richAPI = richAPI, questieAPI = questieAPI, tomtomAPI = tomtomAPI, movementAPI = movementAPI,
    nativeAPI = nativeAPI, tick = tick, summary = summary}
end
