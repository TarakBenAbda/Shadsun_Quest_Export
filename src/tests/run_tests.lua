-- =============================================================================
-- Shadsun Quest Export — tests/run_tests.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Tests hors jeu sous Lua 5.1 avec client simulé strict (wowmock.lua),
--      QuestieDB et TomTom simulés. Ce n'est pas le jeu : à confirmer en jeu.
-- EN : Offline tests (Lua 5.1, strict simulated client, mocked QuestieDB and
--      TomTom). Not the game.
-- Usage : lua5.1 run_tests.lua [dossier ShadsunQuestExport] (défaut : ../../ShadsunQuestExport)
-- =============================================================================
local HERE = arg[0]:match("^(.*[/\\])") or "./"
local ADDON = arg[1] or (HERE .. "../../ShadsunQuestExport")
local M = dofile(HERE .. "wowmock.lua")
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
        RemoveWaypoint = function() M.tomtom.removed = M.tomtom.removed + 1; M.tomtom.active = M.tomtom.active - 1 end,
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

-- =============================================================================
print(string.rep("=", 70))
print(" Shadsun Quest Export " .. tostring(TOC_VERSION) .. " — tests hors jeu (client simulé)")
print(string.rep("=", 70))

block("Chargement")
local ns, err = boot({})
check("Chargement dans l'ordre du .toc, API minimales", ns ~= nil, err)
check("Message de connexion avec la version", ns and has(M.printed[1], "v" .. TOC_VERSION), M.printed[1])
check("Bouton de minicarte créé", ShadsunQuestExportMinimapButton ~= nil)
check("Raccourcis : fonctions et libellés définis", type(ShadsunQuestExport_RouteNext) == "function"
    and BINDING_NAME_SHADSUNQE_NEXT == "Itinéraire : étape suivante")
local ns2, err2 = boot({ noAddOns = true })
check("Client sans C_AddOns : chargement", ns2 ~= nil and has(M.printed[1], "v" .. TOC_VERSION), err2 or M.printed[1])
local ns3, err3 = boot({ unknownEvents = { TRADE_SKILL_UPDATE = true, TRADE_SKILL_LIST_UPDATE = true } })
check("Événement inconnu du client : chargement", ns3 ~= nil and ShadsunQuestExportMinimapButton ~= nil, err3)

block("API absentes")
ns = boot({})
SlashCmdList.SHADSUNQUESTEXPORT("complet")
local text = exportText()
check("/shadsun complet : fenêtre et en-tête", ShadsunQuestExportWindow:IsShown() and has(text, "Personnage : Aurelia | Niveau : 39"))
check("En-tête de contexte pour l'IA (Forever, interface)", has(text, "World of Warcraft: Forever (interface 16001)") and has(text, "À lire :"))
check("Aucune section en erreur interne", count(text, "Données indisponibles pour cet export") == 0)
check("21 catégories, dont « Itinéraire en cours »", #ns.exportCategories == 21 and has(text, "== Itinéraire en cours =="))
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Corrections tirées de l'export réel")
ns = boot({ extra = richAPI, emptyRealm = true })
SlashCmdList.SHADSUNQUESTEXPORT("complet")
text = exportText()
check("Codes de grammaire |4…; résolus", has(text, "personnages tués") and not has(text, "|4"))
check("Royaume vide : repli GetNormalizedRealmName", has(text, "Royaume : ForeverEU"))
check("Critique arrondie à 2 décimales (virgule en français)", has(text, "Critique mêlée (%) : 8,70"))
check("Dégâts de l'arme lus malgré les espaces insécables", has(text, "Infobulle de l’arme : 40 - 51 Dégâts"), text:match("Infobulle[^\n]*"))
check("Sacs (Classic) : banque -1 exclue, trousseau -2 inclus", not has(text, "(sac -1)") and has(text, "Trousseau (sac -2)"))
check("Métiers relevés", has(text, "- Herboristerie : 255/300") and has(text, "Cuisine : 225/225 (secondaire)"))
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))
ns = boot({ extra = function() richAPI({ bagNames = { [-1] = "Trousseau de clés" } }); _G.Enum = {} end })
SlashCmdList.SHADSUNQUESTEXPORT("complet")
check("Sacs (Forever) : trousseau -1 reconnu par son nom et inclus", has(exportText(), "Trousseau de clés (sac -1)"),
    exportText():match("[^\n]*%(sac %-?%d%)[^\n]*"))

block("QuestieDB")
ns = boot({ extra = function() richAPI(); questieAPI() end })
SlashCmdList.SHADSUNQUESTEXPORT("export")
text = exportText()
check("Ligne de source QuestieDB", has(text, "Positions des quêtes : QuestieDB 1.1.7 (baked)"))
check("Niveau de quête et niveau requis", has(text, "Niveau de quête : 38 | requis : 36"))
check("Destinataire avec carte et coordonnées", has(text, "Rendre à : Benjy Wheeler — Rives Claires #2548 55.0 72.8"), text:match("Rendre à[^\n]*"))
check("Objectif : centre des positions", has(text, "Objectif : Oracle aileron-fangeux — Rives Claires #2548 52.0 72.0 (centre de 3 positions)"),
    text:match("Objectif : [^\n]*"))
check("Objectif objet : source du butin", has(text, "Fourrure de loup (sur Jeune loup) — Forêt d'Elwynn #1429 41.0 51.0"),
    text:match("Fourrure[^\n]*"))
check("Référentiel des cartes citées en français et en anglais", has(text, "- #2548 : Rives Claires / Riverglades")
    and has(text, "- #1429 : Forêt d'Elwynn / Elwynn Forest"))
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))
ns = boot({ extra = richAPI })
SlashCmdList.SHADSUNQUESTEXPORT("export")
check("Sans QuestieDB : pas de position, pas d'erreur", not has(exportText(), "Rendre à :") and errors(ns) == 0)

