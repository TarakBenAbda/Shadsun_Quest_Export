-- =============================================================================
-- Shadsun Quest Export — Route/Navigator.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Itinéraires enregistrés par personnage et suivi d'une seule étape à la
--      fois. Le repère de l'étape actuelle est posé dans TomTom (flèche) ou,
--      à défaut, comme repère natif de la carte. Passage à l'étape suivante :
--      à la main, à l'arrivée (rayon réglable) ou quand la quête liée est
--      acceptée, terminée ou rendue. L'add-on ne fait aucune action de jeu.
--      2.0 : aucun plafond de nombre de guides ni purge automatique ; le guide
--      actif est désigné par sa clé stable (activeGuide), le numéro de ligne
--      activeRoute n'est plus qu'une copie recalculée pour compatibilité.
--      Les guides de packs (moteur 2.0) passent par GuideRuntime.
-- EN : Saved routes per character; one step tracked at a time. Waypoint via
--      TomTom (arrow) or native map pin. Advances manually, on arrival or on
--      quest events. The add-on never performs game actions.
--      2.0: no guide count limit, no purge; active guide referenced by its
--      stable key; pack guides go through GuideRuntime.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Nav = {}
addon.Nav = Nav

local currentUID, nativeSet, armed = nil, false, false
addon.navMode = "none"

local function data() return addon.characterData() end

function Nav.Routes()
    local character = data()
    if type(character.routes) ~= "table" then character.routes = {} end
    return character.routes
end

-- Recalcule la copie numérique activeRoute depuis la clé stable (lecture par
-- une 1.x en cas de retour arrière). / Recompute the numeric copy from the key.
function Nav.SyncActiveIndex()
    local character = data()
    local active = character.activeGuide
    if type(active) == "table" and active.kind == "personal" then
        local index = addon.Store.PersonalIndex(active.id)
        character.activeRoute = index
        if not index then character.activeGuide = nil end
    elseif active == nil and type(character.activeRoute) == "number" then
        local route = Nav.Routes()[character.activeRoute]
        if route then
            character.activeGuide = {kind = "personal", id = addon.Store.EnsurePersonalId(route)}
        else
            character.activeRoute = nil
        end
    else
        character.activeRoute = nil
    end
end

function Nav.Active()
    local character = data()
    local active = character.activeGuide
    if type(active) ~= "table" then
        if type(character.activeRoute) ~= "number" then return nil end
        Nav.SyncActiveIndex()
        active = character.activeGuide
        if type(active) ~= "table" then return nil end
    end
    if active.kind == "personal" then
        local routes = Nav.Routes()
        local index = character.activeRoute
        local route = type(index) == "number" and routes[index] or nil
        if not route or route.id ~= active.id then
            index, route = addon.Store.PersonalIndex(active.id)
            character.activeRoute = index
        end
        return route, index
    elseif active.kind == "pack" and addon.GuideRuntime then
        return addon.GuideRuntime.ActiveRoute(), nil
    end
    return nil
end

function Nav.ActiveKey()
    local active = data().activeGuide
    if type(active) ~= "table" then return end
    if active.kind == "personal" then return addon.Store.PersonalKey(active.id) end
    if active.kind == "pack" then return addon.Store.PackKey(active.packId, active.guideId) end
end

function Nav.Step()
    local route = Nav.Active()
    if not route then return end
    return route.steps[route.current or 1], route
end

-- -----------------------------------------------------------------------------
-- Repères / waypoints
-- -----------------------------------------------------------------------------
local currentTitle, reasserting, hooked = nil, false, false

local function clearWaypoint()
    local tomtom = rawget(_G, "TomTom")
    if currentUID and type(tomtom) == "table" and tomtom.RemoveWaypoint then
        pcall(tomtom.RemoveWaypoint, tomtom, currentUID)
    end
    currentUID, currentTitle = nil, nil
    if nativeSet and C_Map and C_Map.ClearUserWaypoint then addon.read(C_Map.ClearUserWaypoint) end
    nativeSet = false
