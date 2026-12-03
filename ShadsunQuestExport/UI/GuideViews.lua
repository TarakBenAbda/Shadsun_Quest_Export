-- =============================================================================
-- Shadsun Quest Export — UI/GuideViews.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Sous-onglets « Aperçu » et « Importer » de l'onglet Guides.
--      Aperçu : guide complet (liste virtualisée), état de chaque étape,
--      dépendances, guide suivant, provenance et qualité des données
--      présentées de façon factuelle ; choisir un point de reprise ; migrer
--      la progression d'une ancienne révision.
--      Importer : coller un pack, des fragments (dans n'importe quel ordre),
--      une traduction, un patch ou un itinéraire v1 ; analyse découpée (le
--      jeu reste fluide), aperçu complet, choix explicite en cas de conflit,
--      dossier de destination, confirmation, quarantaine, rapport.
-- EN : "Preview" and "Import" sub-tabs of the Guides tab.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local MARGIN = 16

-- -----------------------------------------------------------------------------
-- Aperçu / preview
-- -----------------------------------------------------------------------------
local preview = {}

local function stepText(loaded, step, position)
    local display = addon.GuideRuntime.DisplayStepFor(loaded, step, position)
    return display.text
end

local function buildPreview(view)
    local title = view:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", MARGIN, -4)
    title:SetPoint("RIGHT", -MARGIN, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    local info = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    info:SetPoint("TOPLEFT", MARGIN, -26)
    info:SetPoint("RIGHT", -MARGIN, 0)
    info:SetJustifyH("LEFT")
    info:SetWordWrap(true)
    info:SetHeight(42)
    local listPanel = W.Panel(view)
    listPanel:SetPoint("TOPLEFT", MARGIN - 4, -72)
    listPanel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 100)
    local list = W.ScrollList(view, 20, function(owner)
        local row = CreateFrame("Button", nil, owner)
        local selectedTexture = row:CreateTexture(nil, "BACKGROUND")
        selectedTexture:SetAllPoints(row)
        selectedTexture:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.16)
        row.selected = selectedTexture
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints(row)
        hover:SetColorTexture(1, 1, 1, 0.05)
        local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("LEFT", 6, 0)
        text:SetPoint("RIGHT", -6, 0)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        row.text = text
        row:SetScript("OnClick", function(self)
            preview.selected = self.item and self.item.position
            preview.render()
        end)
        return row
    end, function(row, entry)
        row.text:SetText(entry.line)
        row.selected:SetShown(preview.selected == entry.position)
    end)
    list:SetPoint("TOPLEFT", MARGIN, -76)
    list:SetPoint("BOTTOMRIGHT", -MARGIN, 104)
    local detail = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    detail:SetPoint("BOTTOMLEFT", MARGIN, 76)
    detail:SetPoint("BOTTOMRIGHT", -MARGIN, 76)
    detail:SetJustifyH("LEFT")
    detail:SetWordWrap(false)

    function preview.render()
        local key = preview.key
        local kind, packId, guideId = addon.Store.ParseKey(key)
        if kind ~= "pack" then
            title:SetText(T("Aperçu"))
            info:SetText(T("Choisis un guide de pack dans la bibliothèque, puis « Voir les étapes ». Les guides personnels s'ouvrent dans l'onglet Itinéraire."))
            list:SetItems({})
            detail:SetText("")
            return
        end
        local loaded, err = addon.GuideRuntime.Load(packId, guideId)
        if not loaded then title:SetText(T("Aperçu")); info:SetText(err or "?"); list:SetItems({}); return end
        preview.loaded = loaded
        local entry = loaded.entry
        local guideTitle = addon.Texts.Resolve(loaded.pack, loaded.view.guide.titleKey, nil, loaded.overlay) or guideId
        title:SetText(addon.Texts.Sanitize(guideTitle))
        local record = addon.Progress.Get(packId, guideId, loaded.revision)
        local parts = {T("Pack : %s · révision %s", entry.title or packId, tostring(loaded.revision))}
        if entry.meta and entry.meta.author then parts[#parts + 1] = T("auteur : %s", entry.meta.author) end
        if entry.meta and (entry.meta.rights or entry.meta.license) then parts[#parts + 1] = T("droits : %s", entry.meta.rights or entry.meta.license) end
        if entry.meta and entry.meta.provenance then parts[#parts + 1] = T("provenance : %s", entry.meta.provenance) end
        parts[#parts + 1] = T("langues : %s", table.concat(entry.locales or {}, ", "))
        local counts = entry.counts or {}
        parts[#parts + 1] = T("données valides ; actions non prises en charge : %d ; coordonnées non vérifiées : %d", counts.unsupported or 0, counts.unverified or 0)
        parts[#parts + 1] = T("parcours non vérifié en jeu par l'add-on")
        if entry.meta and entry.meta.testOnly then parts[#parts + 1] = "|cffe0b050" .. T("pack de test") .. "|r" end
        info:SetText(table.concat(parts, " · "))
        local items = {}
        local ctx = addon.Conditions.NewContext()
        local memo = {}
        local activeKey = addon.Nav.ActiveKey()
        local isActive = activeKey == key
        local current = isActive and addon.Nav.Active() and addon.Nav.Active().current
        for position, step in ipairs(loaded.view.steps) do
            local latched = record and record.steps[step.id]
            local label
            if latched then label = addon.GuideRuntime.StateLabel(latched.s)
            elseif record and position <= 400 then
                local state = addon.Engine.StepState(loaded.view, record, ctx, step.id, memo)
                label = addon.GuideRuntime.StateLabel(state.state)
            else
                label = addon.GuideRuntime.StateLabel("pending")
            end
            local marker = current == position and "|cff7fd77f>|r " or "  "
            items[position] = {position = position, line = ("%s%d. [%s] %s"):format(marker, position, label, stepText(loaded, step, position))}
        end
        list:SetItems(items)
        local selected = preview.selected and loaded.view.steps[preview.selected]
        if selected then
            local deps = {}
            for _, ref in ipairs(type(selected.prerequisites) == "table" and selected.prerequisites or {}) do
                deps[#deps + 1] = type(ref) == "string" and ref or (ref.guideId .. (ref.stepId and ("/" .. ref.stepId) or ""))
            end
            local nexts = {}
            for _, transition in ipairs(type(loaded.view.guide.transitions) == "table" and loaded.view.guide.transitions or {}) do
                nexts[#nexts + 1] = transition.to and transition.to.guideId or "?"
            end
            detail:SetText(T("Étape %d (%s) · prérequis : %s · guide suivant : %s", preview.selected, selected.id,
                #deps > 0 and table.concat(deps, ", ") or T("aucun"), #nexts > 0 and table.concat(nexts, ", ") or T("aucun")))
        else
            detail:SetText(T("%d étapes · clic sur une étape : détails et reprise", #items))
        end
    end

    local follow = W.Button(view, T("Suivre ce guide"), function()
        local _, packId, guideId = addon.Store.ParseKey(preview.key)
        if packId then addon.GuideRuntime.Activate(packId, guideId); preview.render() end
    end, 110, {primary = true, icon = W.ActionIcon("go")})
    follow:SetPoint("BOTTOMLEFT", MARGIN - 4, 44)
    local resumeHere = W.Button(view, T("Reprendre à cette étape"), function()
        local _, packId, guideId = addon.Store.ParseKey(preview.key)
        if not packId or not preview.selected or not preview.loaded then return end
        if addon.Nav.ActiveKey() ~= preview.key then addon.GuideRuntime.Activate(packId, guideId) end
        addon.GuideRuntime.GoTo(preview.loaded.view.steps[preview.selected].id)
        preview.render()
    end, 150, {tooltip = T("Point de reprise : le guide continue à partir de cette étape (aucune étape n'est marquée faite).")})
    resumeHere:SetPoint("LEFT", follow, "RIGHT", 4, 0)
    local unmark = W.Button(view, T("Annuler l'état"), function()
        if not preview.selected or not preview.loaded then return end
        local _, packId, guideId = addon.Store.ParseKey(preview.key)
        if addon.Nav.ActiveKey() == preview.key then
            addon.GuideRuntime.Unmark(preview.loaded.view.steps[preview.selected].id)
        else
            local record = addon.Progress.Get(packId, guideId, preview.loaded.revision)
            if record then addon.Engine.Unmark(preview.loaded.view, record, preview.loaded.view.steps[preview.selected].id) end
        end
        preview.render()
    end, 110, {tooltip = T("Retire « fait » ou « passée » de l'étape choisie.")})
    unmark:SetPoint("LEFT", resumeHere, "RIGHT", 4, 0)
    local migrate = W.Dropdown(view, function()
        local options = {{"__none", T("Reprendre une progression…")}}
        local _, packId, guideId = addon.Store.ParseKey(preview.key or "")
        if packId then
            for key in pairs(addon.characterData().progress or {}) do
                local p, g, r = key:match("^(.-)/(.-)@(.+)$")
                if p == packId and g == guideId and preview.loaded and r ~= preview.loaded.revision then
                    options[#options + 1] = {r, T("depuis la révision %s", r)}
                end
            end
        end
        return options
    end, function() return "__none" end, function(value)
        if value == "__none" or not preview.loaded then return end
        local _, packId, guideId = addon.Store.ParseKey(preview.key)
        local result = addon.Progress.Migrate(packId, guideId, value, preview.loaded.revision, preview.loaded.view.guide)
        if result then
            addon.message(T("Progression reprise : %d étape(s) ; %d non retrouvée(s) dans la nouvelle révision.", result.kept, #result.lost))
            if addon.Nav.ActiveKey() == preview.key then addon.GuideRuntime.Rebuild() end
        end
        preview.render()
    end, 190)
    migrate:SetPoint("LEFT", unmark, "RIGHT", 4, 0)
    local back = W.Button(view, T("Retour à la bibliothèque"), function() addon.ShowGuidesView("library") end, 150)
    back:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 44)
    preview.frame = view
end

addon.RegisterGuidesView("preview", "Aperçu", 2, buildPreview, function(_, key)
    if key and key ~= preview.key then preview.key, preview.selected = key, nil end
    if not preview.key and addon.GuidesPanel() then
        local panel = addon.GuidesPanel()
        preview.key = panel.selectedKey or addon.Nav.ActiveKey()
    end
    preview.render()
end)
function addon.GuidePreview() return preview end

-- -----------------------------------------------------------------------------
-- Importer / import
-- -----------------------------------------------------------------------------
local importer = {}

local function reportLines(tx)
    local lines = {}
    if not tx then return "" end
    if tx.kind == "pack" and tx.preview then
        local p = tx.preview
        lines[#lines + 1] = T("Pack : %s (%s) · révision %s · auteur : %s", p.title or "?", p.packId or "?", tostring(p.revision), p.author or T("non indiqué"))
        lines[#lines + 1] = T("Guides : %d (jouables par le moteur : %d, partiels : %d) · étapes : %d · actions : %d (manuelles : %d)",
            p.guides, p.playable, p.partial, p.steps, p.actions, p.manual)
        local coverage = {}
        for _, locale in ipairs(p.locales or {}) do
            local c = p.coverage and p.coverage[locale]
            coverage[#coverage + 1] = c and ("%s %d/%d"):format(locale, c.present, c.total) or locale
        end
        lines[#lines + 1] = T("Langues : %s · actions inconnues : %d · coordonnées non vérifiées : %d · références externes : %d",
            table.concat(coverage, ", "), p.unsupported, p.unverified, p.externalRefs)
        if p.rights then lines[#lines + 1] = T("Droits déclarés : %s", p.rights) end
        local conflicts = {new = T("nouveau pack"), identical = T("déjà importé (contenu identique)"),
            same_revision = T("CONFLIT : même révision, contenu différent — choisis ci-dessous"),
            update = T("mise à jour : autre révision déjà présente — choisis ci-dessous")}
        lines[#lines + 1] = T("Bibliothèque : %s", conflicts[p.conflict] or p.conflict)
        lines[#lines + 1] = T("Taille : %s octets · avertissements : %d", addon.thousands(p.bytes or 0), p.warnings or 0)
        if p.testOnly then lines[#lines + 1] = T("Pack marqué « test » par son auteur.") end
        lines[#lines + 1] = T("Données valides ≠ parcours vérifié en jeu : la jouabilité réelle se constate en suivant le guide.")
    elseif tx.kind == "pack" and tx.report then
        lines[#lines + 1] = T("Pack INVALIDE : rien ne sera importé (%d erreur(s)).", #tx.report.errors)
        for index = 1, math.min(8, #tx.report.errors) do
            local e = tx.report.errors[index]
            lines[#lines + 1] = ("%s : %s"):format(e.path, e.message)
        end
        lines[#lines + 1] = T("Les données lisibles peuvent être mises en quarantaine (non jouables) pour une correction ultérieure.")
    elseif tx.kind == "texts" then
        lines[#lines + 1] = tx.message or ""
    elseif tx.message then
        lines[#lines + 1] = tx.message
    end
    return table.concat(lines, "\n")
end

local function buildImport(view)
    local hint = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", MARGIN, -4)
    hint:SetPoint("RIGHT", -MARGIN, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    hint:SetText(T("Colle ici un pack (#SQE-GUIDE-PACK v1), des fragments (#SQE-PACK-PART v1, dans n'importe quel ordre), une traduction, un patch ou un itinéraire. Un fichier se prépare hors jeu avec tools/prepare_pack.py."))
    hint:SetHeight(28)
    local area = W.TextArea(view, "ShadsunQuestExportImportScroll")
    area:SetPoint("TOPLEFT", MARGIN - 4, -36)
    area:SetPoint("TOPRIGHT", -(MARGIN - 4), -36)
    area:SetHeight(150)
    importer.box = area.box
    -- Collage rapide : un gros collage (plusieurs centaines de Ko) dans une zone multiligne gèle le jeu
    -- pendant la mise en page. Les caractères collés sont mis en mémoire via OnChar ; la zone n'en garde
    -- qu'un aperçu court (SetMaxBytes). / Fast paste: a huge paste in a multi-line box freezes the client
    -- during layout. Pasted characters are buffered through OnChar; the box keeps a short preview only.
    local PREVIEW_BYTES = 2000
    local buffer, count, stamp = {}, 0, nil
    importer.pasted = nil
    local box = area.box
    if box.SetMaxBytes then box:SetMaxBytes(PREVIEW_BYTES) end
    local function flush(self)
        self:SetScript("OnUpdate", nil)
        local text = table.concat(buffer)
        buffer, count, stamp = {}, 0, nil
        if #text >= PREVIEW_BYTES - 1 then
            -- Collage long : le texte complet est conservé hors de la zone. / Long paste kept outside the box.
            importer.pasted = text
            self:ClearFocus()
            importer.report:SetText(T("Texte collé : %d caractères. Clique sur « Analyser ».", #text))
        else
            importer.pasted = nil
        end
    end
    box:SetScript("OnChar", function(self, char)
        local now = GetTime and GetTime() or 0
        if stamp ~= now then
            buffer, count, stamp = {}, 0, now
            self:SetScript("OnUpdate", flush)
        end
        count = count + 1
        buffer[count] = char
    end)
    box:SetScript("OnTextChanged", function(self, userInput)
        -- Saisie manuelle : le texte affiché redevient la référence. / Manual edit: the box is the reference again.
        if userInput and stamp == nil and importer.pasted and #(self:GetText() or "") < PREVIEW_BYTES - 1 then importer.pasted = nil end
    end)
    local report = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    report:SetPoint("TOPLEFT", MARGIN, -218)
    report:SetPoint("RIGHT", -MARGIN, 0)
    report:SetJustifyH("LEFT")
    report:SetJustifyV("TOP")
    report:SetWordWrap(true)
    report:SetHeight(170)
    importer.report = report
    local pendingText = view:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    pendingText:SetPoint("BOTTOMLEFT", MARGIN, 100)
    pendingText:SetPoint("BOTTOMRIGHT", -MARGIN, 100)
    pendingText:SetJustifyH("LEFT")
    pendingText:SetWordWrap(false)

    local choice, destination = "new_version", "__auto"
    local choiceDropdown = W.Dropdown(view, {{"new_version", T("Nouvelle version (devient la courante)")},
        {"keep_both", T("Conserver les deux (garder la courante)")}, {"cancel", T("Annuler l'import")}},
        function() return choice end, function(v) choice = v end, 250)
    choiceDropdown:SetPoint("BOTTOMLEFT", MARGIN - 4, 72)
    local destinationDropdown = W.Dropdown(view, function()
        local options = {{"__auto", T("Dossier proposé par le pack")}, {"__new", T("Nouveau dossier au nom du pack")}, {"__root", T("Racine")}}
        local function walk(parent, depth)
            for _, folder in ipairs(addon.Store.Children(parent)) do
                options[#options + 1] = {folder.id, string.rep("  ", depth) .. folder.name}
                walk(folder.id, depth + 1)
            end
        end
        walk(nil, 0)
        return options
    end, function() return destination end, function(v) destination = v end, 220)
    destinationDropdown:SetPoint("LEFT", choiceDropdown, "RIGHT", 6, 0)

    local commitButton, quarantineButton
    function importer.update()
        local tx = importer.tx
        local needsChoice = tx and tx.kind == "pack" and tx.ok and (tx.conflict == "same_revision" or tx.conflict == "update")
        choiceDropdown:SetShown(needsChoice and true or false)
        destinationDropdown:SetShown(tx and tx.kind == "pack" and tx.ok and tx.conflict ~= "identical" or false)
        commitButton:SetEnabled(tx and tx.ok and (tx.kind == "pack" or tx.kind == "texts") or false)
        quarantineButton:SetShown(tx and tx.kind == "pack" and not tx.ok and tx.pack ~= nil or false)
        local pendingParts = addon.Import.PendingParts()
        if #pendingParts > 0 then
            local parts = {}
            for _, p in ipairs(pendingParts) do parts[#parts + 1] = ("%s %d/%d"):format(p.tx, p.received, p.total) end
            pendingText:SetText(T("Fragments en attente : %s", table.concat(parts, ", ")))
        else
            pendingText:SetText("")
        end
    end

    local function finish(tx)
        importer.busy = false
        importer.tx = tx
        if tx.kind == "patch" then
            report:SetText(T("Patch détecté : ouverture du sous-onglet Patchs."))
            if addon.OpenPatchText then addon.OpenPatchText(importer.lastText) end
        elseif tx.kind == "route" then
            report:SetText(T("Itinéraire v1 détecté : ouverture de l'onglet Itinéraire."))
            if addon.OpenRouteWindowWith then addon.OpenRouteWindowWith(tx.text) end
        else
            report:SetText(reportLines(tx))
        end
        choice = "new_version"
        importer.update()
    end

    -- Analyse découpée : le JSON est lu par morceaux, le jeu reste fluide.
    -- Chunked analysis: JSON is read in slices, the game stays responsive.
    function importer.analyze()
        if importer.busy then return end
        -- Texte collé en mémoire (collage rapide) ou contenu de la zone. / Buffered paste or box content.
        local text = importer.pasted or addon.Import.FromEditBox(importer.box:GetText() or "")
        importer.lastText = text
        importer.busy = true
        report:SetText(T("Analyse en cours…"))
        local co = coroutine.create(function() return addon.Import.AnalyzeText(text, {yield = true}) end)
        local function stepRun()
            local ok, result = coroutine.resume(co)
            if not ok then
                addon.recordError("Import", result)
                finish({ok = false, kind = "error", message = T("Erreur interne pendant l'analyse : rien n'a été importé.")})
            elseif coroutine.status(co) == "dead" then
                finish(result or {ok = false, message = "?"})
            elseif C_Timer and C_Timer.After then
                C_Timer.After(0, stepRun)
            else
                stepRun()
            end
        end
        stepRun()
    end

    local paste = W.Button(view, T("Coller"), function()
        importer.pasted = nil
        importer.box:SetFocus()
        importer.box:HighlightText()
        report:SetText(T("Zone prête : fais Ctrl+V, puis « Analyser »."))
    end, 70, {small = true})
    paste:SetPoint("TOPLEFT", MARGIN - 4, -192)
    local analyze = W.Button(view, T("Analyser"), function() importer.analyze() end, 80, {small = true, primary = true})
    analyze:SetPoint("LEFT", paste, "RIGHT", 4, 0)
    local clear = W.Button(view, T("Effacer"), function()
        importer.pasted = nil
        importer.box:SetText("")
        importer.tx = nil
        report:SetText("")
        importer.update()
    end, 70, {small = true})
    clear:SetPoint("LEFT", analyze, "RIGHT", 4, 0)
    local dropPending = W.Button(view, T("Abandonner les fragments"), function()
        for _, p in ipairs(addon.Import.PendingParts()) do addon.Import.DropPending(p.tx) end
        importer.update()
    end, 150, {small = true})
    dropPending:SetPoint("LEFT", clear, "RIGHT", 4, 0)

    commitButton = W.Button(view, T("Valider l'import"), function()
        local tx = importer.tx
        if not tx then return end
        local result
        if tx.kind == "texts" then
            result = addon.Import.CommitTexts(tx.id)
            if result.ok and addon.GuideRuntime.State() then addon.GuideRuntime.Rebuild() end
        else
            local folder
            if destination == "__new" then folder = addon.Store.CreateFolder(tx.title or tx.pack.packId)
            elseif destination ~= "__auto" and destination ~= "__root" then folder = destination end
            local pick = (tx.conflict == "new" or tx.conflict == "identical") and "import" or choice
            result = addon.Import.Commit(tx.id, pick, folder)
            if result.ok and destination == "__root" and not result.unchanged and not result.cancelled then
                for _, guide in ipairs(tx.index and tx.index.guides or {}) do
                    addon.Store.Place(addon.Store.PackKey(tx.pack.packId, guide.guideId), nil)
                end
            end
        end
        report:SetText(result.message or "")
        if result.ok then importer.tx = nil end
        importer.update()
        if addon.GuidesPanel() and addon.GuidesPanel().render then addon.GuidesPanel().render() end
    end, 110, {primary = true})
    importer.commitButton = commitButton
    commitButton:SetPoint("BOTTOMLEFT", MARGIN - 4, 44)
    quarantineButton = W.Button(view, T("Mettre en quarantaine"), function()
        if not importer.tx then return end
        local result = addon.Import.Quarantine(importer.tx.id)
        report:SetText(result.message or "")
        importer.tx = nil
        importer.update()
    end, 140)
    quarantineButton:SetPoint("LEFT", commitButton, "RIGHT", 6, 0)
    local cancel = W.Button(view, T("Annuler l'import"), function()
        if importer.tx and importer.tx.id then addon.Import.Cancel(importer.tx.id) end
        importer.tx = nil
        report:SetText(T("Import annulé : bibliothèque inchangée."))
        importer.update()
    end, 120)
    cancel:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 44)
    importer.update()
end

addon.RegisterGuidesView("import", "Importer", 3, buildImport, function() if importer.update then importer.update() end end)
function addon.GuideImporter() return importer end
function addon.OpenImportWith(text)
    addon.ShowGuidesView("import")
    importer.pasted = (text and #text >= 2000) and text or nil
    importer.box:SetText(importer.pasted and text:sub(1, 1500) or (text or ""))
    importer.analyze()
end
