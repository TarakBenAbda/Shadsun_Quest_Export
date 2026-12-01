-- =============================================================================
-- Shadsun Quest Export — UI/Widgets.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Composants d'interface au style de Shadsun Gold Lens : fenêtres sombres
--      à bord doré avec portrait, titre et filet dorés ; boutons plats dont la
--      largeur suit le texte ; panneaux ; titres de section ; cases à cocher ;
--      sélecteurs ; poignée de redimensionnement ; icônes d'action.
--      Uniquement des gabarits du client moderne (BackdropTemplate,
--      UICheckButtonTemplate, UIPanelScrollFrameTemplate, UIPanelCloseButton).
-- EN : Widgets in the Shadsun Gold Lens style: dark gold-bordered windows,
--      flat auto-width buttons, panels, sections, checkboxes, cyclers, resize
--      grip, action icons.
-- =============================================================================

local _, addon = ...
local W = {}
addon.W = W

W.GOLD = {0.90, 0.75, 0.40}
W.BORDER = {0.30, 0.26, 0.18}
W.FIELD_BG = {0.02, 0.025, 0.035, 0.92}
W.BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
    insets = {left = 3, right = 3, top = 3, bottom = 3},
}
W.PANEL_BACKDROP = {bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1}
W.PORTRAIT = "Interface\\AddOns\\ShadsunQuestExport\\Aurelia"

-- Icônes des actions d'itinéraire, livrées avec l'add-on (Media\action_*.tga) :
-- elles s'affichent quel que soit le client. / Bundled action icons.
local MEDIA = "Interface\\AddOns\\ShadsunQuestExport\\Media\\"
W.ACTION_ICONS = {}
for _, action in ipairs({"go", "talk", "kill", "loot", "use", "accept", "turnin", "fly", "boat", "hearth", "train", "shop", "note"}) do
    W.ACTION_ICONS[action] = MEDIA .. "action_" .. action
end
function W.ActionIcon(action) return W.ACTION_ICONS[action] or W.ACTION_ICONS.go end

local function setBorder(frame, color, alpha)
    frame:SetBackdropBorderColor(color[1], color[2], color[3], alpha or 1)
end

function W.Panel(parent)
    local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    panel:SetBackdrop(W.PANEL_BACKDROP)
    panel:SetBackdropColor(0.04, 0.05, 0.07, 0.85)
    setBorder(panel, W.BORDER, 0.9)
    return panel
end

function W.Background(frame, r, g, b, a)
    local texture = frame:CreateTexture(nil, "BACKGROUND")
    texture:SetColorTexture(r, g, b, a)
    return texture
end

-- Bouton plat, texte doré centré, largeur selon le texte (et l'icône).
-- Flat button, centered gold text, width fits the text (and icon).
function W.Button(parent, label, onClick, minWidth, options)
    options = options or {}
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetBackdrop(W.PANEL_BACKDROP)
    if options.primary then
        button:SetBackdropColor(W.GOLD[1] * 0.30, W.GOLD[2] * 0.30, W.GOLD[3] * 0.30, 0.95)
        setBorder(button, W.GOLD)
    else
        button:SetBackdropColor(W.FIELD_BG[1], W.FIELD_BG[2], W.FIELD_BG[3], W.FIELD_BG[4])
        setBorder(button, W.BORDER)
    end
    local text = button:CreateFontString(nil, "ARTWORK", options.small and "GameFontNormalSmall" or "GameFontNormal")
    text:SetPoint("CENTER", options.icon and 9 or 0, 0)
    button:SetFontString(text)
    if options.icon then
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetSize(14, 14)
        icon:SetPoint("RIGHT", text, "LEFT", -4, 0)
        icon:SetTexture(options.icon)
        button.icon = icon
    end
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetPoint("TOPLEFT", 1, -1)
    highlight:SetPoint("BOTTOMRIGHT", -1, 1)
    highlight:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.12)
    button:SetScript("OnEnter", function(self)
        setBorder(self, W.GOLD)
        if options.tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(label)
            GameTooltip:AddLine(options.tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function(self)
        setBorder(self, options.primary and W.GOLD or W.BORDER)
        GameTooltip:Hide()
    end)
    button.extraWidth = options.icon and 18 or 0
    button.height = options.small and 20 or 22
    W.SetButtonText(button, label, minWidth)
    button:SetScript("OnClick", onClick)
    return button
end

-- Bouton rouge du jeu (UIPanelButtonTemplate), comme les boutons « Taille »
-- de Gold Lens et Photo Mode. / Game red button, like Gold Lens and Photo Mode.
function W.GameButton(parent, label, width, height, onClick, tooltip)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width or 100, height or 22)
    button:SetText(label)
    if onClick then button:SetScript("OnClick", onClick) end
    if tooltip then
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM", 0, -4)
            GameTooltip:SetText(label)
            GameTooltip:AddLine(tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return button
end

function W.SetButtonText(button, label, minWidth)
    button:SetText(label)
    local fontString = button:GetFontString()
    local width = fontString and fontString:GetStringWidth() or 0
    button:SetSize(math.max(minWidth or 72, math.ceil(width) + 24 + (button.extraWidth or 0)), button.height or 22)
end

-- Titre de section avec filet doré jusqu'au bord droit du parent.
-- Section title with a gold rule to the parent's right edge.
function W.Section(parent, text)
    local title = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetText(text)
    local rule = parent:CreateTexture(nil, "ARTWORK")
    rule:SetHeight(1)
    rule:SetPoint("LEFT", title, "RIGHT", 8, 0)
    rule:SetPoint("RIGHT", parent, "RIGHT", -14, 0)
    rule:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.35)
    title.rule = rule
    return title
