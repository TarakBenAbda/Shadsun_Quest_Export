-- =============================================================================
-- Shadsun Quest Export — UI/AIViews.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Sous-onglets « Export IA » et « Patchs » de l'onglet Guides.
--      Export IA : type de demande et niveau (listes déroulantes), question,
--      consigne facultative ; taille, contenu inclus et exclu, données
--      inconnues affichés avant la copie. L'export v1 reste disponible dans
--      l'onglet Export (« Demander la suite à l'IA »).
--      Patchs : coller la réponse de l'IA (le texte autour du bloc est
--      ignoré), validation locale, aperçu des changements, application après
--      clic explicite, annuler, rétablir, revenir à l'état d'avant, journal.
-- EN : "AI export" and "Patches" sub-tabs: v2 export with request type and
--      level; patch validation, preview, explicit apply, undo/redo/rollback.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local MARGIN = 16

-- -----------------------------------------------------------------------------
-- Export IA / AI export
-- -----------------------------------------------------------------------------
local aiView = {kind = "whereAmI", mode = "quick", prompt = true}

local function buildAI(view)
    local typeLabel = view:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    typeLabel:SetPoint("TOPLEFT", MARGIN, -8)
    typeLabel:SetText(T("Demande :"))
    local options = {}
    for _, r in ipairs(addon.AIContext.REQUESTS) do options[#options + 1] = {r[1], T(r[2])} end
    local kindDropdown = W.Dropdown(view, options, function() return aiView.kind end, function(v) aiView.kind = v end, 270)
    kindDropdown:SetPoint("LEFT", typeLabel, "RIGHT", 6, 0)
    local modeLabel = view:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    modeLabel:SetPoint("LEFT", kindDropdown, "RIGHT", 12, 0)
    modeLabel:SetText(T("Niveau :"))
    local modes = {}
    for _, m in ipairs(addon.AIContext.MODES) do modes[#modes + 1] = {m[1], T(m[2])} end
    local modeDropdown = W.Dropdown(view, modes, function() return aiView.mode end, function(v) aiView.mode = v end, 140,
        T("Rapide : fenêtre d'étapes réglable dans les options. Étendu : guide complet. Complet ciblé : guide et guides liés."))
    modeDropdown:SetPoint("LEFT", modeLabel, "RIGHT", 6, 0)
    local question = W.Input(view, 400, T("Ta question (facultatif)"))
    question:SetPoint("TOPLEFT", MARGIN, -36)
    question:SetPoint("RIGHT", -MARGIN, 0)
    aiView.question = question
    local prompt = W.Check(view, T("Ajouter la consigne pour l'IA"), 220,
        T("Place avant l'export les règles de réponse (explication puis bloc importable, rien d'inventé)."),
        function(checked) aiView.prompt = checked end)
    prompt:SetPoint("TOPLEFT", MARGIN - 4, -62)
    prompt:SetChecked(true)
    local info = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    info:SetPoint("TOPLEFT", MARGIN, -90)
    info:SetPoint("RIGHT", -MARGIN, 0)
    info:SetJustifyH("LEFT")
    info:SetJustifyV("TOP")
    info:SetWordWrap(true)
    info:SetHeight(44)
    info:SetText(T("Choisis la demande et le niveau, puis « Générer l'export ». Rien n'est envoyé : tu copies et colles toi-même dans ton IA."))
    aiView.info = info
    local area = W.TextArea(view, "ShadsunQuestExportAIScroll")
    area:SetPoint("TOPLEFT", MARGIN - 4, -138)
    area:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 44)
    aiView.box = area.box

    function aiView.generate()
        local ok, document, text, meta = pcall(addon.AIContext.Build, {type = aiView.kind, mode = aiView.mode,
            question = aiView.question:GetText()})
        if not ok then
            addon.recordError("AIExport", document)
            info:SetText(T("Erreur interne pendant l'export : rien n'a été produit (voir Diagnostic)."))
            return
        end
        local full = text
        if aiView.prompt then
            local q = aiView.question:GetText()
            full = addon.AIContext.PromptText() .. " " .. ((q and q ~= "") and q or addon.AIContext.RequestLabel(aiView.kind)) .. "\n\n" .. text
        end
        aiView.text, aiView.meta = full, meta
        aiView.box:SetText((full:gsub("|", "||")))
        aiView.box:HighlightText()
        aiView.box:SetFocus()
        local guide = meta.guideKind == "pack" and T("guide de pack") or meta.guideKind == "personal" and T("guide personnel") or T("aucun guide suivi")
        info:SetText(T("Export v2 prêt (%s octets, %s) : %d étape(s) passée(s), %d à venir, %d prérequis hors fenêtre, %d guide(s) lié(s). Données inconnues : %d (listées dans coverage). Tout est sélectionné : Ctrl+C.",
            addon.thousands(meta.bytes), guide, meta.previous, meta.upcoming, meta.dependencies, meta.related, meta.unknown))
    end
    local generate = W.Button(view, T("Générer l'export"), function() aiView.generate() end, 130, {primary = true})
    generate:SetPoint("BOTTOMLEFT", MARGIN - 4, 12)
    local select = W.Button(view, T("Sélectionner pour copier"), function()
        aiView.box:SetFocus()
        aiView.box:HighlightText()
    end, 160)
    select:SetPoint("LEFT", generate, "RIGHT", 6, 0)
    local toPatch = W.Button(view, T("Coller la réponse (Patchs)"), function() addon.ShowGuidesView("patches") end, 170)
    toPatch:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 12)
