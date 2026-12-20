-- =============================================================================
-- Shadsun Quest Export — InterfaceData.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Sacs portés, macros, barres d'action, raccourcis, grimoire,
--      progression, réputations, collections et add-ons chargés.
-- EN : Carried bags, macros, action bars, bindings, spellbook, progress,
--      reputations, collections and loaded add-ons.
-- =============================================================================
local _, addon = ...
local T = addon.T
local read, public, clean = addon.read, addon.public, addon.text

local function value(data, fallback)
    if public(data, "number") or public(data, "string") then return tostring(data) end
    return fallback or T("indisponible")
end

local function spellName(id)
    return C_Spell and clean(read(C_Spell.GetSpellName, id))
end

-- Trousseau : valeur d'Enum.BagIndex.Keyring, ou nom du conteneur.
-- Keyring: Enum.BagIndex.Keyring value, or the container name.
local keyringNames = {"trousseau", "keyring", "key ring"}
local function isKeyring(bag)
    local index = Enum and Enum.BagIndex
    if index and index.Keyring == bag then return true end
    if index and index.Bank == bag then return false end
    local name = C_Container and clean(read(C_Container.GetBagName, bag))
    name = name and name:lower()
    if not name then return false end
    for _, word in ipairs(keyringNames) do
        if name:find(word, 1, true) then return true end
    end
    return false
end

addon.IsKeyring = isKeyring

