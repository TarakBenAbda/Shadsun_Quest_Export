-- =============================================================================
-- Shadsun Quest Export — UI/DungeonWindow.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Fenêtre « Objectifs du donjon » et fenêtre « Résumé du donjon ».
--      Chaque objectif : couleur d'état, compteur réel, boss ou PNJ, salle ou
--      lieu, facultatif ou obligatoire ; boutons Cibler (prépare le bouton
--      sécurisé « Cibler » de l'add-on : c'est ton clic qui cible), Journal
--      (ouvre le journal des quêtes), Repère (TomTom, si des coordonnées sont
--      connues), Fait (confirmation à la main) et Ignorer.
-- EN : "Dungeon objectives" and "Dungeon summary" windows. Target only
--      prepares the add-on's secure Target button (your click targets).
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local frame, summaryFrame

local ROW = 40

local function openQuestLog(questID)
    -- Capacités détectées, jamais d'erreur si absentes. / Capability-detected.
    local log = C_QuestLog
    local index = log and addon.read(log.GetLogIndexForQuestID, questID)
    if rawget(_G, "QuestMapFrame_OpenToQuestDetails") then
        pcall(QuestMapFrame_OpenToQuestDetails, questID)
        return
    end
    if rawget(_G, "ToggleQuestLog") then pcall(ToggleQuestLog) end
    if index and rawget(_G, "SelectQuestLogEntry") then pcall(SelectQuestLogEntry, index) end
    if index and rawget(_G, "QuestLog_Update") then pcall(QuestLog_Update) end
end

local function waypoint(o)
    local tomtom = rawget(_G, "TomTom")
    if not (o.mapID and o.x) then return addon.message(T("Pas de coordonnées connues pour cet objectif.")) end
    if type(tomtom) ~= "table" or not tomtom.AddWaypoint then return addon.message(T("TomTom n'est pas installé : repère impossible.")) end
    pcall(tomtom.AddWaypoint, tomtom, o.mapID, o.x / 100, o.y / 100, {title = o.label or "SQE", persistent = false})
end

local function target(o)
    local step = addon.Nav.Step()
    local name = o.boss or o.npc
    if not name then return end
    if not step then return addon.message(T("Démarre un itinéraire pour utiliser le bouton « Cibler ».")) end
    addon.targetOverride = {step = step, names = {name}}
    if addon.UpdateTarget then addon.UpdateTarget() end
    addon.message(T("Bouton « Cibler » prêt pour %s : clique-le (ou son raccourci) pour cibler.", name))
end

