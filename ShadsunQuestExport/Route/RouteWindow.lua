-- =============================================================================
-- Shadsun Quest Export — Route/RouteWindow.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Onglet Itinéraire : coller la réponse de l'IA (zone
--      entière cliquable, analyse automatique après collage), vérifier les
--      étapes affichées en entier avec leur icône (erreurs en rouge,
--      avertissements en orange, détail au survol), réordonner, supprimer,
--      démarrer, reprendre ou supprimer un itinéraire enregistré.
--      Un add-on ne peut pas lire le presse-papiers : le bouton « Coller »
--      prépare la zone et l'on appuie sur Ctrl+V.
-- EN : Resizable route window: paste (whole area clickable, auto-analyse),
--      check full-text steps with icons, reorder, start, resume or delete.
--      Add-ons cannot read the clipboard: « Paste » focuses the box for Ctrl+V.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local frame

local WIDTH, HEIGHT, MARGIN = 720, 600, 16
local PASTE_HEIGHT = 110

local colors = {error = "|cffff5555", warning = "|cffffb347", info = "|cff9d9d9d"}

local function stepLine(step)
    local status = addon.RouteLogic.Status(step)
    local mark = ""
    if status == "done" then mark = "|cff7fd77f" .. T(step.doneAhead and "faite en avance" or "fait") .. "|r · "
    elseif status ~= "todo" then mark = "|cff9d9d9d" .. addon.RouteLogic.Label(status) .. "|r · " end
    local parts = {mark .. "|cffe6c066" .. addon.Route.ActionLabel(step.action) .. "|r"}
    if step.mapID then
        parts[#parts + 1] = (addon.Zones.Name(step.mapID) or step.zoneName or "?") .. " #" .. step.mapID
    elseif step.zoneName then
        parts[#parts + 1] = step.zoneName
    end
    if step.x then parts[#parts + 1] = addon.decimal(step.x) .. " " .. addon.decimal(step.y) end
    if step.level then parts[#parts + 1] = "|cff9d9d9d" .. T("niv. %s", step.level) .. "|r" end
    local line = table.concat(parts, " · ")
    if step.text and step.text ~= "" then line = line .. "\n" .. step.text end
    local quests = addon.RouteLogic.QuestList(step)
    if quests and #quests > 1 then
        line = line .. "  |cff9d9d9d" .. T("(quêtes %s)", table.concat(quests, ", ")) .. "|r"
    elseif step.quest then line = line .. "  |cff9d9d9d" .. T("(quête %d)", step.quest) .. "|r" end
    if step.skipped then line = line .. "  |cff9d9d9d" .. T("passée : %s", step.skipped) .. "|r" end
    if step.condition then line = line .. "  |cff9d9d9d" .. T("si : %s", step.conditionText or "?") .. "|r" end
    if step.target then line = line .. "  |cff9d9d9d" .. T("cible : %s", step.target) .. "|r" end
    return line
end

local function stepMarker(step)
    local marker
    for _, item in ipairs(step.issues or {}) do
        if item.level == "error" then return colors.error .. "[!]|r" end
        if item.level == "warning" then marker = colors.warning .. "[!]|r" end
    end
    return marker or ""
end

local function create(parent)
    frame = parent

    -- 1. Coller / paste -------------------------------------------------------------
    local pasteTitle = W.Section(frame, T("1. Coller la réponse de l'IA (bloc #SQE-ITINERAIRE ou lignes /way)"))
    pasteTitle:SetPoint("TOPLEFT", MARGIN, -6)
    local pastePanel = W.Panel(frame)
    pastePanel:SetPoint("TOPLEFT", MARGIN - 4, -22)
    pastePanel:SetPoint("TOPRIGHT", -(MARGIN - 4), -22)
    pastePanel:SetHeight(PASTE_HEIGHT)
    local pasteScroll = CreateFrame("ScrollFrame", "ShadsunQuestExportRoutePaste", frame, "UIPanelScrollFrameTemplate")
    pasteScroll:SetPoint("TOPLEFT", MARGIN + 2, -26)
    pasteScroll:SetPoint("TOPRIGHT", -(MARGIN + 24), -26)
    pasteScroll:SetHeight(PASTE_HEIGHT - 8)
    local paste = CreateFrame("EditBox", nil, pasteScroll)
    paste:SetWidth(WIDTH - 2 * MARGIN - 36)
    -- Hauteur minimale = toute la zone : un clic n'importe où donne le focus.
    -- Minimum height = whole area: a click anywhere focuses the box.
    paste:SetHeight(PASTE_HEIGHT - 8)
    paste:SetMultiLine(true)
    paste:SetAutoFocus(false)
    paste:SetFontObject(GameFontHighlightSmall)
    paste:SetTextInsets(4, 4, 4, 4)
    paste:SetMaxLetters(0)
    paste:EnableMouse(true)
    paste:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    pasteScroll:SetScrollChild(paste)
    pasteScroll:SetScript("OnMouseDown", function() paste:SetFocus() end)
    pastePanel:EnableMouse(true)
    pastePanel:SetScript("OnMouseDown", function() paste:SetFocus() end)
    pasteScroll:SetScript("OnSizeChanged", function(_, width) if width and width > 40 then paste:SetWidth(width - 6) end end)
    frame.paste = paste

    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", pastePanel, "TOPLEFT", 8, -8)
    hint:SetText(T("Clique ici puis appuie sur Ctrl+V (Cmd+V sur Mac)."))
    paste:SetScript("OnEditFocusGained", function() hint:Hide() end)
    paste:SetScript("OnEditFocusLost", function(self) hint:SetShown(self:GetText() == "") end)

    -- 2. Étapes / steps ---------------------------------------------------------------
    local listTitle = W.Section(frame, T("2. Vérifier les étapes"))
    listTitle:SetPoint("TOPLEFT", MARGIN, -172)
    local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", MARGIN, -190)
    status:SetPoint("TOPRIGHT", -MARGIN, -190)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)

    local listPanel = W.Panel(frame)
    listPanel:SetPoint("TOPLEFT", MARGIN - 4, -206)
    listPanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 84)
    local listScroll = CreateFrame("ScrollFrame", "ShadsunQuestExportRouteList", frame, "UIPanelScrollFrameTemplate")
    listScroll:SetPoint("TOPLEFT", MARGIN, -210)
    listScroll:SetPoint("BOTTOMRIGHT", -(MARGIN + 24), 88)
    local content = CreateFrame("Frame", nil, listScroll)
    content:SetSize(WIDTH - 2 * MARGIN - 36, 10)
    listScroll:SetScrollChild(content)
    local rows = {}
    local contentWidth = WIDTH - 2 * MARGIN - 36

    local function render()
        local route = frame.route
        local steps = route and route.steps or {}
        local y = 0
        for index, step in ipairs(steps) do
            local row = rows[index]
            if not row then
                row = CreateFrame("Button", nil, content)
                local highlight = row:CreateTexture(nil, "BACKGROUND")
                highlight:SetAllPoints(row)
                highlight:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.16)
                row.highlight = highlight
                local hover = row:CreateTexture(nil, "HIGHLIGHT")
                hover:SetAllPoints(row)
                hover:SetColorTexture(1, 1, 1, 0.05)
                local number = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                number:SetPoint("TOPLEFT", 4, -5)
                number:SetWidth(26)
                number:SetJustifyH("RIGHT")
                row.number = number
                local icon = row:CreateTexture(nil, "ARTWORK")
                icon:SetSize(16, 16)
                icon:SetPoint("TOPLEFT", 34, -3)
                row.icon = icon
                local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                text:SetPoint("TOPLEFT", 56, -5)
                text:SetJustifyH("LEFT")
                text:SetWordWrap(true)
                row.label = text
                local marker = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                marker:SetPoint("TOPRIGHT", -4, -5)
                row.marker = marker
                row:SetScript("OnClick", function(self)
                    frame.selected = self.index
                    render()
                end)
                row:SetScript("OnEnter", function(self)
                    local current = frame.route and frame.route.steps[self.index]
                    if not current then return end
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(T("Étape %d", self.index))
                    GameTooltip:AddLine(stepLine(current), 1, 1, 1, true)
                    for _, item in ipairs(current.issues or {}) do
                        GameTooltip:AddLine((colors[item.level] or "") .. T(item.key, unpack(item.args or {})) .. "|r", 1, 1, 1, true)
                    end
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                rows[index] = row
            end
            row.index = index
            step.number = index
            local current = frame.loaded and route.current == index
            row.number:SetText((current and "|cff7fd77f>|r " or "") .. index .. ".")
            row.icon:SetTexture(W.ActionIcon(step.action))
            row.label:SetWidth(contentWidth - 84)
            row.label:SetText(stepLine(step))
            row.marker:SetText(stepMarker(step))
            local height = math.max(24, math.ceil(row.label:GetStringHeight() or 12) + 10)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetSize(contentWidth, height)
            row.highlight:SetShown(frame.selected == index)
            row:Show()
            y = y + height
        end
        for index = #steps + 1, #rows do rows[index]:Hide() end
        content:SetSize(contentWidth, math.max(10, y))
        listScroll:UpdateScrollChildRect()

        if not route then
            status:SetText(T("Aucun itinéraire analysé."))
        else
            local errors, warnings = addon.Route.CountIssues(route)
            status:SetText(T("%s · %d étapes · %d erreur(s) · %d avertissement(s) — survole une étape pour le détail.",
                route.title or T("Sans titre"), #steps, errors, warnings))
        end
    end
    frame.render = render
    listScroll:SetScript("OnSizeChanged", function(_, width)
        if width and width > 100 then
            contentWidth = width - 4
            render()
        end
    end)

    local function analyse()
        local route = addon.Route.Enrich(addon.Route.Parse(paste:GetText()))
        frame.route, frame.loaded, frame.selected = route, nil, nil
        frame.analysedText = paste:GetText()
        if #route.steps == 0 then
            frame.route = nil
            render()
            status:SetText(colors.error .. T("Aucune étape trouvée. Vérifie le bloc #SQE-ITINERAIRE … #FIN.") .. "|r")
            return
        end
        paste:ClearFocus()
        render()
    end
    frame.analyse = analyse

    -- Analyse automatique quand un texte d'itinéraire vient d'être collé.
    -- Auto-analyse when a route text has just been pasted.
    local lastLength = 0
    paste:SetScript("OnTextChanged", function(self, userInput)
        local text = self:GetText() or ""
        if userInput and #text - lastLength > 40 and (text:find("SQE", 1, true) or text:find("/way", 1, true)) then
            lastLength = #text
            analyse()
            return
        end
        lastLength = #text
    end)

    -- Boutons sous la zone de collage / buttons under the paste area ----------------
    local pasteButton = W.Button(frame, T("Coller"), function()
        paste:SetText("")
        lastLength = 0
        paste:SetFocus()
        status:SetText("|cffe6c066" .. T("Appuie maintenant sur Ctrl+V : l'analyse se lance toute seule.") .. "|r")
    end, 80, {icon = W.ActionIcon("note"), tooltip = T("Un add-on ne peut pas lire le presse-papiers : ce bouton vide la zone et la prépare. Appuie ensuite sur Ctrl+V.")})
    pasteButton:SetPoint("TOPLEFT", MARGIN - 4, -140)
    local analyseButton = W.Button(frame, T("Analyser"), analyse, 90, {primary = true})
    analyseButton:SetPoint("LEFT", pasteButton, "RIGHT", 6, 0)
    local clearButton = W.Button(frame, T("Effacer"), function()
        paste:SetText("")
        lastLength = 0
        frame.route, frame.loaded, frame.selected = nil, nil, nil
        render()
    end, 80)
    clearButton:SetPoint("LEFT", analyseButton, "RIGHT", 6, 0)
    local promptButton = W.Button(frame, T("Consigne pour l'IA"), function() addon.ShowPrompt() end, 96)
    promptButton:SetPoint("LEFT", clearButton, "RIGHT", 6, 0)
    local saveGuideButton = W.Button(frame, T("Enregistrer comme guide"), function()
        if frame.openNamePanel then frame.openNamePanel() end
    end, 120, {icon = W.ActionIcon("train"),
        tooltip = T("Ajoute cet itinéraire à l'onglet Guides sans le démarrer ; tu choisis son nom.")})
    saveGuideButton:SetPoint("LEFT", promptButton, "RIGHT", 6, 0)

    -- Modification d'une étape : sa ligne au format v1, modifiable puis relue.
    -- Step editing: its v1 line, edited then re-read.
    local editPanel = W.Panel(frame)
    editPanel:SetPoint("BOTTOMLEFT", MARGIN - 4, 80)
    editPanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 80)
    editPanel:SetHeight(28)
    editPanel:Hide()
    local editBox = CreateFrame("EditBox", nil, editPanel)
    editBox:SetPoint("TOPLEFT", 6, -4)
    editBox:SetPoint("BOTTOMRIGHT", -190, 4)
    editBox:SetAutoFocus(false)
    editBox:SetFontObject(GameFontHighlightSmall)
    editBox:SetMaxLetters(0)
    local function setEditing(on)
        editPanel:SetShown(on)
        listPanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), on and 112 or 84)
        listScroll:SetPoint("BOTTOMRIGHT", -(MARGIN + 24), on and 116 or 88)
        if on then editBox:SetFocus() else editBox:ClearFocus() end
    end
    local function saveEdit()
        local route, index = frame.route, frame.selected
        if not route or not index then return setEditing(false) end
        local step = addon.Route.ParseStep(editBox:GetText(), index)
        if step then
            addon.Route.Enrich({steps = {step}})
            route.steps[index] = step
        end
        setEditing(false)
        render()
    end
    editBox:SetScript("OnEnterPressed", saveEdit)
    editBox:SetScript("OnEscapePressed", function() setEditing(false) end)
    local saveButton = W.Button(editPanel, T("Enregistrer"), saveEdit, 90, {small = true, primary = true})
    saveButton:SetPoint("RIGHT", -94, 0)
    local cancelButton = W.Button(editPanel, T("Annuler"), function() setEditing(false) end, 80, {small = true})
    cancelButton:SetPoint("RIGHT", -6, 0)

    -- Nom du guide à enregistrer (sans démarrer). / Name of the guide to save.
    local namePanel = W.Panel(frame)
    namePanel:SetPoint("BOTTOMLEFT", MARGIN - 4, 80)
    namePanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 80)
    namePanel:SetHeight(28)
    namePanel:Hide()
    local nameLabel = namePanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameLabel:SetPoint("LEFT", 8, 0)
    nameLabel:SetText(T("Nom du guide :"))
    local nameBox = CreateFrame("EditBox", nil, namePanel)
    nameBox:SetPoint("LEFT", nameLabel, "RIGHT", 8, 0)
    nameBox:SetPoint("RIGHT", -190, 0)
    nameBox:SetHeight(20)
    nameBox:SetAutoFocus(false)
    nameBox:SetFontObject(GameFontHighlightSmall)
    nameBox:SetMaxLetters(120)
    local function setNaming(on)
        namePanel:SetShown(on)
        if on then setEditing(false) end
        listPanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), on and 112 or 84)
        listScroll:SetPoint("BOTTOMRIGHT", -(MARGIN + 24), on and 116 or 88)
        if on then nameBox:SetFocus() else nameBox:ClearFocus() end
    end
    local function saveGuide()
        local route = frame.route
        if not route then return setNaming(false) end
        local name = addon.displayable(addon.text(nameBox:GetText()) or "")
        if name == "" then name = nil end
        if frame.loaded then
            -- Déjà dans la bibliothèque : on la renomme seulement. / Already saved: rename.
            if name then route.title = name end
        else
            frame.loaded = addon.Nav.AddGuide(route, name)
        end
        setNaming(false)
        render()
        addon.message(T("Guide enregistré : %s (onglet Guides). Démarre-le quand tu veux.", route.title or ""))
    end
    nameBox:SetScript("OnEnterPressed", saveGuide)
    nameBox:SetScript("OnEscapePressed", function() setNaming(false) end)
    local saveNameButton = W.Button(namePanel, T("Enregistrer"), saveGuide, 90, {small = true, primary = true})
    saveNameButton:SetPoint("RIGHT", -94, 0)
    local cancelNameButton = W.Button(namePanel, T("Annuler"), function() setNaming(false) end, 80, {small = true})
    cancelNameButton:SetPoint("RIGHT", -6, 0)
    function frame.openNamePanel()
        -- Le texte collé prime sur l'itinéraire affiché (souvent celui en cours).
        -- The pasted text wins over the displayed route (often the active one).
        local text = paste:GetText() or ""
        if text:find("%S") and text ~= frame.analysedText then analyse() end
        if not frame.route then analyse() end
        if not frame.route then return end
        nameBox:SetText(frame.route.title or "")
        setNaming(true)
    end

    local function move(delta)
        local route, index = frame.route, frame.selected
        if not route or not index then return end
        local target = index + delta
        if target < 1 or target > #route.steps then return end
        route.steps[index], route.steps[target] = route.steps[target], route.steps[index]
        frame.selected = target
        render()
    end
    local upButton = W.Button(frame, T("Monter"), function() move(-1) end, 72)
    upButton:SetPoint("BOTTOMLEFT", MARGIN - 4, 46)
    local downButton = W.Button(frame, T("Descendre"), function() move(1) end, 72)
    downButton:SetPoint("LEFT", upButton, "RIGHT", 6, 0)
    local editButton = W.Button(frame, T("Modifier"), function()
        local route, index = frame.route, frame.selected
        if not route or not index then return end
        editBox:SetText(addon.Route.StepToText(route.steps[index], index))
        namePanel:Hide()
        setEditing(true)
    end, 72, {tooltip = T("Modifie la ligne de l'étape choisie (même format que l'IA), puis Entrée.")})
    editButton:SetPoint("LEFT", downButton, "RIGHT", 6, 0)
    local addButton = W.Button(frame, T("Ajouter ici"), function()
        local route = frame.route
        if not route then
            route = {version = 1, steps = {}, title = T("Itinéraire du %s", date("%Y-%m-%d %H:%M"))}
            frame.route = route
        end
        local mapID = C_Map and addon.read(C_Map.GetBestMapForUnit, "player")
        local position = mapID and addon.read(C_Map.GetPlayerMapPosition, mapID, "player")
        local x, y
        if position and position.GetXY then x, y = position:GetXY() end
        local step = {issues = {}, action = "go", mapID = mapID, source = "export", text = T("Point ajouté"),
            x = x and math.floor(x * 1000 + 0.5) / 10 or nil, y = y and math.floor(y * 1000 + 0.5) / 10 or nil}
        local index = (frame.selected or #route.steps) + 1
        table.insert(route.steps, index, step)
        frame.selected = index
        render()
    end, 90, {tooltip = T("Ajoute une étape « aller » à ta position actuelle, après l'étape choisie.")})
    addButton:SetPoint("LEFT", editButton, "RIGHT", 6, 0)
    local deleteStep = W.Button(frame, T("Supprimer l'étape"), function()
        local route, index = frame.route, frame.selected
        if route and index then
            table.remove(route.steps, index)
            frame.selected = nil
            render()
        end
    end, 96)
    deleteStep:SetPoint("LEFT", addButton, "RIGHT", 6, 0)

    local goButton = W.Button(frame, T("Aller à l'étape"), function()
        if frame.loaded and frame.selected then
            addon.Nav.Activate(frame.loaded)
            addon.Nav.Go(frame.selected)
            render()
        end
    end, 96, {tooltip = T("Suit directement l'étape choisie de l'itinéraire démarré.")})
    goButton:SetPoint("BOTTOMLEFT", MARGIN - 4, 16)
    local askButton = W.Button(frame, T("Demander la suite à l'IA"), function() addon.ShowAskAI() end, 96,
        {icon = W.ActionIcon("talk")})
    askButton:SetPoint("LEFT", goButton, "RIGHT", 6, 0)
    -- Recherche d'étape (3.0) : un numéro choisit l'étape, un mot cherche la
    -- suivante qui le contient. / Step search: a number or a word.
    local search = W.Input(frame, 150, T("N° ou mot à chercher"), nil, function(text)
        local route = frame.route
        if not route or text == "" then return end
        local number = tonumber(text)
        if number and route.steps[number] then
            frame.selected = number
        else
            local wanted = addon.Import.Normalize(text)
            local start = frame.selected or 0
            for offset = 1, #route.steps do
                local index = (start + offset - 1) % #route.steps + 1
                local step = route.steps[index]
                local hay = addon.Import.Normalize((step.text or "") .. " " .. (step.details or "") .. " " .. (step.target or "") .. " " .. (step.zoneName or ""))
                if hay:find(wanted, 1, true) then frame.selected = index; break end
            end
        end
        render()
    end)
    search:SetPoint("LEFT", askButton, "RIGHT", 6, 0)
    frame.search = search

    local startButton = W.Button(frame, T("Démarrer l'itinéraire"), function()
        if not frame.route or #frame.route.steps == 0 then return end
        if frame.loaded then
            addon.Nav.Activate(frame.loaded)
            if frame.selected then addon.Nav.Go(frame.selected) end
        else
            frame.loaded = 1
            addon.Nav.Save(frame.route)
        end
        render()
    end, 160, {primary = true, icon = W.ActionIcon("go")})
    startButton:SetPoint("BOTTOMRIGHT", -(MARGIN + 10), 16)

    function frame:Refresh()
        if not frame.route or frame.loaded then
            local route, index = addon.Nav.Active()
            if route then frame.route, frame.loaded = route, index end
        end
        hint:SetShown(paste:GetText() == "")
        render()
    end
end

addon.RegisterTab("route", "Itinéraire", 2, create, function(parent) parent:Refresh() end, addon.W.ActionIcon("go"))

function addon.ToggleRouteWindow() addon.ToggleTab("route") end

-- Ouvre un itinéraire enregistré dans l'onglet. / Opens a saved route in the tab.
function addon.OpenSavedRoute(index)
    addon.ShowTab("route")
    local route = addon.Nav.Routes()[index]
    if route then frame.route, frame.loaded, frame.selected = route, index, nil end
    frame.render()
end

-- Pour les tests et la commande /shadsun : ouvrir avec un texte.
-- For tests and commands: open with a text.
function addon.OpenRouteWindowWith(text)
    addon.ShowTab("route")
    frame.paste:SetText(text or "")
end

function addon.RouteTabFrame() return frame end
