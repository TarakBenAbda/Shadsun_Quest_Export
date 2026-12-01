-- =============================================================================
-- Shadsun Quest Export — Diagnostics.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Rapport copiable de /shadsun diag : client, langue, API présentes,
--      erreurs interceptées et mesure du dernier export.
-- EN : Copyable /shadsun diag report: client, locale, available APIs,
--      captured errors and last export timing.
-- =============================================================================

local _, addon = ...
local T = addon.T

-- API utilisées par l'add-on, regroupées par catégorie d'export.
-- APIs used by the add-on, grouped by export category.
local apis = {
    {"Quêtes", "C_QuestLog.GetInfo", "C_QuestLog.GetQuestObjectives", "C_QuestLog.GetAllCompletedQuestIDs",
        "C_QuestLog.GetTitleForQuestID", "C_QuestLog.RequestLoadQuestByID"},
    {"Position et vols", "C_Map.GetBestMapForUnit", "C_Map.GetPlayerMapPosition", "C_TaxiMap.GetAllTaxiNodes",
        "GetTaxiMapID", "NumTaxiNodes", "GetBindLocation"},
    {"Métiers", "GetProfessions", "GetProfessionInfo", "C_SkillInfo.GetSkillLineInfoByID", "GetNumSkillLines",
        "GetSkillLineInfo"},
    {"Cuisine", "C_TradeSkillUI.GetAllRecipeIDs", "C_TradeSkillUI.GetRecipeSchematic", "GetTradeSkillLine",
        "GetNumTradeSkills", "GetTradeSkillInfo", "GetTradeSkillReagentInfo"},
    {"Talents", "C_Traits.GetConfigInfo", "C_ClassTalents.GetActiveConfigID", "GetNumTalentTabs", "GetTalentInfo",
        "UnitCharacterPoints"},
    {"Équipement", "GetInventoryItemID", "C_TooltipInfo.GetInventoryItem", "C_Item.GetDetailedItemLevelInfo",
        "C_UnitAuras.GetAuraDataByIndex"},
    {"Interface", "C_Container.GetContainerItemInfo", "GetActionInfo", "GetMacroInfo", "GetBinding",
        "C_SpellBook.GetSpellBookItemInfo"},
    {"Itinéraire", "C_Map.SetUserWaypoint", "C_Map.GetWorldPosFromMapPos", "C_SuperTrack.SetSuperTrackedUserWaypoint"},
    {"Progression", "C_CurrencyInfo.GetCurrencyListInfo", "C_Reputation.GetFactionDataByIndex", "GetFactionInfo",
        "C_MountJournal.GetMountIDs", "C_ToyBox.GetNumFilteredToys", "C_AddOns.GetAddOnMetadata", "GetAddOnMetadata"},
}

local function exists(path)
    local value = _G
    for part in path:gmatch("[^%.]+") do
        if type(value) ~= "table" then return false end
        value = value[part]
    end
    return type(value) == "function"
end

function addon.BuildDiagnostic(version)
    local lines = {"Shadsun Quest Export v" .. tostring(version) .. " — " .. T("diagnostic")}
    local gameVersion, build, buildDate, interface = addon.read(GetBuildInfo)
    lines[#lines + 1] = T("Client : %s (build %s, %s) | Interface : %s",
        tostring(gameVersion or "?"), tostring(build or "?"), tostring(buildDate or "?"), tostring(interface or "?"))
    lines[#lines + 1] = T("Langue du client : %s | Langue de l'add-on : %s (réglage : %s) | En combat : %s | Schéma des données : %s",
        tostring(addon.read(GetLocale) or "?"), addon.Lang(), addon.settings().language,
        addon.read(InCombatLockdown) and T("oui") or T("non"), tostring(addon.characterData().schema or "?"))
    local questieVersion, questieMode = addon.Questie.Version()
    lines[#lines + 1] = T("QuestieDB : %s | TomTom : %s | Repère actuel : %s",
        questieVersion and (questieVersion .. " (" .. tostring(questieMode or "?") .. ")") or T("absent"),
        type(rawget(_G, "TomTom")) == "table" and T("présent") or T("absent"), tostring(addon.navMode))
    local route = addon.Nav.Active()
    lines[#lines + 1] = route and T("Itinéraire actif : %s, étape %d/%d", route.title or "?", route.current or 1, #route.steps)
        or T("Itinéraire actif : aucun")
    -- Moteur 2.0 : bibliothèque, cache, empreintes. / 2.0 engine status.
    if addon.Store and addon.Registry then
        local okCounts, counts = pcall(addon.Store.Counts)
        local decoded, limit = addon.Registry.CacheInfo()
        local info = addon.GuideRuntime and addon.GuideRuntime.Info()
        lines[#lines + 1] = T("Moteur 2.0 : packs %s · guides personnels %s · dossiers %s · packs décodés %d/%d · SHA-256 : %s",
            okCounts and tostring(counts.packs or "?") or "?", okCounts and tostring(counts.personal or "?") or "?",
            okCounts and tostring(counts.folders or "?") or "?", decoded, limit, tostring(addon.Sha256.backend))
        lines[#lines + 1] = info and T("Guide de pack actif : %s/%s (révision %s), étape %d/%d", info.packId, info.guideId,
            tostring(info.revision), info.current or 0, info.steps or 0) or T("Guide de pack actif : aucun")
    end
    local last = addon.lastExport
    lines[#lines + 1] = last and T("Dernier export : %s ms | %s caractères | %d section(s) recalculée(s)",
        last.ms and ("%.0f"):format(last.ms) or "?", addon.thousands(last.chars), last.rebuilt)
        or T("Dernier export : aucun dans cette session.")

    addon.section(lines, T("Erreurs interceptées : %d", addon.diag.errors))
    if #addon.diag.recent == 0 then lines[#lines + 1] = T("Aucune.") end
    for _, message in ipairs(addon.diag.recent) do lines[#lines + 1] = "- " .. message end

    addon.section(lines, T("API présentes dans ce client"))
    for _, group in ipairs(apis) do
        local present, missing = {}, {}
        for index = 2, #group do
            local list = exists(group[index]) and present or missing
            list[#list + 1] = group[index]
        end
        lines[#lines + 1] = T("%s — présentes : %s", T(group[1]), #present > 0 and table.concat(present, ", ") or T("aucune"))
        if #missing > 0 then lines[#lines + 1] = "    " .. T("absentes : %s", table.concat(missing, ", ")) end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = T("Copie ce rapport tel quel pour signaler un problème.")
    return table.concat(lines, "\n")
end
