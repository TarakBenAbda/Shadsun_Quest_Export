-- =============================================================================
-- Shadsun Quest Export — Talents.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Talents de la configuration active (système C_Traits), avec repli sur
--      l'API classique par onglets (GetTalentInfo).
-- EN : Active talent configuration (C_Traits system), falling back to the
--      classic tab-based API (GetTalentInfo).
-- =============================================================================

local _, addon = ...
local T = addon.T

local function activeConfig()
    local specs = C_SpecializationInfo
    local group = specs and addon.read(specs.GetActiveSpecGroup)
    local configID
    if specs and addon.public(group, "number") and group > 0 then
        configID = addon.read(specs.GetCombatConfigIDForSpecGroup, group)
    end
    if not addon.public(configID, "number") or configID <= 0 then
        configID = C_ClassTalents and addon.read(C_ClassTalents.GetActiveConfigID)
    end
    if addon.public(configID, "number") and configID > 0 then
        return configID, group
    end
end

local function talentName(configID, node)
    local entryID = node.activeEntry and node.activeEntry.entryID
    if not entryID and node.entryIDs and #node.entryIDs == 1 then
        entryID = node.entryIDs[1]
    end
    local entry = entryID and addon.read(C_Traits.GetEntryInfo, configID, entryID)
    local definition = entry and entry.definitionID
        and addon.read(C_Traits.GetDefinitionInfo, entry.definitionID)
    local spellID = definition and definition.spellID
    local name = definition and addon.text(definition.overrideName)
    if not name and spellID and C_Spell then
        name = addon.text(addon.read(C_Spell.GetSpellName, spellID))
    end
    return name, spellID
end

-- Repli : arbres classiques à onglets. / Fallback: classic tab-based trees.
local function appendClassicTalents(lines)
    local public = addon.public
    local tabs = addon.read(GetNumTalentTabs)
    if not public(tabs, "number") or tabs == 0 or not GetTalentInfo then return false end
    local spent, rows = 0, {}
    for tab = 1, tabs do
        -- Le nom est la première chaîne renvoyée (l'ordre varie selon les clients).
        -- The name is the first string returned (order varies by client).
        local tabName
        local info = {addon.read(GetTalentTabInfo, tab)}
        for index = 1, 3 do
            if public(info[index], "string") and not tabName then tabName = addon.text(info[index]) end
        end
        local tabSpent = 0
        local talents = {}
        local count = addon.read(GetNumTalents, tab)
        for index = 1, public(count, "number") and count or 0 do
            local name, _, tier, column, rank, maxRank = addon.read(GetTalentInfo, tab, index)
            if public(rank, "number") and rank > 0 then
                tabSpent = tabSpent + rank
                talents[#talents + 1] = T("  - %s %d/%s (rang %s, colonne %s)", addon.text(name) or T("Talent"),
                    rank, tostring(maxRank or "?"), tostring(tier or "?"), tostring(column or "?"))
            end
        end
        spent = spent + tabSpent
        rows[#rows + 1] = T("%s : %d point(s)", tabName or (T("Arbre") .. " " .. tab), tabSpent)
        for _, talent in ipairs(talents) do rows[#rows + 1] = talent end
    end
    local unspent = addon.read(UnitCharacterPoints, "player")
    lines[#lines + 1] = T("Points dépensés : %d | Points disponibles : %s", spent,
        public(unspent, "number") and tostring(unspent) or T("indisponibles"))
    for _, row in ipairs(rows) do lines[#lines + 1] = row end
    if spent == 0 then lines[#lines + 1] = T("Aucun talent appliqué.") end
    return true
end

function addon.appendTalents(lines)
    addon.section(lines, T("Talents"))
    local configID, group = activeConfig()
    local config = C_Traits and configID and addon.read(C_Traits.GetConfigInfo, configID)
    if not config or type(config.treeIDs) ~= "table" or #config.treeIDs == 0 then
        if not appendClassicTalents(lines) then
            lines[#lines + 1] = T("Talents indisponibles. Attends quelques secondes puis actualise l’export.")
        end
        return
    end

    local talents, seenNodes = {}, {}
    local spent, available = 0, nil
    local incomplete, currencyUncertain = false, false
    for _, treeID in ipairs(config.treeIDs) do
        local currencies = addon.read(C_Traits.GetTreeCurrencyInfo, configID, treeID, true)
        local hasQuantity = false
        for _, currency in ipairs(currencies or {}) do
            local quantity = currency.quantity
            if addon.public(quantity, "number") and quantity >= 0 then
                hasQuantity = true
                if available ~= nil and available ~= quantity then currencyUncertain = true end
                available = quantity
            end
        end
        if not hasQuantity then currencyUncertain = true end

        local nodes = addon.read(C_Traits.GetTreeNodes, treeID)
        if type(nodes) ~= "table" or #nodes == 0 then incomplete = true end
        for _, nodeID in ipairs(nodes or {}) do
            if not seenNodes[nodeID] then
                seenNodes[nodeID] = true
                local node = addon.read(C_Traits.GetNodeInfo, configID, nodeID)
                local rank = node and node.activeRank
                if not addon.public(rank, "number") then
                    incomplete = true
                elseif rank > 0 then
                    spent = spent + rank
                    local name, spellID = talentName(configID, node)
                    local maxRank = addon.public(node.maxRanks, "number") and node.maxRanks or "?"
                    local label = name or (T("Talent") .. " #" .. nodeID)
                    local id = spellID and (" | " .. T("Sort") .. " #" .. spellID) or ""
                    talents[#talents + 1] = T("- %s %s/%s (Nœud #%s%s)", label, rank, maxRank, nodeID, id)
                    if not name then incomplete = true end
                end
            end
        end
    end

    if group == 1 or group == 2 then
        lines[#lines + 1] = T("Configuration active : %s", group == 1 and T("Principale") or T("Secondaire"))
    end
    lines[#lines + 1] = T("Rangs appliqués relevés : %d | Points disponibles : %s",
        spent, not currencyUncertain and available ~= nil and tostring(available) or T("indisponibles")
    )
    table.sort(talents)
    for _, talent in ipairs(talents) do lines[#lines + 1] = talent end
    if incomplete then
        lines[#lines + 1] = T("Relevé partiel. Actualise l’export si des talents ou des noms manquent.")
    elseif spent == 0 then
        lines[#lines + 1] = T("Aucun talent appliqué.")
    end
end
