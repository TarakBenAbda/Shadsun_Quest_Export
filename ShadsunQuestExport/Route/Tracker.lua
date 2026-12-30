-- =============================================================================
-- Shadsun Quest Export — Route/Tracker.lua
-- Auteur : Tarak Ben Abda – novembre 2026 (sections structurées : décembre 2026)
-- FR : Cadre de suivi déplaçable et redimensionnable (largeur) : icône de
--      l'action, étape et niveau, barre de progression, texte complet avec
--      retour à la ligne (la hauteur suit le texte), zone, coordonnées,
--      distance, repère utilisé, aide quand l'étape n'a pas de point, puis
--      Précédente, Suivante, Liste et Arrêter. Une minuterie (0,5 s) mesure
--      la distance et la zone pour le passage automatique.
-- EN : Movable, width-resizable tracker with icon, progress bar, full
--      wrapped text and a 0.5 s ticker for auto-advance.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local tracker

local navLabels = {tomtom = "TomTom", native = "repère natif", none = "sans repère", paused = "en pause"}
local MIN_WIDTH, MAX_WIDTH = 260, 640

-- Hauteur : au moins celle du texte ; si tu agrandis le cadre vers le bas,
-- l'espace gagné affiche davantage d'étapes suivantes (10 au plus).
-- Height: at least the text's; extra height shows more upcoming steps.
local MAX_PREVIEW = 10

