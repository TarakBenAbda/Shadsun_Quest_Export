-- =============================================================================
-- Shadsun Quest Export — Delta.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Exports Complet, Rapide et Delta (3.0).
--      - Complet : toutes les catégories ; il devient l'export de référence
--        (instantané léger : quêtes du journal, quêtes terminées, niveau,
--        équipement porté, objets des sacs, étapes de l'itinéraire).
--      - Rapide : le préréglage Résumé.
--      - Delta : seulement ce qui a changé depuis la référence, avec une
--        phrase de contexte pour que l'IA ne prenne pas une information
--        absente pour une information fausse.
--      Section « État de l'export » : version de l'add-on et du jeu, guide
--      actif, étape, étapes faites, passées (motifs), conditions non remplies.
-- EN : Full, Quick and Delta exports. Full becomes the reference snapshot;
--      Delta lists only changes since it, with context for the AI. "Export
--      state" section: versions, active guide, step statuses, skip reasons,
--      unmet conditions.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Delta = {}
addon.Delta = Delta

local EQUIP_SLOTS = 19
local MAX_LINES = 40

local function snapshot()
    local snap = {at = addon.read(time) or 0, level = addon.read(UnitLevel, "player"), log = {}, completed = {}, equipped = {}, items = {}, steps = {}}
    local log = C_QuestLog
    if log and log.GetNumQuestLogEntries and log.GetInfo then
        for index = 1, (addon.read(log.GetNumQuestLogEntries) or 0) do
            local entry = addon.read(log.GetInfo, index)
            if entry and not entry.isHeader and entry.questID and entry.questID > 0 then
                snap.log[entry.questID] = entry.title or true
            end
        end
    end
    local ids = log and log.GetAllCompletedQuestIDs and addon.read(log.GetAllCompletedQuestIDs)
    for _, id in ipairs(type(ids) == "table" and ids or {}) do snap.completed[id] = true end
    if GetInventoryItemID then
        for slot = 1, EQUIP_SLOTS do snap.equipped[slot] = addon.read(GetInventoryItemID, "player", slot) or false end
    end
    local api = C_Container
    if api and api.GetContainerNumSlots and api.GetContainerItemInfo then
        for bag = 0, (NUM_BAG_SLOTS or 4) do
            for slot = 1, (addon.read(api.GetContainerNumSlots, bag) or 0) do
                local ok, item = pcall(api.GetContainerItemInfo, bag, slot)
                if ok and type(item) == "table" and type(item.itemID) == "number" then
                    snap.items[item.itemID] = (snap.items[item.itemID] or 0) + (item.stackCount or 1)
                end
            end
        end
    end
    local route = addon.Nav and addon.Nav.Active()
    if route and not route.engine then
        snap.route = route.title
        for index, step in ipairs(route.steps) do
            snap.steps[index] = step.done and "done" or (step.skipped and "skipped") or false
        end
    end
    return snap
end
Delta.Snapshot = snapshot

-- L'export complet devient la référence. / The full export becomes the reference.
function Delta.SetReference()
    addon.characterData().exportRef = snapshot()
end

function Delta.Reference() return addon.characterData().exportRef end

local function capped(lines, list, format)
    table.sort(list, function(a, b) return tostring(a[1]) < tostring(b[1]) end)
    for index, entry in ipairs(list) do
        if index > MAX_LINES then
            lines[#lines + 1] = T("… et %d autres.", #list - MAX_LINES)
            break
        end
        lines[#lines + 1] = format(entry)
    end
end

function addon.appendChanges(lines)
    addon.section(lines, T("Changements depuis l'export de référence (Delta)"))
    local ref = Delta.Reference()
    if not ref then
        lines[#lines + 1] = T("Aucun export de référence : fais d'abord un export Complet. Ce Delta ne peut rien comparer.")
        return
    end
    local now = snapshot()
    lines[#lines + 1] = T("Référence : export complet du %s. Seuls les changements observés depuis sont listés ; ce qui n'est pas cité n'a pas changé ou n'a pas été relevé — garde les informations de l'export complet.",
        addon.read(date, "%Y-%m-%d %H:%M", ref.at) or "?")
    if ref.level ~= now.level then lines[#lines + 1] = T("Niveau : %s → %s", tostring(ref.level), tostring(now.level)) end
    local accepted, turnedIn, abandoned = {}, {}, {}
    for id, title in pairs(now.log) do
        if not ref.log[id] then accepted[#accepted + 1] = {type(title) == "string" and title or ("?"), id} end
    end
    for id, title in pairs(ref.log) do
        if not now.log[id] then
            local entry = {type(title) == "string" and title or "?", id}
            if now.completed[id] then turnedIn[#turnedIn + 1] = entry else abandoned[#abandoned + 1] = entry end
        end
    end
    for id in pairs(now.completed) do
        if not ref.completed[id] and not ref.log[id] then
            turnedIn[#turnedIn + 1] = {(C_QuestLog and C_QuestLog.GetTitleForQuestID and addon.read(C_QuestLog.GetTitleForQuestID, id)) or "?", id}
        end
    end
    local function questLine(e) return ("- %s (ID %d)"):format(e[1], e[2]) end
    lines[#lines + 1] = T("Quêtes acceptées : %d", #accepted); capped(lines, accepted, questLine)
    lines[#lines + 1] = T("Quêtes rendues : %d", #turnedIn); capped(lines, turnedIn, questLine)
    if #abandoned > 0 then lines[#lines + 1] = T("Quêtes quittées ou abandonnées : %d", #abandoned); capped(lines, abandoned, questLine) end
    local gear = {}
    for slot = 1, EQUIP_SLOTS do
        local before, after = ref.equipped[slot], now.equipped[slot]
        if before ~= nil and before ~= after then
            gear[#gear + 1] = {slot, before, after}
        end
    end
    lines[#lines + 1] = T("Changements d'équipement : %d", #gear)
    capped(lines, gear, function(e)
        local function name(id) return id and ((addon.itemName and addon.itemName(id)) or ("ID " .. id)) or T("vide") end
        return T("- emplacement %d : %s → %s", e[1], name(e[2] or nil), name(e[3] or nil))
    end)
    local gained = {}
    for id, count in pairs(now.items) do
        local before = ref.items[id] or 0
        if count > before then gained[#gained + 1] = {(addon.itemName and addon.itemName(id)) or ("?"), id, count - before} end
    end
    lines[#lines + 1] = T("Objets obtenus (sacs) : %d", #gained)
    capped(lines, gained, function(e) return ("- %s (ID %d) +%d"):format(e[1], e[2], e[3]) end)
    if now.route and now.route == ref.route then
        local done, skipped = {}, {}
        for index, state in pairs(now.steps) do
            if state and state ~= ref.steps[index] then
                if state == "done" then done[#done + 1] = {index} else skipped[#skipped + 1] = {index} end
            end
        end
        lines[#lines + 1] = T("Étapes de l'itinéraire faites depuis : %d, passées : %d", #done, #skipped)
    elseif now.route then
        lines[#lines + 1] = T("Itinéraire actif changé depuis la référence : %s", now.route)
    end
end

-- État de l'export : versions, guide actif, statut détaillé des étapes.
-- Export state: versions, active guide, detailed step statuses.
function addon.appendExportState(lines)
    addon.section(lines, T("État de l'export et du guide"))
    local build, _, _, interface = addon.read(GetBuildInfo)
    lines[#lines + 1] = T("Add-on : Shadsun Quest Export %s | Jeu : %s (interface %s)", tostring(addon.version), tostring(build or "?"), tostring(interface or "?"))
    local route = addon.Nav and addon.Nav.Active()
    if not route then
        lines[#lines + 1] = T("Aucun guide actif.")
        return
    end
    lines[#lines + 1] = T("Guide actif : %s (%s), étape %d/%d", route.title or "?", route.engine and T("pack") or T("personnel"),
        route.current or 1, #(route.steps or {}))
    if route.engine then return end
    local logic = addon.RouteLogic
    local counts, skipped, unmet, unconfirmed = {}, {}, {}, {}
    for index, step in ipairs(route.steps) do
        local status, reason = logic.Status(step)
        counts[status] = (counts[status] or 0) + 1
        if status == "skipped" then skipped[#skipped + 1] = ("- %d. %s — %s"):format(index, step.text or "?", reason or "?") end
        if status == "inapplicable" or status == "unknown" then unmet[#unmet + 1] = ("- %d. %s — %s"):format(index, step.text or "?", reason or "?") end
        if status == "unconfirmed" then unconfirmed[#unconfirmed + 1] = ("- %d. %s"):format(index, step.text or "?") end
    end
    local parts = {}
    for _, key in ipairs({"done", "todo", "optional", "verify", "unconfirmed", "skipped", "inapplicable", "unknown"}) do
        if counts[key] then parts[#parts + 1] = logic.Label(key) .. " " .. counts[key] end
    end
    lines[#lines + 1] = T("Étapes : %s", table.concat(parts, " · "))
    local ahead = 0
    for _, step in ipairs(route.steps) do if step.doneAhead then ahead = ahead + 1 end end
    if ahead > 0 then lines[#lines + 1] = T("Étapes faites en avance (observées) : %d", ahead) end
    if #skipped > 0 then lines[#lines + 1] = T("Étapes passées et motifs :"); for _, l in ipairs(skipped) do lines[#lines + 1] = l end end
    if #unmet > 0 then lines[#lines + 1] = T("Conditions non remplies ou non vérifiables :"); for _, l in ipairs(unmet) do lines[#lines + 1] = l end end
    if #unconfirmed > 0 then lines[#lines + 1] = T("Disponibilité non confirmée sur Forever :"); for _, l in ipairs(unconfirmed) do lines[#lines + 1] = l end end
    for _, variant in ipairs(logic.Variants(route)) do
        lines[#lines + 1] = T("Variante « %s » : %s", variant.group,
            #variant.chosen > 0 and table.concat(variant.chosen, ", ") or (variant.unknown and T("indéterminée") or T("aucune applicable")))
    end
end

function addon.appendDungeonSection(lines)
    addon.section(lines, T("Donjon"))
    addon.appendDungeon(lines)
end

function addon.appendGearSection(lines)
    addon.section(lines, T("Objectifs d'équipement"))
    addon.appendGearGoals(lines)
end