end

-- Priorité de la flèche : si un autre add-on (Questie…) redirige la flèche de
-- TomTom pendant un itinéraire, elle est remise sur l'étape actuelle. La
-- dernière cible des autres add-ons est mémorisée pour la rendre à la pause
-- ou à l'arrêt. / Arrow priority; the other add-ons' last target is kept so
-- that it can be restored on pause or stop.
local lastForeign

local function hookTomTom(tomtom)
    if hooked or type(hooksecurefunc) ~= "function" or type(tomtom) ~= "table"
        or type(tomtom.SetCrazyArrow) ~= "function" then return end
    hooked = true
    hooksecurefunc(tomtom, "SetCrazyArrow", function(_, uid, distance, title)
        if reasserting or uid == nil or uid == currentUID then return end
        -- Un de nos repères « toutes les étapes » n'est pas une cible étrangère.
        -- One of our "all steps" pins is not a foreign target.
        if not addon.IsOwnPin(uid) then lastForeign = {uid = uid, distance = distance, title = title} end
        if not currentUID or addon.settings().arrowPriority == false then return end
        if C_Timer and C_Timer.After then C_Timer.After(0, addon.ReassertArrow) else addon.ReassertArrow() end
    end)
end

-- À la connexion : écouter la flèche dès le départ. / Listen from login.
function Nav.InitTomTom()
    hookTomTom(rawget(_G, "TomTom"))
end

-- Rend la flèche à la dernière cible d'un autre add-on, si elle existe encore.
-- Gives the arrow back to the other add-ons' last target, if still valid.
local function restoreForeignArrow()
    local tomtom = rawget(_G, "TomTom")
    if not lastForeign or type(tomtom) ~= "table" or not tomtom.SetCrazyArrow then return false end
    if tomtom.IsValidWaypoint then
        local ok, valid = pcall(tomtom.IsValidWaypoint, tomtom, lastForeign.uid)
        if ok and not valid then return false end
    end
    reasserting = true
    local ok = pcall(tomtom.SetCrazyArrow, tomtom, lastForeign.uid, lastForeign.distance, lastForeign.title)
    reasserting = false
    return ok
end