end

function addon.AIExportView() return aiView end

-- -----------------------------------------------------------------------------
-- Patchs / patches
-- -----------------------------------------------------------------------------
local patches = {}

local function activeKey()
    if patches.report and patches.report.target then return patches.report.target.gkey end
    local state = addon.GuideRuntime.State()
    return state and state.gkey or nil
end

local function buildPatches(view)
    local hint = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", MARGIN, -4)
    hint:SetPoint("RIGHT", -MARGIN, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    hint:SetHeight(28)
    hint:SetText(T("Colle la réponse de l'IA : seul le bloc #SQE-GUIDE-PATCH v1 est lu, le texte autour est ignoré. Rien n'est appliqué sans ton clic."))
    local area = W.TextArea(view, "ShadsunQuestExportPatchScroll")
    area:SetPoint("TOPLEFT", MARGIN - 4, -34)
    area:SetPoint("TOPRIGHT", -(MARGIN - 4), -34)
    area:SetHeight(110)
    patches.box = area.box
    local reportArea = W.TextArea(view, "ShadsunQuestExportPatchReport")
    reportArea:SetPoint("TOPLEFT", MARGIN - 4, -176)
    reportArea:SetPoint("BOTTOMRIGHT", -(MARGIN - 4), 72)
    patches.reportBox = reportArea.box
    local status = view:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    status:SetPoint("BOTTOMLEFT", MARGIN, 50)
    status:SetPoint("BOTTOMRIGHT", -MARGIN, 50)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    patches.status = status

    local applyButton, undoButton, redoButton, rollbackButton
    local function show(text) patches.reportBox:SetText(((text or ""):gsub("|", "||"))) end
    patches.show = show

    function patches.update()
        local report = patches.report
        applyButton:SetEnabled(report and report.ok or false)
        local key = activeKey()
        local info = addon.PatchEngine.Info(key)
        undoButton:SetEnabled(info.active > 0)
        rollbackButton:SetEnabled(info.active > 0)
        redoButton:SetEnabled(info.redo > 0)
        local journal = addon.PatchEngine.Journal(key)
        local names = {applied = T("appliqué"), undone = T("annulé"), redone = T("rétabli"), rolled_back = T("état restauré")}
        local last = journal[1] and ("%s : %s"):format(names[journal[1].kind] or journal[1].kind, journal[1].title or journal[1].patchId) or T("aucun")
        status:SetText(key and T("Patchs actifs sur ce guide : %d · dernier changement : %s", info.active, last)
            or T("Aucun guide de pack suivi : les patchs visent un guide de pack."))
    end

    function patches.analyze()
        patches.confirm = nil
        local text = patches.box:GetText() or ""
        local value, err, meta = addon.PatchParser.Parse(text)
        if not value then
            patches.report = nil
            show(T("Patch illisible : %s", err and err.message or "?"))
            patches.update()
            return
        end
        local report = addon.PatchValidator.Validate(value)
        patches.report = report
        local textReport = addon.PatchValidator.ReportText(report, value)
        if meta and meta.preamble then textReport = T("Texte avant le bloc ignoré (explication de l'IA).") .. "\n" .. textReport end
        show(textReport)
        patches.update()
    end

    function patches.apply()
        local report = patches.report
        if not report or not report.ok then return end
        if report.needsRevalidation and not patches.confirm then
            patches.confirm = true
            show(addon.PatchValidator.ReportText(report, report.patch) .. "\n\n"
                .. T("La situation a pu changer depuis l'export. Vérifie l'aperçu, puis clique de nouveau sur « Appliquer le patch » pour confirmer."))
            return
        end
        local result = addon.PatchEngine.Apply(report)
        patches.confirm = nil
        if result.ok then patches.report = nil end
        show(result.message)
        addon.message(result.message)
        patches.update()
    end

    local paste = W.Button(view, T("Coller"), function()
        patches.box:SetFocus()
        patches.box:HighlightText()
        show(T("Zone prête : fais Ctrl+V, puis « Analyser »."))
    end, 70, {small = true})
    paste:SetPoint("TOPLEFT", MARGIN - 4, -150)
    local analyze = W.Button(view, T("Analyser"), function() patches.analyze() end, 80, {small = true, primary = true})
    analyze:SetPoint("LEFT", paste, "RIGHT", 4, 0)
    local clear = W.Button(view, T("Effacer"), function()
        patches.box:SetText("")
        patches.report, patches.confirm = nil, nil
        show("")
        patches.update()
    end, 70, {small = true})
    clear:SetPoint("LEFT", analyze, "RIGHT", 4, 0)

    applyButton = W.Button(view, T("Appliquer le patch"), function() patches.apply() end, 130, {primary = true})
    applyButton:SetPoint("BOTTOMLEFT", MARGIN - 4, 12)
    undoButton = W.Button(view, T("Annuler le dernier patch"), function()
        local result = addon.PatchEngine.Undo(activeKey())
        show(result.message); patches.update()
    end, 160, {tooltip = T("Retire la surcouche du dernier patch ; la progression des étapes du guide est conservée.")})
    undoButton:SetPoint("LEFT", applyButton, "RIGHT", 6, 0)
    redoButton = W.Button(view, T("Rétablir"), function()
        local result = addon.PatchEngine.Redo(activeKey())
        show(result.message); patches.update()
    end, 80)
    redoButton:SetPoint("LEFT", undoButton, "RIGHT", 6, 0)
    rollbackButton = W.Button(view, T("Revenir à l'état d'avant"), function()
        local result = addon.PatchEngine.Rollback(activeKey())
        show(result.message); patches.update()
    end, 160, {tooltip = T("Retire le dernier patch et restaure la progression enregistrée juste avant son application.")})
    rollbackButton:SetPoint("LEFT", redoButton, "RIGHT", 6, 0)
    patches.applyButton = applyButton
    patches.update()
end

function addon.PatchView() return patches end

-- Texte reçu de l'import ou d'une commande. / Text from import or command.
function addon.OpenPatchText(text)
    addon.ShowGuidesView("patches")
    if patches.box and text then
        patches.box:SetText((text:gsub("|", "||")))
        patches.analyze()
    end
end

function addon.ShowAIExport()
    addon.ShowGuidesView("ai")
end

addon.RegisterGuidesView("ai", "Export IA", 4, buildAI)
addon.RegisterGuidesView("patches", "Patchs", 5, buildPatches, function() if patches.update then patches.update() end end)
