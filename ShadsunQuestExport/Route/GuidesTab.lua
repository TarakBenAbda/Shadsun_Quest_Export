-- =============================================================================
-- Shadsun Quest Export — Route/GuidesTab.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Onglet Guides : bibliothèque des itinéraires enregistrés (30 par
--      personnage) avec avancement et date ; Reprendre, Voir les étapes,
--      Renommer, Dupliquer, Copier le guide (texte v1), Supprimer.
-- EN : Guides tab: saved routes library with progress and date; resume,
--      view, rename, duplicate, copy (v1 text), delete.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local panel

local MARGIN, ROW_HEIGHT = 16, 40

local function age(timestamp)
    if type(timestamp) ~= "number" then return "" end
    local days = math.floor((time() - timestamp) / 86400)
    if days <= 0 then return T("aujourd'hui") end
    if days == 1 then return T("hier") end
    return T("il y a %d jours", days)
end

local function build(parent)
    panel = parent
    local title = W.Section(parent, T("Mes guides"))
    title:SetPoint("TOPLEFT", MARGIN, -6)
    local status = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", MARGIN, -24)
    status:SetPoint("TOPRIGHT", -MARGIN, -24)
    status:SetJustifyH("LEFT")

    local listPanel = W.Panel(parent)
    listPanel:SetPoint("TOPLEFT", MARGIN - 4, -40)
    listPanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 84)
    local scroll = CreateFrame("ScrollFrame", "ShadsunQuestExportGuidesList", parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", MARGIN, -44)
    scroll:SetPoint("BOTTOMRIGHT", -(MARGIN + 24), 88)
    local content = CreateFrame("Frame", nil, scroll)
    local contentWidth = 720 - 2 * MARGIN - 36
    content:SetSize(contentWidth, 10)
    scroll:SetScrollChild(content)
    local rows = {}

    local function render()
        local routes = addon.Nav.Routes()
        local _, activeIndex = addon.Nav.Active()
        for index, route in ipairs(routes) do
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
                local icon = row:CreateTexture(nil, "ARTWORK")
                icon:SetSize(28, 28)
                icon:SetPoint("LEFT", 6, 0)
                row.icon = icon
                local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                name:SetPoint("TOPLEFT", 42, -5)
                name:SetJustifyH("LEFT")
                name:SetWordWrap(false)
                row.name = name
                local info = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                info:SetPoint("TOPLEFT", 42, -23)
                info:SetJustifyH("LEFT")
                info:SetWordWrap(false)
                row.info = info
                -- Barre d'avancement / progress bar
                local track = row:CreateTexture(nil, "ARTWORK")
                track:SetSize(120, 4)
                track:SetPoint("RIGHT", -10, 0)
                track:SetColorTexture(1, 1, 1, 0.08)
                local bar = row:CreateTexture(nil, "OVERLAY")
                bar:SetHeight(4)
                bar:SetPoint("LEFT", track, "LEFT")
                bar:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.9)
                row.bar = bar
                row:SetScript("OnClick", function(self)
                    panel.selected = self.index
                    render()
                end)
                row:SetScript("OnDoubleClick", function(self) addon.Nav.Activate(self.index); render() end)
                rows[index] = row
            end
            row.index = index
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
            row:SetSize(contentWidth, ROW_HEIGHT - 2)
            local steps = #route.steps
            local current = math.min(route.current or 1, math.max(1, steps))
            local done = route.finished and steps or (current - 1)
            row.icon:SetTexture(W.ActionIcon(route.steps[current] and route.steps[current].action or "note"))
            row.name:SetWidth(contentWidth - 190)
            row.name:SetText((index == activeIndex and "|cff7fd77f> |r" or "") .. (route.title or T("Sans titre")))
            row.info:SetWidth(contentWidth - 190)
            row.info:SetText(T("%d étapes · %d faites · %s", steps, done, age(route.created))
                .. (index == activeIndex and (" · |cff7fd77f" .. T("en cours de suivi") .. "|r") or "")
                .. (route.finished and (" · " .. T("terminé")) or ""))
            row.bar:SetWidth(math.max(1, 120 * done / math.max(1, steps)))
            row.highlight:SetShown(panel.selected == index)
            row:Show()
        end
        for index = #routes + 1, #rows do rows[index]:Hide() end
        content:SetSize(contentWidth, math.max(10, #routes * ROW_HEIGHT))
        scroll:UpdateScrollChildRect()
        status:SetText(#routes == 0 and T("Aucun guide enregistré. Colle un itinéraire dans l'onglet Itinéraire, puis Démarrer.")
            or T("%d guide(s) sur %d · clic : choisir · double-clic : reprendre", #routes, addon.Nav.MAX_ROUTES))
    end
    panel.render = render
    scroll:SetScript("OnSizeChanged", function(_, width)
        if width and width > 100 then contentWidth = width - 4; render() end
    end)

    -- Renommer : champ en bas de la liste / rename field
    local renamePanel = W.Panel(parent)
    renamePanel:SetPoint("BOTTOMLEFT", MARGIN - 4, 80)
    renamePanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 80)
    renamePanel:SetHeight(28)
    renamePanel:Hide()
    local renameBox = CreateFrame("EditBox", nil, renamePanel)
    renameBox:SetPoint("TOPLEFT", 6, -4)
    renameBox:SetPoint("BOTTOMRIGHT", -190, 4)
    renameBox:SetAutoFocus(false)
    renameBox:SetFontObject(GameFontHighlightSmall)
    renameBox:SetMaxLetters(120)
    local function setRenaming(on)
        renamePanel:SetShown(on)
        listPanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), on and 112 or 84)
        scroll:SetPoint("BOTTOMRIGHT", -(MARGIN + 24), on and 116 or 88)
        if on then renameBox:SetFocus() else renameBox:ClearFocus() end
    end
    local function saveName()
        local route = addon.Nav.Routes()[panel.selected or 0]
        local name = addon.displayable(addon.text(renameBox:GetText()) or "")
        if route and name ~= "" then route.title = name end
        setRenaming(false)
        render()
        if addon.UpdateTracker then addon.UpdateTracker() end
    end
    renameBox:SetScript("OnEnterPressed", saveName)
    renameBox:SetScript("OnEscapePressed", function() setRenaming(false) end)
    local saveButton = W.Button(renamePanel, T("Enregistrer"), saveName, 90, {small = true, primary = true})
    saveButton:SetPoint("RIGHT", -94, 0)
    local cancelButton = W.Button(renamePanel, T("Annuler"), function() setRenaming(false) end, 80, {small = true})
    cancelButton:SetPoint("RIGHT", -6, 0)

    local function selected() return addon.Nav.Routes()[panel.selected or 0], panel.selected end

    local resume = W.Button(parent, T("Reprendre"), function()
        local route, index = selected()
        if route then addon.Nav.Activate(index); render() end
    end, 110, {primary = true, icon = W.ActionIcon("go")})
    resume:SetPoint("BOTTOMLEFT", MARGIN - 4, 46)
    local view = W.Button(parent, T("Voir les étapes"), function()
        local _, index = selected()
        if index then addon.OpenSavedRoute(index) end
    end, 96)
    view:SetPoint("LEFT", resume, "RIGHT", 6, 0)
    local rename = W.Button(parent, T("Renommer"), function()
        local route = selected()
        if not route then return end
        renameBox:SetText(route.title or "")
        setRenaming(true)
    end, 90)
    rename:SetPoint("LEFT", view, "RIGHT", 6, 0)
    local duplicate = W.Button(parent, T("Dupliquer"), function()
        local _, index = selected()
        if index then addon.Nav.Duplicate(index); panel.selected = 1; render() end
    end, 90)
    duplicate:SetPoint("LEFT", rename, "RIGHT", 6, 0)
    local copy = W.Button(parent, T("Copier le guide"), function()
        local route = selected()
        if route then
            addon.ShowText(addon.Route.ToText(route, true),
                T("Guide au format v1 — sélectionne, copie, puis partage-le ou donne-le à ton IA."), nil, true)
        end
    end, 110, {icon = W.ActionIcon("note")})
    copy:SetPoint("BOTTOMLEFT", MARGIN - 4, 16)
    local stop = W.Button(parent, T("Arrêter le suivi"), function() addon.Nav.Stop(); render() end, 110)
    stop:SetPoint("LEFT", copy, "RIGHT", 6, 0)
    local delete = W.Button(parent, T("Supprimer le guide"), function()
        local _, index = selected()
        if index then addon.Nav.Delete(index); panel.selected = nil; render() end
    end, 120)
    delete:SetPoint("BOTTOMRIGHT", -(MARGIN + 10), 16)
end

addon.RegisterTab("guides", "Guides", 3, build, function(parent) parent.render() end, addon.W.ActionIcon("train"))

function addon.ToggleGuides() addon.ToggleTab("guides") end
function addon.GuidesPanel() return panel end