local function layout()
    if not tracker then return end
    local width = tracker:GetWidth()
    local inner = width - 20
    tracker.text:SetWidth(inner)
    tracker.details:SetWidth(inner)
    tracker.place:SetWidth(inner)
    tracker.hint:SetWidth(inner)
    tracker.preview:SetWidth(inner)
    tracker.bar:SetWidth(math.max(1, inner * (tracker.progress or 0)))
    if tracker.isSizing then return end -- pendant le glissement : la souris décide

    local base = 10 + 22 + 8
    base = base + math.ceil(tracker.text:GetStringHeight() or 12) + 4
    if tracker.details:IsShown() then base = base + math.ceil(tracker.details:GetStringHeight() or 10) + 4 end
    base = base + math.ceil(tracker.place:GetStringHeight() or 10) + 2
    if tracker.hint:IsShown() then base = base + math.ceil(tracker.hint:GetStringHeight() or 10) + 2 end
    base = base + 34
    base = base + 24 -- seconde rangée de boutons / second button row

    local lines = tracker.previewLines or {}
    local function previewHeight(count)
        if count <= 0 then
            tracker.preview:SetText("")
            return 0
        end
        local shown = {}
        for index = 1, count do shown[index] = lines[index] end
        tracker.preview:SetText(T("Ensuite :") .. "\n" .. table.concat(shown, "\n"))
        return math.ceil(tracker.preview:GetStringHeight() or 10) + 4
    end
    local userHeight = addon.characterData().trackerHeight
    local count = math.min(#lines, addon.settings().previewCount or 2)
    if addon.StepView.Prefs().mode == "compact" then count = math.min(count, 1) end
    local height = base + previewHeight(count)
    while type(userHeight) == "number" and count < math.min(#lines, MAX_PREVIEW) do
        local taller = base + previewHeight(count + 1)
        if taller > userHeight then
            previewHeight(count)
            break
        end
        count, height = count + 1, taller
    end
    tracker.preview:SetShown(count > 0)
    tracker:SetHeight(math.max(height, type(userHeight) == "number" and userHeight or 0))
    if addon.PlaceTargetButton then addon.PlaceTargetButton() end
end

function addon.TrackerFrame() return tracker end

local function create()
    tracker = CreateFrame("Frame", "ShadsunQuestExportTracker", UIParent, "BackdropTemplate")
    local savedWidth = addon.characterData().trackerWidth
    tracker:SetSize(type(savedWidth) == "number" and savedWidth or 340, 110)
    tracker:SetFrameStrata("MEDIUM")
    tracker:SetClampedToScreen(true)
    tracker:SetMovable(true)
    tracker:EnableMouse(true)
    tracker:RegisterForDrag("LeftButton")
    tracker:SetBackdrop(W.BACKDROP)
    tracker:SetBackdropColor(0.05, 0.06, 0.08, 0.88)
    tracker:SetBackdropBorderColor(0.72, 0.58, 0.32, 0.9)
    tracker:SetScript("OnDragStart", tracker.StartMoving)
    tracker:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        if point then addon.characterData().trackerPoint = {point, relativePoint, x, y} end
        if addon.PlaceTargetButton then addon.PlaceTargetButton() end
    end)
    local saved = addon.characterData().trackerPoint
    if type(saved) == "table" and type(saved[1]) == "string" and type(saved[3]) == "number" then
        tracker:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        tracker:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -260, -220)
    end

    local icon = tracker:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("TOPLEFT", 10, -10)
    tracker.icon = icon
    local title = tracker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    title:SetPoint("RIGHT", -84, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    tracker.title = title
    -- Bouton « toutes les étapes sur la carte » (icône), second clic : vue normale.
    -- "All steps on the map" button (icon); second click: default view.
    local mapButton = CreateFrame("Button", nil, tracker)
    mapButton:SetSize(20, 20)
    mapButton:SetPoint("TOPRIGHT", -10, -11)
    local mapIcon = mapButton:CreateTexture(nil, "ARTWORK")
    mapIcon:SetAllPoints(mapButton)
    mapIcon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    mapIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    mapButton.icon = mapIcon
    local mapGlow = mapButton:CreateTexture(nil, "OVERLAY")
    mapGlow:SetPoint("TOPLEFT", -2, 2)
    mapGlow:SetPoint("BOTTOMRIGHT", 2, -2)
    mapGlow:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.35)
    mapGlow:Hide()
    mapButton.glow = mapGlow
    mapButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    mapButton:SetScript("OnClick", function()
        addon.MapOverlay.Toggle()
        addon.UpdateTracker()
    end)
    mapButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(addon.MapOverlay.IsOn() and T("Revenir à l'affichage normal") or T("Afficher toutes les étapes sur la carte"))
        GameTooltip:AddLine(T("Un repère TomTom pour chaque étape restante, sur la carte et la minicarte. La flèche reste sur l'étape en cours."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    mapButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    tracker.mapButton = mapButton
    local level = tracker:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    level:SetPoint("RIGHT", mapButton, "LEFT", -6, 0)
    tracker.level = level

    -- Barre de progression dorée / gold progress bar
    local track = tracker:CreateTexture(nil, "ARTWORK")
    track:SetHeight(3)
    track:SetPoint("TOPLEFT", 10, -36)
    track:SetPoint("TOPRIGHT", -10, -36)
    track:SetColorTexture(1, 1, 1, 0.08)
    local bar = tracker:CreateTexture(nil, "OVERLAY")
    bar:SetHeight(3)
    bar:SetPoint("TOPLEFT", track, "TOPLEFT")
    bar:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.9)
    tracker.bar = bar

    local text = tracker:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 10, -44)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    tracker.text = text
    -- Description détaillée de l'étape (facultative), sous l'étape courte.
    -- Optional detailed description, under the short step text.
    local details = tracker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    details:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -4)
    details:SetJustifyH("LEFT")
    details:SetWordWrap(true)
    details:SetTextColor(0.84, 0.80, 0.68)
    details:Hide()
    tracker.details = details
    local place = tracker:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    place:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -4)
    place:SetJustifyH("LEFT")
    place:SetWordWrap(true)
    tracker.place = place
    local hint = tracker:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", place, "BOTTOMLEFT", 0, -2)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    tracker.hint = hint
    -- Aperçu des étapes suivantes / next steps preview
    local preview = tracker:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    preview:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -4)
    preview:SetJustifyH("LEFT")
    preview:SetWordWrap(true)
    tracker.preview = preview

    local previous = W.Button(tracker, "<", function() addon.Nav.Prev() end, 30, {small = true})
    previous:SetPoint("BOTTOMLEFT", 8, 8)
    local nextButton = W.Button(tracker, ">", function() addon.Nav.Next() end, 30, {small = true})
    nextButton:SetPoint("LEFT", previous, "RIGHT", 4, 0)
    local list = W.Button(tracker, T("Liste"), function() addon.ToggleRouteWindow() end, 56, {small = true})
    list:SetPoint("LEFT", nextButton, "RIGHT", 4, 0)
    local stop = W.Button(tracker, T("Arrêter"), function() addon.Nav.Stop() end, 60, {small = true})
    stop:SetPoint("BOTTOMRIGHT", -22, 8)
    -- Pause : la flèche de TomTom revient à ce qu'elle suivait avant (Questie…),
    -- l'itinéraire et sa position sont gardés. / Pause: TomTom's arrow returns
    -- to what it followed before; the route and its position are kept.
    local pause = W.Button(tracker, T("Reprendre"), function()
        if addon.Nav.IsPaused() then addon.Nav.Resume() else addon.Nav.Pause() end
    end, 60, {small = true, tooltip = T("Pause : la flèche revient à Questie ou à ton repère précédent ; l'itinéraire reste là où tu en es.")})
    pause:SetPoint("RIGHT", stop, "LEFT", -4, 0)
    tracker.pause = pause

    -- Guides de packs (2.0) : « Fait » (confirmation si une quête n'est pas
    -- observée terminée) et « Passer » avec un motif choisi dans une liste.
    -- Pack guides: "Done" (confirmation when needed) and "Skip" with a reason.
    local done = W.Button(tracker, T("Fait"), function()
        local route = addon.Nav.Active()
        if not route or not route.engine then return end
        local stepId = addon.GuideRuntime.CurrentStepId()
        local confirmed = tracker.confirmStep ~= nil and tracker.confirmStep == stepId
        local result = addon.GuideRuntime.Done(confirmed)
        if result and result.needsConfirm then
            tracker.confirmStep = stepId
            addon.message(T("Pas encore observé : %s. Clique de nouveau sur « Fait » pour confirmer.", table.concat(result.reasons, ", ")))
            addon.UpdateTracker()
        else
            tracker.confirmStep = nil
        end
    end, 56, {small = true, tooltip = T("Marquer l'étape faite. Si le jeu ne l'observe pas (quête non rendue…), un second clic confirme.")})
    done:SetPoint("BOTTOMLEFT", 8, 32)
    tracker.done = done
    local skip = W.Dropdown(tracker, {{"__none", T("Passer…")}, {"already", T("Déjà faite autrement")},
        {"notime", T("Pas le temps")}, {"unavailable", T("Indisponible dans le jeu")}, {"other", T("Autre raison")}},
        function() return "__none" end, function(value)
            if value == "__none" then return end
            local labels = {already = T("Déjà faite autrement"), notime = T("Pas le temps"),
                unavailable = T("Indisponible dans le jeu"), other = T("Autre raison")}
            addon.GuideRuntime.Skip(labels[value])
        end, 110, T("Passer l'étape avec un motif : elle n'est pas marquée faite, ce qui en dépend reste bloqué."))
    skip:SetPoint("LEFT", done, "RIGHT", 4, 0)
    tracker.skip = skip

    -- Itinéraires personnels (3.0) : menu « Actions… » (passer avec un motif,
    -- réinitialiser, flèche TomTom, aller à une étape, résumé du donjon) et
    -- bouton « Messages » (messages de groupe avec vrais liens).
    -- Personal routes: "Actions..." menu and "Messages" button.
    local actions = W.Dropdown(tracker, function() return addon.TrackerActions() end,
        function() return "__none" end, function(value) addon.TrackerAction(value) end, 110,
        T("Passer avec un motif, réinitialiser l'étape, remettre la flèche, aller à une étape, résumé du donjon."))
    actions:SetPoint("BOTTOMLEFT", 8, 32)
    tracker.actions = actions
    local messages = W.Button(tracker, T("Messages"), function() addon.ShowMessages() end, 70,
        {small = true, tooltip = T("Messages de groupe (recrutement, une fois groupé, au chef) avec de vrais liens de quêtes.")})
    messages:SetPoint("BOTTOMRIGHT", -22, 32)
    tracker.messages = messages

    W.ResizeGrip(tracker, MIN_WIDTH, 80, MAX_WIDTH, 700, function(width, height)
        addon.characterData().trackerWidth = width
        addon.characterData().trackerHeight = height
        layout()
    end)
    tracker:SetScript("OnSizeChanged", function() layout() end)