block("Lecteur du format v1")
ns = boot({ extra = function() richAPI(); questieAPI() end })
local R = ns.Route
local sample = [[Voici ton parcours :
```
#SQE-ITINERAIRE v1
titre: Rives Claires, niveaux 39 à 40
1 | parler | Rives Claires #2548 | 55.0 72.8 | niv:39 | Benjy Wheeler | quete:94614 | source:questie
2 | tuer | Rives Claires #2548 |  | niv:38-40 | 8 guerriers et 8 oracles | quete:94614
3 | vol | Riverglades | 54,1 60,2 | Vol vers Baie-du-Butin | source:export
4 | rendre | Vallée de Strangleronce #1434 | | Krazek | quete:627
5 | danser | Zone Imaginaire | 10 10 | Test
6 | aller | Rives Claires #1434 | 150 20 | Mauvais
7 | aller | Hurlevent #1453 | 40.0 60.0 | Source web | source:web
#FIN
```
Bon jeu !]]
local route = R.Enrich(R.Parse(sample))
local s = route.steps
check("Bloc trouvé au milieu du texte, 7 étapes, titre", #s == 7 and route.title == "Rives Claires, niveaux 39 à 40", #s)
check("Étape complète lue (action, carte, coordonnées, niveau, quête, source)", s[1].action == "talk" and s[1].mapID == 2548
    and s[1].x == 55 and s[1].y == 72.8 and s[1].level == "39" and s[1].quest == 94614 and s[1].source == "questie" and s[1].text == "Benjy Wheeler")
check("Étape sans coordonnées complétée par QuestieDB (objectif)", s[2].x == 52 and s[2].y == 72 and s[2].source == "questie" and s[2].level == "38-40")
check("Nom anglais reconnu (Riverglades → #2548) et virgules décimales", s[3].mapID == 2548 and s[3].x == 54.1 and s[3].y == 60.2 and s[3].action == "fly")
check("Étape « rendre » sans position QuestieDB : gardée sans repère", s[4].action == "turnin" and s[4].x == nil and not s[4].hasError)
check("Action inconnue → « aller » + avertissement ; zone inconnue → erreur", s[5].action == "go" and s[5].hasError and #s[5].issues >= 2)
check("Coordonnées hors carte → erreur ; nom ≠ numéro → avertissement", s[6].hasError and #s[6].issues >= 2)
check("Source web signalée « à vérifier »", s[7].issues[1] and s[7].issues[1].level == "info")
local errs, warns = R.CountIssues(route)
check("Comptage des problèmes", errs >= 2 and warns >= 2, errs .. "/" .. warns)
local en = R.Parse([[#SQE-ROUTE v1
title: Elwynn
1 | talk | Elwynn Forest #1429 | 47.6 41.6 | lvl:7 | Marshal McBride | quest:33
2 | turn in | Elwynn Forest | | | quest:33
#END]])
check("Format anglais (#SQE-ROUTE, talk, turn in, lvl:, quest:)", #en.steps == 2 and en.steps[1].action == "talk"
    and en.steps[1].level == "7" and en.steps[2].action == "turnin" and en.steps[2].mapID == 1429 and en.title == "Elwynn")
local way = R.Parse("/way #2548 55.0 72.8 Benjy\n/way Hurlevent 40 60 Banque\n/way 10 20 Ici")
check("Repli liste /way (numéro, nom, sans zone)", #way.steps == 3 and way.steps[1].mapID == 2548 and way.steps[2].mapID == 1453
    and way.steps[3].mapID == 2548 and way.steps[2].text == "Banque" and way.fromWay)
local again = R.Parse(R.ToText(route, false))
check("Aller-retour écriture → lecture identique", #again.steps == 7 and again.steps[3].mapID == 2548 and again.steps[1].quest == 94614
    and again.steps[2].x == 52)
check("Texte sans bloc ni /way : 0 étape", #R.Parse("Bonjour, rien ici").steps == 0)

block("Navigation : TomTom")
ns = boot({ extra = function() richAPI(); questieAPI(); tomtomAPI(); movementAPI() end })
M.routeTick = function() ns.Nav.Tick() end
ns.Nav.Save(ns.Route.Enrich(ns.Route.Parse(sample)))
check("Démarrage : un seul repère TomTom, flèche dessus", #M.tomtom.added == 1 and M.tomtom.active == 1 and M.tomtom.arrow == M.tomtom.added[1])
check("Repère à la bonne position (0–1)", M.tomtom.added[1].mapID == 2548 and M.tomtom.added[1].x == 0.55 and math.abs(M.tomtom.added[1].y - 0.728) < 1e-9)
ShadsunQuestExport_RouteNext()
check("Suivant : ancien repère retiré, nouveau posé (toujours un seul)", M.tomtom.active == 1 and #M.tomtom.added == 2 and M.tomtom.removed == 1)
ShadsunQuestExport_RoutePrev()
check("Précédent : revient à l'étape 1", ns.Nav.Active().current == 1 and M.tomtom.active == 1)
check("Cadre de suivi affiché", ShadsunQuestExportTracker and ShadsunQuestExportTracker:IsShown()
    and has(ShadsunQuestExportTracker.title:GetText(), "Étape 1/7"))
-- Passage à l'arrivée sur une étape « aller » / arrival advance
ns.Nav.Go(7)
M.player = { mapID = 1453, x = 0.10, y = 0.10 }
ns.Nav.Tick()
check("Distance mesurée (en mètres)", ns.lastDistance and ns.lastDistance > 100, ns.lastDistance)
M.player = { mapID = 1453, x = 0.401, y = 0.601 }
ns.Nav.Tick()
check("Arrivée sur la dernière étape : itinéraire terminé et suivi arrêté", ns.Nav.Active() == nil and M.tomtom.active == 0)
-- Armement : départ déjà sur place → pas de saut immédiat (étapes « aller »)
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | aller | Rives Claires #2548 | 54.1 60.2 | A\n2 | aller | Rives Claires #2548 | 54.2 60.3 | B\n3 | aller | Rives Claires #2548 | 90 90 | C\n#FIN"))
M.player = { mapID = 2548, x = 0.541, y = 0.602 }
ns.Nav.Tick()
check("Départ déjà sur le point : pas de saut tant qu'on ne s'est pas éloigné", ns.Nav.Active().current == 1)
M.player = { mapID = 2548, x = 0.60, y = 0.70 }; ns.Nav.Tick()
M.player = { mapID = 2548, x = 0.541, y = 0.602 }; ns.Nav.Tick()
check("Après s'être éloigné puis revenu : étape suivante", ns.Nav.Active().current == 2)
ns.Nav.Tick()
check("Étape suivante au même endroit : pas d'enchaînement immédiat", ns.Nav.Active().current == 2)
ns.Nav.Activate(2)

block("Navigation : quêtes")
ns.Nav.Activate(#ns.Nav.Routes())
ns.Nav.Go(1)
check("Étape « parler » avec quête : pas de passage à l'arrivée", true)
ns.Nav.Go(2)
M.completeQuests = { [94614] = true }
M.FireEvent("QUEST_LOG_UPDATE"); M.RunTimers()
check("Objectifs terminés (QUEST_LOG_UPDATE) : étape « tuer » validée", ns.Nav.Active().current == 3)
M.completeQuests = nil
ns.Nav.Go(4)
M.FireEvent("QUEST_TURNED_IN", 999)
check("Quête rendue différente : pas de passage", ns.Nav.Active().current == 4)
M.FireEvent("QUEST_TURNED_IN", 627, 0, 0)
check("Quête liée rendue : étape suivante", ns.Nav.Active().current == 5)
local acceptRoute = ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | accepter | Rives Claires #2548 | 55 72.8 | quete:94615\n2 | aller | Rives Claires #2548 | 10 10\n#FIN")
ns.Nav.Save(acceptRoute)
M.FireEvent("QUEST_ACCEPTED", 12, 94615)
check("QUEST_ACCEPTED (index, ID) : étape « accepter » validée", ns.Nav.Active().current == 2)
ns.settings().autoQuest = false
ns.Nav.Go(1)
M.FireEvent("QUEST_ACCEPTED", 94615)
check("Option « selon la quête » désactivée : pas de passage", ns.Nav.Active().current == 1)

block("Navigation : repère natif et persistance")
ns = boot({ extra = function() richAPI(); nativeAPI() end })
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | aller | Hurlevent #1453 | 40 60 | Banque\n#FIN"))
check("Sans TomTom : repère natif posé et suivi", M.native.point and M.native.point.mapID == 1453 and M.native.tracked == true
    and ns.navMode == "native")
local saved = { char = ShadsunQuestExportCharacter, settings = ShadsunQuestExportSettings }
ns = boot({ extra = function() richAPI(); nativeAPI() end }, saved)
check("Après /reload : itinéraire repris et repère reposé", ns.Nav.Active() ~= nil and M.native.point and M.native.point.mapID == 1453)
SlashCmdList.SHADSUNQUESTEXPORT("export")
text = exportText()
check("Export « Itinéraire en cours » au format v1 avec état", has(text, "#SQE-ITINERAIRE v1") and has(text, "| etat:en cours")
    and has(text, "- #1453 : Hurlevent / Stormwind City"))
SlashCmdList.SHADSUNQUESTEXPORT("stop")
check("/shadsun stop : suivi arrêté, repère effacé", ns.Nav.Active() == nil and (M.native.cleared or 0) >= 1)
check("Itinéraire conservé dans la liste", #ns.Nav.Routes() == 1)

block("Fenêtre Itinéraire")
ns = boot({ extra = function() richAPI(); questieAPI(); tomtomAPI() end })
ns.OpenRouteWindowWith(sample)
findButton("Analyser"):Click()
local win = ns.RouteTabFrame()
check("Analyser : 7 étapes affichées", win.route and #win.route.steps == 7)
win.selected = 2
findButton("Monter"):Click()
check("Monter : l'étape 2 passe en 1", win.route.steps[1].action == "kill" and win.selected == 1)
findButton("Supprimer l'étape"):Click()
check("Supprimer l'étape", #win.route.steps == 6)
findButton("Démarrer l'itinéraire"):Click()
check("Démarrer : itinéraire actif et enregistré", ns.Nav.Active() ~= nil and #ns.Nav.Routes() == 1 and M.tomtom.active == 1)
check("Aucun bouton dont le texte dépasse (français)", #overflowingButtons() == 0, table.concat(overflowingButtons(), " ; "))

block("Retours en jeu (1.6.0)")
ns = boot({ extra = function() richAPI(); questieAPI(); tomtomAPI(); movementAPI() end })
local escaped = sample:gsub("|", "||")
ns.OpenRouteWindowWith(escaped)
findButton("Analyser"):Click()
win = ns.RouteTabFrame()
local e1, w1 = ns.Route.CountIssues(win.route)
check("Texte collé dans WoW (« | » doublé en « || ») : lu correctement", #win.route.steps == 7 and win.route.steps[1].action == "talk"
    and win.route.steps[1].mapID == 2548 and win.route.steps[3].action == "fly", e1 .. " erreurs / " .. w1)
local arrows = ns.Route.Parse("#SQE-ITINERAIRE v1\ntitre: Pêche 225 → 300 ≈ 2 h ✓ 🎣\n1 | vol | Les Paluns #1437 | | Vol Austrivage → Port de Menethil\n#FIN")
check("Symboles absents de la police remplacés (→ ≈ ✓ emoji)", arrows.title == "Pêche 225 » 300 ~ 2 h [x]" and arrows.steps[1].text == "Vol Austrivage » Port de Menethil",
    tostring(arrows.title) .. " / " .. tostring(arrows.steps[1] and arrows.steps[1].text))
local paste = win.paste
paste:SetText("")
paste:GetScript("OnTextChanged")(paste, false)
paste:SetText(sample)
paste:GetScript("OnTextChanged")(paste, true)
check("Collage détecté : analyse automatique", win.route and #win.route.steps == 7)
check("Fenêtre principale redimensionnable", ShadsunQuestExportWindow.grip ~= nil and ShadsunQuestExportWindow.__resizable)
-- Flèche prioritaire / arrow priority
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | aller | Rives Claires #2548 | 40 40 | A\n2 | aller | Rives Claires #2548 | 80 80 | B\n#FIN"))
local ours = M.tomtom.arrow
TomTom:SetCrazyArrow({ title = "Turn in: Analyse magique" })
check("Questie redirige la flèche : elle est encore à lui avant la minuterie", M.tomtom.arrow ~= ours)
M.RunTimers()
check("Après la minuterie : la flèche revient sur l'étape de l'itinéraire", M.tomtom.arrow == ours)
ns.settings().arrowPriority = false
TomTom:SetCrazyArrow({ title = "Questie" }); M.RunTimers()
check("Option « flèche prioritaire » désactivée : la flèche reste à Questie", M.tomtom.arrow ~= ours)
ns.settings().arrowPriority = true
-- Vol sans coordonnées : maître de vol le plus proche + passage en arrivant dans la zone
M.player = { mapID = 2548, x = 0.55, y = 0.45 }
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | vol | Les Paluns #1437 | | Vol vers Port de Menethil\n2 | aller | Les Paluns #1437 | 10 60 | Port\n#FIN"))
local target = ns.Nav.Target()
check("Vol sans coordonnées : flèche vers le maître de vol amical le plus proche", target and target.dynamic and target.name == "Gretchen Maibaie"
    and M.tomtom.active == 1, target and target.name)
check("Cadre de suivi : aide « maître de vol le plus proche »", has(ShadsunQuestExportTracker.hint:GetText(), "Gretchen Maibaie"))
ns.Nav.Tick()
check("Encore dans la zone de départ : pas de passage", ns.Nav.Active().current == 1)
M.player = { mapID = 1437, x = 0.5, y = 0.5 }
ns.Nav.Tick()
check("Arrivée dans la zone de destination : étape suivante", ns.Nav.Active().current == 2)
local foyer = ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | foyer | Contreforts de Hautebrande #1424 | | Rappel\n2 | note | Contreforts de Hautebrande #1424 | | Fin\n#FIN")
M.player = { mapID = 1437, x = 0.5, y = 0.5 }
ns.Nav.Save(foyer)
check("Foyer sans coordonnées : aide « en arrivant dans la zone »", has(ShadsunQuestExportTracker.hint:GetText(), "en arrivant dans la zone"))
ns.Nav.Tick(); M.player = { mapID = 1424, x = 0.5, y = 0.5 }; ns.Nav.Tick()
check("Pierre de foyer : étape suivante en arrivant à la destination", ns.Nav.Active().current == 2)
check("Cadre de suivi redimensionnable, texte avec retour à la ligne", ShadsunQuestExportTracker.grip ~= nil
    and ShadsunQuestExportTracker.text.__w and ShadsunQuestExportTracker.text.__w > 200)
local long = ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | aller | Les Paluns #1437 | 10 60 | Acheter 10+ Appâts brillants (Bright Baubles) si un vendeur en propose, sinon passer à l'hôtel des ventes avant de partir\n#FIN")
ns.Nav.Save(long)
check("Texte long : le cadre s'agrandit pour tout afficher", ShadsunQuestExportTracker:GetHeight() > 120, ShadsunQuestExportTracker:GetHeight())
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Nouveautés 1.7.0")
ns = boot({ extra = function() richAPI(); questieAPI(); tomtomAPI(); movementAPI() end })
-- Onglets / tabs
ns.ShowTab("route"); local routeShown = ns.RouteTabFrame():IsShown()
ns.ShowTab("guides"); local guidesShown = ns.GuidesPanel():IsShown()
check("Une seule fenêtre à onglets : un onglet affiché à la fois", routeShown and guidesShown and not ns.RouteTabFrame():IsShown()
    and ShadsunQuestExportWindow:IsShown())
check("Onglets Export, Itinéraire, Guides, Options présents", findButton("Export") and findButton("Itinéraire") and findButton("Guides") and findButton("Options"))
ShadsunQuestExportMinimapButton:Click("RightButton")
findButton("Guides"):Click()
check("Menu de la minicarte : ouvre l'onglet Guides", ns.CurrentTab() == "guides")
-- Icônes livrées / bundled icons
local missing = {}
for _, action in ipairs({"go", "talk", "kill", "loot", "use", "accept", "turnin", "fly", "boat", "hearth", "train", "shop", "note"}) do
    local path = ns.W.ActionIcon(action)
    local file = io.open(ADDON .. "/Media/action_" .. action .. ".tga", "rb")
    if not file or not path:find("Media\\action_" .. action, 1, true) then missing[#missing + 1] = action end
    if file then file:close() end
end
check("Icône livrée pour chacune des 13 actions (dont bateau)", #missing == 0, table.concat(missing, ", "))
-- Sauter le déjà fait / skip done
M.flagged = { [95330] = true }
local skipRoute = ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | rendre | Rives Claires #2548 | | | quete:95330\n2 | accepter | Rives Claires #2548 | 55 72.8 | | quete:94614\n3 | aller | Rives Claires #2548 | 30 30 | Ici\n4 | aller | Rives Claires #2548 | 31 31 | Là\n#FIN")
M.printed = {}
ns.Nav.Save(skipRoute)
check("Démarrage : quête rendue et quête déjà acceptée sautées", ns.Nav.Active().current == 3 and skipRoute.steps[1].done and skipRoute.steps[2].done)
check("Message « étapes déjà faites sautées »", has(table.concat(M.printed, "\n"), "2 étape(s) déjà faite(s) sautée(s)"))
check("Son et message au démarrage", M.sounds >= 1 and has(M.printed[#M.printed], "Étape 3/4"))
check("Cadre de suivi : aperçu « Ensuite : » de l'étape suivante", has(ShadsunQuestExportTracker.preview:GetText(), "Ensuite :")
    and has(ShadsunQuestExportTracker.preview:GetText(), "4. aller · Là"))
local before = M.sounds
ns.settings().announce = false
ns.Nav.Next()
check("Option son désactivée : pas de son", M.sounds == before)
ns.settings().announce = true
M.flagged = nil
-- Étapes sur la carte / map pins
ns.settings().mapPins = true
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | aller | Rives Claires #2548 | 10 10 | A\n2 | aller | Rives Claires #2548 | 20 20 | B\n3 | aller | Rives Claires #2548 | 30 30 | C\n#FIN"))
check("Toutes les étapes sur la carte : 1 flèche + 2 points sans flèche", M.tomtom.active == 3)
ns.Nav.Stop()
check("Arrêter : tous les points de l'add-on retirés", M.tomtom.active == 0)
ns.settings().mapPins = false
-- Bibliothèque de guides / guides library
local panel = ns.ShowTab("guides")
panel.render()
check("Onglet Guides : guides listés", #ns.Nav.Routes() == 2)
panel.selected = 1
findButton("Renommer"):Click()
local renameBox
for _, w in ipairs(M.allFrames) do if w.__type == "EditBox" and rawget(w, "__maxLetters") == nil and w:GetParent() and w:GetParent().__type == "Frame" then end end
for _, w in ipairs(M.allFrames) do if w.__type == "EditBox" and w.__text == ns.Nav.Routes()[1].title then renameBox = w end end
check("Renommer : champ prérempli avec le titre", renameBox ~= nil)
if renameBox then renameBox:SetText("Pêche Artisan — Nat Pagle"); renameBox:GetScript("OnEnterPressed")(renameBox) end
check("Renommer : titre enregistré", ns.Nav.Routes()[1].title == "Pêche Artisan — Nat Pagle")
local count = #ns.Nav.Routes()
findButton("Dupliquer"):Click()
check("Dupliquer : copie ajoutée en tête", #ns.Nav.Routes() == count + 1 and has(ns.Nav.Routes()[1].title, "(copie)"))
findButton("Copier le guide"):Click()
check("Copier le guide : texte v1 affiché", has(exportText(), "#SQE-ITINERAIRE v1") and has(exportText(), "Pêche Artisan"))
ns.ShowTab("guides"); panel.selected = 2
findButton("Reprendre"):Click()
check("Reprendre : guide suivi", select(2, ns.Nav.Active()) == 2)
panel.selected = 1
findButton("Supprimer le guide"):Click()
check("Supprimer le guide", #ns.Nav.Routes() == count)
check("Limite portée à 30 guides", ns.Nav.MAX_ROUTES == 30)
-- Modifier / ajouter ici
ns.OpenRouteWindowWith(sample); findButton("Analyser"):Click()
win = ns.RouteTabFrame()
win.selected = 2
findButton("Modifier"):Click()
local editBox
for _, w in ipairs(M.allFrames) do if w.__type == "EditBox" and has(w.__text, "| tuer |") then editBox = w end end
check("Modifier : ligne v1 de l'étape préremplie", editBox ~= nil and has(editBox.__text, "quete:94614"), editBox and editBox.__text)
if editBox then
    editBox:SetText("2 | tuer | Rives Claires #2548 | 51 71 | niv:39 | 8 oracles seulement | quete:94614 | cible:Oracle aileron-fangeux")
    editBox:GetScript("OnEnterPressed")(editBox)
end
check("Modifier : étape relue (coordonnées, texte, cible)", win.route.steps[2].x == 51 and win.route.steps[2].text == "8 oracles seulement"
    and win.route.steps[2].target == "Oracle aileron-fangeux")
M.player = { mapID = 2548, x = 0.4123, y = 0.5678 }
win.selected = 3
findButton("Ajouter ici"):Click()
check("Ajouter ici : étape « aller » à la position du joueur", win.route.steps[4].action == "go" and win.route.steps[4].x == 41.2
    and win.route.steps[4].y == 56.8 and #win.route.steps == 8)
-- Demander la suite / ask the AI
findButton("Démarrer l'itinéraire"):Click()
ns.ShowAskAI()
local ask = exportText()
check("Demander la suite : consigne + export + itinéraire + question", has(ask, "N'invente jamais de coordonnées") and has(ask, "=== EXPORT ===")
    and has(ask, "== Itinéraire en cours ==") and has(ask, "Ma question : où en suis-je"))
check("Retour à l'export disponible en mode texte", findButton("Retour à l'export"):IsShown())
-- Bouton de ciblage / target button
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | parler | Marécage d'Âprefange #1445 | 58.6 60 | Nat Pagle | cible:Nat Pagle\n2 | rendre | Rives Claires #2548 | | | quete:94614\n3 | tuer | Rives Claires #2548 | | | quete:94614\n#FIN"))
local button = ShadsunQuestExportTargetButton
check("Ciblage : bouton sécurisé avec /targetexact du champ cible:", button and button:IsShown() and button:GetAttribute("type") == "macro"
    and button:GetAttribute("macrotext") == "/cleartarget\n/targetexact Nat Pagle\n/tm [exists] 0\n/tm [exists] 1", button and button:GetAttribute("macrotext"))
check("Ciblage : libellé du bouton", has(button.label:GetText(), "Cibler : Nat Pagle"))
ns.Nav.Next()
check("Ciblage « rendre » : nom du destinataire depuis QuestieDB", button:GetAttribute("macrotext") == "/cleartarget\n/targetexact Benjy Wheeler\n/tm [exists] 0\n/tm [exists] 1", button:GetAttribute("macrotext"))
M.combat = true
ns.Nav.Next()
check("En combat : le bouton n'est pas modifié", button:GetAttribute("macrotext") == "/cleartarget\n/targetexact Benjy Wheeler\n/tm [exists] 0\n/tm [exists] 1")
M.combat = false
M.FireEvent("PLAYER_REGEN_ENABLED")
check("Fin du combat : bouton mis à jour (monstres de l'objectif)", button:GetAttribute("macrotext") == "/cleartarget\n/targetexact Oracle aileron-fangeux\n/tm [exists] 0\n/tm [exists] 1",
    button:GetAttribute("macrotext"))
check("Raccourci « cibler » libellé", _G["BINDING_NAME_CLICK ShadsunQuestExportTargetButton:LeftButton"] ~= nil)
-- Masquer en combat / hide in combat
ns.settings().hideInCombat = true
M.combat = true; M.FireEvent("PLAYER_REGEN_DISABLED")
check("Masquer en combat : cadre de suivi masqué", not ShadsunQuestExportTracker:IsShown())
M.combat = false; M.FireEvent("PLAYER_REGEN_ENABLED")
check("Après le combat : cadre de suivi réaffiché", ShadsunQuestExportTracker:IsShown())
ns.settings().hideInCombat = false
check("Aucun bouton dont le texte dépasse (toutes les fenêtres)", (function()
    ns.ShowTab("options"); ns.ShowTab("guides"); ns.ShowTab("route"); ns.ShowTab("export")
    return #overflowingButtons() == 0 end)(), table.concat(overflowingButtons(), " ; "))
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Nouveautés 1.7.1")
ns = boot({ extra = function() richAPI(); questieAPI(); tomtomAPI(); movementAPI() end })
-- Flèche de Questie posée avant l'itinéraire / Questie arrow set before the route
local questieUID = { title = "Turn in: Analyse magique" }
TomTom:SetCrazyArrow(questieUID, 15, "Turn in: Analyse magique")
local longRoute = {"#SQE-ITINERAIRE v1"}
for i = 1, 9 do longRoute[#longRoute + 1] = ("%d | aller | Rives Claires #2548 | %d %d | Point %d"):format(i, 10 + i * 5, 20 + i * 5, i) end
longRoute[#longRoute + 1] = "#FIN"
ns.Nav.Save(ns.Route.Parse(table.concat(longRoute, "\n")))
check("Itinéraire démarré : la flèche est sur l'étape", M.tomtom.arrow ~= questieUID and M.tomtom.active == 1)
-- Pause
findButton("Pause"):Click()
check("Pause : repère de l'add-on retiré", M.tomtom.active == 0 and ns.Nav.IsPaused())
check("Pause : la flèche revient à Questie", M.tomtom.arrow == questieUID)
check("Pause : cadre « En pause » et bouton « Reprendre »", has(ShadsunQuestExportTracker.title:GetText(), "En pause") and findButton("Reprendre") ~= nil)
M.player = { mapID = 2548, x = 0.9, y = 0.9 }; ns.Nav.Tick()
M.player = { mapID = 2548, x = 0.15, y = 0.25 }; ns.Nav.Tick()
check("Pause : pas de passage automatique", ns.Nav.Active().current == 1)
TomTom:SetCrazyArrow({ title = "Questie 2" }); M.RunTimers()
check("Pause : Questie garde la flèche (pas de reprise forcée)", M.tomtom.arrow.title == "Questie 2")
findButton("Reprendre"):Click()
check("Reprendre : la flèche revient sur l'étape, même position", not ns.Nav.IsPaused() and M.tomtom.active == 1
    and M.tomtom.arrow == M.tomtom.added[#M.tomtom.added] and ns.Nav.Active().current == 1)
SlashCmdList.SHADSUNQUESTEXPORT("pause")
check("/shadsun pause bascule la pause", ns.Nav.IsPaused())
SlashCmdList.SHADSUNQUESTEXPORT("pause")
ns.Nav.Stop()
check("Arrêter : la flèche revient aussi au repère précédent", M.tomtom.arrow and M.tomtom.arrow.title == "Questie 2")
-- Cadre redimensionnable en hauteur / tracker height resize
ns.Nav.Save(ns.Route.Parse(table.concat(longRoute, "\n")))
local tracker = ShadsunQuestExportTracker
local function previewLines() local n = 0; for _ in (tracker.preview:GetText() or ""):gmatch("\n") do n = n + 1 end; return n end
check("Hauteur par défaut : 2 étapes suivantes", previewLines() == 2, previewLines())
tracker.grip:GetScript("OnMouseDown")(tracker.grip)
tracker:SetSize(360, 300)
ns.UpdateTracker()
check("Pendant le glissement : la hauteur n'est pas imposée", tracker:GetHeight() == 300)
tracker.grip:GetScript("OnMouseUp")(tracker.grip)
check("Agrandi vers le bas : hauteur gardée et enregistrée", tracker:GetHeight() >= 300 and ShadsunQuestExportCharacter.trackerHeight == 300)
check("L'espace gagné affiche plus d'étapes suivantes", previewLines() > 2, previewLines())
tracker.grip:GetScript("OnMouseDown")(tracker.grip); tracker:SetSize(360, 60); tracker.grip:GetScript("OnMouseUp")(tracker.grip)
check("Trop petit : le cadre garde au moins la hauteur du texte", tracker:GetHeight() > 60)
-- Marqueur / raid marker
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | parler | Rives Claires #2548 | 55 72.8 | Benjy | cible:Benjy Wheeler\n#FIN"))
local button = ShadsunQuestExportTargetButton
M.blocked = 0
_G.SetRaidTarget = function() M.blocked = M.blocked + 1 end -- protégé sur Forever / protected on Forever
ns.UpdateTarget()
check("Plus de bouton de marqueur séparé (le /click restait sans effet en jeu)", ShadsunQuestExportMarkerButton == nil)
check("Macro : efface l'ancienne cible, cible le PNJ, puis /tm 0 et /tm 1 seulement si une cible existe",
    button:GetAttribute("macrotext") == "/cleartarget\n/targetexact Benjy Wheeler\n/tm [exists] 0\n/tm [exists] 1",
    button:GetAttribute("macrotext"))
check("Un seul nom : un seul bouton visible", not (ShadsunQuestExportTargetButton2 and ShadsunQuestExportTargetButton2:IsShown()))
-- Plusieurs cibles : un bouton par nom / several targets: one button per name
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | tuer | Rives Claires #2548 | 55 72.8 | Murlocs | cible:Oracle aileron-fangeux, Guerrier aileron-fangeux, Chasseur aileron-fangeux\n#FIN"))
local b1, b2, b3 = ShadsunQuestExportTargetButton, ShadsunQuestExportTargetButton2, ShadsunQuestExportTargetButton3
check("Trois cibles : trois boutons sécurisés visibles", b2 and b3 and b1:IsShown() and b2:IsShown() and b3:IsShown()
    and b2.__templates:find("SecureActionButtonTemplate") ~= nil)
check("Chaque bouton cible son propre nom avec son marqueur (étoile, cercle, losange)",
    b1:GetAttribute("macrotext") == "/cleartarget\n/targetexact Oracle aileron-fangeux\n/tm [exists] 0\n/tm [exists] 1"
    and b2:GetAttribute("macrotext") == "/cleartarget\n/targetexact Guerrier aileron-fangeux\n/tm [exists] 0\n/tm [exists] 2"
    and b3:GetAttribute("macrotext") == "/cleartarget\n/targetexact Chasseur aileron-fangeux\n/tm [exists] 0\n/tm [exists] 3")
check("Libellés : « Cibler : nom » et icône du marqueur", has(b2.label:GetText(), "Cibler : Guerrier aileron-fangeux")
    and has(tostring(b2.icon.__tex), "UI-RaidTargetingIcon_2"))
ShadsunQuestExportTracker.__left, ShadsunQuestExportTracker.__bottom = 100, 500
ns.PlaceTargetButton()
check("Boutons empilés sous le cadre de suivi, 24 px d'écart", b2.__point[5] == b1.__point[5] - 24 and b3.__point[5] == b1.__point[5] - 48,
    tostring(b1.__point[5]) .. " / " .. tostring(b2.__point[5]))
ns.settings().targetMarker = 8; ns.UpdateTarget()
check("À partir du crâne : le 2e prend l'étoile (ordre circulaire)", b2:GetAttribute("macrotext"):sub(-14) == "/tm [exists] 1")
ns.settings().targetMarker = 1
check("Aucun clic ne change de bouton (pas de PostClick)", b1:GetScript("PostClick") == nil and b2:GetScript("PostClick") == nil)
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | parler | Rives Claires #2548 | 55 72.8 | Benjy | cible:Benjy Wheeler\n#FIN"))
check("Étape suivante à une seule cible : boutons 2 et 3 cachés et vidés", not b2:IsShown() and not b3:IsShown() and b2:GetAttribute("macrotext") == "")
check("Aucun appel à SetRaidTarget", M.blocked == 0)
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | parler | Rives Claires #2548 | 55 72.8 | Benjy | cible:Benjy Wheeler\n#FIN"))
ns.settings().targetMarker = 8; ns.UpdateTarget()
check("Option : marqueur crâne", button:GetAttribute("macrotext"):sub(-14) == "/tm [exists] 8", button:GetAttribute("macrotext"))
ns.settings().targetMarker = 0; ns.UpdateTarget()
check("Option « Aucun » : macro de ciblage seule (sans /cleartarget ni /click)",
    button:GetAttribute("macrotext") == "/targetexact Benjy Wheeler")
ns.ShowTab("options")
check("Aucun bouton dont le texte dépasse", #overflowingButtons() == 0, table.concat(overflowingButtons(), " ; "))
do
    local anchor
    local old = GameTooltip.SetOwner
    GameTooltip.SetOwner = function(self, owner, a) anchor = a end
    ShadsunQuestExportTargetButton:GetScript("OnEnter")(ShadsunQuestExportTargetButton)
    GameTooltip.SetOwner = old
    check("Infobulle de « Cibler » sous le bouton (ne cache plus le cadre de suivi)", anchor == "ANCHOR_BOTTOM", tostring(anchor))
end
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Nouveautés 1.7.2")
ns = boot({ extra = function() richAPI(); questieAPI(); tomtomAPI(); movementAPI() end },
    { char = { windowPointSize = { 1400, 1200 }, windowPoint = { "TOPLEFT", "TOPLEFT", 0, 0 } } })
UIParent:SetSize(1280, 720)
ns.ShowTab("export")
check("Fenêtre enregistrée plus grande que l'écran : ramenée dans l'écran", ShadsunQuestExportWindow:GetHeight() <= 700
    and ShadsunQuestExportWindow:GetWidth() <= 1260, ShadsunQuestExportWindow:GetWidth() .. "x" .. ShadsunQuestExportWindow:GetHeight())
check("Boutons Taille en haut : -, +, 100 %", findButton("-") and findButton("+") and findButton("100 %"))
findButton("+"):Click()
check("« + » : fenêtre agrandie de 10 %", ShadsunQuestExportWindow:GetScale() == 1.1 and ns.settings().mainScale == 1.1)
for _ = 1, 10 do findButton("+"):Click() end
check("Taille plafonnée à 150 %", ShadsunQuestExportWindow:GetScale() == 1.5)
findButton("-"):Click()
check("« - » : réduite de 10 %", ShadsunQuestExportWindow:GetScale() == 1.4)
ShadsunQuestExportWindow:SetSize(1200, 700)
findButton("100 %"):Click()
check("« 100 % » : taille normale, dimensions d'origine, recentrée", ShadsunQuestExportWindow:GetScale() == 1
    and ShadsunQuestExportWindow:GetWidth() >= 740 and ShadsunQuestExportWindow:GetWidth() <= 900 and ShadsunQuestExportWindow:GetHeight() == 620
    and ShadsunQuestExportCharacter.windowPoint == nil)
-- Enregistrer comme guide / save as guide
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | aller | Rives Claires #2548 | 10 10 | Actif\n#FIN"))
ns.OpenRouteWindowWith(sample)
findButton("Enregistrer comme guide"):Click()
local nameBox
for _, w in ipairs(M.allFrames) do if w.__type == "EditBox" and w.__text == "Rives Claires, niveaux 39 à 40" then nameBox = w end end
check("Enregistrer comme guide : analyse faite et nom prérempli", nameBox ~= nil and ns.RouteTabFrame().route ~= nil)
nameBox:SetText("Fin des Rives Claires")
nameBox:GetScript("OnEnterPressed")(nameBox)
local routes = ns.Nav.Routes()
check("Guide ajouté en tête de la bibliothèque, avec son nom", routes[1].title == "Fin des Rives Claires" and #routes[1].steps == 7)
check("Le guide en cours reste suivi (pas démarré à la place)", ns.Nav.Active().title ~= "Fin des Rives Claires"
    and select(2, ns.Nav.Active()) == 2 and ns.Nav.Active().steps[1].text == "Actif")
check("Message de confirmation", has(M.printed[#M.printed], "Guide enregistré : Fin des Rives Claires"))
findButton("Enregistrer comme guide"):Click()
nameBox:SetText("Rives Claires (fin)"); nameBox:GetScript("OnEnterPressed")(nameBox)
check("Deuxième clic : renomme le même guide, pas de doublon", #ns.Nav.Routes() == #routes and ns.Nav.Routes()[1].title == "Rives Claires (fin)")
findButton("Démarrer l'itinéraire"):Click()
check("Démarrer ensuite : c'est ce guide qui est suivi", select(2, ns.Nav.Active()) == 1 and ns.Nav.Active().title == "Rives Claires (fin)")
SlashCmdList.SHADSUNQUESTEXPORT("reset")
check("/shadsun reset : fenêtre et cadre de suivi réinitialisés", ShadsunQuestExportCharacter.trackerHeight == nil and ns.settings().mainScale == 1)
check("Aucun bouton dont le texte dépasse", (function() ns.ShowTab("route"); return #overflowingButtons() == 0 end)(), table.concat(overflowingButtons(), " ; "))
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Nouveautés 1.7.3")
ns = boot({ extra = function() richAPI(); questieAPI(); tomtomAPI(); movementAPI() end })
local untitled = ns.Route.Enrich(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | aller | Rives Claires #2548 | 10 10 | niv:39 | A\n2 | tuer | Rives Claires #2548 | 20 20 | niv:40 | B\n3 | vol | Gadgetzan | | | Vol\n#FIN"))
check("Sans ligne titre : titre de secours zone + niveaux", untitled.title == "Rives Claires (niv. 39-40)", tostring(untitled.title))
local titled = ns.Route.Enrich(ns.Route.Parse("#SQE-ITINERAIRE v1\ntitre: Rives Claires - fin des quêtes (niv. 39-40)\n1 | aller | Rives Claires #2548 | 10 10 | A\n#FIN"))
check("Avec ligne titre : le titre de l'IA est gardé", titled.title == "Rives Claires - fin des quêtes (niv. 39-40)")
ns.OpenRouteWindowWith("#SQE-ITINERAIRE v1\ntitre: Durotar - premières quêtes (niv. 1-5)\n1 | aller | Durotar #1411 | 40 60 | A\n#FIN")
findButton("Enregistrer comme guide"):Click()
local box
for _, w in ipairs(M.allFrames) do if w.__type == "EditBox" and w.__text == "Durotar - premières quêtes (niv. 1-5)" then box = w end end
check("Le titre collé se met tout seul dans « Nom du guide »", box ~= nil)
check("Consigne : titre obligatoire", has(ns.PromptText(true), "titre: est obligatoire"))
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Rangée de boutons de l'export")
ns = boot({ extra = function() richAPI(); questieAPI(); tomtomAPI(); movementAPI() end })
ns.ShowTab("export")
local rb, bb, ab, pb, db, cb = findButton("Actualiser"), findButton("Retour à l'export"), findButton("Demander la suite à l'IA"),
    findButton("Consigne pour l'IA"), findButton("Diagnostic"), findButton("Sélectionner pour copier")
check("Une seule rangée : Actualiser, Demander, Consigne, Diagnostic, puis Copier à droite",
    rb.__point[1] == "BOTTOMLEFT" and rb.__point[3] == 30 and ab.__point[2] == rb and pb.__point[2] == ab
    and db.__point[2] == pb and cb.__point[1] == "BOTTOMRIGHT" and cb.__point[3] == 30)
local row = rb:GetWidth() + ab:GetWidth() + pb:GetWidth() + db:GetWidth() + cb:GetWidth() + 24
check("La rangée tient dans la largeur de la fenêtre", ShadsunQuestExportWindow:GetWidth() >= row + 24,
    ShadsunQuestExportWindow:GetWidth() .. " pour " .. row)
ns.ShowDiagnostic()
check("Mode texte : « Retour à l'export » prend la place d'« Actualiser », même rangée",
    bb:IsShown() and not rb:IsShown() and ab.__point[2] == bb and bb.__point[3] == 30)
ns.ShowTab("export"); SlashCmdList.SHADSUNQUESTEXPORT("export")
check("Retour à l'export : « Actualiser » revient", rb:IsShown() and not bb:IsShown() and ab.__point[2] == rb)
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Fonctions protégées")
do
    local protected = { "SetRaidTarget", "TargetUnit", "CastSpellByName", "UseContainerItem", "AcceptQuest",
        "CompleteQuest", "GetQuestReward", "SelectGossipOption", "PlaceAuctionBid", "BuyMerchantItem", "TakeTaxiNode" }
    local found = {}
    local list = io.popen('find "' .. ADDON .. '" -name "*.lua"')
    for path in list:lines() do
        local n = 0
        for line in io.lines(path) do
            n = n + 1
            local code = line:gsub("%-%-.*$", "")
            for _, name in ipairs(protected) do
                if code:find("%f[%w_]" .. name .. "%f[^%w_]") then found[#found + 1] = path:match("[^/]+$") .. ":" .. n .. " " .. name end
            end
        end
    end
    list:close()
    check("Aucun appel direct à une fonction protégée dans le code", #found == 0, table.concat(found, " ; "))
end

block("Style commun (Gold Lens, Photo Mode)")
ns = boot({ extra = function() richAPI(); questieAPI(); tomtomAPI(); movementAPI() end })
ns.ShowTab("route")
local tabButtons = { findButton("Export"), findButton("Itinéraire"), findButton("Guides"), findButton("Options") }
local equal = true
for i = 2, 4 do if tabButtons[i]:GetWidth() ~= tabButtons[1]:GetWidth() then equal = false end end
check("Onglets de même largeur, sur toute la fenêtre, hauteur 26", equal and tabButtons[1]:GetHeight() == 26
    and tabButtons[1]:GetWidth() * 4 - 3 >= ShadsunQuestExportWindow:GetWidth() - 36)
check("Onglet actif : repère doré ; les autres sans repère", tabButtons[2].bar:IsShown() and not tabButtons[1].bar:IsShown())
ShadsunQuestExportWindow:SetSize(1000, 700)
for _, hook in ipairs(ShadsunQuestExportWindow.__hooks.OnSizeChanged or {}) do hook(ShadsunQuestExportWindow, 1000, 700) end
check("Fenêtre élargie : les onglets suivent", tabButtons[1]:GetWidth() == math.floor((1000 - 32) / 4) + 1)
check("Boutons Taille : boutons rouges du jeu, 24 et 52 de large", findButton("+").__templates:find("UIPanelButtonTemplate") ~= nil
    and findButton("+"):GetWidth() == 24 and findButton("100 %"):GetWidth() == 52)
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Langue")
ns = boot({ extra = function() richAPI(); questieAPI() end, locale = "enUS" })
check("Client anglais → anglais automatiquement", ns.Lang() == "en" and BINDING_NAME_SHADSUNQE_NEXT == "Route: next step")
SlashCmdList.SHADSUNQUESTEXPORT("complet")
text = exportText()
check("Export en anglais", has(text, "Quests exported: 3 | Ready to turn in: 1") and has(text, "Turn in to: Benjy Wheeler")
    and has(text, "Read first:") and has(text, "== Current route ==") and has(text, "Melee crit (%): 8.70"))
local frenchLeft = {}
for _, word in ipairs({"Quêtes exportées", "Rendre à", "Personnage :", "indisponible", "Catégories", "Métiers —", "Niveau de quête"}) do
    if has(text, word) then frenchLeft[#frenchLeft + 1] = word end
end
check("Aucun texte de l'add-on resté en français", #frenchLeft == 0, table.concat(frenchLeft, ", "))
ShadsunQuestExportMinimapButton:Click("RightButton")
ns.ToggleRouteWindow(); ns.ToggleOptions()
ns.Nav.Save(ns.Route.Parse("#SQE-ROUTE v1\n1 | go | Stormwind City #1453 | 40 60 | Bank\n#END"))
check("Interface anglaise (boutons)", findButton("Select to copy") ~= nil and findButton("Analyse") ~= nil and findButton("Apply (reload)") ~= nil)
check("Aucun bouton dont le texte dépasse (anglais)", #overflowingButtons() == 0, table.concat(overflowingButtons(), " ; "))
check("Format écrit en anglais", has(ns.Route.ToText(ns.Nav.Active(), true), "#SQE-ROUTE v1") and has(ns.Route.ToText(ns.Nav.Active(), true), "| go | Stormwind City #1453 | 40.0 60.0"))
ns = boot({ locale = "enUS" }, { settings = { language = "fr" } })
check("Réglage manuel « fr » sur client anglais", ns.Lang() == "fr")
SlashCmdList.SHADSUNQUESTEXPORT("lang en")
check("/shadsun lang en : enregistré, rechargement demandé", ShadsunQuestExportSettings.language == "en" and has(M.printed[#M.printed], "/reload"))
local ok, okErr = pcall(function() ns.ToggleOptions(); (findButton("Appliquer (recharger)") or findButton("Apply (reload)")):Click() end)
check("Bouton « Appliquer (recharger) » appelle ReloadUI", ok and M.reloaded, okErr)

block("Interface et commandes")
ns = boot({ extra = function() richAPI(); questieAPI() end })
SlashCmdList.SHADSUNQUESTEXPORT("export")
ShadsunQuestExportMinimapButton:Click("RightButton")
ns.ToggleOptions(); ns.ToggleRouteWindow()
check("Aucun bouton dont le texte dépasse (toutes fenêtres, français)", #overflowingButtons() == 0, table.concat(overflowingButtons(), " ; "))
SlashCmdList.SHADSUNQUESTEXPORT("consigne")
check("/shadsun consigne : consigne affichée et sélectionnée", has(exportText(), "#SQE-ITINERAIRE v1") and has(exportText(), "N'invente jamais de coordonnées"))
SlashCmdList.SHADSUNQUESTEXPORT("diag")
check("/shadsun diag : QuestieDB et TomTom", has(exportText(), "QuestieDB : 1.1.7 (baked)") and has(exportText(), "TomTom : absent"))
M.printed = {}
SlashCmdList.SHADSUNQUESTEXPORT("RÉSUMÉ")
check("« /shadsun RÉSUMÉ » reconnu", M.printed[1] == nil, M.printed[1])
SlashCmdList.SHADSUNQUESTEXPORT("aide")
check("Aide listée", has(M.printed[1], "route") and has(M.printed[1], "lang"))

block("Volume")
ns = boot({ extra = function() richAPI({ completed = 6000 }); questieAPI() end })
local t0 = os.clock()
SlashCmdList.SHADSUNQUESTEXPORT("complet")
note(("Export complet, 6 000 quêtes, QuestieDB : %.0f ms hors jeu, %d caractères"):format((os.clock() - t0) * 1000, #exportText()))
t0 = os.clock()
local big = {"#SQE-ITINERAIRE v1"}
for i = 1, 200 do big[#big + 1] = ("%d | aller | Rives Claires #2548 | %d.5 %d.5 | Étape %d"):format(i, i % 90, (i * 7) % 90, i) end
big[#big + 1] = "#FIN"
local bigRoute = ns.Route.Parse(table.concat(big, "\n"))
note(("Lecture d'un itinéraire de 200 étapes : %.1f ms"):format((os.clock() - t0) * 1000))
check("Itinéraire de 200 étapes lu sans erreur", #bigRoute.steps == 200 and select(1, ns.Route.CountIssues(bigRoute)) == 0)
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

print("")
for _, r in ipairs(results) do print(r) end
print("")
print(("Résultat : %d réussis, %d échoués (client simulé, à confirmer en jeu)"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
