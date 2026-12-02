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
-- Logo de l'add-on (Media) : icône 64 px, médaillon 128 px (fenêtre principale).
-- Add-on logo (Media): 64 px icon, 128 px medallion (main window).
W.ICON = "Interface\\AddOns\\ShadsunQuestExport\\Media\\icon"
W.MEDALLION = "Interface\\AddOns\\ShadsunQuestExport\\Media\\medaillon"
W.MEDALLION_SIZE, W.MEDALLION_X, W.MEDALLION_Y = 92, -28, 50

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

-- -----------------------------------------------------------------------------
-- 2.0 : liste déroulante, liste virtualisée, champ de recherche, sous-onglets.
-- 2.0: dropdown, virtualised list, search box, segmented sub-tabs.
-- -----------------------------------------------------------------------------
local openMenu

local function closeMenu()
    if openMenu then openMenu:Hide(); openMenu = nil end
end
W.CloseMenu = closeMenu

-- Liste déroulante : options = {{valeur, libellé}, …} ou fonction qui les
-- renvoie. Un clic ouvre la liste sous le bouton ; un choix la ferme.
-- Dropdown: options list or function; click opens the list below.
function W.Dropdown(parent, options, getValue, setValue, width, tooltip)
    local button = W.Button(parent, "", nil, width or 120, {small = true, tooltip = tooltip})
    button:SetSize(width or 120, 20)
    local arrow = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    arrow:SetPoint("RIGHT", -6, 0)
    arrow:SetText("v")
    local label = button:GetFontString()
    label:ClearAllPoints()
    label:SetPoint("LEFT", 8, 0)
    label:SetPoint("RIGHT", -18, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    local function list() return type(options) == "function" and options() or options end
    function button:Refresh()
        local current = getValue()
        for _, option in ipairs(list()) do
            if option[1] == current then self:SetText(option[2]); return end
        end
        self:SetText(list()[1] and list()[1][2] or "")
    end
    local menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetBackdrop(W.PANEL_BACKDROP)
    menu:SetBackdropColor(0.04, 0.05, 0.07, 0.98)
    menu:SetBackdropBorderColor(W.GOLD[1], W.GOLD[2], W.GOLD[3], 1)
    menu:EnableMouse(true)
    menu:Hide()
    menu.rows = {}
    button.menu = menu
    local VISIBLE = 14
    local function fill(offset)
        local items = list()
        menu.offset = math.max(0, math.min(offset or 0, #items - VISIBLE))
        local shown = math.min(VISIBLE, #items)
        for index = 1, shown do
            local row = menu.rows[index]
            if not row then
                row = CreateFrame("Button", nil, menu)
                row:SetHeight(18)
                local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                text:SetPoint("LEFT", 6, 0)
                text:SetPoint("RIGHT", -6, 0)
                text:SetJustifyH("LEFT")
                text:SetWordWrap(false)
                row:SetFontString(text)
                local hover = row:CreateTexture(nil, "HIGHLIGHT")
                hover:SetAllPoints(row)
                hover:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.18)
                row:SetScript("OnClick", function(self)
                    closeMenu()
                    setValue(self.value)
                    button:Refresh()
                end)
                menu.rows[index] = row
            end
            local option = items[index + menu.offset]
            row.value = option[1]
            row:SetText((option[1] == getValue() and "> " or "  ") .. option[2])
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 2, -2 - (index - 1) * 18)
            row:SetPoint("TOPRIGHT", -2, -2 - (index - 1) * 18)
            row:Show()
        end
        for index = shown + 1, #menu.rows do menu.rows[index]:Hide() end
        menu:SetSize(math.max(button:GetWidth(), 140), shown * 18 + 4)
    end
    menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", function(_, delta) fill((menu.offset or 0) - delta) end)
    button:SetScript("OnClick", function(self)
        if openMenu == menu then closeMenu(); return end
        closeMenu()
        fill(0)
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -2)
        menu:Show()
        openMenu = menu
    end)
    button:SetScript("OnHide", function() if openMenu == menu then closeMenu() end end)
    button:Refresh()
    return button
end

-- Liste virtualisée : un nombre fixe de lignes réutilisées, quel que soit le
-- nombre d'éléments (jamais des milliers de cadres). / Virtualised list.
function W.ScrollList(parent, rowHeight, createRow, updateRow)
    local frame = CreateFrame("Frame", nil, parent)
    frame.rows, frame.items, frame.offset, frame.rowHeight = {}, {}, 0, rowHeight
    local slider = CreateFrame("Slider", nil, frame)
    slider:SetOrientation("VERTICAL")
    slider:SetWidth(10)
    slider:SetPoint("TOPRIGHT", 0, 0)
    slider:SetPoint("BOTTOMRIGHT", 0, 0)
    slider:SetMinMaxValues(0, 0)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    slider:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    local thumb = slider:GetThumbTexture()
    if thumb then thumb:SetSize(8, 24); thumb:SetVertexColor(W.GOLD[1], W.GOLD[2], W.GOLD[3]) end
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(slider)
    track:SetColorTexture(1, 1, 1, 0.05)
    frame.slider = slider
    local function visibleCount()
        return math.max(1, math.floor((frame:GetHeight() or rowHeight) / rowHeight))
    end
    function frame:Render()
        local count = visibleCount()
        local maxOffset = math.max(0, #self.items - count)
        self.offset = math.max(0, math.min(self.offset, maxOffset))
        slider:SetMinMaxValues(0, maxOffset)
        if slider:GetValue() ~= self.offset then self.updating = true; slider:SetValue(self.offset); self.updating = false end
        slider:SetShown(maxOffset > 0)
        for index = 1, count do
            local row = self.rows[index]
            if not row then
                row = createRow(self)
                self.rows[index] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight)
            row:SetPoint("TOPRIGHT", -14, -(index - 1) * rowHeight)
            row:SetHeight(rowHeight - 2)
            local item = self.items[index + self.offset]
            if item then row.item = item; updateRow(row, item, index + self.offset); row:Show()
            else row.item = nil; row:Hide() end
        end
        for index = count + 1, #self.rows do self.rows[index]:Hide() end
    end
    function frame:SetItems(items) self.items = items or {}; self:Render() end
    function frame:ScrollTo(position)
        local count = visibleCount()
        if position <= self.offset then self.offset = position - 1
        elseif position > self.offset + count then self.offset = position - count end
        self:Render()
    end
    slider:SetScript("OnValueChanged", function(_, value)
        if frame.updating then return end
        frame.offset = math.floor(value + 0.5)
        frame:Render()
    end)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(self, delta) self.offset = self.offset - delta * 3; self:Render() end)
    frame:SetScript("OnSizeChanged", function(self) self:Render() end)
    return frame
