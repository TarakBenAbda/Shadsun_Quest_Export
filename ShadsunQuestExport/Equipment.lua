-- =============================================================================
-- Shadsun Quest Export — Equipment.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Équipement, armes, caractéristiques et effets actifs du personnage.
-- EN : Gear, weapons, stats and active auras of the character.
-- =============================================================================

local _, addon = ...
local T = addon.T
local read, public, clean = addon.read, addon.public, addon.text
local slots = {
    "Tête", "Cou", "Épaules", "Chemise", "Torse", "Taille", "Jambes", "Pieds", "Poignets",
    "Mains", "Anneau 1", "Anneau 2", "Bijou 1", "Bijou 2", "Dos", "Main droite",
    "Main gauche", "À distance / relique", "Tabard",
}

local function equipmentAt(slot)
    local id = read(GetInventoryItemID, "player", slot)
    if not public(id, "number") or id <= 0 then return end
    local link = read(GetInventoryItemLink, "player", slot)
    local name = addon.itemName(id, link) or T("Nom indisponible")
    return id, ("%s (#%d)"):format(name, id), link
end

local function weaponTooltip(slot)
    -- Garder le libellé natif de l'objet. Cela préserve les décimales et
    -- évite de présenter la vitesse modifiée par un buff comme celle de l'arme.
    local tooltip = C_TooltipInfo and read(C_TooltipInfo.GetInventoryItem, "player", slot)
    local damage, speed, dps
    if public(tooltip, "table") then
        for _, line in ipairs(tooltip.lines or {}) do
            local left, right = clean(line.leftText), clean(line.rightText)
            local label = left and left:lower() or ""
            if label:match("^%d+%s*[-–]%s*%d+") and (label:find("damage", 1, true) or label:find("dégât", 1, true)) then
                damage = left
            end
            local speedLabel = right and right:lower() or label
            if speedLabel:match("^vitesse%s+%d") or speedLabel:match("^speed%s+%d") then
                speed = right or left
            end
            if label:find("dégâts par seconde", 1, true) or label:find("damage per second", 1, true)
                or label:find(" dps", 1, true) then
                dps = left
            end
        end
    end
    return damage, speed, dps
end

