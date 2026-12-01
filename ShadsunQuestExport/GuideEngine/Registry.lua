-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Registry.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Accès unifié à la bibliothèque : guides personnels, guides partagés
--      sur le compte et guides des packs importés. Liste, recherche (titre
--      FR/EN, zone, niveau, numéro de quête, PNJ), filtres, tri, dossiers.
--      Le contenu complet d'un pack n'est décodé qu'à l'activation ou à
--      l'aperçu ; le cache ne garde que quelques packs décodés (recalculables)
--      et n'efface jamais les données de l'utilisateur.
-- EN : Unified library access (personal, shared, pack guides); search,
--      filters, sort, folders. Packs are decoded on demand; the cache only
--      holds recomputable decoded packs.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Registry = {}
addon.Registry = Registry

local decoded, order = {}, {} -- cache recalculable / recomputable cache
local MAX_DECODED = 3

function Registry.Invalidate(packId)
    for key in pairs(decoded) do
        if packId == nil or key:find(packId .. "@", 1, true) == 1 then decoded[key] = nil end
    end
end

function Registry.CacheInfo()
    local count = 0
    for _ in pairs(decoded) do count = count + 1 end
    return count, MAX_DECODED
end

function Registry.PackEntry(packId, revisionKey)
    local pack = addon.Store.Library().packs[packId or ""]
    if type(pack) ~= "table" or type(pack.revisions) ~= "table" then return nil end
    revisionKey = revisionKey or pack.current
    return pack.revisions[revisionKey or ""], revisionKey, pack
end

