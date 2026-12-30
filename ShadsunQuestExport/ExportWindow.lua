-- =============================================================================
-- Shadsun Quest Export — ExportWindow.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Onglet Export : catégories (libellé cliquable + infobulle), préréglages,
--      aperçu en lecture seule, compteurs. Le même aperçu sert à afficher un
--      texte (consigne, diagnostic, guide, demande à l'IA) avec un bouton
--      « Retour à l'export ».
-- EN : Export tab: categories, presets, read-only preview, counters; the
--      preview also shows texts (prompt, diagnostics…) with a Back button.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local panel

local MARGIN = 16
local COLUMNS, ROWS = 3, 9

local function build(parent, refresh)
    panel = parent
    local columnWidth = math.floor((720 - 2 * MARGIN) / COLUMNS)

    -- Catégories / categories ----------------------------------------------------
    local box = W.Panel(parent)
    box:SetPoint("TOPLEFT", MARGIN - 6, -4)
    box:SetPoint("TOPRIGHT", -(MARGIN - 6), -4)
    box:SetHeight(44 + ROWS * 22)
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", MARGIN, -14)
    title:SetText(T("Catégories à exporter"))

    local none = W.Button(parent, T("Aucun"), function() refresh("none") end, 64)
    none:SetPoint("TOPRIGHT", -MARGIN, -10)
    local all = W.Button(parent, T("Complet"), function() refresh("all", true) end, 72,
        {tooltip = T("Tout cocher. Cet export devient la référence du Delta.")})
    all:SetPoint("RIGHT", none, "LEFT", -6, 0)
    local summary = W.Button(parent, T("Rapide"), function() refresh("summary", true) end, 72,
        {tooltip = T("Préréglage court (anciennement Résumé).")})
    summary:SetPoint("RIGHT", all, "LEFT", -6, 0)
    local delta = W.Button(parent, T("Delta"), function() refresh("delta", true) end, 64,
        {tooltip = T("Seulement ce qui a changé depuis le dernier export Complet, avec le contexte pour l'IA.")})
    delta:SetPoint("RIGHT", summary, "LEFT", -6, 0)

    local checks = {}
    for index, category in ipairs(addon.exportCategories) do
        local key = category[1]
        local column = math.floor((index - 1) / ROWS)
        local row = (index - 1) % ROWS
        local check = W.Check(parent, T(category[2]), columnWidth - 4, T(category[5]), function(checked)
            local data = addon.characterData()
            data.exportSelection = data.exportSelection or addon.exportSelection("summary")
            data.exportSelection[key] = checked
            refresh()
        end)
        check:SetPoint("TOPLEFT", MARGIN + column * columnWidth, -38 - row * 22)
        checks[key] = check
    end

    -- Ligne d'état / status line --------------------------------------------------
    local textTop = -4 - (44 + ROWS * 22) - 8
    local status = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", MARGIN, textTop)
    status:SetPoint("TOPRIGHT", -MARGIN, textTop)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)

    -- Aperçu en lecture seule / read-only preview ---------------------------------
    local textBackground = W.Panel(parent)
    textBackground:SetPoint("TOPLEFT", MARGIN - 6, textTop - 18)
    textBackground:SetPoint("BOTTOMRIGHT", -(MARGIN - 6), 62)
    local scroll = CreateFrame("ScrollFrame", "ShadsunQuestExportScroll", parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", MARGIN, textTop - 22)
    scroll:SetPoint("BOTTOMRIGHT", -(MARGIN + 24), 66)
    local editBox = CreateFrame("EditBox", nil, scroll)
    editBox:SetWidth(720 - 2 * MARGIN - 34)
    editBox:SetMultiLine(true)
    editBox:SetAutoFocus(false)
    editBox:SetFontObject(GameFontHighlightSmall)
    editBox:SetTextInsets(2, 2, 2, 2)
    editBox:SetMaxLetters(0)
    editBox:EnableMouse(true)
    scroll:SetScrollChild(editBox)
    scroll:SetScript("OnSizeChanged", function(_, width) if width and width > 40 then editBox:SetWidth(width - 8) end end)
    scroll:SetScript("OnMouseDown", function() editBox:SetFocus() end)

    local function selectAll()
        editBox:SetFocus()
        editBox:SetCursorPosition(0)
        editBox:HighlightText()
        scroll:UpdateScrollChildRect()
        scroll:SetVerticalScroll(0)
        status:SetText("|cff7fd77f" .. T("Texte sélectionné.") .. "|r " .. T("Appuie sur Ctrl+C (Cmd+C sur Mac), puis colle-le dans ton IA."))
    end
    editBox:SetScript("OnEscapePressed", function() addon.MainWindow:Hide() end)
    parent:SetScript("OnHide", function() editBox:ClearFocus() end)
    editBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput and panel.text then
            self:SetText(panel.text)
            selectAll()
        end
    end)

    -- Boutons / buttons -------------------------------------------------------------
    -- Une seule rangée : « Retour à l'export » prend la place d'« Actualiser »
    -- quand un texte (consigne, diagnostic) est affiché.
    -- One single row: "Back to export" replaces "Refresh" while a text is shown.
    local ROW_Y = 30
    local refreshButton = W.Button(parent, T("Actualiser"), function() refresh(nil, false, true) end, 96,
        {icon = "Interface\\Icons\\INV_Misc_PocketWatch_01"})
    refreshButton:SetPoint("BOTTOMLEFT", MARGIN - 4, ROW_Y)
    local backButton = W.Button(parent, T("Retour à l'export"), function() refresh() end, 96)
    backButton:SetPoint("BOTTOMLEFT", MARGIN - 4, ROW_Y)
    backButton:Hide()
    local askButton = W.Button(parent, T("Demander la suite à l'IA"), function() addon.ShowAskAI() end, 96,
        {icon = W.ActionIcon("talk"), tooltip = T("Consigne + export + état de l'itinéraire, prêts à copier dans ChatGPT ou Claude.")})
    local function placeRow(first)
        askButton:ClearAllPoints()
        askButton:SetPoint("LEFT", first, "RIGHT", 6, 0)
    end
    placeRow(refreshButton)
    local promptButton = W.Button(parent, T("Consigne pour l'IA"), function() addon.ShowPrompt() end, 96,
        {icon = W.ActionIcon("note"), tooltip = T("Texte à coller au début d'une conversation avec une IA qui n'a ni la skill ni les instructions du projet.")})
    promptButton:SetPoint("LEFT", askButton, "RIGHT", 6, 0)
    local diagButton = W.Button(parent, T("Diagnostic"), function() addon.ShowDiagnostic() end, 96,
        {icon = "Interface\\Icons\\INV_Misc_Spyglass_02"})
    diagButton:SetPoint("LEFT", promptButton, "RIGHT", 6, 0)
    local copyButton = W.Button(parent, T("Sélectionner pour copier"), function()
        if panel.mode == "export" then refresh(nil, true) else selectAll() end
    end, 150, {primary = true})
    copyButton:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), ROW_Y)
    local credit = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    credit:SetPoint("BOTTOMRIGHT", -(MARGIN - 2), 12)
    credit:SetText(T("Créé par %s", addon.author))
    -- La fenêtre s'élargit si la rangée ne tient pas (textes plus longs en jeu).
    -- The window widens if the row does not fit (longer texts in game).
    local rowWidth = math.max(refreshButton:GetWidth(), backButton:GetWidth()) + askButton:GetWidth()
        + promptButton:GetWidth() + diagButton:GetWidth() + copyButton:GetWidth() + 4 * 6 + 24
    addon.RequireWindowWidth(rowWidth + 2 * (MARGIN - 4))

    local function showText(text)
        panel.text = text
        editBox:SetText(text)
        editBox:SetCursorPosition(0)
        scroll:UpdateScrollChildRect()
        scroll:SetVerticalScroll(0)
        editBox:ClearFocus()
    end

    function panel:ShowExport(exportText, selection, focus, lineCount)
        self.mode = "export"
        backButton:Hide()
        refreshButton:Show()
        placeRow(refreshButton)
        local selected = 0
        for key, check in pairs(checks) do
            check:SetChecked(selection[key] == true)
            if selection[key] then selected = selected + 1 end
        end
        showText(exportText)
        status:SetText(T("Aperçu · %d/%d catégories · %s lignes · %s caractères · ~%s jetons",
            selected, #addon.exportCategories, addon.thousands(lineCount or 0),
            addon.thousands(#exportText), addon.thousands(#exportText / 3.5)))
        if focus then selectAll() end
    end

    function panel:ShowText(text, heading, focus)
        self.mode = "text"
        refreshButton:Hide()
        backButton:Show()
        placeRow(backButton)
        showText(text)
        status:SetText(heading or "")
        if focus then selectAll() end
    end
end

addon.RegisterTab("export", "Export", 1, function(parent) build(parent, addon.refreshExport) end, nil, W.ActionIcon("note"))

function addon.ShowExport(exportText, selection, _, focus, lineCount)
    addon.ShowTab("export")
    panel:ShowExport(exportText, selection, focus, lineCount)
    -- Compatibilité des tests et du diagnostic. / Compatibility for tests.
    addon.MainWindow.text = exportText
end

function addon.ShowText(text, heading, _, focus)
    addon.ShowTab("export")
    panel:ShowText(text, heading, focus)
    addon.MainWindow.text = text
end

function addon.ToggleWindow(refresh)
    if addon.CurrentTab() then
        addon.MainWindow:Hide()
    else
        refresh(nil, false, true)
    end
end