end

-- fromTick : seule la ligne de lieu change. / Only the place line changes.
-- Masquage en combat ou en donjon (options). / Hidden in combat or instances.
local function hiddenByContext()
    local settings = addon.settings()
    if settings.hideInCombat and addon.read(InCombatLockdown) then return true end
    if settings.hideInInstance then
        local inInstance = addon.read(IsInInstance)
        if inInstance then return true end
    end
    return false
end

function addon.UpdateTracker(fromTick)
    local step, route = addon.Nav.Step()
    local show = step and addon.settings().showTracker ~= false and not hiddenByContext()
        and not addon.characterData().trackerHidden
    if not show then
        if tracker then tracker:Hide() end
        if addon.UpdateTarget and not fromTick then addon.UpdateTarget() end
        return
    end
    if not tracker then create() end
    local target = addon.currentTarget
    if not fromTick then
        tracker.icon:SetTexture(W.ActionIcon(step.action))
        local paused = addon.Nav.IsPaused()
        W.SetButtonText(tracker.pause, paused and T("Reprendre") or T("Pause"), 60)
        tracker.pause.height = 20
        tracker.pause:SetHeight(20)
        tracker.title:SetText((paused and ("|cffffb347" .. T("En pause") .. "|r · ") or "")
            .. T("Étape %d/%d", route.current or 1, #route.steps) .. " · " .. addon.Route.ActionLabel(step.action))
        tracker.level:SetText(step.level and T("niv. %s", step.level) or "")
        tracker.mapButton.glow:SetShown(addon.MapOverlay.IsOn())
        tracker.progress = (route.current or 1) / math.max(1, #route.steps)
        local mainText = (step.text and step.text ~= "") and step.text or (route.title or "")
        if route.engine then
            local extra = {}
            for _, line in ipairs(step.actionLines or {}) do extra[#extra + 1] = line end
            if step.counters and #(step.actionLines or {}) == 0 then extra[#extra + 1] = T("Progression : %s", step.counters) end
            if step.blockedReason then extra[#extra + 1] = "|cffffb347" .. T("Pourquoi bloquée : %s", step.blockedReason) .. "|r" end
            local parallel = route.parallel or {}
            if #parallel > 0 then
                extra[#extra + 1] = T("En parallèle :")
                for index = 1, math.min(4, #parallel) do
                    local item = parallel[index]
                    extra[#extra + 1] = ("- %s%s"):format(item.text or "?", item.optional and (" " .. T("(facultatif)")) or "")
                end
            end
            if #extra > 0 then mainText = mainText .. "\n" .. table.concat(extra, "\n") end
        end
        tracker.text:SetText(mainText)
        local details = step.details
        local showDetails = details and details ~= "" and addon.settings().showStepDetails ~= false
        if not route.engine then
            details = table.concat(addon.StepView.Lines(step, route), "\n")
            showDetails = details ~= ""
        end
        tracker.details:SetText(showDetails and details or "")
        tracker.details:SetShown(showDetails and true or false)
        tracker.place:ClearAllPoints()
        tracker.place:SetPoint("TOPLEFT", showDetails and tracker.details or tracker.text, "BOTTOMLEFT", 0, -4)
        tracker.engineRow = route.engine and true or nil
        tracker.done:SetShown(route.engine and true or false)
        tracker.skip:SetShown(route.engine and true or false)
        tracker.actions:SetShown(not route.engine)
        tracker.actions:Refresh()
        addon.ApplyTrackerStyle()
        -- Aide quand l'étape n'a pas de point précis. / Help when no exact point.
        local hint
        if route.engine and route.review then
            hint = T("Relecture d'une étape précédente : > pour revenir à l'étape en cours.")
        elseif route.engine and route.loopPending then
            hint = T("Condition de boucle non vérifiable : « Fait » pour continuer.")
        elseif route.engine and tracker.confirmStep == step.stepId then
            hint = T("Clique de nouveau sur « Fait » pour confirmer.")
        elseif route.engine and step.mapID and not step.x and step.arrivalZone then
            hint = T("Étape suivante en arrivant dans la zone : %s.", addon.Zones.Name(step.mapID) or "?")
        elseif route.engine and not step.x then
            hint = T("Pas de coordonnées : fais l'étape puis « Fait », ou > pour avancer sans valider.")
        elseif target and target.dynamic then
            hint = T("Flèche : maître de vol le plus proche (%s).", target.name or "?")
        elseif not step.x and step.mapID and (step.action == "fly" or step.action == "boat" or step.action == "hearth" or step.action == "go") then
            hint = T("Étape suivante en arrivant dans la zone : %s.", addon.Zones.Name(step.mapID) or step.zoneName or "?")
        elseif not step.x then
            hint = T("Pas de coordonnées pour cette étape : passe à la suivante avec >.")
        end
        tracker.hint:SetText(hint or "")
        tracker.hint:SetShown(hint ~= nil)
        tracker.preview:ClearAllPoints()
        tracker.preview:SetPoint("TOPLEFT", hint and tracker.hint or tracker.place, "BOTTOMLEFT", 0, -4)
        -- Étapes suivantes (non faites) : le nombre affiché est décidé par layout().
        -- Next (not done) steps: how many are shown is decided by layout().
        local lines = {}
        local index = (route.current or 1) + 1
        while #lines < MAX_PREVIEW and route.steps[index] do
            local nextStep = route.steps[index]
            if not nextStep.done and not (not route.engine and addon.RouteLogic.Passable(nextStep)) then
                lines[#lines + 1] = ("%d. %s%s"):format(index, addon.Route.ActionLabel(nextStep.action),
                    (nextStep.text and nextStep.text ~= "") and (" · " .. nextStep.text) or "")
            end
            index = index + 1
        end
        tracker.previewLines = lines
    end
    local parts = {}
    if step.mapID then parts[#parts + 1] = (addon.Zones.Name(step.mapID) or step.zoneName or "") end
    if target then parts[#parts + 1] = addon.decimal(target.x) .. " " .. addon.decimal(target.y) end
    if addon.lastDistance and target then
        parts[#parts + 1] = ("%d %s"):format(addon.lastDistance, addon.Lang() == "en" and "yd" or "m")
    end
    if target then parts[#parts + 1] = T(navLabels[addon.navMode] or "sans repère") end
    if step.source == "web" or step.source == "estimate" then
        parts[#parts + 1] = "|cffffb347" .. T("à vérifier") .. "|r"
    end
    tracker.place:SetText(table.concat(parts, " · "))
    tracker:Show()
    layout()
end

-- Minuterie indépendante du cadre. / Ticker independent of the frame.
local ticker = CreateFrame("Frame")
local elapsedTotal = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
    elapsedTotal = elapsedTotal + (elapsed or 0)
    if elapsedTotal < 0.5 then return end
    elapsedTotal = 0
    if addon.Nav.Step() then
        local ok, err = pcall(addon.Nav.Tick)
        if not ok then addon.recordError("Itinéraire", err) end
    end
end)
addon.routeTicker = ticker

-- Masquer / afficher le cadre sans arrêter ni mettre en pause le guide (la
-- flèche et le passage automatique continuent). / Hide or show the tracker
-- without stopping or pausing the guide (arrow and auto-advance keep going).
function addon.ToggleTrackerHidden()
    local data = addon.characterData()
    data.trackerHidden = not data.trackerHidden or nil
    addon.UpdateTracker()
    if data.trackerHidden then
        addon.message(T("Cadre de suivi masqué : le guide continue (flèche et passage automatique). Maj ou Ctrl + clic sur l'icône pour l'afficher."))
    else
        addon.message(T("Cadre de suivi affiché."))
    end
    return data.trackerHidden == true
end


-- -----------------------------------------------------------------------------
-- Personnalisation (3.0) : taille du texte, opacité, contraste.
-- Personalisation: font size, opacity, contrast.
-- -----------------------------------------------------------------------------
local function setSize(fontString, size)
    if not fontString.GetFont then return end
    local path, _, flags = fontString:GetFont()
    if path then fontString:SetFont(path, size, flags or "") end
end

function addon.ApplyTrackerStyle()
    if not tracker then return end
    local ui = addon.StepView.Prefs()
    local size = ui.fontSize
    setSize(tracker.text, size)
    setSize(tracker.details, size - 1)
    setSize(tracker.preview, size - 2)
    setSize(tracker.place, size - 2)
    local high = ui.contrast == "high"
    tracker:SetBackdropColor(high and 0 or 0.05, high and 0 or 0.06, high and 0 or 0.08, high and math.max(ui.opacity, 0.95) or ui.opacity)
    tracker.details:SetTextColor(high and 1 or 0.84, high and 1 or 0.80, high and 1 or 0.68)
end

-- Menu « Actions… » des itinéraires personnels. / Personal route actions menu.
local SKIP_REASONS = {already = "Déjà faite autrement", notime = "Pas le temps",
    unavailable = "Indisponible dans le jeu", group = "Pas de groupe", other = "Autre raison"}

function addon.TrackerActions()
    local list = {{"__none", T("Actions…")}}
    for _, key in ipairs({"already", "notime", "unavailable", "group", "other"}) do
        list[#list + 1] = {"skip:" .. key, T("Passer : %s", T(SKIP_REASONS[key]))}
    end
    list[#list + 1] = {"done", T("Marquer faite (à la main)")}
    list[#list + 1] = {"reset", T("Réinitialiser l'étape")}
    list[#list + 1] = {"arrow", T("Remettre la flèche TomTom")}
    list[#list + 1] = {"jump", T("Aller à une étape (liste)")}
    if addon.Dungeon then
        list[#list + 1] = {"dungeon", T("Objectifs du donjon")}
        list[#list + 1] = {"summary", T("Résumé du donjon")}
    end
    list[#list + 1] = {"gear", T("Objectifs d'équipement")}
    return list
end

function addon.TrackerAction(value)
    if not value or value == "__none" then return end
    local nav = addon.Nav
    local reason = value:match("^skip:(.+)$")
    if reason then return nav.Skip(T(SKIP_REASONS[reason] or "Autre raison")) end
    if value == "done" then return nav.Next() end
    if value == "reset" then return nav.ResetStep() end
    if value == "arrow" then
        if addon.ReassertArrow then addon.ReassertArrow() end
        return nav.Refresh()
    end
    if value == "jump" then return addon.ToggleRouteWindow() end
    if value == "dungeon" and addon.ShowDungeon then return addon.ShowDungeon() end
    if value == "summary" and addon.ShowDungeonSummary then return addon.ShowDungeonSummary() end
    if value == "gear" and addon.ShowGearGoals then return addon.ShowGearGoals() end
end
