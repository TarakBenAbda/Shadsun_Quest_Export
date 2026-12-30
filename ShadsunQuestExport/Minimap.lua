-- =============================================================================
-- Shadsun Quest Export — Minimap.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Icône de l'add-on (boussole-émeraude) sur la minicarte. Clic gauche : ouvrir ou fermer la
--      fenêtre. Clic droit : menu d'actions (largeur calculée sur le libellé
--      le plus long). Glisser : déplacer autour de la minicarte.
-- EN : Add-on icon (emerald compass) on the minimap. Left-click: toggle the window.
--      Right-click: action menu (width fits the longest label). Drag: move.
-- =============================================================================

local _, addon = ...
local T = addon.T
local iconPath = [[Interface\AddOns\ShadsunQuestExport\Media\icon]]

local function createMenu(refreshExport, anchor)
    local W = addon.W
    local menu = CreateFrame("Frame", "ShadsunQuestExportMinimapMenu", UIParent, "BackdropTemplate")
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:SetBackdrop(W.BACKDROP)
    menu:SetBackdropColor(0.06, 0.07, 0.10, 0.97)
    menu:SetBackdropBorderColor(0.72, 0.58, 0.32, 1)
    local title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -10)
    title:SetText("Shadsun Quest Export")
    menu:Hide()
    tinsert(UISpecialFrames, menu:GetName())

    local actions = {
        {T("Ouvrir l’export"), function() refreshExport(nil, false, true) end, "Interface\\Icons\\INV_Misc_Book_09"},
        {T("Sélectionner pour copier"), function() refreshExport(nil, true, true) end, "Interface\\Icons\\INV_Misc_Note_01"},
        {T("Préréglage Résumé"), function() refreshExport("summary", true, true) end, "Interface\\Icons\\INV_Misc_Note_01"},
        {T("Tout cocher"), function() refreshExport("all", true, true) end, "Interface\\Icons\\INV_Misc_Note_01"},
        {T("Export Delta"), function() refreshExport("delta", true, true) end, "Interface\\Icons\\INV_Misc_Note_01"},
        {T("Itinéraire"), function() addon.ShowTab("route") end, W.ActionIcon("go")},
        {T("Guides"), function() addon.ShowTab("guides") end, W.ActionIcon("train")},
        {T("Importer un pack"), function() addon.ShowGuidesView("import") end, W.ActionIcon("loot")},
        {T("Demander la suite à l'IA"), function() addon.ShowAskAI() end, W.ActionIcon("talk")},
        {T("Consigne pour l'IA"), function() addon.ShowPrompt() end, W.ActionIcon("note")},
        {T("Options"), function() addon.ShowTab("options") end, "Interface\\Icons\\INV_Misc_Gear_01"},
        {T("Diagnostic"), function() addon.ShowDiagnostic() end, "Interface\\Icons\\INV_Misc_Spyglass_02"},
    }
    local buttons, widest = {}, 150
    for index, action in ipairs(actions) do
        local button = W.Button(menu, action[1], function()
            menu:Hide()
            action[2]()
        end, 150, {icon = action[3]})
        widest = math.max(widest, button:GetWidth())
        button:SetPoint("TOP", 0, -30 - (index - 1) * 26)
        buttons[index] = button
    end
    for _, button in ipairs(buttons) do button:SetSize(widest, 22) end
    menu:SetSize(widest + 24, 40 + #actions * 26)
    menu:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, 0)
    return menu
end

function addon.CreateMinimapButton(refreshExport)
    if not Minimap or addon.minimapButton then return end
    local data = addon.characterData()
    local button = CreateFrame("Button", "ShadsunQuestExportMinimapButton", Minimap)
    addon.minimapButton = button
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 10)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture([[Interface\Minimap\UI-Minimap-ZoomButton-Highlight]], "ADD")

    -- Icône de l'add-on (médaillon transparent, pas de masque rond).
    -- Add-on icon (transparent medallion, no round mask).
    local portrait = button:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(24, 24)
    portrait:SetPoint("CENTER")
    portrait:SetTexture(iconPath)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture([[Interface\Minimap\MiniMap-TrackingBorder]])

    local menu
    button:SetScript("OnClick", function(self, mouseButton)
        GameTooltip:Hide()
        -- Maj ou Ctrl + clic (gauche ou droit) : masquer / afficher le cadre de suivi.
        -- Shift or Ctrl + click (left or right): hide / show the tracker.
        if (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown()) then
            if menu then menu:Hide() end
            addon.ToggleTrackerHidden()
            return
        end
        if mouseButton == "RightButton" then
            menu = menu or createMenu(refreshExport, self)
            if menu:IsShown() then menu:Hide() else menu:Show() end
        else
            if menu then menu:Hide() end
            addon.ToggleWindow(refreshExport)
        end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Shadsun Quest Export")
        GameTooltip:AddLine(T("Clic gauche : ouvrir ou fermer l’export."), 1, 1, 1)
        GameTooltip:AddLine(T("Clic droit : menu des actions."), 1, 1, 1)
        GameTooltip:AddLine(addon.characterData().trackerHidden and T("Maj ou Ctrl + clic : afficher le cadre de suivi.")
            or T("Maj ou Ctrl + clic : masquer le cadre de suivi (le guide continue)."), 1, 1, 1)
        GameTooltip:AddLine(T("Glisser : déplacer l’icône."), 0.8, 0.8, 0.8)
        local step, route = addon.Nav.Step()
        if step then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(T("Étape %d/%d", route.current or 1, #route.steps) .. " · " .. addon.Route.ActionLabel(step.action), 1, 0.82, 0)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local angle = type(data.minimapAngle) == "number" and data.minimapAngle or 225
    local function place()
        local radians = math.rad(angle)
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER",
            math.cos(radians) * (Minimap:GetWidth() / 2 + 4),
            math.sin(radians) * (Minimap:GetHeight() / 2 + 4))
    end
    place()

    button:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", function()
            local centerX, centerY = Minimap:GetCenter()
            if not centerX or not centerY then return end
            local cursorX, cursorY = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX))
            place()
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        data.minimapAngle = angle
    end)
end
