-- =============================================================================
-- Shadsun Quest Export — Route/GuidesTab.lua
-- Auteur : Tarak Ben Abda – novembre 2026 · Created by Tarak Ben Abda (2.0, décembre 2026)
-- FR : Onglet Guides (2.0) : sous-onglets Bibliothèque, Aperçu, Importer,
--      Réalignement et Patchs. La bibliothèque réunit guides personnels,
--      guides partagés sur le compte et guides des packs importés, rangés en
--      dossiers imbriqués, avec fil d'Ariane, recherche (titre FR/EN, zone,
--      niveau, numéro de quête, PNJ), filtres, tri, favoris, récents et
--      archives. La liste est virtualisée (nombre fixe de lignes). Aucun
--      plafond de nombre ; suppression seulement après confirmation.
--      Les guides de packs s'ouvrent en lecture seule : « Dupliquer » en fait
--      une adaptation personnelle modifiable.
-- EN : Guides tab (2.0): Library, Preview, Import, Realign and Patches
--      sub-tabs; nested folders, search, filters, virtualised list, no count
--      limit, confirmed deletion; pack guides are read-only.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local panel
local views, viewOrder = {}, {}

local MARGIN, ROW = 16, 34
local FOLDER_ICON = "Interface\\Icons\\INV_Misc_Bag_08"