function addon.appendBags(lines)
    addon.section(lines, T("Inventaire des sacs portés"))
    local api = C_Container
    if not api or not api.GetContainerItemInfo then
        lines[#lines + 1] = T("Inventaire indisponible.")
        return
    end
    -- Conteneurs portés uniquement : trousseau, sac à dos, sacs 1–4, sac de
    -- composants. Sur Forever, le trousseau est le conteneur -1 (« Trousseau de
    -- clés ») ; sur Classic, -1 est la banque et le trousseau -2. Un conteneur
    -- négatif n'est donc gardé que s'il est reconnu comme trousseau.
    -- Carried containers only. On Forever the keyring is container -1; on
    -- Classic -1 is the bank. A negative container is kept only if it is the keyring.
    local lastBag = NUM_BAG_SLOTS or 4
    local index = Enum and Enum.BagIndex or {}
    local reagent = public(index.ReagentBag, "number") and index.ReagentBag > lastBag and index.ReagentBag or nil
    local bags = {}
    for _, bag in ipairs({-2, -1}) do
        if isKeyring(bag) and bag ~= index.Bank then bags[#bags + 1] = bag end
    end
    for bag = 0, lastBag do bags[#bags + 1] = bag end
    if reagent then bags[#bags + 1] = reagent end
    for _, bag in ipairs(bags) do
        do
            local count = read(api.GetContainerNumSlots, bag)
            if public(count, "number") and count > 0 then
                local name = clean(read(api.GetBagName, bag))
                local free = read(api.GetContainerNumFreeSlots, bag)
                lines[#lines + 1] = T("%s (sac %d) | %s places libres sur %d",
                    name or (isKeyring(bag) and T("Trousseau") or bag == 0 and T("Sac à dos") or T("Sac")), bag, value(free), count)
                for slot = 1, count do
                    local ok, item = pcall(api.GetContainerItemInfo, bag, slot)
                    if ok and public(item, "table") and public(item.itemID, "number") then
                        local link = public(item.hyperlink, "string") and item.hyperlink or nil
                        local variant = link and link:match("|H(item:[^|]+)|h")
                        lines[#lines + 1] = T("- Case %d : %s (#%d) × %s%s", slot,
                            addon.itemName(item.itemID, link) or T("Nom indisponible"), item.itemID,
                            value(item.stackCount), variant and (" | " .. variant) or "")
                    elseif not ok or not public(item, "nil") then
                        lines[#lines + 1] = T("- Case %d : lecture indisponible.", slot)
                    end
                end
            elseif bag == 0 then
                lines[#lines + 1] = T("Sac %d : lecture indisponible.", bag)
            end
        end
    end
end

function addon.appendMacros(lines)
    addon.section(lines, T("Macros"))
    local account, character = read(GetNumMacros)
    if not public(account, "number") or not public(character, "number") or not GetMacroInfo then
        lines[#lines + 1] = T("Macros indisponibles.")
        return
    end
    for _, group in ipairs({{T("Compte"), 0, account}, {T("Personnage"), MAX_ACCOUNT_MACROS or 120, character}}) do
        lines[#lines + 1] = ("%s (%d)"):format(group[1], group[3])
        for offset = 1, group[3] do
            local index = group[2] + offset
            local name, _, body = read(GetMacroInfo, index)
            lines[#lines + 1] = ("- #%d %s"):format(index, clean(name) or T("Nom indisponible"))
            lines[#lines + 1] = public(body, "string") and ("    " .. body:gsub("\n", "\n    ")) or "    " .. T("Texte indisponible.")
        end
    end
end

function addon.appendActions(lines)
    addon.section(lines, T("Barres d’action — emplacements natifs"))
    local api = C_ActionBar
    local getInfo = GetActionInfo or (api and api.GetActionInfo)
    if not getInfo then
        lines[#lines + 1] = T("Barres d’action indisponibles.")
        return
    end
    lines[#lines + 1] = T("Page principale active : %s", value(read(GetActionBarPage or (api and api.GetActionBarPage))))
    local filled, partial = 0, false
    local count = math.max(NUM_ACTIONBAR_SLOTS or 0, 180)
    for slot = 1, count do
        local ok, kind, id, subtype = pcall(getInfo, slot)
        if not ok or not (public(kind, "string") or public(kind, "nil")) then
            partial = true
        elseif kind then
            filled = filled + 1
            local name
            if public(id, "number") then
                if kind == "spell" or kind == "companion" then name = spellName(id) end
                if kind == "item" then name = addon.itemName(id) end
                if kind == "macro" then name = clean(read(GetMacroInfo, id)) end
            end
            name = name or clean(read(api and api.GetActionText or GetActionText, slot))
            lines[#lines + 1] = T("- Emplacement %d : %s | ID %s%s%s", slot, kind,
                value(id), name and (" | " .. name) or "", clean(subtype) and (" | " .. clean(subtype)) or "")
        end
    end
    lines[#lines + 1] = T("%d emplacements occupés%s.", filled, partial and (" " .. T("(relevé partiel)")) or "")
end

function addon.appendBindings(lines)
    addon.section(lines, T("Raccourcis des commandes"))
    local count = read(GetNumBindings)
    if not public(count, "number") or not GetBinding then
        lines[#lines + 1] = T("Raccourcis indisponibles.")
        return
    end
    local function appendBinding(command, _, ...)
        local keys = {}
        for index = 1, select("#", ...) do
            local key = clean(select(index, ...))
            if key then keys[#keys + 1] = key end
        end
        command = clean(command)
        if command and #keys > 0 then
            -- Libellé localisé si le jeu le fournit. / Localized label when available.
            local label = clean(_G["BINDING_NAME_" .. command])
            lines[#lines + 1] = "- " .. (label and label ~= command and (label .. " (" .. command .. ")") or command)
                .. addon.colon() .. table.concat(keys, ", ")
        end
    end
    for index = 1, count do appendBinding(read(GetBinding, index)) end
end

function addon.appendSpellbook(lines)
    addon.section(lines, T("Grimoire"))
    local api = C_SpellBook
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    local count = api and read(api.GetNumSpellBookSkillLines)
    if bank == nil or not public(count, "number") or not api.GetSpellBookItemInfo then
        lines[#lines + 1] = T("Grimoire indisponible.")
        return
    end
    for tab = 1, count do
        local info = read(api.GetSpellBookSkillLineInfo, tab)
        if public(info, "table") and public(info.itemIndexOffset, "number")
            and public(info.numSpellBookItems, "number") then
            lines[#lines + 1] = clean(info.name) or (T("Onglet") .. " " .. tab)
            for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local entry = read(api.GetSpellBookItemInfo, slot, bank)
                if public(entry, "table") then
                    local name = clean(entry.name) or spellName(entry.spellID) or T("Nom indisponible")
                    local rank = clean(entry.subName)
                    lines[#lines + 1] = ("- %s%s | ID %s%s"):format(name,
                        rank and (" (" .. rank .. ")") or "", value(entry.spellID or entry.actionID),
                        entry.isPassive and (" | " .. T("passif")) or "")
                else
                    lines[#lines + 1] = T("- Entrée indisponible.")
                end
            end
        end
    end
end

function addon.appendProgress(lines)
    addon.section(lines, T("Progression et ressources"))
    lines[#lines + 1] = T("XP : %s/%s | Bonus de repos : %s",
        value(read(UnitXP, "player")), value(read(UnitXPMax, "player")), value(read(GetXPExhaustion), T("aucun ou indisponible")))
    local coins = read(GetMoney)
    if public(coins, "number") then
        lines[#lines + 1] = T("Bourse : %d po %d pa %d pc",
            math.floor(coins / 10000), math.floor(coins / 100) % 100, coins % 100)
    end
    local api = C_CurrencyInfo
    local count = api and read(api.GetCurrencyListSize)
    if public(count, "number") then
        for index = 1, count do
            local row = read(api.GetCurrencyListInfo, index)
            if public(row, "table") and not row.isHeader and clean(row.name) then
                lines[#lines + 1] = ("- %s : %s"):format(row.name, value(row.quantity))
            end
        end
    end
end

function addon.appendReputations(lines)
    addon.section(lines, T("Réputations — lignes accessibles"))
    local api = C_Reputation
    local modern = api and api.GetFactionDataByIndex
    local count = read(modern and api.GetNumFactions or GetNumFactions)
    if not public(count, "number") or (not modern and not GetFactionInfo) then
        lines[#lines + 1] = T("Réputations indisponibles.")
        return
    end
    lines[#lines + 1] = T("Déplie les groupes dans la fenêtre Réputation pour compléter le relevé.")
    for index = 1, count do
        local row
        if modern then
            row = read(api.GetFactionDataByIndex, index)
        else
            -- API classique / classic API
            local name, _, standing, barMin, barMax, barValue, _, _, isHeader, _, hasRep = read(GetFactionInfo, index)
            row = {name = name, reaction = standing, currentStanding = barValue,
                currentReactionThreshold = barMin, nextReactionThreshold = barMax,
                isHeader = isHeader, isHeaderWithRep = hasRep}
        end
        if public(row, "table") and (not row.isHeader or row.isHeaderWithRep) and clean(row.name) then
            local reaction = public(row.reaction, "number") and clean(_G["FACTION_STANDING_LABEL" .. row.reaction])
            lines[#lines + 1] = T("- %s : %s | valeur %s | seuils %s–%s", row.name,
                reaction or value(row.reaction), value(row.currentStanding),
                value(row.currentReactionThreshold), value(row.nextReactionThreshold))
        end
    end
end

function addon.appendCollections(lines)
    addon.section(lines, T("Montures et jouets"))
    local mount = C_MountJournal
    local ids = mount and read(mount.GetMountIDs)
    local mounts = {}
    if public(ids, "table") and mount.GetMountInfoByID then
        for _, id in ipairs(ids) do
            local name, _, _, _, _, _, _, _, _, _, collected = read(mount.GetMountInfoByID, id)
            if collected == true then
                mounts[#mounts + 1] = ("- %s (#%d)"):format(clean(name) or T("Nom indisponible"), id)
            end
        end
        table.sort(mounts)
        lines[#lines + 1] = T("Montures relevées : %d", #mounts)
        for _, row in ipairs(mounts) do lines[#lines + 1] = row end
    else
        lines[#lines + 1] = T("Montures indisponibles.")
    end
    local toys = C_ToyBox
    local count = toys and read(toys.GetNumFilteredToys)
    if public(count, "number") and toys.GetToyFromIndex and PlayerHasToy then
        lines[#lines + 1] = T("Jouets (selon les filtres du coffre à jouets)")
        for index = 1, count do
            local id = read(toys.GetToyFromIndex, index)
            if public(id, "number") and id > 0 and read(PlayerHasToy, id) == true then
                local _, name = read(toys.GetToyInfo, id)
                lines[#lines + 1] = ("- %s (#%d)"):format(clean(name) or addon.itemName(id) or T("Nom indisponible"), id)
            end
        end
    else
        lines[#lines + 1] = T("Jouets indisponibles.")
    end
end

function addon.appendLoadedAddons(lines)
    addon.section(lines, T("Addons chargés"))
    local api = C_AddOns or {}
    local getCount = api.GetNumAddOns or GetNumAddOns
    local isLoaded = api.IsAddOnLoaded or IsAddOnLoaded
    local getInfo = api.GetAddOnInfo or GetAddOnInfo
    local getMeta = api.GetAddOnMetadata or GetAddOnMetadata
    local count = read(getCount)
    if not public(count, "number") or not isLoaded then
        lines[#lines + 1] = T("Liste des addons indisponible.")
        return
    end
    for index = 1, count do
        local loaded = read(isLoaded, index)
        if loaded == true or loaded == 1 then
            local name, title = read(getInfo, index)
            local label = addon.plain(title) or clean(name)
            local version = addon.plain(read(getMeta, index, "Version"))
            if label then
                lines[#lines + 1] = "- " .. label .. (version and (" | " .. version) or "")
            end
        end
    end
end