end

-- Case à cocher ; le libellé fait partie de la zone cliquable.
-- Checkbox; the label is part of the clickable area.
function W.Check(parent, label, width, tooltip, onClick)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(22, 22)
    local captionWidth = (width or 200) - 26
    check:SetHitRectInsets(0, -captionWidth, 0, 0)
    local caption = check:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    caption:SetPoint("LEFT", check, "RIGHT", 2, 0)
    caption:SetWidth(captionWidth)
    caption:SetJustifyH("LEFT")
    caption:SetWordWrap(false)
    caption:SetText(label)
    check.caption = caption
    check:SetScript("OnClick", function(self) if onClick then onClick(self:GetChecked() and true or false) end end)
    if tooltip then
        check:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label)
            GameTooltip:AddLine(tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return check
end

-- Sélecteur : options = {{valeur, libellé}, …} ; clic gauche : suivante,
-- clic droit : précédente. Largeur fixée sur le libellé le plus long.
-- Value cycler; width fits the longest label.
function W.Cycle(parent, options, getValue, setValue, minWidth)
    local button = W.Button(parent, "", nil, minWidth)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function index()
        local current = getValue()
        for position, option in ipairs(options) do
            if option[1] == current then return position end
        end
        return 1
    end
    local widest = minWidth or 72
    for _, option in ipairs(options) do
        button:SetText(option[2] .. "  »")
        local fontString = button:GetFontString()
        widest = math.max(widest, math.ceil(fontString and fontString:GetStringWidth() or 0) + 24)
    end
    button:SetSize(widest, 22)
    function button:Refresh() self:SetText(options[index()][2] .. "  »") end
    button:SetScript("OnClick", function(self, mouseButton)
        local step = mouseButton == "RightButton" and -1 or 1
        local position = (index() - 1 + step) % #options + 1
        setValue(options[position][1])
        self:Refresh()
    end)
    button:Refresh()
    return button
end

-- Poignée de redimensionnement (coin inférieur droit).
-- Resize grip (bottom-right corner).
function W.ResizeGrip(frame, minWidth, minHeight, maxWidth, maxHeight, onResized)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(minWidth, minHeight, maxWidth or 1400, maxHeight or 1000)
    elseif frame.SetMinResize then
        frame:SetMinResize(minWidth, minHeight)
    end
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        frame.isSizing = true
        frame:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        frame.isSizing = false
        if onResized then onResized(frame:GetWidth(), frame:GetHeight()) end
    end)
    frame.grip = grip
    return grip
end

-- Fenêtre déplaçable, position (et taille) enregistrées sous data[key].
-- Movable window; position (and size) saved under data[key].
function W.Window(name, width, height, title, key, options)
    options = options or {}
    local data = addon.characterData()
    local frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    local savedSize = key and data[key .. "Size"]
    if options.resizable and type(savedSize) == "table" and type(savedSize[1]) == "number" then
        width, height = savedSize[1], savedSize[2]
    end
    frame:SetSize(width, height)
    frame:SetFrameStrata(options.strata or "HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetBackdrop(W.BACKDROP)
    frame:SetBackdropColor(0.06, 0.07, 0.10, 0.97)
    setBorder(frame, {0.72, 0.58, 0.32})
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        if point and key then addon.characterData()[key] = {point, relativePoint, x, y} end
    end)
    local saved = key and data[key]
    if type(saved) == "table" and type(saved[1]) == "string" and type(saved[3]) == "number" then
        frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        frame:SetPoint("CENTER")
    end

    -- Portrait d'Aurelia, titre et filet dorés. / Portrait, gold title and rule.
    local portrait = frame:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(26, 26)
    portrait:SetPoint("TOPLEFT", 10, -6)
    portrait:SetTexture(W.PORTRAIT)
    local mask = frame:CreateMaskTexture()
    mask:SetAllPoints(portrait)
    mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    portrait:AddMaskTexture(mask)
    local titleText = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    titleText:SetPoint("TOPLEFT", 42, -12)
    titleText:SetPoint("RIGHT", -34, 0)
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)
    titleText:SetText(title)
    frame.TitleText = titleText
    local rule = frame:CreateTexture(nil, "ARTWORK")
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 10, -36)
    rule:SetPoint("TOPRIGHT", -10, -36)
    rule:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.30)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)

    if options.resizable then
        W.ResizeGrip(frame, options.minWidth or width, options.minHeight or height, options.maxWidth, options.maxHeight,
            function(newWidth, newHeight) addon.characterData()[key .. "Size"] = {newWidth, newHeight} end)
    end
    frame:Hide()
    tinsert(UISpecialFrames, name)
    return frame
end
