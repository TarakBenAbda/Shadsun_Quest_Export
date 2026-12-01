-- =============================================================================
-- Shadsun Quest Export — UI/MainWindow.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Fenêtre unique à onglets plats (Export | Itinéraire | Guides | Options),
--      redimensionnable, position et taille enregistrées. Chaque onglet est
--      construit à sa première ouverture (RegisterTab).
-- EN : Single window with flat tabs, resizable; each tab is built on first
--      display.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W

local tabs, order = {}, {}
local window, current

-- builder(panel) construit le contenu ; onShow(panel) à chaque affichage.
-- builder(panel) builds the content; onShow(panel) runs on each display.
function addon.RegisterTab(key, label, position, builder, onShow, icon)
    tabs[key] = {key = key, label = label, position = position, builder = builder, onShow = onShow, icon = icon}
    order[#order + 1] = key
    table.sort(order, function(a, b) return tabs[a].position < tabs[b].position end)
end

local DEFAULT_WIDTH, DEFAULT_HEIGHT = 740, 620
local MIN_SCALE, MAX_SCALE = 0.6, 1.5
local minWidth = 720

-- Taille de la fenêtre : « - » / « + » (pas de 10 %), « 100 % » (échelle,
-- taille et position d'origine) ; mémorisée pour le compte, comme Gold Lens.
-- Window scale: « - » / « + » (10 % steps), « 100 % » (default scale, size and
-- position); saved account-wide, like Gold Lens.
function addon.ApplyScale()
    if not window then return end
    local scale = tonumber(addon.settings().mainScale) or 1
    scale = math.min(MAX_SCALE, math.max(MIN_SCALE, math.floor(scale * 10 + 0.5) / 10))
    addon.settings().mainScale = scale
    window:SetScale(scale)
end

-- La fenêtre ne doit jamais dépasser l'écran (bord bas inaccessible).
-- The window must never exceed the screen (bottom edge out of reach).
local function fitToScreen()
    local screenWidth = (UIParent:GetWidth() or 1400) / (window:GetScale() or 1)
    local screenHeight = (UIParent:GetHeight() or 900) / (window:GetScale() or 1)
    local width = math.min(window:GetWidth(), screenWidth - 20)
    local height = math.min(window:GetHeight(), screenHeight - 20)
    window:SetSize(math.max(minWidth, width), math.max(560, height))
    if window.SetResizeBounds then
        window:SetResizeBounds(minWidth, 560, math.max(minWidth, screenWidth - 20), math.max(560, screenHeight - 20))
    end
end

-- Largeur minimale demandée par un onglet (rangée de boutons sur une ligne).
-- Minimum width requested by a tab (one-line button row).
function addon.RequireWindowWidth(width)
    width = math.ceil(width or 0)
    if width <= minWidth then return end
    minWidth = width
    if window then fitToScreen() end
end

function addon.ResetWindow()
    local data = addon.characterData()
    data.windowPoint, data.windowPointSize = nil, nil
    addon.settings().mainScale = 1
    if window then
        addon.ApplyScale()
        window:ClearAllPoints()
        window:SetPoint("CENTER")
        window:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
        fitToScreen()
    end
end

local function create()
    window = W.Window("ShadsunQuestExportWindow", DEFAULT_WIDTH, DEFAULT_HEIGHT, "Shadsun Quest Export · v" .. tostring(addon.version),
        "windowPoint", {medallion = true, resizable = true, minWidth = 720, minHeight = 560, maxWidth = 1400, maxHeight = 1200})
    -- Boutons rouges du jeu, mêmes tailles que Gold Lens et Photo Mode.
    -- Game red buttons, same sizes as Gold Lens and Photo Mode.
    local reset = W.GameButton(window, "100 %", 52, 20, function() addon.ResetWindow() end,
        T("Taille normale, dimensions d'origine et fenêtre recentrée."))
    reset:SetPoint("TOPRIGHT", -36, -10)
    local plus = W.GameButton(window, "+", 24, 20, function()
        addon.settings().mainScale = (addon.settings().mainScale or 1) + 0.1
        addon.ApplyScale()
        fitToScreen()
    end)
    plus:SetPoint("RIGHT", reset, "LEFT", -4, 0)
    local minus = W.GameButton(window, "-", 24, 20, function()
        addon.settings().mainScale = (addon.settings().mainScale or 1) - 0.1
        addon.ApplyScale()
    end)
    minus:SetPoint("RIGHT", plus, "LEFT", -4, 0)
    local sizeLabel = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sizeLabel:SetPoint("RIGHT", minus, "LEFT", -6, 0)
    sizeLabel:SetText(T("Taille"))
    window.TitleText:SetPoint("RIGHT", sizeLabel, "LEFT", -10, 0)
    addon.ApplyScale()
    fitToScreen()
    window:HookScript("OnShow", fitToScreen)
    -- Onglets plats sur toute la largeur, collés, avec repère doré (style
    -- Gold Lens / Photo Mode) ; les icônes de Quest Export sont gardées.
    -- Full-width flat tabs with a gold marker (Gold Lens / Photo Mode style),
    -- keeping Quest Export's icons.
    for _, key in ipairs(order) do
        local tab = tabs[key]
        local button = W.Button(window, T(tab.label), function() addon.ShowTab(key) end, 96, {icon = tab.icon})
        button.bar = button:CreateTexture(nil, "OVERLAY")
        button.bar:SetHeight(2)
        button.bar:SetPoint("BOTTOMLEFT", 1, 1)
        button.bar:SetPoint("BOTTOMRIGHT", -1, 1)
        button.bar:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 1)
        button.bar:Hide()
        button:SetScript("OnEnter", nil)
        button:SetScript("OnLeave", nil)
        tab.button = button
        local panel = CreateFrame("Frame", nil, window)
        panel:SetPoint("TOPLEFT", 0, -70)
        panel:SetPoint("BOTTOMRIGHT", 0, 0)
        panel:Hide()
        tab.panel = panel
    end
    local tabRule = window:CreateTexture(nil, "ARTWORK")
    tabRule:SetHeight(1)
    tabRule:SetPoint("TOPLEFT", 16, -66)
    tabRule:SetPoint("TOPRIGHT", -16, -66)
    tabRule:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.5)
    local function layoutTabs()
        local count = math.max(#order, 1)
        local width = math.floor(((window:GetWidth() or DEFAULT_WIDTH) - 32) / count) + 1
        for index, key in ipairs(order) do
            local button = tabs[key].button
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", 16 + (index - 1) * (width - 1), -40)
            button:SetSize(width, 26)
        end
    end
    layoutTabs()
    window:HookScript("OnSizeChanged", layoutTabs)
    addon.MainWindow = window
end

-- Onglet actif : fond doré, texte blanc, repère doré ; autres sombres, texte doré.
-- Active tab: gold background, white text, gold marker; others dark, gold text.
local function paintTabs()
    for _, key in ipairs(order) do
        local button = tabs[key].button
        local label = button:GetFontString()
        local on = key == current
        button.bar:SetShown(on)
        if on then
            button:SetBackdropColor(W.GOLD[1] * 0.28, W.GOLD[2] * 0.28, W.GOLD[3] * 0.28, 0.95)
            button:SetBackdropBorderColor(W.GOLD[1], W.GOLD[2], W.GOLD[3], 1)
            if label then label:SetTextColor(1, 1, 1) end
            button:LockHighlight()
        else
            button:SetBackdropColor(W.FIELD_BG[1], W.FIELD_BG[2], W.FIELD_BG[3], W.FIELD_BG[4])
            button:SetBackdropBorderColor(W.BORDER[1], W.BORDER[2], W.BORDER[3], 1)
            if label then label:SetTextColor(W.GOLD[1], W.GOLD[2], W.GOLD[3]) end
            button:UnlockHighlight()
        end
    end
end

function addon.ShowTab(key)
    if not tabs[key] then return end
    if not window then create() end
    for name, tab in pairs(tabs) do
        if name ~= key then tab.panel:Hide() end
    end
    local tab = tabs[key]
    if not tab.built then
        tab.built = true
        tab.builder(tab.panel)
    end
    current = key
    paintTabs()
    tab.panel:Show()
    window:Show()
    if tab.onShow then tab.onShow(tab.panel) end
    return tab.panel
end

function addon.CurrentTab()
    return window and window:IsShown() and current or nil
end

-- Ouvre l'onglet, ou ferme la fenêtre s'il est déjà affiché.
-- Opens the tab, or closes the window if it is already shown.
function addon.ToggleTab(key)
    if addon.CurrentTab() == key then
        window:Hide()
    else
        addon.ShowTab(key)
    end
end