local function createRow(list)
    local row = CreateFrame("Frame", nil, list)
    row:EnableMouse(true)
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", 4, -2)
    text:SetPoint("RIGHT", -230, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    row.text = text
    local function button(label, width, tooltip, fn)
        local b = W.Button(row, T(label), function() if row.item then fn(row.item) end end, width, {small = true, tooltip = T(tooltip)})
        return b
    end
    row.ignore = button("Ignorer", 52, "Ignorer cet objectif pour ce passage (gris).", function(o) addon.Dungeon.Toggle("ignored", o.index) end)
    row.ignore:SetPoint("TOPRIGHT", -2, -2)
    row.done = button("Fait", 40, "Confirmer à la main (pour ce qui n'est pas vérifiable).", function(o) addon.Dungeon.Toggle("manual", o.index) end)
    row.done:SetPoint("RIGHT", row.ignore, "LEFT", -3, 0)
    row.way = button("Repère", 52, "Repère TomTom vers l'objectif.", waypoint)
    row.way:SetPoint("RIGHT", row.done, "LEFT", -3, 0)
    row.log = button("Journal", 52, "Ouvrir le journal des quêtes.", function(o) if o.quest then openQuestLog(o.quest) end end)
    row.log:SetPoint("RIGHT", row.way, "LEFT", -3, 0)
    row.target = button("Cibler", 48, "Prépare le bouton sécurisé « Cibler » : ton clic cible.", target)
    row.target:SetPoint("TOPRIGHT", row.log, "BOTTOMRIGHT", 0, -2)
    row:SetScript("OnEnter", function(self)
        local o = self.item
        if not o then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if o.item and GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(o.item)
        else
            GameTooltip:SetText(o.label or "?")
        end
        if o.quest and C_QuestLog then
            for _, objective in ipairs(addon.read(C_QuestLog.GetQuestObjectives, o.quest) or {}) do
                GameTooltip:AddLine(objective.text or "", 1, 1, 1, true)
            end
        end
        if o.note then GameTooltip:AddLine(o.note, 0.85, 0.75, 0.5, true) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function updateRow(row, o)
    local state, detail = addon.Dungeon.State(o, frame.current and frame.current.run)
    local color = addon.Dungeon.COLORS[state] or ""
    local parts = {color .. (o.label or o.boss or (o.quest and T("Quête %d", o.quest)) or "?") .. "|r"}
    parts[#parts + 1] = color .. detail .. "|r"
    local info = {}
    info[#info + 1] = o.optional and T("facultatif") or T("obligatoire")
    if o.boss then info[#info + 1] = T("boss : %s", o.boss) end
    if o.npc then info[#info + 1] = T("PNJ : %s", o.npc) end
    if o.where then info[#info + 1] = o.where end
    if o.tier then info[#info + 1] = o.tier end
    if o.verify then info[#info + 1] = T("à confirmer") end
    row.text:SetText(table.concat(parts, " · ") .. "\n|cff9a9a9a" .. table.concat(info, " · ") .. "|r")
    row.target:SetShown((o.boss or o.npc) and true or false)
    row.log:SetShown(o.quest and true or false)
    row.way:SetShown(o.x and true or false)
    W.SetButtonText(row.ignore, o.ignored and T("Rétablir") or T("Ignorer"), 52)
end

local function create()
    frame = W.Window("ShadsunQuestExportDungeon", 620, 460, T("Objectifs du donjon"), "dungeonPoint",
        {resizable = true, minWidth = 520, minHeight = 300})
    local choice = W.Dropdown(frame, function() return addon.Dungeon.Options() end,
        function() return addon.characterData().dungeonManual or "auto" end,
        function(value) addon.Dungeon.SetManual(value) end, 200, T("Choisir le donjon à la main (définitions du guide actif) ou le détecter."))
    choice:SetPoint("TOPLEFT", 14, -46)
    frame.choice = choice
    local header = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("LEFT", choice, "RIGHT", 10, 0)
    header:SetPoint("RIGHT", -100, 0)
    header:SetJustifyH("LEFT")
    header:SetWordWrap(false)
    frame.header = header
    local summary = W.Button(frame, T("Résumé"), function() addon.ShowDungeonSummary() end, 80,
        {small = true, tooltip = T("Résumé du passage : fait, manqué, équipement, quêtes à rendre.")})
    summary:SetPoint("TOPRIGHT", -14, -46)
    local list = W.ScrollList(frame, ROW, createRow, updateRow)
    list:SetPoint("TOPLEFT", 14, -74)
    list:SetPoint("BOTTOMRIGHT", -14, 34)
    frame.list = list
    local legend = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    legend:SetPoint("BOTTOMLEFT", 14, 12)
    legend:SetPoint("RIGHT", -30, 0)
    legend:SetJustifyH("LEFT")
    legend:SetText("|cff5fd35f" .. T("fait") .. "|r · |cffffd24a" .. T("en cours") .. "|r · |cffff5f5f" .. T("obligatoire manquant")
        .. "|r · |cff9a9a9a" .. T("facultatif, indisponible ou ignoré") .. "|r · " .. T("Un boss tué ne compte pas comme un objet obtenu."))
    function frame:Refresh()
        local current = addon.Dungeon.Current()
        frame.current = current
        choice:Refresh()
        if not current then
            header:SetText(T("Pas dans un donjon : choisis un donjon du guide dans la liste."))
            list:SetItems({})
            return
        end
        local origin = current.fromGuide and T("objectifs du guide") or T("quêtes du journal")
        header:SetText((current.name or "?") .. (current.wing and (" · " .. current.wing) or "") .. " · " .. origin)
        list:SetItems(current.objectives)
    end
end

function addon.ShowDungeon()
    if not frame then create() end
    frame:Show()
    frame:Refresh()
end

function addon.DungeonFrame() return frame end

-- Résumé / summary ---------------------------------------------------------------
function addon.ShowDungeonSummary(summary)
    if not summaryFrame then
        summaryFrame = W.Window("ShadsunQuestExportDungeonSummary", 520, 420, T("Résumé du donjon"), "dungeonSummaryPoint",
            {resizable = true, minWidth = 400, minHeight = 260})
        local area = W.TextArea(summaryFrame, nil)
        area:SetPoint("TOPLEFT", 12, -44)
        area:SetPoint("BOTTOMRIGHT", -12, 12)
        summaryFrame.area = area
    end
    summary = summary or addon.Dungeon.Summary(false)
    summaryFrame.area.box:SetText(table.concat(addon.Dungeon.SummaryLines(summary), "\n"))
    summaryFrame:Show()
end

function addon.DungeonSummaryFrame() return summaryFrame end