local function appendWeapon(lines, slot)
    local id, label = equipmentAt(slot)
    if not id then
        if slot == 16 then lines[#lines + 1] = T("Arme principale : aucune ou information indisponible.") end
        return
    end
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local _, kind, subkind, equipLocation, _, itemClass = read(instant, id)
    if slot ~= 16 and itemClass ~= 2 then return end
    local details = {label}
    local typeLabel = clean(subkind) or clean(kind)
    local slotType = public(equipLocation, "string") and clean(_G[equipLocation])
    if typeLabel then details[#details + 1] = typeLabel end
    if slotType and slotType ~= typeLabel then details[#details + 1] = slotType end
    lines[#lines + 1] = T(slots[slot]) .. addon.colon() .. table.concat(details, " | ")

    local damage, speed, dps = weaponTooltip(slot)
    if damage or speed or dps then
        lines[#lines + 1] = T("Infobulle de l’arme : %s | %s | %s",
            damage or T("dégâts indisponibles"), speed or T("vitesse indisponible"), dps or T("DPS indisponible"))
    end

    if slot == 16 or slot == 17 then
        local min, max, offMin, offMax = read(UnitDamage, "player")
        local mainSpeed, offSpeed = read(UnitAttackSpeed, "player")
        local attackSpeed = mainSpeed
        if slot == 17 then min, max, attackSpeed = offMin, offMax, offSpeed end
        if public(min, "number") and public(max, "number") and public(attackSpeed, "number") and attackSpeed > 0 then
            lines[#lines + 1] = T("Mêlée avec effets actifs : %.1f–%.1f | %.2f s | %.1f DPS théorique",
                min, max, attackSpeed, (min + max) / (2 * attackSpeed))
        elseif not damage and not speed and not dps then
            lines[#lines + 1] = T("Dégâts, vitesse et DPS indisponibles.")
        end
    elseif not damage and not speed and not dps then
        lines[#lines + 1] = T("Dégâts, vitesse et DPS indisponibles.")
    end
end

function addon.appendWeapons(lines)
    addon.section(lines, T("Armes équipées"))
    for slot = 16, 18 do appendWeapon(lines, slot) end
end

local function numberLabel(value)
    return public(value, "number") and tostring(value) or T("indisponible")
end

local function appendBuffs(lines, filter, label)
    label = T(label or "Buffs actifs")
    local getter = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not getter then
        lines[#lines + 1] = label .. addon.colon() .. T("indisponibles") .. "."
        return
    end
    local buffs, partial = {}, false
    for index = 1, 255 do
        local ok, aura = pcall(getter, "player", index, filter or "HELPFUL")
        if not ok or (not public(aura, "table") and not public(aura, "nil")) then
            partial = true
            break
        end
        if aura == nil then break end
        local name = clean(aura.name)
        if name then
            local id = public(aura.spellId, "number") and (" (#%d)"):format(aura.spellId) or ""
            buffs[#buffs + 1] = name .. id
        else
            partial = true
        end
    end
    table.sort(buffs)
    local state = #buffs > 0 and table.concat(buffs, " · ") or (partial and T("indisponibles") or T("aucun"))
    lines[#lines + 1] = label .. addon.colon() .. state .. (partial and #buffs > 0 and (" " .. T("(liste partielle)")) or "")
end

function addon.appendEquipment(lines)
    addon.section(lines, T("Équipement détaillé"))
    local getLevel = C_Item and C_Item.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo
    if not GetInventoryItemID then lines[#lines + 1] = T("Équipement indisponible.") end
    for slot, slotName in ipairs(slots) do
        local id, label, link = equipmentAt(slot)
        if id then
            local itemLevel = read(getLevel, public(link, "string") and link or id)
            local level = public(itemLevel, "number") and (" | " .. T("niveau d’objet %d", itemLevel)) or ""
            local variant = public(link, "string") and link:match("|H(item:[^|]+)|h")
            lines[#lines + 1] = "- " .. T(slotName) .. addon.colon() .. label .. level .. (variant and (" | " .. variant) or "")
        end
    end

end

function addon.appendStats(lines)
    addon.section(lines, T("Statistiques actuelles"))
    local _, strength = read(UnitStat, "player", 1)
    local _, stamina = read(UnitStat, "player", 3)
    local base, bonus, malus = read(UnitAttackPower, "player")
    local attackPower
    if public(base, "number") and public(bonus, "number") and public(malus, "number") then
        attackPower = base + bonus + malus
    end
    local mana = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
    lines[#lines + 1] = T("PV max : %s | Mana max : %s",
        numberLabel(read(UnitHealthMax, "player")), numberLabel(read(UnitPowerMax, "player", mana)))
    lines[#lines + 1] = T("Force : %s | Endurance : %s | Puissance d’attaque : %s",
        numberLabel(strength), numberLabel(stamina), numberLabel(attackPower))
    local stats = {
        {"Agilité", function() return select(2, read(UnitStat, "player", 2)) end},
        {"Intelligence", function() return select(2, read(UnitStat, "player", 4)) end},
        {"Esprit", function() return select(2, read(UnitStat, "player", 5)) end},
        {"Armure", function() return select(2, read(UnitArmor, "player")) end},
        {"Critique mêlée (%)", GetCritChance}, {"Critique des sorts du Sacré (%)", function() return read(GetSpellCritChance, 2) end},
        {"Hâte (%)", GetHaste}, {"Esquive (%)", GetDodgeChance},
        {"Parade (%)", GetParryChance}, {"Blocage (%)", GetBlockChance},
    }
    for _, stat in ipairs(stats) do
        -- Pourcentages arrondis à 2 décimales. / Percentages rounded to 2 decimals.
        local value = read(stat[2])
        if stat[1]:find("(%)", 1, true) and public(value, "number") then
            lines[#lines + 1] = T(stat[1]) .. addon.colon() .. addon.decimal(value, 2)
        else
            lines[#lines + 1] = T(stat[1]) .. addon.colon() .. numberLabel(value)
        end
    end
end

function addon.appendAuras(lines)
    addon.section(lines, T("Effets actifs"))
    appendBuffs(lines)
    appendBuffs(lines, "HARMFUL", "Effets négatifs")
end