end

-- Champ de saisie d'une ligne avec texte d'aide. / One-line input with hint.
function W.Input(parent, width, hint, onChange, onEnter)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(width or 160, 20)
    box:SetBackdrop(W.PANEL_BACKDROP)
    box:SetBackdropColor(W.FIELD_BG[1], W.FIELD_BG[2], W.FIELD_BG[3], W.FIELD_BG[4])
    box:SetBackdropBorderColor(W.BORDER[1], W.BORDER[2], W.BORDER[3], 1)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlightSmall)
    box:SetTextInsets(6, 6, 0, 0)
    box:SetMaxLetters(120)
    local placeholder = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    -- Texte d'aide limité à la case (coupé avec « … » s'il est trop long).
    -- Hint clamped to the box (truncated with "..." when too long).
    placeholder:SetPoint("LEFT", 6, 0)
    placeholder:SetPoint("RIGHT", -6, 0)
    placeholder:SetJustifyH("LEFT")
    placeholder:SetWordWrap(false)
    placeholder:SetText(hint or "")
    box.placeholder = placeholder
    box:SetScript("OnTextChanged", function(self)
        placeholder:SetShown((self:GetText() or "") == "")
        if onChange then onChange(self:GetText() or "") end
    end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus(); if onEnter then onEnter(self:GetText() or "") end end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

-- Sous-onglets plats (même style que les onglets principaux).
-- Flat sub-tabs (same style as the main tabs).
function W.SubTabs(parent, entries, onSelect)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(22)
    bar.buttons = {}
    for index, entry in ipairs(entries) do
        local button = W.Button(bar, entry[2], function() onSelect(entry[1]) end, 90, {small = true})
        button.key = entry[1]
        bar.buttons[index] = button
    end
    function bar:Layout(width)
        local count = #self.buttons
        local each = math.floor((width or 680) / count)
        for index, button in ipairs(self.buttons) do
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", (index - 1) * (each - 1), 0)
            button:SetSize(each, 22)
        end
    end
    function bar:Select(key)
        for _, button in ipairs(self.buttons) do
            local on = button.key == key
            if on then
                button:SetBackdropColor(W.GOLD[1] * 0.28, W.GOLD[2] * 0.28, W.GOLD[3] * 0.28, 0.95)
                button:SetBackdropBorderColor(W.GOLD[1], W.GOLD[2], W.GOLD[3], 1)
                button:LockHighlight()
            else
                button:SetBackdropColor(W.FIELD_BG[1], W.FIELD_BG[2], W.FIELD_BG[3], W.FIELD_BG[4])
                button:SetBackdropBorderColor(W.BORDER[1], W.BORDER[2], W.BORDER[3], 1)
                button:UnlockHighlight()
            end
        end
    end
    return bar
end

-- Zone de texte multiligne défilante (collage, aperçu). / Scrolling text area.
function W.TextArea(parent, name)
    local panel = W.Panel(parent)
    local scroll = CreateFrame("ScrollFrame", name, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlightSmall)
    box:SetWidth(600)
    box:SetMaxLetters(0)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(box)
    scroll:SetScript("OnSizeChanged", function(_, width) if width and width > 50 then box:SetWidth(width - 4) end end)
    panel.box, panel.scroll = box, scroll
    return panel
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

    -- Logo, titre et filet dorés. Fenêtre principale : grand médaillon posé sur
    -- le coin supérieur gauche (comme Gold Lens) ; autres fenêtres : icône.
    -- Logo, gold title and rule. Main window: large medallion overlapping the
    -- top-left corner (as in Gold Lens); other windows: small icon.
    local titleX = 42
    local logo = frame:CreateTexture(nil, "OVERLAY", nil, 7)
    if options.medallion then
        local sz, mx, my = W.MEDALLION_SIZE, W.MEDALLION_X, W.MEDALLION_Y
        logo:SetSize(sz, sz)
        logo:SetPoint("TOPLEFT", mx, my)
        logo:SetTexture(W.MEDALLION)
        if frame.SetClampRectInsets then frame:SetClampRectInsets(mx, 0, my, 0) end
        titleX = mx + sz + 8
    else
        logo:SetSize(26, 26)
        logo:SetPoint("TOPLEFT", 10, -6)
        logo:SetTexture(W.ICON)
    end
    frame.logo = logo
    local titleText = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    titleText:SetPoint("TOPLEFT", titleX, -12)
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
