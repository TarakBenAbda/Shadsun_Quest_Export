-- =============================================================================
-- Shadsun Quest Export — UI/ResyncView.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Sous-onglet « Réalignement » de l'onglet Guides.
--      Diagnostic local (écarts constatés et leurs preuves, données
--      inconnues), trois meilleures options de reprise avec le détail du
--      score, et pour chacune : reprendre ici, trajet de rattrapage (liaisons
--      vérifiées seulement) ou guide suivant. Tout se fait avec un point de
--      reprise ; « Restaurer » revient en arrière. « Préparer la demande
--      pour l'IA » ouvre l'export v2 avec ce diagnostic.
-- EN : "Realignment" sub-tab: local diagnosis, top 3 options with score
--      details, resume / catch-up route / next guide, restore, AI request.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local MARGIN = 16
local view = {rows = {}}

local function gapLines(result)
    local lines = {}
    if not result.ok then return result.message or "" end
    local snap = result.snapshot
    local here = snap.mapID and addon.mapInfo(snap.mapID)
    lines[#lines + 1] = T("Situation : niveau %s · %s · foyer : %s · étape en cours : %d", tostring(snap.level or "?"),
        here and here.name or T("zone inconnue"), snap.hearth or T("inconnu"), result.cursor)
    if #result.gaps == 0 then
        lines[#lines + 1] = T("Aucun écart constaté : tu peux continuer le guide.")
    else
        lines[#lines + 1] = T("Écarts constatés :")
        for _, g in ipairs(result.gaps) do
            local status = g.verificationStatus == "verified" and T("constaté") or T("à vérifier")
            lines[#lines + 1] = ("  - %s (%s)%s : %s"):format(T(addon.Resync.GAP_LABELS[g.code] or g.code), status,
                g.stepId and (" [" .. g.stepId .. "]") or "", table.concat(g.evidence or {}, " ; "))
        end
    end
    if #result.unknowns > 0 then lines[#lines + 1] = T("Inconnu (non supposé) : %s", table.concat(result.unknowns, " ; ")) end
    for _, bad in ipairs(result.infeasible) do
        lines[#lines + 1] = T("Écarté : étape %d [%s] : %s", bad.position, bad.stepId, bad.reason or "?")
    end
    lines[#lines + 1] = T("Score %s : points par critère, le plus bas est le meilleur ; un prérequis obligatoire n'est jamais compensé.", result.scoreVersion)
    return table.concat(lines, "\n")
end

local function candidateText(c, index)
    if c.kind == "nextGuide" then
        return T("Option %d : passer au guide suivant « %s »", index, c.title or c.guideId),
            table.concat({c.parts[1].text, c.uncertain and T("condition de passage inconnue") or nil}, " · ")
    end
    local details = {}
    for _, p in ipairs(c.parts) do details[#details + 1] = ("%s %d (%s)"):format(p.label, p.points, p.text or "") end
    local title = T("Option %d : étape %d%s — %s", index, c.position, c.isCurrent and (" " .. T("(en cours)")) or "",
        (c.text or ""):sub(1, 60))
    return title, T("score %d", c.score) .. (c.uncertain and (" · " .. T("incertain")) or "") .. " · " .. table.concat(details, " · ")
end

local function build(frame)
    local analyze = W.Button(frame, T("Analyser ma situation"), function() view.analyze() end, 160, {primary = true})
    analyze:SetPoint("TOPLEFT", MARGIN - 4, -6)
    local restore = W.Button(frame, T("Restaurer"), function()
        local result = addon.Resync.Restore()
        view.status:SetText(result.message or "")
        addon.message(result.message)
    end, 90, {tooltip = T("Revient à la position et à la progression d'avant le dernier réalignement.")})
    restore:SetPoint("LEFT", analyze, "RIGHT", 6, 0)
    local ask = W.Button(frame, T("Préparer la demande pour l'IA"), function()
        local diag = view.result and addon.Resync.Diagnostics(view.result) or {}
        addon.ShowGuidesView("ai")
        local ai = addon.AIExportView()
        ai.kind, ai.mode = "resync", "extended"
        local ok, _, text, meta = pcall(addon.AIContext.Build, {type = "resync", mode = "extended", diagnostics = diag})
        if ok and ai.box then
            local full = addon.AIContext.PromptText() .. " " .. addon.AIContext.RequestLabel("resync") .. "\n\n" .. text
            ai.box:SetText((full:gsub("|", "||")))
            ai.box:HighlightText()
            ai.info:SetText(T("Export v2 « Me réaligner » prêt avec le diagnostic local (%s octets). Ctrl+C, puis colle la réponse dans Patchs.", addon.thousands(meta.bytes)))
        end
    end, 200)
    ask:SetPoint("TOPRIGHT", -(MARGIN - 4), -6)
    local area = W.TextArea(frame, "ShadsunQuestExportResyncReport")
    area:SetPoint("TOPLEFT", MARGIN - 4, -34)
    area:SetPoint("TOPRIGHT", -(MARGIN - 4), -34)
    area:SetHeight(150)
    view.report = area.box
    for index = 1, 4 do
        local row = W.Panel(frame)
        row:SetPoint("TOPLEFT", MARGIN - 4, -190 - (index - 1) * 64)
        row:SetPoint("TOPRIGHT", -(MARGIN - 4), -190 - (index - 1) * 64)
        row:SetHeight(60)
        row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.title:SetPoint("TOPLEFT", 8, -6)
        row.title:SetPoint("RIGHT", -8, 0)
        row.title:SetJustifyH("LEFT")
        row.title:SetWordWrap(false)
        row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.detail:SetPoint("TOPLEFT", 8, -22)
        row.detail:SetPoint("RIGHT", -300, 0)
        row.detail:SetJustifyH("LEFT")
        row.detail:SetJustifyV("TOP")
        row.detail:SetWordWrap(true)
        row.detail:SetHeight(34)
        row.resume = W.Button(row, T("Reprendre ici"), function() view.choose(row, "resume") end, 110, {small = true, primary = true,
            tooltip = T("Le guide continue à cette étape ; les étapes laissées de côté ne sont pas marquées faites.")})
        row.resume:SetPoint("BOTTOMRIGHT", -150, 6)
        row.catchUp = W.Button(row, T("Trajet de rattrapage"), function() view.choose(row, "catchup") end, 136, {small = true,
            tooltip = T("Ajoute des étapes temporaires (liaisons vérifiées seulement, sinon une étape à confirmer), puis reprend le guide.")})
        row.catchUp:SetPoint("BOTTOMRIGHT", -8, 6)
        row:Hide()
        view.rows[index] = row
    end
    local status = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    status:SetPoint("BOTTOMLEFT", MARGIN, 16)
    status:SetPoint("BOTTOMRIGHT", -MARGIN, 16)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)
    view.status = status

    function view.choose(row, how)
        local c = row.candidate
        if not c then return end
        local result
        if c.kind == "nextGuide" then result = addon.Resync.SwitchGuide(c)
        elseif how == "catchup" then result = addon.Resync.ApplyCatchUp(c)
        else result = addon.Resync.ResumeAt(c.stepId) end
        status:SetText(result.message or "")
        addon.message(result.message)
    end

    function view.analyze()
        local ok, result = pcall(addon.Resync.Analyze)
        if not ok then
            addon.recordError("Resync", result)
            view.report:SetText(T("Erreur interne pendant l'analyse (voir Diagnostic)."))
            return
        end
        view.result = result
        view.report:SetText((gapLines(result):gsub("|", "||")))
        for index, row in ipairs(view.rows) do
            local c = result.ok and result.candidates[index]
            row.candidate = c
            if c then
                local title, detail = candidateText(c, index)
                row.title:SetText(title)
                row.detail:SetText(detail)
                row.resume:SetText(c.kind == "nextGuide" and T("Activer ce guide") or T("Reprendre ici"))
                row.catchUp:SetShown(c.kind == "step" and not c.isCurrent or (c.kind == "step" and c.travel and c.travel.kind ~= "same_zone"))
                row:Show()
            else
                row:Hide()
            end
        end
        if result.ok and #result.candidates == 0 then
            status:SetText(T("Aucune option faisable trouvée : vérifie les prérequis indiqués, ou prépare la demande pour l'IA."))
        else
            status:SetText("")
        end
    end
end

function addon.ResyncView() return view end

addon.RegisterGuidesView("resync", "Réalignement", 6, build, function() if view.analyze then view.analyze() end end)
