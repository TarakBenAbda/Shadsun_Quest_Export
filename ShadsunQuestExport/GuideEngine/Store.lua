-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Store.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Bibliothèque de guides, sans plafond de nombre et sans purge.
--      - Compte (ShadsunQuestExportLibrary) : packs importés (contenu de
--        référence en lecture seule, stocké sous forme de JSON canonique et
--        décodé seulement à l'activation), dossiers imbriqués, rangement,
--        favoris, récents, guides personnels partagés, traductions ajoutées,
--        quarantaine et fragments d'import en attente.
--      - Personnage (ShadsunQuestExportCharacter) : guides personnels v1
--        (routes), avec un identifiant stable et un dossier facultatif ;
--        guide actif désigné par sa clé, plus par un numéro de ligne.
--      Aucune fonction de ce fichier ne supprime de guide selon le nombre :
--      seule une suppression demandée par le joueur retire un guide.
--      Clés d'éléments : "personal:<id>", "shared:<id>", "pack:<packId>/<guideId>".
-- EN : Guide library with no count limit and no purge. Account: imported
--      packs (canonical JSON, decoded on activation), folders, placement,
--      favourites, shared guides, translations, quarantine, pending
--      fragments. Character: personal v1 routes with stable IDs.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Store = {}
addon.Store = Store

Store.SCHEMA = 1
local RECENT_SIZE = 20 -- liste d'affichage « récents », pas des données / display list only

local function now() return (time and time()) or 0 end
local checkedLibrary -- table déjà vérifiée dans cette session / already checked this session

-- -----------------------------------------------------------------------------
-- Variable du compte : création et réparations sans perte.
-- Account variable: creation and lossless repairs.
-- -----------------------------------------------------------------------------
local function tableField(owner, key)
    if type(owner[key]) ~= "table" then
        if owner[key] ~= nil then
            owner.quarantine = type(owner.quarantine) == "table" and owner.quarantine or {}
            owner.quarantine[#owner.quarantine + 1] = {kind = "field", key = key, value = owner[key], at = now(),
                reason = "type inattendu"}
        end
        owner[key] = {}
    end
    return owner[key]
end

function Store.Library()
    local library = rawget(_G, "ShadsunQuestExportLibrary")
    if type(library) ~= "table" then
        library = {}
        ShadsunQuestExportLibrary = library
    end
    if checkedLibrary == library then return library end
    tableField(library, "quarantine")
    tableField(library, "packs")
    tableField(library, "folders")
    tableField(library, "placements")
    tableField(library, "favorites")
    tableField(library, "recent")
    tableField(library, "archived")
    tableField(library, "shared")
    tableField(library, "translations")
    tableField(library, "pending")
    tableField(library, "log")
    if type(library.nextFolder) ~= "number" then library.nextFolder = 1 end
    if type(library.nextShared) ~= "number" then library.nextShared = 1 end
    -- Dossiers invalides : mis en quarantaine, jamais effacés.
    for id, folder in pairs(library.folders) do
        if type(folder) ~= "table" or type(folder.name) ~= "string" then
            library.quarantine[#library.quarantine + 1] = {kind = "folder", id = id, value = folder, at = now(),
                reason = "dossier illisible"}
            library.folders[id] = nil
        else
            folder.id = id
            if folder.parent ~= nil and (type(folder.parent) ~= "string" or not library.folders[folder.parent]) then
                folder.parent = nil
            end
        end
    end
    -- Parent en boucle : remonté à la racine. / Parent cycles: moved to root.
    for id, folder in pairs(library.folders) do
        local seen, cursor = {[id] = true}, folder.parent
        while cursor do
            if seen[cursor] then folder.parent = nil; break end
            seen[cursor] = true
            cursor = library.folders[cursor] and library.folders[cursor].parent
        end
    end
    library.schema = Store.SCHEMA
    checkedLibrary = library
    return library
end

function Store.Log(kind, text, extra)
    local log = Store.Library().log
    table.insert(log, 1, {kind = kind, text = text, at = now(), extra = extra})
    while #log > 200 do log[#log] = nil end -- journal d'affichage borné / bounded display log
end

-- -----------------------------------------------------------------------------
-- Guides personnels : identifiants stables et migration du personnage.
-- Personal guides: stable IDs and character migration.
-- -----------------------------------------------------------------------------
local idCounter = 0
function Store.NewId(prefix)
    idCounter = idCounter + 1
    return ("%s%d-%d"):format(prefix or "p", now(), idCounter)
end

local function validRoute(route)
    return type(route) == "table" and type(route.steps) == "table"
end

-- Migration du schéma 2 (1.x) vers 3 (2.0) : ajoute des champs, n'en retire
-- aucun ; une 1.x qui relit ces données retrouve ses itinéraires.
-- Schema 2 → 3: only adds fields, so a 1.x client still reads the routes.
function Store.MigrateCharacter(data)
    local routes = data.routes
    if routes ~= nil and type(routes) ~= "table" then
        data.routesQuarantine = data.routesQuarantine or {}
        table.insert(data.routesQuarantine, {value = routes, reason = "liste illisible", at = now()})
        routes = nil
    end
    routes = routes or {}
    local fromSchema = data.schema
    local needsBackup = (fromSchema or 0) < 3 and #routes > 0 and not data.migrationBackup

    -- 1. Préparation hors place : rien n'est modifié tant que tout n'est pas
    --    validé. / Work on a staging list first.
    local staged, quarantined, seen = {}, {}, {}
    local legacyActive = type(data.activeRoute) == "number" and routes[data.activeRoute] or nil
    for index = 1, #routes do
        local route = routes[index]
        if validRoute(route) then
            local id = type(route.id) == "string" and route.id or nil
            if not id or seen[id] then id = Store.NewId("p") end
            seen[id] = true
            staged[#staged + 1] = {route = route, id = id}
        else
            quarantined[#quarantined + 1] = {value = route, reason = "guide illisible", index = index, at = now()}
        end
    end
    -- Éléments non numériques (corruption) : conservés en quarantaine.
    for key, value in pairs(routes) do
        if type(key) ~= "number" or key < 1 or key > #routes or key % 1 ~= 0 then
            quarantined[#quarantined + 1] = {value = value, reason = "entrée hors liste", key = tostring(key), at = now()}
        end
    end

    -- 2. Validation puis application. / Validate, then apply.
    local ok, err = pcall(function()
        if needsBackup then
            local ids = {}
            for _, entry in ipairs(staged) do ids[#ids + 1] = entry.id end
            data.migrationBackup = {fromSchema = fromSchema or 2, at = now(), count = #routes,
                activeRoute = data.activeRoute, routePaused = data.routePaused, ids = ids}
        end
        local clean = {}
        for _, entry in ipairs(staged) do
            entry.route.id = entry.id
            clean[#clean + 1] = entry.route
        end
        if #quarantined > 0 then
            data.routesQuarantine = data.routesQuarantine or {}
            for _, item in ipairs(quarantined) do table.insert(data.routesQuarantine, item) end
        end
        data.routes = clean
        if legacyActive and type(data.activeGuide) ~= "table" then
            data.activeGuide = {kind = "personal", id = legacyActive.id}
        end
    end)
    if not ok then
        addon.recordError("Migration", err)
        return false, err
    end
    return true, #quarantined
end

function Store.PersonalIndex(id)
    local routes = addon.characterData().routes
    if type(routes) ~= "table" or not id then return end
    for index, route in ipairs(routes) do
        if route.id == id then return index, route end
    end
end

function Store.EnsurePersonalId(route)
    if type(route.id) ~= "string" then route.id = Store.NewId("p") end
    return route.id
end

-- -----------------------------------------------------------------------------
-- Clés d'éléments / item keys
-- -----------------------------------------------------------------------------
function Store.PersonalKey(id) return "personal:" .. id end
function Store.SharedKey(id) return "shared:" .. id end
function Store.PackKey(packId, guideId) return "pack:" .. packId .. "/" .. guideId end

function Store.ParseKey(key)
    if type(key) ~= "string" then return end
    local kind, rest = key:match("^(%a+):(.+)$")
    if kind == "pack" then
        local packId, guideId = rest:match("^(.-)/(.+)$")
        return kind, packId, guideId
    end
    return kind, rest
end

-- -----------------------------------------------------------------------------
-- Dossiers imbriqués / nested folders
-- -----------------------------------------------------------------------------
local function cleanName(name)
    name = addon.displayable(addon.text(name) or "")
    if not name or name == "" then return nil end
    return name:sub(1, 120)
end

function Store.CreateFolder(name, parent)
    local library = Store.Library()
    name = cleanName(name)
    if not name then return nil, T("Nom de dossier vide.") end
    if parent and not library.folders[parent] then return nil, T("Dossier parent introuvable.") end
    local id = "f" .. library.nextFolder
    library.nextFolder = library.nextFolder + 1
    library.folders[id] = {id = id, name = name, parent = parent, created = now()}
    return id
end

function Store.RenameFolder(id, name)
    local folder = Store.Library().folders[id]
    name = cleanName(name)
    if not folder or not name then return false end
    folder.name = name
    return true
end

-- Vrai si `ancestor` est `id` ou l'un de ses parents. / Ancestry test.
function Store.IsWithin(id, ancestor)
    local folders, guard = Store.Library().folders, 0
    while id and guard < 1000 do
        if id == ancestor then return true end
        id = folders[id] and folders[id].parent
        guard = guard + 1
    end
    return false
end

function Store.MoveFolder(id, parent)
    local folders = Store.Library().folders
    if not folders[id] then return false, T("Dossier introuvable.") end
    if parent and not folders[parent] then return false, T("Dossier parent introuvable.") end
    if parent and Store.IsWithin(parent, id) then return false, T("Impossible : un dossier ne peut pas entrer dans lui-même.") end
    folders[id].parent = parent
    return true
end

function Store.Path(id)
    local folders, path, guard = Store.Library().folders, {}, 0
    while id and folders[id] and guard < 1000 do
        table.insert(path, 1, folders[id])
        id = folders[id].parent
        guard = guard + 1
    end
    return path
end

function Store.Children(parent)
    local list = {}
    for _, folder in pairs(Store.Library().folders) do
        if folder.parent == parent then list[#list + 1] = folder end
    end
    table.sort(list, function(a, b) return addon.Json.ByteLess(a.name:lower(), b.name:lower()) end)
    return list
end

-- Dossier d'un élément. / Item folder.
function Store.FolderOf(key)
    local kind, id = Store.ParseKey(key)
    if kind == "personal" then
        local _, route = Store.PersonalIndex(id)
        return route and route.folderId
    end
    return Store.Library().placements[key]
end

function Store.Place(key, folderId)
    local library = Store.Library()
    if folderId and not library.folders[folderId] then return false end
    local kind, id = Store.ParseKey(key)
    if kind == "personal" then
        local _, route = Store.PersonalIndex(id)
        if not route then return false end
        route.folderId = folderId
    else
        library.placements[key] = folderId
    end
    return true
end

-- Suppression d'un dossier : son contenu (sous-dossiers et guides) remonte au
-- parent. Aucun guide n'est supprimé. / Deleting a folder moves its content up.
function Store.DeleteFolder(id)
    local library = Store.Library()
    local folder = library.folders[id]
    if not folder then return false end
    local parent = folder.parent
    for _, child in pairs(library.folders) do
        if child.parent == id then child.parent = parent end
    end
    for key, placed in pairs(library.placements) do
        if placed == id then library.placements[key] = parent end
    end
    for _, route in ipairs(addon.characterData().routes or {}) do
        if route.folderId == id then route.folderId = parent end
    end
    library.folders[id] = nil
    return true
end

-- -----------------------------------------------------------------------------
-- Favoris, récents, archives / favourites, recent, archive
-- -----------------------------------------------------------------------------
function Store.SetFavorite(key, on) Store.Library().favorites[key] = on and true or nil end
function Store.IsFavorite(key) return Store.Library().favorites[key] == true end
function Store.SetArchived(key, on) Store.Library().archived[key] = on and true or nil end
function Store.IsArchived(key) return Store.Library().archived[key] == true end

function Store.Touch(key)
    local recent = Store.Library().recent
    for index = #recent, 1, -1 do
        if recent[index] == key then table.remove(recent, index) end
    end
    table.insert(recent, 1, key)
    while #recent > RECENT_SIZE do recent[#recent] = nil end
end

-- -----------------------------------------------------------------------------
-- Partage compte / personnage (copies explicites) / explicit sharing
-- -----------------------------------------------------------------------------
local function copyRoute(route)
    local copy = addon.Route.Parse(addon.Route.ToText(route, false))
    copy.title = route.title
    copy.created = now()
    copy.current = 1
    return copy
end

function Store.ShareToAccount(personalId)
    local _, route = Store.PersonalIndex(personalId)
    if not route then return nil end
    local library = Store.Library()
    local id = "s" .. library.nextShared
    library.nextShared = library.nextShared + 1
    local copy = copyRoute(route)
    copy.id = id
    library.shared[id] = copy
    return id
end

function Store.CopySharedToCharacter(sharedId)
    local route = Store.Library().shared[sharedId]
    if not route then return nil end
    local copy = copyRoute(route)
    copy.id = Store.NewId("p")
    local routes = addon.Nav.Routes()
    table.insert(routes, 1, copy)
    addon.Nav.SyncActiveIndex()
    return copy.id
end

function Store.DeleteShared(sharedId)
    local library = Store.Library()
    if not library.shared[sharedId] then return false end
    library.shared[sharedId] = nil
    library.placements[Store.SharedKey(sharedId)] = nil
    return true
end

-- -----------------------------------------------------------------------------
-- Comptes pour le diagnostic / counts for diagnostics
-- -----------------------------------------------------------------------------
function Store.Counts()
    local library = Store.Library()
    local packs, revisions, guides, shared, folders = 0, 0, 0, 0, 0
    for _, pack in pairs(library.packs) do
        packs = packs + 1
        for _, revision in pairs(type(pack.revisions) == "table" and pack.revisions or {}) do
            revisions = revisions + 1
            if pack.current and pack.revisions[pack.current] == revision then
                guides = guides + #((revision.index and revision.index.guides) or {})
            end
        end
    end
    for _ in pairs(library.shared) do shared = shared + 1 end
    for _ in pairs(library.folders) do folders = folders + 1 end
    return {packs = packs, revisions = revisions, packGuides = guides, shared = shared, folders = folders,
        personal = #(addon.characterData().routes or {}), quarantine = #library.quarantine}
end
