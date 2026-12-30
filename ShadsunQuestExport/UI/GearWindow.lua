-- =============================================================================
-- Shadsun Quest Export — UI/GearWindow.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Fenêtre « Objectifs d'équipement » : choix de l'ensemble (liste
--      déroulante), une ligne par objet (icône, lien, emplacement, où il se
--      trouve, source), ajout manuel par ID ou lien, retrait des objets
--      ajoutés à la main.
-- EN : "Equipment goals" window: set dropdown, one row per item, manual add
--      by ID or link, removal of manual items.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local frame

local function createRow(list)
    local row = CreateFrame("Frame", nil, list)
    row:EnableMouse(true)
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", 2, 0)
    row.icon = icon
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    text:SetPoint("RIGHT", -70, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    row.text = text
    row.remove = W.Button(row, T("Retirer"), function()
        if row.item then addon.GearGoals.Remove(row.item.set, row.item.id) end
    end, 60, {small = true, tooltip = T("Retirer cet objet ajouté à la main.")})
    row.remove:SetPoint("RIGHT", -2, 0)
    row:SetScript("OnEnter", function(self)
        if not self.item then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.item.id) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function updateRow(row, goal)
    local G = addon.GearGoals
    local status = G.Status(goal.id)
    row.icon:SetTexture(G.Icon(goal.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
    local where = (G.COLORS[status.state] or "") .. T(G.LABELS[status.state] or status.state) .. "|r"
    if status.state == "bank" and status.bankAt then
        where = where .. " |cff9a9a9a(" .. T("relevé du %s", addon.read(date, "%Y-%m-%d", status.bankAt) or "?") .. ")|r"
    end
    local info = {}
    if goal.slot then info[#info + 1] = goal.slot end
    if goal.tier then info[#info + 1] = goal.tier end
    if goal.boss then info[#info + 1] = T("boss : %s", goal.boss) end
    if goal.dungeon then info[#info + 1] = goal.dungeon end
    if goal.source then info[#info + 1] = goal.source end
    row.text:SetText(G.Link(goal.id) .. " · " .. where .. (#info > 0 and ("\n|cff9a9a9a" .. table.concat(info, " · ") .. "|r") or ""))
    row.remove:SetShown(goal.origin == "manual")
end

local function create()
    frame = W.Window("ShadsunQuestExportGear", 560, 440, T("Objectifs d'équipement"), "gearPoint",
        {resizable = true, minWidth = 460, minHeight = 300})
    frame.set = "__all"
    local choice = W.Dropdown(frame, function()
        local list = {{"__all", T("Tous les ensembles")}}
        for _, set in ipairs(addon.GearGoals.Sets()) do list[#list + 1] = {set, set} end
        return list
    end, function() return frame.set end, function(value) frame.set = value; frame:Refresh() end, 180,
        T("Ensemble affiché (T0, T0.5, BiS, Vindicte, Protection…)."))
    choice:SetPoint("TOPLEFT", 14, -46)
    frame.choice = choice
    local list = W.ScrollList(frame, 34, createRow, updateRow)
    list:SetPoint("TOPLEFT", 14, -74)
    list:SetPoint("BOTTOMRIGHT", -14, 64)
    frame.list = list
    local setBox = W.Input(frame, 120, T("Ensemble (ex. T0)"))
    setBox:SetPoint("BOTTOMLEFT", 14, 36)
    local idBox = W.Input(frame, 150, T("ID ou lien d'objet"))
    idBox:SetPoint("LEFT", setBox, "RIGHT", 6, 0)
    local slotBox = W.Input(frame, 100, T("Emplacement"))
    slotBox:SetPoint("LEFT", idBox, "RIGHT", 6, 0)
    local status = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    status:SetPoint("BOTTOMLEFT", 14, 14)
    status:SetPoint("RIGHT", -30, 0)
    status:SetJustifyH("LEFT")
    frame.status = status
    local add = W.Button(frame, T("Ajouter"), function()
        local ok, message = addon.GearGoals.Add(setBox:GetText(), idBox:GetText(), slotBox:GetText())
        status:SetText(ok and T("Objet ajouté.") or message or "")
        if ok then idBox:SetText("") end
    end, 70, {small = true, primary = true})
    add:SetPoint("LEFT", slotBox, "RIGHT", 6, 0)
    frame.setBox, frame.idBox, frame.slotBox = setBox, idBox, slotBox
    function frame:Refresh()
        choice:Refresh()
        local items = {}
        for _, goal in ipairs(addon.GearGoals.Goals()) do
            if frame.set == "__all" or goal.set == frame.set then items[#items + 1] = goal end
        end
        list:SetItems(items)
        if #items == 0 then
            status:SetText(T("Aucun objectif : le guide peut en définir (@equipement), ou ajoute-les ici."))
        end
    end
end

function addon.ShowGearGoals()
    if not frame then create() end
    frame:Show()
    frame:Refresh()
end

function addon.GearFrame() return frame end