-- target = {mapID, x, y (0–100), title}
local function setWaypoint(target)
    clearWaypoint()
    if not target or not target.mapID or not target.x then return "none" end
    local mode = addon.settings().nav or "auto"
    local tomtom = rawget(_G, "TomTom")
    if (mode == "auto" or mode == "tomtom") and type(tomtom) == "table" and tomtom.AddWaypoint then
        local ok, uid = pcall(tomtom.AddWaypoint, tomtom, target.mapID, target.x / 100, target.y / 100, {
            title = target.title, persistent = false, minimap = true, world = true, crazy = true,
            cleardistance = 0, from = "Shadsun Quest Export",
        })
        if ok and uid then
            currentUID, currentTitle = uid, target.title
            hookTomTom(tomtom)
            -- La flèche vise ce repère (comme /way), pas le plus proche.
            -- The arrow targets this waypoint (like /way), not the closest one.
            if tomtom.SetCrazyArrow then
                reasserting = true
                pcall(tomtom.SetCrazyArrow, tomtom, uid, addon.settings().arriveDistance or 15, target.title)
                reasserting = false
            end
            return "tomtom"
        end
    end
    if (mode == "auto" or mode == "native") and C_Map and C_Map.SetUserWaypoint
        and type(rawget(_G, "UiMapPoint")) == "table" and UiMapPoint.CreateFromCoordinates then
        if C_Map.CanSetUserWaypointOnMap and addon.read(C_Map.CanSetUserWaypointOnMap, target.mapID) == false then
            return "none"
        end
        local point = addon.read(UiMapPoint.CreateFromCoordinates, target.mapID, target.x / 100, target.y / 100)
        if point and pcall(C_Map.SetUserWaypoint, point) then
            nativeSet = true
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                addon.read(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
            end
            return "native"
        end
    end
    return "none"
end

-- Toutes les étapes du guide sur la carte du monde (option, TomTom requis) :
-- repères sans flèche ni minicarte, retirés au changement d'étape.
-- All guide steps on the world map (option, needs TomTom): no arrow.
local pinUIDs = {}
local function clearPins()
    local tomtom = rawget(_G, "TomTom")
    for _, uid in ipairs(pinUIDs) do
        if type(tomtom) == "table" and tomtom.RemoveWaypoint then pcall(tomtom.RemoveWaypoint, tomtom, uid) end
    end
    pinUIDs = {}
end
local function setPins(route)
    clearPins()
    local tomtom = rawget(_G, "TomTom")
    -- Option permanente, ou vue « toutes les étapes » du cadre de suivi (aussi sur la minicarte).
    -- Permanent option, or the tracker's "all steps" view (also on the minimap).
    local overview = addon.routeOverview == true
    if not route or not (addon.settings().mapPins or overview) or type(tomtom) ~= "table" or not tomtom.AddWaypoint then return end
    local target = addon.currentTarget
    for index, step in ipairs(route.steps) do
        local onTarget = target and target.mapID == step.mapID and target.x == step.x and target.y == step.y
        if index > (route.current or 1) and step.x and step.mapID and not step.done and not onTarget then
            local ok, uid = pcall(tomtom.AddWaypoint, tomtom, step.mapID, step.x / 100, step.y / 100, {
                title = T("Étape %d", index) .. ((step.text and step.text ~= "") and (" · " .. step.text) or ""),
                persistent = false, minimap = overview, world = true, crazy = false, cleardistance = 0,
                from = "Shadsun Quest Export",
            })
            if ok and uid and uid ~= currentUID then pinUIDs[#pinUIDs + 1] = uid end
        end
    end
end

function addon.IsOwnPin(uid)
    for _, pin in ipairs(pinUIDs) do if pin == uid then return true end end
    return false
end

-- Remet la flèche sur l'étape en cours ; si TomTom a retiré notre repère,
-- il est reposé. / Puts the arrow back on the current step; re-adds our
-- waypoint if TomTom removed it.
function addon.ReassertArrow()
    local tomtom = rawget(_G, "TomTom")
    if type(tomtom) ~= "table" or not currentUID or Nav.IsPaused() then return end
    if addon.settings().arrowPriority == false then return end
    if tomtom.IsValidWaypoint then
        local ok, valid = pcall(tomtom.IsValidWaypoint, tomtom, currentUID)
        if ok and valid == false then
            currentUID = nil
            setWaypoint(addon.currentTarget)
            return
        end
    end
    if tomtom.SetCrazyArrow then
        reasserting = true
        pcall(tomtom.SetCrazyArrow, tomtom, currentUID, addon.settings().arriveDistance or 15, currentTitle)
        reasserting = false
    end
end

local function stepTitle(step, route)
    return T("Étape %d/%d", route.current or 1, #route.steps) .. " · " .. addon.Route.ActionLabel(step.action)
        .. ((step.text and step.text ~= "") and (" · " .. step.text) or "")
end

local function playerPosition()
    local mapID = C_Map and addon.read(C_Map.GetBestMapForUnit, "player")
    if not mapID then return end
    local position = addon.read(C_Map.GetPlayerMapPosition, mapID, "player")
    local x, y
    if position and position.GetXY then x, y = position:GetXY() end
    return mapID, x and x * 100, y and y * 100
end

-- Cible de l'étape : ses coordonnées, sinon (vol) le maître de vol le plus
-- proche connu de QuestieDB sur la carte du joueur.
-- Step target: its coordinates, else (flight) the nearest flight master.
local function targetFor(step, route)
    if not step then return end
    if step.x and step.mapID then
        return {mapID = step.mapID, x = step.x, y = step.y, title = stepTitle(step, route)}
    end
    if step.action == "fly" and addon.Questie.Available() then
        local mapID, x, y = playerPosition()
        local master = mapID and addon.Questie.NearestFlightMaster(mapID, x, y)
        if master then
            return {mapID = master.mapID, x = master.x, y = master.y, dynamic = true,
                title = stepTitle(step, route) .. " · " .. T("maître de vol : %s", master.name or "?"), name = master.name}
        end
    end
end

function Nav.Target() return addon.currentTarget end

function Nav.IsPaused()
    return Nav.Active() ~= nil and data().routePaused == true
end

function Nav.Refresh()
    local step, route = Nav.Step()
    armed, addon.zoneArmed = false, false
    local hadOurs = currentUID ~= nil
    if step and Nav.IsPaused() then
        -- En pause : aucun repère de l'add-on. / Paused: no waypoint of ours.
        addon.currentTarget = targetFor(step, route)
        clearWaypoint()
        addon.navMode = "paused"
        setPins(nil)
        if hadOurs then restoreForeignArrow() end
    else
        clearPins()
        addon.currentTarget = targetFor(step, route)
        addon.navMode = step and setWaypoint(addon.currentTarget) or (clearWaypoint() or "none")
        if not step and hadOurs then restoreForeignArrow() end
        setPins(step and route)
        -- Ajouter des points peut déplacer la flèche : elle revient sur l'étape.
        -- Adding pins may move the arrow: put it back on the step.
        if step and addon.navMode == "tomtom" then addon.ReassertArrow() end
    end
    if addon.UpdateTracker then addon.UpdateTracker() end
    if addon.UpdateTarget then addon.UpdateTarget() end
    if addon.ClearExportCache then addon.ClearExportCache() end
end

-- -----------------------------------------------------------------------------
-- Gestion des itinéraires / route management
-- -----------------------------------------------------------------------------
-- Étape déjà faite d'après le journal et l'historique des quêtes.
-- Step already done according to the quest log and history.
local function questState(questID)
    local log = C_QuestLog
    if not log then return false, false, false end
    local completed = addon.read(log.IsQuestFlaggedCompleted, questID) == true
    local index = addon.read(log.GetLogIndexForQuestID, questID)
    local inLog = type(index) == "number" and index > 0
    if not inLog and log.IsOnQuest then inLog = addon.read(log.IsOnQuest, questID) == true end
    local objectives = inLog and addon.read(log.IsComplete, questID) == true
    return completed, inLog, objectives
end

function Nav.StepDone(step)
    -- Fait, passé, non applicable, ou fin observée (3.0 : plusieurs quêtes et objets).
    -- Done, skipped, inapplicable, or observed completion.
    return addon.RouteLogic.Passable(step)
end

-- Marque les étapes faites (même en avance) et avance au premier pas utile.
-- Marks done steps (even ahead) and moves to the first useful step.
function Nav.SkipDone(route, from)
    if not route or route.engine or addon.settings().skipDone == false then return 0 end
    local logic = addon.RouteLogic
    local skipped = 0
    for _, step in ipairs(route.steps) do
        if not step.done and logic.Observed(step) == true and logic.Eval(step.condition) ~= false then
            step.done = true
            step.doneAhead = true
        end
    end
    local index = from or route.current or 1
    while route.steps[index] and Nav.StepDone(route.steps[index]) do
        index = index + 1
        skipped = skipped + 1
    end
    if route.steps[index] then route.current = index end
    return skipped
end

-- Passer l'étape avec un motif (jamais « faite »). / Skip with a reason.
function Nav.Skip(reason)
    local route = Nav.Active()
    if route and route.engine then return addon.GuideRuntime.Skip(reason) end
    local step = Nav.Step()
    if not step then return end
    step.skipped = reason and reason ~= "" and reason or T("Autre raison")
    Nav.Next()
end

-- Réinitialiser l'étape en cours (ni faite ni passée). / Reset the current step.
function Nav.ResetStep(index)
    local route = Nav.Active()
    if route and route.engine then return addon.GuideRuntime.Unmark() end
    if not route then return end
    local step = route.steps[index or route.current or 1]
    if not step then return end
    step.done, step.skipped, step.doneAhead = nil, nil, nil
    Nav.Refresh()
end

-- Son discret et message à chaque changement d'étape (option).
-- Soft sound and chat message on each step change (option).
local function announce()
    local step, route = Nav.Step()
    if not step or addon.settings().announce == false then return end
    if PlaySound then
        local kit = SOUNDKIT and (SOUNDKIT.MAP_PING or SOUNDKIT.IG_QUEST_LIST_OPEN) or 3175
        pcall(PlaySound, kit)
    end
    addon.message(T("Étape %d/%d", route.current or 1, #route.steps) .. " · " .. addon.Route.ActionLabel(step.action)
        .. ((step.text and step.text ~= "") and (" · " .. step.text) or ""))
end

Nav.Announce = function() announce() end

-- Active un élément de la bibliothèque par sa clé (personnel, partagé, pack).
-- Activates a library item by key.
function Nav.ActivateKey(key)
    local kind, a, b = addon.Store.ParseKey(key)
    if kind == "personal" then
        local index = addon.Store.PersonalIndex(a)
        if index then Nav.Activate(index); return true end
    elseif kind == "shared" then
        local id = addon.Store.CopySharedToCharacter(a)
        local index = id and addon.Store.PersonalIndex(id)
        if index then
            addon.message(T("Guide partagé copié dans ce personnage."))
            Nav.Activate(index)
            return true
        end
    elseif kind == "pack" then
        return addon.GuideRuntime.Activate(a, b)
    end
    return false
end

-- Ajouts : en tête de liste, avec un identifiant stable ; aucune limite de
-- nombre et aucune suppression d'ancien guide. / Additions: no limit, no purge.
local function insertRoute(route)
    addon.Store.EnsurePersonalId(route)
    table.insert(Nav.Routes(), 1, route)
    Nav.SyncActiveIndex()
    if addon.Store then addon.Store.Touch(addon.Store.PersonalKey(route.id)) end
    return route
end

function Nav.Duplicate(index)
    local source = Nav.Routes()[index]
    if not source then return end
    local copy = addon.Route.Parse(addon.Route.ToText(source, false))
    copy.title = (source.title or T("Sans titre")) .. " " .. T("(copie)")
    copy.current, copy.created = 1, time()
    copy.folderId = source.folderId
    insertRoute(copy)
    return copy
end

-- Ajoute un guide à la bibliothèque sans le démarrer (en tête de liste).
-- Adds a guide to the library without starting it (at the top).
function Nav.AddGuide(route, title)
    route.current = 1
    route.created = time()
    route.title = title or route.title or T("Itinéraire du %s", date("%Y-%m-%d %H:%M"))
    insertRoute(route)
    return 1
end

function Nav.Save(route)
    if addon.GuideRuntime then addon.GuideRuntime.Suspend() end
    route.current = 1
    route.created = time()
    route.title = route.title or T("Itinéraire du %s", date("%Y-%m-%d %H:%M"))
    insertRoute(route)
    data().activeGuide = {kind = "personal", id = route.id}
    Nav.SyncActiveIndex()
    data().routePaused = nil
    local skipped = Nav.SkipDone(route, 1)
    if skipped > 0 then addon.message(T("%d étape(s) déjà faite(s) sautée(s).", skipped)) end
    Nav.Refresh()
    announce()
    return route
end

function Nav.Activate(index)
    local route = Nav.Routes()[index]
    if route then
        if addon.GuideRuntime then addon.GuideRuntime.Suspend() end
        data().activeGuide = {kind = "personal", id = addon.Store.EnsurePersonalId(route)}
        Nav.SyncActiveIndex()
        data().routePaused = nil
        route.finished = nil
        addon.Store.Touch(addon.Store.PersonalKey(route.id))
        Nav.SkipDone(route)
        Nav.Refresh()
        announce()
    end
end

function Nav.Go(index, silent)
    local route = Nav.Active()
    if route and route.engine then return addon.GuideRuntime.GoToIndex(index) end
    if not route or #route.steps == 0 then return end
    route.current = math.max(1, math.min(#route.steps, index))
    Nav.Refresh()
    if not silent then announce() end
end

function Nav.Next()
    local route = Nav.Active()
    if route and route.engine then return addon.GuideRuntime.Next() end
    if not route then return end
    -- L'étape quittée est faite ; on saute aussi celles déjà faites ensuite.
    -- The left step is done; already-done following steps are skipped too.
    local leaving = route.steps[route.current or 1]
    if leaving and not leaving.skipped and addon.RouteLogic.Eval(leaving.condition) ~= false then leaving.done = true end
    local nextIndex = (route.current or 1) + 1
    while addon.settings().skipDone ~= false and route.steps[nextIndex] and Nav.StepDone(route.steps[nextIndex]) do
        local nextStep = route.steps[nextIndex]
        if not nextStep.skipped and addon.RouteLogic.Eval(nextStep.condition) ~= false then nextStep.done = true end
        nextIndex = nextIndex + 1
    end
    if nextIndex > #route.steps then
        route.finished = true
        addon.message(T("Itinéraire terminé : %s", route.title or ""))
        Nav.Stop()
        return
    end
    Nav.Go(nextIndex)
end

function Nav.Prev()
    local route = Nav.Active()
    if route and route.engine then return addon.GuideRuntime.Prev() end
    if not route then return end
    local index = math.max(1, (route.current or 1) - 1)
    if route.steps[index] then route.steps[index].done, route.steps[index].skipped = nil, nil end
    Nav.Go(index)
end

function Nav.Pause()
    if not Nav.Active() then return end
    data().routePaused = true
    Nav.Refresh()
    addon.message(T("Itinéraire en pause : la flèche revient à son repère précédent."))
end

function Nav.Resume()
    if not Nav.Active() then return end
    data().routePaused = nil
    Nav.Refresh()
    announce()
end

-- Arrête le suivi sans effacer l'itinéraire. / Stops tracking, keeps the route.
function Nav.Stop()
    if addon.GuideRuntime then addon.GuideRuntime.Suspend() end
    data().activeGuide = nil
    data().activeRoute = nil
    data().routePaused = nil
    addon.routeOverview = nil
    clearPins()
    Nav.Refresh()
end

-- Suppression demandée par le joueur (la seule qui retire un guide).
-- Player-requested deletion (the only way a guide is removed).
function Nav.Delete(index)
    local routes = Nav.Routes()
    local route = routes[index]
    if not route then return end
    local active = data().activeGuide
    table.remove(routes, index)
    if type(active) == "table" and active.kind == "personal" and active.id == route.id then
        data().activeGuide = nil
    end
    Nav.SyncActiveIndex()
    if addon.Store then
        local key = addon.Store.PersonalKey(route.id or "")
        addon.Store.SetFavorite(key, false)
        addon.Store.SetArchived(key, false)
        addon.Store.Log("delete", route.title or "?")
    end
    Nav.Refresh()
end

-- -----------------------------------------------------------------------------
-- Distance et passage automatique / distance and auto-advance
-- -----------------------------------------------------------------------------
function Nav.Distance(step)
    step = step or addon.currentTarget
    if not step or not step.mapID or not step.x or not C_Map then return end
    local position = addon.read(C_Map.GetPlayerMapPosition, step.mapID, "player")
    if not position or not position.GetXY then return end
    local px, py = position:GetXY()
    if type(px) ~= "number" or (px == 0 and py == 0) then return end
    if C_Map.GetWorldPosFromMapPos and type(rawget(_G, "CreateVector2D")) == "function" then
        local _, here = addon.read(C_Map.GetWorldPosFromMapPos, step.mapID, CreateVector2D(px, py))
        local _, there = addon.read(C_Map.GetWorldPosFromMapPos, step.mapID, CreateVector2D(step.x / 100, step.y / 100))
        if here and there and here.GetXY and there.GetXY then
            local hx, hy = here:GetXY()
            local tx, ty = there:GetXY()
            return math.sqrt((hx - tx) ^ 2 + (hy - ty) ^ 2)
        end
    end
end

-- Actions qui se terminent en arrivant sur le point (sans quête liée pour
-- certaines) ; vol, bateau et foyer se terminent en arrivant dans la zone.
-- Actions completed on reaching the point; flight, boat and hearth complete
-- on reaching the step's zone.
local arrivalActions = {go = true, train = true, shop = true}
local questActions = {accept = true, turnin = true, talk = true}
local zoneActions = {fly = true, boat = true, hearth = true}

local function arrivalApplies(step)
    if not step.x then return false end
    if arrivalActions[step.action] then return true end
    return questActions[step.action] and not step.quest
end

-- La carte du joueur (ou une carte parente) est-elle celle de l'étape ?
-- Is the player's map (or a parent map) the step's map?
local function inStepZone(step)
    local mapID = C_Map and addon.read(C_Map.GetBestMapForUnit, "player")
    for _ = 1, 4 do
        if not mapID then return false end
        if mapID == step.mapID then return true end
        local info = addon.mapInfo(mapID)
        mapID = info and info.parentMapID
    end
    return false
end

local function zoneApplies(step)
    return step.mapID and (zoneActions[step.action] or (step.action == "go" and not step.x))
end

local lastCheck = 0
function Nav.Tick()
    local step = Nav.Step()
    if not step or Nav.IsPaused() then return end
    -- Toutes les 2 s : notre repère existe-t-il encore dans TomTom ?
    -- Every 2 s: does our waypoint still exist in TomTom?
    local now = addon.read(GetTime) or 0
    if currentUID and now - lastCheck >= 2 then
        lastCheck = now
        local tomtom = rawget(_G, "TomTom")
        if type(tomtom) == "table" and tomtom.IsValidWaypoint then
            local ok, valid = pcall(tomtom.IsValidWaypoint, tomtom, currentUID)
            if ok and valid == false then
                currentUID = nil
                setWaypoint(addon.currentTarget)
            end
        end
    end
    local settings = addon.settings()
    if step.engine then
        -- Guide de pack : l'arrivée est transmise au moteur (déplacement seul).
        if settings.autoArrive ~= false and step.arrivalZone and step.mapID then
            if not inStepZone(step) then addon.zoneArmed = true
            elseif addon.zoneArmed then addon.zoneArmed = false; addon.GuideRuntime.OnArrival("zone", step); return end
        end
        local distance = Nav.Distance()
        addon.lastDistance = distance
        if distance and settings.autoArrive ~= false and step.arrivalPoint then
            local radius = step.radiusYards or settings.arriveDistance or 15
            if distance > radius * 1.5 then armed = true end
            if armed and distance <= radius then armed = false; addon.GuideRuntime.OnArrival("point", step); return end
        end
        if addon.UpdateTracker then addon.UpdateTracker(true) end
        return
    end
    -- Passage à l'arrivée dans la zone (vol, bateau, foyer, aller sans point).
    -- Armé seulement après avoir été hors de la zone.
    if settings.autoArrive ~= false and zoneApplies(step) then
        if not inStepZone(step) then
            addon.zoneArmed = true
        elseif addon.zoneArmed then
            Nav.Next()
            return
        end
    end
    local distance = Nav.Distance()
    addon.lastDistance = distance
    if distance and settings.autoArrive ~= false and arrivalApplies(step) then
        local radius = settings.arriveDistance or 15
        -- Armé seulement après avoir été loin du point : évite d'enchaîner des
        -- étapes au même endroit. / Armed only after being away from the point.
        if distance > radius * 1.5 then armed = true end
        if armed and distance <= radius then Nav.Next() return end
    end
    if addon.UpdateTracker then addon.UpdateTracker(true) end
end

-- Changement de zone : la cible « maître de vol le plus proche » est recalculée.
-- Zone change: the nearest-flight-master target is recomputed.
function Nav.OnZoneChanged()
    local target = addon.currentTarget
    local step, route = Nav.Step()
    if step and step.action == "fly" and not step.x then
        local newTarget = targetFor(step, route)
        if not target or not newTarget or newTarget.mapID ~= target.mapID or newTarget.x ~= target.x then
            addon.currentTarget = newTarget
            addon.navMode = setWaypoint(newTarget)
            if addon.UpdateTracker then addon.UpdateTracker() end
        end
    end
end

-- Événements de quêtes et de sacs : l'étape en cours avance quand sa fin est
-- observée ; les étapes suivantes faites en avance sont repérées (3.0).
-- Quest and bag events: the current step advances on observed completion;
-- later steps done ahead are detected.
local pendingCheck = false
function Nav.OnQuestEvent(event, ...)
    local route = Nav.Active()
    if route and route.engine then return addon.GuideRuntime.OnEvent(event) end
    local logic = addon.RouteLogic
    if event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN" then
        for index = 1, select("#", ...) do
            local id = select(index, ...)
            if type(id) == "number" and id > 0 then
                if event == "QUEST_ACCEPTED" then logic.seenAccepted[id] = true else logic.seenTurnedIn[id] = true end
            end
        end
    end
    if addon.settings().autoQuest == false or Nav.IsPaused() or not route then return end
    local immediate = event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN"
    if pendingCheck and not immediate then return end
    pendingCheck = not immediate
    local function run()
        pendingCheck = false
        local active = Nav.Active()
        if not active or active.engine or Nav.IsPaused() then return end
        local step = active.steps[active.current or 1]
        if not step then return end
        -- Étapes en avance (affichées « faite en avance » dans la liste).
        for index = (active.current or 1) + 1, #active.steps do
            local other = active.steps[index]
            if not other.done and logic.Observed(other) == true and logic.Eval(other.condition) ~= false then
                other.done, other.doneAhead = true, true
            end
        end
        if logic.Observed(step) == true then Nav.Next() else Nav.Refresh() end
    end
    if immediate or not (C_Timer and C_Timer.After) then run() else C_Timer.After(0.3, run) end
end

-- -----------------------------------------------------------------------------
-- Catégorie d'export / export category
-- -----------------------------------------------------------------------------
function addon.appendRoute(lines)
    addon.section(lines, T("Itinéraire en cours"))
    local route = Nav.Active()
    if not route then
        lines[#lines + 1] = T("Aucun itinéraire actif.")
        return
    end
    lines[#lines + 1] = T("Titre : %s | Étape actuelle : %d/%d", route.title or "?", route.current or 1, #route.steps)
    if route.engine then
        -- Guide de pack : étape actuelle et suivantes (l'export v2 donne tout).
        lines[#lines + 1] = T("Pack : %s · guide %s · révision %s", route.packId or "?", route.guideId or "?", route.revision or "?")
        local from, to = route.current or 1, math.min(#route.steps, (route.current or 1) + 15)
        for index = from, to do
            local step = route.steps[index]
            addon.cite(step.mapID)
            lines[#lines + 1] = addon.Route.StepToText(step, index) .. (step.stateLabel and (" | " .. step.stateLabel) or "")
        end
        return
    end
    for _, step in ipairs(route.steps) do addon.cite(step.mapID) end
    lines[#lines + 1] = addon.Route.ToText(route, true)
end

-- Raccourcis clavier (Bindings.xml) / key bindings
function ShadsunQuestExport_RouteNext() Nav.Next() end
function ShadsunQuestExport_RoutePrev() Nav.Prev() end
function ShadsunQuestExport_RouteWindow() if addon.ToggleRouteWindow then addon.ToggleRouteWindow() end end