-- Sous-onglets enregistrés par les autres fichiers. / Sub-views registry.
function addon.RegisterGuidesView(key, label, position, builder, onShow)
    views[key] = {key = key, label = label, position = position, builder = builder, onShow = onShow}
    viewOrder[#viewOrder + 1] = key
    table.sort(viewOrder, function(a, b) return views[a].position < views[b].position end)
end

local function age(timestamp)
    if type(timestamp) ~= "number" then return "" end
    local days = math.floor((time() - timestamp) / 86400)
    if days <= 0 then return T("aujourd'hui") end
    if days == 1 then return T("hier") end
    return T("il y a %d jours", days)
end
addon.GuideAge = age

-- Guide de pack → adaptation personnelle (forme v1). / Pack guide → personal route.
function addon.PackGuideToRoute(packId, guideId)
    local loaded = addon.GuideRuntime.Load(packId, guideId)
    if not loaded then return nil end
    local route = {steps = {}, created = time(), current = 1}
    for position, step in ipairs(loaded.view.steps) do
        local display = addon.GuideRuntime.DisplayStepFor(loaded, step, position)
        route.steps[position] = {action = display.action, text = display.text, mapID = display.mapID, x = display.x,
            y = display.y, quest = display.quest, target = display.target, source = "pack"}
    end
    local titleKey = loaded.view.guide.titleKey
    route.title = addon.Texts.Sanitize(addon.Texts.Resolve(loaded.pack, titleKey, nil, loaded.overlay) or guideId) .. " " .. T("(adaptation)")
    return route
end

-- -----------------------------------------------------------------------------
-- Bibliothèque / library view
-- -----------------------------------------------------------------------------
local function buildLibrary(view)
    local state = {folder = nil, mode = "folder", kind = "all", status = "all", faction = "all", sort = "name",
        search = "", myLevel = false, internal = false, locale = "all"}
    panel.state = state

    local breadcrumb = view:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    breadcrumb:SetPoint("TOPLEFT", MARGIN, -4)
    breadcrumb:SetPoint("RIGHT", -240, 0)
    breadcrumb:SetJustifyH("LEFT")
    breadcrumb:SetWordWrap(false)
    local up = W.Button(view, T("Dossier parent"), function()
        local folder = state.folder and addon.Store.Library().folders[state.folder]
        state.folder = folder and folder.parent or nil
        panel.render()
    end, 100, {small = true})
    up:SetPoint("TOPRIGHT", -(MARGIN + 116), -2)
    local newFolder = W.Button(view, T("Nouveau dossier"), function() panel.openName("newFolder", "") end, 110, {small = true})
    newFolder:SetPoint("TOPRIGHT", -MARGIN, -2)

    local search = W.Input(view, 170, T("Rechercher : titre, zone, n° de quête, PNJ"), function(text)
        state.search = text
        panel.render()
    end)
    search:SetPoint("TOPLEFT", MARGIN, -26)
    panel.search = search
    local modes = W.Dropdown(view, {{"folder", T("Dossiers")}, {"all", T("Tout")}, {"favorites", T("Favoris")},
        {"recent", T("Récents")}, {"archived", T("Archivés")}}, function() return state.mode end,
        function(v) state.mode = v; panel.render() end, 92)
    modes:SetPoint("LEFT", search, "RIGHT", 6, 0)
    local kinds = W.Dropdown(view, {{"all", T("Tous les types")}, {"personal", T("Personnels")}, {"shared", T("Partagés")},
        {"pack", T("Packs")}}, function() return state.kind end, function(v) state.kind = v; panel.render() end, 104)
    kinds:SetPoint("LEFT", modes, "RIGHT", 4, 0)
    local status = W.Dropdown(view, {{"all", T("Tous les états")}, {"new", T("Non commencés")}, {"progress", T("En cours")},
        {"finished", T("Terminés")}}, function() return state.status end, function(v) state.status = v; panel.render() end, 104)
    status:SetPoint("LEFT", kinds, "RIGHT", 4, 0)
    local sort = W.Dropdown(view, {{"name", T("Tri : nom")}, {"recent", T("Tri : récents")}, {"level", T("Tri : niveau")},
        {"progress", T("Tri : avancement")}, {"date", T("Tri : date")}}, function() return state.sort end,
        function(v) state.sort = v; panel.render() end, 112)
    sort:SetPoint("LEFT", status, "RIGHT", 4, 0)
    local faction = W.Dropdown(view, {{"all", T("Toutes factions")}, {"Alliance", "Alliance"}, {"Horde", "Horde"}},
        function() return state.faction end, function(v) state.faction = v; panel.render() end, 112)
    faction:SetPoint("TOPLEFT", MARGIN, -50)
    local locale = W.Dropdown(view, {{"all", T("Toutes langues")}, {"frFR", T("Français")}, {"enUS", T("Anglais")}},
        function() return state.locale end, function(v) state.locale = v; panel.render() end, 112)
    locale:SetPoint("LEFT", faction, "RIGHT", 4, 0)
    local level = W.Check(view, T("Adaptés à mon niveau"), 160, nil, function(on) state.myLevel = on; panel.render() end)
    level:SetPoint("LEFT", locale, "RIGHT", 8, 0)
    local internal = W.Check(view, T("Guides internes"), 130, T("Guides appelés par d'autres guides ; masqués par défaut."),
        function(on) state.internal = on; panel.render() end)
    internal:SetPoint("LEFT", level, "RIGHT", 140, 0)

    local listPanel = W.Panel(view)
    listPanel:SetPoint("TOPLEFT", MARGIN - 4, -74)
    listPanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 112)
    local list = W.ScrollList(view, ROW, function(owner)
        local row = CreateFrame("Button", nil, owner)
        row:RegisterForClicks("LeftButtonUp")
        local selectedTexture = row:CreateTexture(nil, "BACKGROUND")
        selectedTexture:SetAllPoints(row)
        selectedTexture:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.16)
        row.selected = selectedTexture
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints(row)
        hover:SetColorTexture(1, 1, 1, 0.05)
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(24, 24)
        icon:SetPoint("LEFT", 6, 0)
        row.icon = icon
        local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        name:SetPoint("TOPLEFT", 38, -3)
        name:SetPoint("RIGHT", -140, 0)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        row.name = name
        local info = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        info:SetPoint("TOPLEFT", 38, -19)
        info:SetPoint("RIGHT", -140, 0)
        info:SetJustifyH("LEFT")
        info:SetWordWrap(false)
        row.info = info
        local track = row:CreateTexture(nil, "ARTWORK")
        track:SetSize(110, 4)
        track:SetPoint("RIGHT", -10, 0)
        track:SetColorTexture(1, 1, 1, 0.08)
        row.track = track
        local bar = row:CreateTexture(nil, "OVERLAY")
        bar:SetHeight(4)
        bar:SetPoint("LEFT", track, "LEFT")
        bar:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.9)
        row.bar = bar
        row:SetScript("OnClick", function(self)
            if not self.item then return end
            panel.selectedKey = self.item.dir and ("folder:" .. self.item.dir.id) or self.item.key
            panel.render()
        end)
        row:SetScript("OnDoubleClick", function(self) if self.item then panel.openItem(self.item) end end)
        return row
    end, function(row, entry)
        if entry.dir then
            row.icon:SetTexture(FOLDER_ICON)
            row.name:SetText(entry.dir.name)
            row.info:SetText(T("Dossier · %d élément(s)", entry.count or 0))
            row.track:Hide(); row.bar:Hide()
            row.selected:SetShown(panel.selectedKey == "folder:" .. entry.dir.id)
            return
        end
        local item = entry
        local icon = item.kind == "pack" and W.ActionIcon("note") or (item.kind == "shared" and W.ActionIcon("talk") or W.ActionIcon("go"))
        row.icon:SetTexture(icon)
        local active = addon.Nav.ActiveKey() == item.key
        row.name:SetText((active and "|cff7fd77f> |r" or "") .. (item.favorite and "* " or "") .. (item.title or "?"))
        local parts = {}
        parts[#parts + 1] = item.kind == "pack" and (item.packTitle or item.packId) or (item.kind == "shared" and T("partagé (compte)") or T("personnel"))
        parts[#parts + 1] = T("%d étapes", item.steps or 0)
        if (item.done or 0) > 0 or item.finished then parts[#parts + 1] = item.finished and T("terminé") or T("%d faites", item.done or 0) end
        if item.levelMin then parts[#parts + 1] = item.levelMax and T("niv. %d-%d", item.levelMin, item.levelMax) or T("niv. %d", item.levelMin) end
        if item.status == "partial" then parts[#parts + 1] = "|cffe0b050" .. T("partiel") .. "|r" end
        if item.translationMissing then parts[#parts + 1] = T("traduction manquante") end
        if item.archived then parts[#parts + 1] = T("archivé") end
        if active then parts[#parts + 1] = "|cff7fd77f" .. T("en cours de suivi") .. "|r" end
        if item.kind ~= "pack" and item.created then parts[#parts + 1] = age(item.created) end
        row.info:SetText(table.concat(parts, " · "))
        row.track:Show(); row.bar:Show()
        row.bar:SetWidth(math.max(1, 110 * (item.finished and 1 or (item.done or 0) / math.max(1, item.steps or 1))))
        row.selected:SetShown(panel.selectedKey == item.key)
    end)
    list:SetPoint("TOPLEFT", MARGIN, -78)
    list:SetPoint("BOTTOMRIGHT", -MARGIN, 116)
    panel.list = list

    local statusText = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("BOTTOMLEFT", MARGIN, 96)
    statusText:SetPoint("BOTTOMRIGHT", -MARGIN, 96)
    statusText:SetJustifyH("LEFT")
    statusText:SetWordWrap(false)
    panel.statusText = statusText

    -- Compatibilité 1.x : selected numérique = ligne de guide personnel.
    -- 1.x compatibility: numeric selection = personal route row.
    local function legacySelection()
        if type(panel.selected) == "number" then
            local route = addon.Nav.Routes()[panel.selected]
            panel.selectedKey = route and addon.Store.PersonalKey(addon.Store.EnsurePersonalId(route)) or nil
            panel.selected = nil
        end
    end

    function panel.render()
        legacySelection()
        local folderFilter = "*"
        if state.mode == "folder" then folderFilter = state.folder end -- nil = racine / root
        local opts = {folder = folderFilter, search = state.search, kind = state.kind,
            state = state.status, faction = state.faction, sort = state.sort, internal = state.internal,
            locale = state.locale, favorites = state.mode == "favorites", recent = state.mode == "recent",
            archived = state.mode == "archived" and "only" or nil,
            level = state.myLevel and (addon.read(UnitLevel, "player")) or nil}
        local items, folders = addon.Registry.Query(opts)
        local all = addon.Registry.Items()
        local entries = {}
        for _, folder in ipairs(folders) do
            local count = #addon.Store.Children(folder.id)
            for _, item in ipairs(all) do if item.folder == folder.id then count = count + 1 end end
            entries[#entries + 1] = {dir = folder, count = count}
        end
        for _, item in ipairs(items) do entries[#entries + 1] = item end
        panel.entries = entries
        list:SetItems(entries)
        local path = {T("Bibliothèque")}
        if state.mode == "folder" then
            for _, folder in ipairs(addon.Store.Path(state.folder)) do path[#path + 1] = folder.name end
        else
            path[#path + 1] = ({all = T("Tout"), favorites = T("Favoris"), recent = T("Récents"), archived = T("Archivés")})[state.mode]
        end
        breadcrumb:SetText(table.concat(path, " > "))
        up:SetShown(state.mode == "folder" and state.folder ~= nil)
        local selected = panel.selectedItem()
        if #all == 0 then
            statusText:SetText(T("Bibliothèque vide. Importe un pack (sous-onglet Importer) ou colle un itinéraire dans l'onglet Itinéraire."))
        elseif selected and selected.kind == "pack" then
            local entry = addon.Registry.PackEntry(selected.packId)
            statusText:SetText(T("Pack %s · révision %s · auteur : %s · lecture seule", selected.packTitle or selected.packId,
                tostring(selected.revision), entry and entry.meta and entry.meta.author or T("non indiqué")))
        else
            statusText:SetText(T("%d élément(s) affiché(s) sur %d · clic : choisir · double-clic : ouvrir ou suivre", #items, #all))
        end
        panel.updateButtons()
    end

    function panel.selectedItem()
        legacySelection()
        local key = panel.selectedKey
        if not key or key:find("^folder:") then return nil end
        for _, entry in ipairs(panel.entries or {}) do if entry.key == key then return entry end end
        return addon.Registry.Get(key)
    end
    function panel.selectedFolder()
        legacySelection()
        local id = panel.selectedKey and panel.selectedKey:match("^folder:(.+)$")
        return id and addon.Store.Library().folders[id]
    end
    function panel.openItem(entry)
        if entry.dir then
            state.mode, state.folder, panel.selectedKey = "folder", entry.dir.id, nil
            panel.render()
        else
            addon.Nav.ActivateKey(entry.key)
            panel.render()
        end
    end

    -- Champ de nom (renommer, nouveau dossier) / name field
    local namePanel = W.Panel(view)
    namePanel:SetPoint("BOTTOMLEFT", MARGIN - 4, 112)
    namePanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 112)
    namePanel:SetHeight(28)
    namePanel:Hide()
    local nameBox = CreateFrame("EditBox", nil, namePanel)
    nameBox:SetPoint("TOPLEFT", 6, -4)
    nameBox:SetPoint("BOTTOMRIGHT", -190, 4)
    nameBox:SetAutoFocus(false)
    nameBox:SetFontObject(GameFontHighlightSmall)
    nameBox:SetMaxLetters(120)
    local nameMode
    local function closeName()
        namePanel:Hide()
        nameBox:ClearFocus()
    end
    local function saveName()
        local text = addon.displayable(addon.text(nameBox:GetText()) or "")
        if text and text ~= "" then
            if nameMode == "newFolder" then
                local id = addon.Store.CreateFolder(text, state.mode == "folder" and state.folder or nil)
                panel.selectedKey = id and ("folder:" .. id)
            elseif nameMode == "folder" then
                local folder = panel.selectedFolder()
                if folder then addon.Store.RenameFolder(folder.id, text) end
            else
                local item = panel.selectedItem()
                if item and item.route then item.route.title = text end
            end
        end
        closeName()
        panel.render()
        if addon.UpdateTracker then addon.UpdateTracker() end
    end
    nameBox:SetScript("OnEnterPressed", saveName)
    nameBox:SetScript("OnEscapePressed", closeName)
    local saveButton = W.Button(namePanel, T("Enregistrer"), saveName, 90, {small = true, primary = true})
    saveButton:SetPoint("RIGHT", -94, 0)
    local cancelButton = W.Button(namePanel, T("Annuler"), closeName, 80, {small = true})
    cancelButton:SetPoint("RIGHT", -6, 0)
    function panel.openName(mode, text)
        nameMode = mode
        nameBox:SetText(text or "")
        namePanel:Show()
        nameBox:SetFocus()
    end

    -- Confirmation de suppression / deletion confirmation
    local confirmPanel = W.Panel(view)
    confirmPanel:SetPoint("BOTTOMLEFT", MARGIN - 4, 112)
    confirmPanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 112)
    confirmPanel:SetHeight(28)
    confirmPanel:Hide()
    local confirmText = confirmPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    confirmText:SetPoint("LEFT", 8, 0)
    confirmText:SetPoint("RIGHT", -250, 0)
    confirmText:SetJustifyH("LEFT")
    confirmText:SetWordWrap(false)
    local pendingDelete
    local confirmButton = W.Button(confirmPanel, T("Confirmer la suppression"), function()
        if pendingDelete then pendingDelete() end
        pendingDelete = nil
        confirmPanel:Hide()
        panel.selectedKey = nil
        panel.render()
    end, 150, {small = true, primary = true})
    confirmButton:SetPoint("RIGHT", -94, 0)
    local keepButton = W.Button(confirmPanel, T("Annuler"), function() pendingDelete = nil; confirmPanel:Hide() end, 80, {small = true})
    keepButton:SetPoint("RIGHT", -6, 0)
    local function askDelete(text, action)
        pendingDelete = action
        confirmText:SetText(text)
        namePanel:Hide()
        confirmPanel:Show()
    end

    -- Boutons / buttons
    local resume = W.Button(view, T("Reprendre"), function()
        local item = panel.selectedItem()
        local folder = panel.selectedFolder()
        if folder then panel.openItem({dir = folder}) elseif item then panel.openItem(item) end
    end, 100, {primary = true, icon = W.ActionIcon("go"), tooltip = T("Suivre ce guide (il reprend là où tu t'étais arrêté).")})
    resume:SetPoint("BOTTOMLEFT", MARGIN - 4, 70)
    local viewSteps = W.Button(view, T("Voir les étapes"), function()
        local item = panel.selectedItem()
        if not item then return end
        if item.kind == "personal" then addon.OpenSavedRoute(item.routeIndex)
        else addon.ShowGuidesView("preview", item.key) end
    end, 100)
    viewSteps:SetPoint("LEFT", resume, "RIGHT", 4, 0)
    local rename = W.Button(view, T("Renommer"), function()
        local folder = panel.selectedFolder()
        if folder then panel.openName("folder", folder.name); return end
        local item = panel.selectedItem()
        if item and item.route then panel.openName("item", item.route.title or "") end
    end, 84)
    rename:SetPoint("LEFT", viewSteps, "RIGHT", 4, 0)
    local move = W.Dropdown(view, function()
        local options = {{"__none", T("Déplacer vers…")}, {"__root", T("Racine")}}
        local function walk(parent, depth)
            for _, folder in ipairs(addon.Store.Children(parent)) do
                options[#options + 1] = {folder.id, string.rep("  ", depth) .. folder.name}
                walk(folder.id, depth + 1)
            end
        end
        walk(nil, 0)
        return options
    end, function() return "__none" end, function(value)
        if value == "__none" then return end
        local target = value ~= "__root" and value or nil
        local folder = panel.selectedFolder()
        if folder then
            local ok, err = addon.Store.MoveFolder(folder.id, target)
            if not ok then addon.message(err) end
        else
            local item = panel.selectedItem()
            if item then addon.Store.Place(item.key, target) end
        end
        panel.render()
    end, 110)
    move:SetPoint("LEFT", rename, "RIGHT", 4, 0)
    panel.moveDropdown = move
    local favorite = W.Button(view, T("Favori"), function()
        local item = panel.selectedItem()
        if item then addon.Store.SetFavorite(item.key, not item.favorite); panel.render() end
    end, 70)
    favorite:SetPoint("LEFT", move, "RIGHT", 4, 0)
    local archive = W.Button(view, T("Archiver"), function()
        local item = panel.selectedItem()
        if item then addon.Store.SetArchived(item.key, not item.archived); panel.render() end
    end, 80)
    archive:SetPoint("LEFT", favorite, "RIGHT", 4, 0)

    local duplicate = W.Button(view, T("Dupliquer"), function()
        local item = panel.selectedItem()
        if not item then return end
        if item.kind == "personal" then
            local copy = addon.Nav.Duplicate(item.routeIndex)
            panel.selectedKey = copy and addon.Store.PersonalKey(copy.id)
        elseif item.kind == "pack" then
            local route = addon.PackGuideToRoute(item.packId, item.guideId)
            if route then
                addon.Nav.AddGuide(route, route.title)
                panel.selectedKey = addon.Store.PersonalKey(route.id)
                addon.message(T("Adaptation créée : guide personnel modifiable (l'original reste intact)."))
            end
        elseif item.kind == "shared" then
            local id = addon.Store.CopySharedToCharacter(item.key:match("^shared:(.+)$"))
            panel.selectedKey = id and addon.Store.PersonalKey(id)
        end
        panel.render()
    end, 84, {tooltip = T("Guide personnel : copie. Guide de pack : crée une adaptation personnelle modifiable.")})
    duplicate:SetPoint("BOTTOMLEFT", MARGIN - 4, 42)
    local copy = W.Button(view, T("Copier le guide"), function()
        local item = panel.selectedItem()
        if not item then return end
        if item.kind == "pack" then
            local text, err = addon.Import.ExportPack(item.packId)
            if text then addon.ShowText(text, T("Pack complet (format #SQE-GUIDE-PACK v1) — sélectionne et copie."), nil, true)
            else addon.message(err) end
        elseif item.route then
            addon.ShowText(addon.Route.ToText(item.route, true),
                T("Guide au format v1 — sélectionne, copie, puis partage-le ou donne-le à ton IA."), nil, true)
        end
    end, 110, {icon = W.ActionIcon("note")})
    copy:SetPoint("LEFT", duplicate, "RIGHT", 4, 0)
    local share = W.Button(view, T("Partager sur le compte"), function()
        local item = panel.selectedItem()
        if item and item.kind == "personal" then
            local id = addon.Store.ShareToAccount(item.route.id)
            if id then addon.message(T("Copie partagée avec tous tes personnages du compte.")) end
            panel.render()
        end
    end, 140)
    share:SetPoint("LEFT", copy, "RIGHT", 4, 0)
    local stop = W.Button(view, T("Arrêter le suivi"), function() addon.Nav.Stop(); panel.render() end, 110)
    stop:SetPoint("LEFT", share, "RIGHT", 4, 0)
    local delete = W.Button(view, T("Supprimer le guide"), function()
        local folder = panel.selectedFolder()
        if folder then
            askDelete(T("Supprimer le dossier « %s » ? Son contenu remonte d'un niveau.", folder.name),
                function() addon.Store.DeleteFolder(folder.id) end)
            return
        end
        local item = panel.selectedItem()
        if not item then return end
        if item.kind == "personal" then
            askDelete(T("Supprimer « %s » ? Conseil : « Copier le guide » avant, pour garder une sauvegarde.", item.title or "?"),
                function()
                    local index = addon.Store.PersonalIndex(item.route.id)
                    if index then addon.Nav.Delete(index) end
                end)
        elseif item.kind == "shared" then
            askDelete(T("Supprimer la copie partagée « %s » ?", item.title or "?"),
                function() addon.Store.DeleteShared(item.key:match("^shared:(.+)$")) end)
        elseif item.kind == "pack" then
            askDelete(T("Supprimer la révision %s du pack « %s » (tous ses guides) ? La progression est conservée.",
                tostring(item.revision), item.packTitle or item.packId),
                function()
                    local activeKey = addon.Nav.ActiveKey()
                    if activeKey and activeKey:find("pack:" .. item.packId .. "/", 1, true) == 1 then addon.Nav.Stop() end
                    addon.Import.DeleteRevision(item.packId, item.revision)
                end)
        end
    end, 120)
    delete:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 42)

    function panel.updateButtons()
        local item, folder = panel.selectedItem(), panel.selectedFolder()
        rename:SetEnabled(folder ~= nil or (item ~= nil and item.kind ~= "pack"))
        share:SetEnabled(item ~= nil and item.kind == "personal")
        resume:SetEnabled(item ~= nil or folder ~= nil)
        viewSteps:SetEnabled(item ~= nil)
        favorite:SetEnabled(item ~= nil)
        archive:SetEnabled(item ~= nil)
        duplicate:SetEnabled(item ~= nil)
        copy:SetEnabled(item ~= nil)
        delete:SetEnabled(item ~= nil or folder ~= nil)
    end
end

-- -----------------------------------------------------------------------------
-- Conteneur et sous-onglets / container and sub-tabs
-- -----------------------------------------------------------------------------
local function build(parent)
    panel = parent
    local entries = {}
    for _, key in ipairs(viewOrder) do entries[#entries + 1] = {key, T(views[key].label)} end
    local bar = W.SubTabs(parent, entries, function(key) addon.ShowGuidesView(key) end)
    bar:SetPoint("TOPLEFT", MARGIN - 4, -4)
    bar:SetPoint("TOPRIGHT", -(MARGIN - 4), -4)
    bar:Layout(708)
    bar:SetScript("OnSizeChanged", function(self, width) if width and width > 100 then self:Layout(width) end end)
    panel.bar = bar
    for _, key in ipairs(viewOrder) do
        local frame = CreateFrame("Frame", nil, parent)
        frame:SetPoint("TOPLEFT", 0, -30)
        frame:SetPoint("BOTTOMRIGHT", 0, 0)
        frame:Hide()
        views[key].frame = frame
    end
    addon.ShowGuidesView("library")
end

function addon.ShowGuidesView(key, arg)
    if not panel then addon.ShowTab("guides") end
    local entry = views[key]
    if not entry or not panel or not entry.frame then return end
    if addon.CurrentTab and addon.CurrentTab() ~= "guides" and addon.MainWindow and addon.MainWindow:IsShown() == false then
        addon.ShowTab("guides")
    end
    for _, other in pairs(views) do if other.frame then other.frame:Hide() end end
    if not entry.built then
        entry.builder(entry.frame)
        entry.built = true
    end
    entry.frame:Show()
    panel.bar:Select(key)
    panel.currentView = key
    if entry.onShow then entry.onShow(entry.frame, arg) end
    return entry.frame
end

addon.RegisterGuidesView("library", "Bibliothèque", 1, buildLibrary, function() if panel.render then panel.render() end end)

addon.RegisterTab("guides", "Guides", 3, build, function(parent)
    if parent.currentView then addon.ShowGuidesView(parent.currentView) end
end, addon.W.ActionIcon("train"))

function addon.ToggleGuides() addon.ToggleTab("guides") end
function addon.GuidesPanel() return panel end
