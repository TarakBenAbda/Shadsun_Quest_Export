-- =============================================================================
-- Shadsun Quest Export — QuestHistory.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Historique Blizzard et dates de remise observées sur ce personnage.
-- EN : Blizzard completion history and turn-in dates observed on this character.
-- =============================================================================

local _, addon = ...
local T = addon.T
local requestedAt = {}
local titleRequestLimit = 20
local retryDelay = 60

function addon.RecordTurnIn(questID)
    if type(questID) ~= "number" or questID <= 0 then
        return
    end
    ShadsunQuestExportTurnIns = ShadsunQuestExportTurnIns or {}
    ShadsunQuestExportTurnIns[questID] = time()
end

local function getTitle(questLog, questID)
    local title = addon.read(questLog.GetTitleForQuestID, questID)
    if type(title) == "string" then
        title = title:gsub("%s+", " "):match("^%s*(.-)%s*$")
        if title ~= "" then
            return title
        end
    end
end

function addon.AppendHistory(lines, includeHistory)
    local questLog = C_QuestLog or {}
    local completed = addon.read(questLog.GetAllCompletedQuestIDs)
    local observed = ShadsunQuestExportTurnIns or {}
    local hasBlizzardHistory = type(completed) == "table"
    local known = {}
    local blizzardCount = 0

    -- Les IDs Blizzard couvrent aussi les remises d'avant l'installation.
    -- Les événements locaux ajoutent une date et couvrent les mises à jour
    -- tardives de la liste Blizzard, ainsi que les répétables observées.
    if hasBlizzardHistory then
        for _, questID in ipairs(completed) do
            if type(questID) == "number" and questID > 0 and not known[questID] then
                known[questID] = true
                blizzardCount = blizzardCount + 1
            end
        end
    end
    local recent = {}
    for questID, timestamp in pairs(observed) do
        known[questID] = true
        recent[#recent + 1] = {id = questID, timestamp = timestamp}
    end
    table.sort(recent, function(left, right)
        if left.timestamp == right.timestamp then
            return left.id < right.id
        end
        return left.timestamp > right.timestamp
    end)

    lines[#lines + 1] = ""
    lines[#lines + 1] = "== " .. T("Progression des quêtes rendues") .. " =="
    if hasBlizzardHistory then
        lines[#lines + 1] = T("Marquées terminées par WoW : %d (peut inclure des entrées internes)", blizzardCount)
    else
        lines[#lines + 1] = T("Historique Blizzard indisponible pour cet export.")
    end
    lines[#lines + 1] = T("Remises datées depuis la mise à jour : %d quêtes distinctes", #recent)
    for index = 1, math.min(#recent, 10) do
        local quest = recent[index]
        lines[#lines + 1] = ("- %s UTC | %s (ID %d)"):format(
            date("!%Y-%m-%d %H:%M:%S", quest.timestamp),
            getTitle(questLog, quest.id) or T("Titre indisponible"), quest.id
        )
    end

    if not includeHistory then
        return
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "== " .. T("Historique détaillé (par ID de quête)") .. " =="
    local ids = {}
    for questID in pairs(known) do
        ids[#ids + 1] = questID
    end
    table.sort(ids)
    if #ids == 0 then
        lines[#lines + 1] = T("Aucun identifiant disponible.")
        return
    end

    local pending, requests = {}, {}
    local now = time()
    for _, questID in ipairs(ids) do
        local title = getTitle(questLog, questID)
        if title then
            local lastTurnIn = observed[questID]
            local stamp = lastTurnIn and T(" | Dernière remise observée : %s UTC",
                date("!%Y-%m-%d %H:%M:%S", lastTurnIn)
            ) or ""
            lines[#lines + 1] = ("- %s (ID %d)%s"):format(title, questID, stamp)
        else
            pending[#pending + 1] = questID
            if questLog.RequestLoadQuestByID and not requestedAt[questID] then
                requests[#requests + 1] = questID
            end
        end
    end

    -- Demander les titres par petits lots, seulement sur action manuelle.
    -- Les IDs sans titre restent dans l'export, même si le serveur les refuse.
    if #requests == 0 and questLog.RequestLoadQuestByID then
        for _, questID in ipairs(pending) do
            if now - requestedAt[questID] >= retryDelay then
                requests[#requests + 1] = questID
            end
        end
    end
    for index = 1, math.min(#requests, titleRequestLimit) do
        local questID = requests[index]
        requestedAt[questID] = now
        addon.read(questLog.RequestLoadQuestByID, questID)
    end

    if #pending > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = T("IDs sans titre : %d", #pending)
        for index = 1, #pending, 10 do
            lines[#lines + 1] = "  " .. table.concat(pending, ", ", index, math.min(index + 9, #pending))
        end
        if #requests > 0 then
            lines[#lines + 1] = T("Attends quelques secondes puis clique sur Actualiser pour récupérer les titres disponibles.")
        end
    end
end
