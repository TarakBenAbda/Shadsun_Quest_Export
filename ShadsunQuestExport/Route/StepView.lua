-- =============================================================================
-- Shadsun Quest Export — Route/StepView.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Présentation structurée d'une étape (3.0) : titre, statut, objectifs
--      (puces), quêtes avec leur état réel, boss et PNJ, objets visés avec
--      icône et compteur réel, avertissements, description multiligne (listes
--      à puces et numérotées). Mode compact ou détaillé et sections visibles
--      au choix, enregistrés par personnage.
-- EN : Structured step view (title, status, objectives, quests with real
--      state, bosses/NPCs, wanted items with icons and real counts, warnings,
--      multiline description). Compact or detailed; visible sections saved
--      per character.
-- =============================================================================

local _, addon = ...
local T = addon.T
local V = {}
addon.StepView = V

local C = {
    head = "|cffd9b25a", ok = "|cff5fd35f", warn = "|cffffb347", bad = "|cffff5f5f",
    grey = "|cff9a9a9a", text = "|cffe6dcc6",
}
V.COLORS = C

V.SECTIONS = {
    {"objectives", "Objectifs"}, {"quests", "Quêtes"}, {"targets", "PNJ et boss"},
    {"items", "Objets"}, {"warnings", "Avertissements"}, {"details", "Description"},
}

-- Préférences d'affichage par personnage. / Per-character display prefs.
function V.Prefs()
    local data = addon.characterData()
    data.ui = type(data.ui) == "table" and data.ui or {}
    local ui = data.ui
    if ui.mode ~= "compact" and ui.mode ~= "detailed" then ui.mode = "detailed" end
    if type(ui.fontSize) ~= "number" then ui.fontSize = 12 end
    ui.fontSize = math.max(9, math.min(18, ui.fontSize))
    if type(ui.opacity) ~= "number" then ui.opacity = 0.88 end
    ui.opacity = math.max(0.2, math.min(1, ui.opacity))
    if ui.contrast ~= "high" then ui.contrast = "normal" end
    ui.hidden = type(ui.hidden) == "table" and ui.hidden or {}
    return ui
end

function V.Visible(section)
    local ui = V.Prefs()
    if ui.mode == "compact" and section ~= "warnings" and section ~= "objectives" then return false end
    return not ui.hidden[section]
end

-- Description : « - » ou « * » → puce, « 1. » → liste numérotée, « ! » → alerte.
-- Description: "-" or "*" bullets, "1." numbered, "!" warning line.
function V.FormatDetails(text)
    local out = {}
    for line in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
        local bullet = line:match("^%s*[%-%*]%s+(.+)$")
        local number, rest = line:match("^%s*(%d+)[%.%)]%s+(.+)$")
        local alert = line:match("^%s*!%s*(.+)$")
        if bullet then out[#out + 1] = "  • " .. bullet
        elseif number then out[#out + 1] = "  " .. number .. ". " .. rest
        elseif alert then out[#out + 1] = C.warn .. "! " .. alert .. "|r"
        elseif line:match("%S") then out[#out + 1] = line end
    end
    return table.concat(out, "\n")
end

local function questName(id)
    local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and addon.read(C_QuestLog.GetTitleForQuestID, id)
    if (not title or title == "") and addon.Questie and addon.Questie.Available and addon.Questie.Available() then
        local quest = addon.Questie.Quest(id)
        title = quest and quest.name
    end
    return (title and title ~= "") and title or T("Quête %d", id)
end

local function questLine(id)
    local completed, inLog, ready = addon.RouteLogic.QuestState(id)
    local state
    if completed then state = C.ok .. T("rendue") .. "|r"
    elseif ready then state = C.ok .. T("prête à rendre") .. "|r"
    elseif inLog then state = C.warn .. T("en cours") .. "|r"
    elseif completed == nil then state = C.grey .. T("état inconnu") .. "|r"
    else state = C.grey .. T("pas acceptée") .. "|r" end
    return ("  • %s (%d) — %s"):format(questName(id), id, state)
end

local function itemLine(item)
    local icon = (C_Item and C_Item.GetItemIconByID and addon.read(C_Item.GetItemIconByID, item.id))
        or (rawget(_G, "GetItemIcon") and addon.read(GetItemIcon, item.id))
    local name = addon.itemName and addon.itemName(item.id) or nil
    local owned = addon.RouteLogic.Owned(item.id)
    local wanted = item.count or 1
    local counter
    if owned == nil then counter = C.grey .. "?/" .. wanted .. "|r"
    elseif owned >= wanted then counter = C.ok .. owned .. "/" .. wanted .. "|r"
    else counter = C.bad .. owned .. "/" .. wanted .. "|r" end
    return ("  %s%s %s"):format(icon and ("|T" .. icon .. ":14:14|t ") or "• ", name or T("Objet %d", item.id), counter)
end

local STATUS_COLOR = {done = C.ok, skipped = C.grey, inapplicable = C.grey, unknown = C.warn,
    unconfirmed = C.warn, verify = C.warn, optional = C.grey, todo = C.text}

-- Lignes de la section structurée (sans le texte court de l'étape).
-- Structured section lines (without the short step text).
function V.Lines(step, route)
    local lines = {}
    if not step then return lines end
    local status, reason = addon.RouteLogic.Status(step)
    if status ~= "todo" then
        lines[#lines + 1] = (STATUS_COLOR[status] or C.text) .. T("Statut : %s", addon.RouteLogic.Label(status))
            .. (reason and (" — " .. reason) or "") .. "|r"
    end
    if step.doneAhead then lines[#lines + 1] = C.ok .. T("Déjà faite en avance (observée dans le jeu).") .. "|r" end
    if step.branch then lines[#lines + 1] = C.grey .. T("Variante : %s", step.branch) .. "|r" end
    local function section(key, title, list)
        if #list == 0 or not V.Visible(key) then return end
        lines[#lines + 1] = C.head .. T(title) .. "|r"
        for _, line in ipairs(list) do lines[#lines + 1] = line end
    end
    local objectives = {}
    for _, text in ipairs(step.objectives or {}) do objectives[#objectives + 1] = "  • " .. text end
    section("objectives", "Objectifs", objectives)
    local quests = {}
    for _, id in ipairs(addon.RouteLogic.QuestList(step) or {}) do quests[#quests + 1] = questLine(id) end
    section("quests", "Quêtes", quests)
    local targets = {}
    if step.target and step.target ~= "" then targets[#targets + 1] = "  • " .. T("PNJ : %s", step.target) end
    for _, boss in ipairs(step.bosses or {}) do targets[#targets + 1] = "  • " .. T("Boss : %s", boss) end
    section("targets", "PNJ et boss", targets)
    local items = {}
    for _, item in ipairs(step.items or {}) do items[#items + 1] = itemLine(item) end
    section("items", "Objets", items)
    local warnings = {}
    for _, text in ipairs(step.warnings or {}) do warnings[#warnings + 1] = C.warn .. "  ! " .. text .. "|r" end
    section("warnings", "Avertissements", warnings)
    if step.details and step.details ~= "" and V.Visible("details") and addon.settings().showStepDetails ~= false then
        lines[#lines + 1] = C.head .. T("Description") .. "|r"
        lines[#lines + 1] = V.FormatDetails(step.details)
    end
    return lines
end