-- Pack décodé (lecture seule) et traductions ajoutées. / Decoded pack + overlay.
function Registry.Load(packId, revisionKey)
    local entry, key = Registry.PackEntry(packId, revisionKey)
    if not entry then return nil, T("Pack introuvable dans la bibliothèque.") end
    local cacheKey = packId .. "@" .. key
    local cached = decoded[cacheKey]
    if cached then return cached.pack, cached.overlay, entry, key end
    local pack, err = addon.Json.Decode(entry.json)
    if not pack then return nil, addon.Import.ErrorText(err) end
    local overlay = ((addon.Store.Library().translations[packId] or {})[key])
    decoded[cacheKey] = {pack = pack, overlay = overlay}
    order[#order + 1] = cacheKey
    while #order > MAX_DECODED do
        local oldest = table.remove(order, 1)
        if oldest ~= cacheKey then decoded[oldest] = nil end
    end
    return pack, overlay, entry, key
end

function Registry.FindGuide(pack, guideId)
    for _, guide in ipairs(pack and pack.guides or {}) do
        if guide.guideId == guideId then return guide end
    end
end

-- -----------------------------------------------------------------------------
-- Éléments de la bibliothèque / library items
-- -----------------------------------------------------------------------------
local function titleFor(titles, fallback)
    local locale = addon.Texts.DisplayLocale()
    if type(titles) == "table" then
        return titles[locale] or titles.enUS or titles.frFR or (next(titles) and titles[next(titles)]) or fallback, titles[locale] == nil
    end
    return fallback, false
end

local function routeProgress(route)
    local steps = #(route.steps or {})
    local current = math.min(route.current or 1, math.max(1, steps))
    return route.finished and steps or (current - 1), steps
end

function Registry.Items()
    local library = addon.Store.Library()
    local items = {}
    local recentRank = {}
    for index, key in ipairs(library.recent) do recentRank[key] = index end
    for index, route in ipairs(addon.characterData().routes or {}) do
        local key = addon.Store.PersonalKey(route.id or ("#" .. index))
        local done, total = routeProgress(route)
        local zones = {}
        for _, step in ipairs(route.steps or {}) do
            if step.mapID and #zones < 20 then zones[#zones + 1] = step.mapID end
        end
        items[#items + 1] = {key = key, kind = "personal", title = route.title or T("Sans titre"), steps = total,
            done = done, finished = route.finished, folder = route.folderId, created = route.created, route = route,
            routeIndex = index, zones = zones, status = "personal"}
    end
    for id, route in pairs(library.shared) do
        local key = addon.Store.SharedKey(id)
        items[#items + 1] = {key = key, kind = "shared", title = route.title or T("Sans titre"), steps = #(route.steps or {}),
            done = 0, folder = library.placements[key], created = route.created, route = route, status = "shared", zones = {}}
    end
    for packId, pack in pairs(library.packs) do
        local entry = type(pack.revisions) == "table" and pack.revisions[pack.current or ""]
        if entry and entry.index then
            for _, guide in ipairs(entry.index.guides or {}) do
                local key = addon.Store.PackKey(packId, guide.guideId)
                local title, missing = titleFor(guide.titles, guide.guideId)
                local summary = addon.Progress and addon.Progress.Summary(packId, guide.guideId, pack.current) or nil
                items[#items + 1] = {key = key, kind = "pack", packId = packId, guideId = guide.guideId,
                    revision = pack.current, packTitle = entry.title, title = title, translationMissing = missing,
                    titles = guide.titles, steps = guide.steps, done = summary and summary.done or 0,
                    finished = summary and summary.finished, started = summary ~= nil, folder = library.placements[key],
                    levelMin = guide.levelMin, levelMax = guide.levelMax, zones = guide.zones or {},
                    factions = guide.factions, classes = guide.classes, categories = guide.categories, tags = guide.tags,
                    internal = guide.internal, status = guide.status, unsupported = guide.unsupported,
                    unverified = guide.unverified, search = guide.search, npcs = guide.npcs, quests = guide.quests,
                    locales = entry.locales, created = entry.importedAt, readOnly = true}
            end
        end
    end
    for _, item in ipairs(items) do
        item.favorite = library.favorites[item.key] == true
        item.archived = library.archived[item.key] == true
        item.recent = recentRank[item.key]
    end
    return items
end

function Registry.Get(key)
    for _, item in ipairs(Registry.Items()) do
        if item.key == key then return item end
    end
end

-- -----------------------------------------------------------------------------
-- Recherche et filtres / search and filters
-- -----------------------------------------------------------------------------
local function zoneText(item)
    local parts = {}
    for _, mapID in ipairs(item.zones or {}) do
        if addon.Zones and addon.Zones.Name then
            parts[#parts + 1] = addon.Import.Normalize(addon.Zones.Name(mapID, "fr") or "")
            parts[#parts + 1] = addon.Import.Normalize(addon.Zones.Name(mapID, "en") or "")
        end
    end
    return table.concat(parts, " ")
end

local function matches(item, query)
    if not query or query == "" then return true end
    local normalized = addon.Import.Normalize(query)
    local number = query:match("^#?(%d+)$")
    if number then
        if item.quests and item.quests:find(" " .. number .. " ", 1, true) then return true end
        if item.kind ~= "pack" then
            for _, step in ipairs(item.route and item.route.steps or {}) do
                if tostring(step.quest) == number then return true end
            end
        end
        if item.npcs and item.npcs:find("#" .. number, 1, true) then return true end
    end
    local haystack = addon.Import.Normalize(item.title or "") .. " " .. (item.search or "") .. " " .. (item.npcs or "")
        .. " " .. zoneText(item) .. " " .. addon.Import.Normalize(item.packTitle or "")
    if item.kind ~= "pack" and item.route then
        for _, step in ipairs(item.route.steps) do haystack = haystack .. " " .. addon.Import.Normalize(step.text or "") end
    end
    return haystack:find(normalized, 1, true) ~= nil
end

local function contains(list, value)
    if type(list) ~= "table" or #list == 0 then return true end
    for _, item in ipairs(list) do if item == value then return true end end
    return false
end

-- opts : folder ("*" = partout), search, faction, class, level, kind, locale,
-- state (new|progress|finished), internal, favorites, recent, archived, sort.
function Registry.Query(opts)
    opts = opts or {}
    local results = {}
    local searching = opts.search and opts.search ~= ""
    for _, item in ipairs(Registry.Items()) do
        local ok = true
        if not searching and not opts.favorites and not opts.recent and opts.folder ~= "*" then
            ok = item.folder == opts.folder
        end
        if ok and opts.favorites then ok = item.favorite end
        if ok and opts.recent then ok = item.recent ~= nil end
        if ok and not opts.archived and item.archived then ok = false end
        if ok and opts.archived == "only" then ok = item.archived end
        if ok and item.internal and not opts.internal then ok = false end
        if ok and opts.kind and opts.kind ~= "all" then ok = item.kind == opts.kind end
        if ok and opts.faction and opts.faction ~= "all" then ok = contains(item.factions, opts.faction) end
        if ok and opts.class and opts.class ~= "all" then ok = contains(item.classes, opts.class) end
        if ok and opts.level then
            ok = (not item.levelMin or item.levelMin <= opts.level) and (not item.levelMax or item.levelMax >= opts.level)
        end
        if ok and opts.locale and opts.locale ~= "all" then ok = item.kind ~= "pack" or contains(item.locales, opts.locale) end
        if ok and opts.dungeon then ok = contains(item.tags, "dungeon") and item.tags ~= nil end
        if ok and opts.state and opts.state ~= "all" then
            if opts.state == "new" then ok = (item.done or 0) == 0 and not item.finished
            elseif opts.state == "progress" then ok = (item.done or 0) > 0 and not item.finished
            elseif opts.state == "finished" then ok = item.finished == true end
        end
        if ok then ok = matches(item, opts.search) end
        if ok then results[#results + 1] = item end
    end
    local sort = opts.sort or "name"
    table.sort(results, function(a, b)
        if sort == "recent" then
            local ra, rb = a.recent or 1e9, b.recent or 1e9
            if ra ~= rb then return ra < rb end
        elseif sort == "level" then
            local la, lb = a.levelMin or 999, b.levelMin or 999
            if la ~= lb then return la < lb end
        elseif sort == "progress" then
            local pa, pb = (a.done or 0) / math.max(1, a.steps or 1), (b.done or 0) / math.max(1, b.steps or 1)
            if pa ~= pb then return pa > pb end
        elseif sort == "date" then
            local da, db = a.created or 0, b.created or 0
            if da ~= db then return da > db end
        end
        return addon.Json.ByteLess(addon.Import.Normalize(a.title or ""), addon.Import.Normalize(b.title or ""))
    end)
    local folders = {}
    if not searching and not opts.favorites and not opts.recent and opts.folder ~= "*" then
        folders = addon.Store.Children(opts.folder)
    end
    return results, folders
end
