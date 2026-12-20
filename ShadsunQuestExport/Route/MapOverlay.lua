-- =============================================================================
-- Shadsun Quest Export — Route/MapOverlay.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Vue « toutes les étapes » : bouton du cadre de suivi qui affiche le
--      chemin restant sur la carte du monde (points numérotés reliés par des
--      traits, étape en cours en vert) et des repères TomTom pour chaque
--      étape (carte et minicarte, sans flèche). Un second clic revient à
--      l'affichage par défaut. Rien n'est envoyé au jeu : dessin seulement.
-- EN : "All steps" view: tracker button showing the remaining path on the
--      world map (numbered dots joined by lines, current step in green) and
--      TomTom pins for each step. A second click restores the default view.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Overlay = {}
addon.MapOverlay = Overlay

local MAX_POINTS = 120
local layer, hooked
local dots, labels, lines = {}, {}, {}
local openedByUs = false

function Overlay.IsOn() return addon.routeOverview == true end

local function canvas()
    local map = rawget(_G, "WorldMapFrame")
    local scroll = type(map) == "table" and map.ScrollContainer
    local child = type(scroll) == "table" and scroll.Child
    if type(child) == "table" and child.CreateTexture then return map, child end
end

local function hideAll()
    for _, list in ipairs({dots, labels, lines}) do
        for _, region in ipairs(list) do region:Hide() end
    end
end

local function acquire(list, index, make)
    local region = list[index]
    if not region then
        region = make()
        list[index] = region
    end
    region:Show()
    return region
end

-- Dessine le chemin restant sur la carte affichée. / Draws the remaining path.
function Overlay.Render()
    local map, child = canvas()
    if not map then return end
    hideAll()
    if not Overlay.IsOn() then return end
    local route = addon.Nav.Active()
    if not route or not route.steps then return end
    local shown = addon.read(map.GetMapID, map)
    local width, height = child:GetWidth() or 0, child:GetHeight() or 0
    if not shown or width <= 0 or height <= 0 then return end
    if not layer then
        layer = CreateFrame("Frame", nil, child)
        layer:SetAllPoints(child)
        layer:SetFrameLevel((child.GetFrameLevel and child:GetFrameLevel() or 1) + 50)
    end
    -- Taille constante à l'écran malgré le zoom. / Constant on-screen size.
    local scale = (child.GetScale and child:GetScale() or 1)
    if not scale or scale <= 0 then scale = 1 end
    local size, thickness = 14 / scale, 3 / scale
    local current = route.current or 1
    local count, lineCount, previous = 0, 0, nil
    for index = current, #route.steps do
        local step = route.steps[index]
        if count >= MAX_POINTS then break end
        if step.mapID == shown and step.x and step.y and not step.done then
            count = count + 1
            local px, py = step.x / 100 * width, -(step.y / 100 * height)
            if previous then
                lineCount = lineCount + 1
                local line = acquire(lines, lineCount, function()
                    local l = layer:CreateLine(nil, "ARTWORK")
                    l:SetColorTexture(1, 0.82, 0.25, 0.85)
                    return l
                end)
                line:SetThickness(thickness)
                line:SetStartPoint("TOPLEFT", layer, previous[1], previous[2])
                line:SetEndPoint("TOPLEFT", layer, px, py)
            end
            local dot = acquire(dots, count, function()
                local d = layer:CreateTexture(nil, "OVERLAY")
                d:SetTexture("Interface\\COMMON\\Indicator-Yellow")
                return d
            end)
            dot:SetSize(size, size)
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", layer, "TOPLEFT", px, py)
            if index == current then dot:SetVertexColor(0.3, 1, 0.3) else dot:SetVertexColor(1, 1, 1) end
            local label = acquire(labels, count, function()
                local f = layer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                f:SetTextColor(1, 1, 1)
                return f
            end)
            label:SetText(tostring(index))
            label:ClearAllPoints()
            label:SetPoint("BOTTOM", dot, "TOP", 0, 1)
            previous = {px, py}
        else
            -- Une étape ailleurs coupe le trait. / A step elsewhere breaks the line.
            if step.mapID ~= shown and not step.done then previous = nil end
        end
    end
    Overlay.lastCount = count
end

local function hook()
    if hooked then return end
    local map = canvas()
    if not map then return end
    hooked = true
    local function safe()
        local ok, err = pcall(Overlay.Render)
        if not ok then addon.recordError("MapOverlay", err) end
    end
    if type(hooksecurefunc) == "function" and type(map.OnMapChanged) == "function" then
        hooksecurefunc(map, "OnMapChanged", safe)
    end
    if map.HookScript then map:HookScript("OnShow", safe) end
end

-- Active ou désactive la vue « toutes les étapes ». / Toggles the overview.
function Overlay.Set(on)
    addon.routeOverview = on and true or nil
    hook()
    local map = canvas()
    if on then
        local step = addon.Nav.Step()
        -- Ouvre la carte sur l'étape en cours (hors combat). / Opens the map (out of combat).
        if map and not addon.read(InCombatLockdown) then
            if not map:IsShown() and type(rawget(_G, "ToggleWorldMap")) == "function" then
                pcall(ToggleWorldMap)
                openedByUs = map:IsShown()
            end
            if step and step.mapID and map.SetMapID then pcall(map.SetMapID, map, step.mapID) end
        end
    elseif openedByUs and map and map:IsShown() and type(rawget(_G, "ToggleWorldMap")) == "function"
        and not addon.read(InCombatLockdown) then
        pcall(ToggleWorldMap)
        openedByUs = false
    end
    addon.Nav.Refresh()
    Overlay.Render()
    if on then
        addon.message(T("Toutes les étapes restantes sont affichées sur la carte. Clique de nouveau sur le bouton pour revenir à l'affichage normal."))
    end
    return Overlay.IsOn()
end

function Overlay.Toggle() return Overlay.Set(not Overlay.IsOn()) end
