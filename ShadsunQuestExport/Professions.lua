-- =============================================================================
-- Shadsun Quest Export — Professions.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Rangs de tous les métiers appris et relevé des recettes de cuisine
--      (API moderne C_TradeSkillUI ou API classique GetTradeSkill*).
-- EN : Ranks of every learned profession and cooking recipe snapshot
--      (modern C_TradeSkillUI API or classic GetTradeSkill* API).
-- =============================================================================

local _, addon = ...
local T = addon.T
local read, public, clean = addon.read, addon.public, addon.text

-- ID de ligne de compétence → noms connus (FR, EN) ; secondaire = true.
-- Skill line ID → known names (FR, EN); secondary = true.
local known = {
    {171, "Alchimie", "Alchemy"}, {164, "Forge", "Blacksmithing"}, {333, "Enchantement", "Enchanting"},
    {202, "Ingénierie", "Engineering"}, {182, "Herboristerie", "Herbalism"}, {165, "Travail du cuir", "Leatherworking"},
    {186, "Minage", "Mining"}, {393, "Dépeçage", "Skinning"}, {197, "Couture", "Tailoring"},
    {755, "Joaillerie", "Jewelcrafting"}, {773, "Calligraphie", "Inscription"},
    {185, "Cuisine", "Cooking", true}, {129, "Secourisme", "First Aid", true, "Premiers soins"},
    {356, "Pêche", "Fishing", true}, {794, "Archéologie", "Archaeology", true},
}
local byName, byID = {}, {}
for _, skill in ipairs(known) do
    byID[skill[1]] = skill
    for index = 2, 5 do
        if type(skill[index]) == "string" then byName[skill[index]:lower()] = skill end
    end
end

-- En-têtes de la fenêtre Compétences (API classique) qui contiennent les métiers.
-- Skills window headers (classic API) that contain professions.
local professionHeaders = {
    ["professions"] = true, ["métiers"] = true, ["secondary skills"] = true, ["compétences secondaires"] = true,
}

local function headerKey(name)
    return name and name:lower():gsub("%s*:%s*$", "")
end

function addon.appendProfessions(lines)
    addon.section(lines, T("Métiers — rang actuel / plafond"))
    local entries, seen = {}, {}
    local collapsed = false

    local function add(id, name, rank, cap)
        if not (public(rank, "number") and public(cap, "number") and cap > 0) then return end
        local skill = (public(id, "number") and byID[id]) or (name and byName[name:lower()])
        local key = skill and skill[1] or (name and name:lower())
        if not key or seen[key] then return end
        seen[key] = true
        entries[#entries + 1] = {
            name = clean(name) or (skill and skill[2]) or (T("Métier") .. " #" .. tostring(id)),
            rank = rank, cap = cap, secondary = skill and skill[4] == true,
        }
    end

    -- 1. API moderne : index de métiers. / Modern API: profession indices.
    local indices = {read(GetProfessions)}
    for slot = 1, 6 do
        local index = indices[slot]
        if public(index, "number") then
            local name, _, rank, cap, _, _, id = read(GetProfessionInfo, index)
            add(id, clean(name), rank, cap)
        end
    end

    -- 2. Accès direct par ID (fonctionne même si une catégorie est repliée).
    --    Direct access by ID (works even when a category is collapsed).
    if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
        for _, skill in ipairs(known) do
            local info = read(C_SkillInfo.GetSkillLineInfoByID, skill[1])
            if public(info, "table") then add(skill[1], clean(info.name) or skill[2], info.rank, info.maxRank) end
        end
    end

    -- 3. API classique : fenêtre Compétences. / Classic API: Skills window.
    local count = read(GetNumSkillLines)
    if public(count, "number") then
        local inProfessions = false
        for index = 1, count do
            local name, isHeader, isExpanded, rank, _, _, cap = read(GetSkillLineInfo, index)
            name = clean(name)
            if isHeader then
                inProfessions = professionHeaders[headerKey(name) or ""] == true
                if inProfessions and not isExpanded then collapsed = true end
            elseif inProfessions or (name and byName[name:lower()]) then
                add(nil, name, rank, cap)
            end
        end
    end

    table.sort(entries, function(a, b)
        if a.secondary ~= b.secondary then return not a.secondary end
        return a.name < b.name
    end)
    for _, entry in ipairs(entries) do
        lines[#lines + 1] = ("- %s : %d/%d%s"):format(entry.name, entry.rank, entry.cap,
            entry.secondary and (" " .. T("(secondaire)")) or "")
    end
    if #entries == 0 then lines[#lines + 1] = T("Aucun métier relevé (indisponible ou non appris).") end
    if collapsed then lines[#lines + 1] = T("Déplie la catégorie Métiers de la fenêtre Compétences pour un relevé complet.") end
end

-- -----------------------------------------------------------------------------
-- Cuisine / cooking
-- -----------------------------------------------------------------------------
local function isCookingName(name)
    local skill = name and byName[name:lower()]
    return skill ~= nil and skill[1] == 185
end

local function isCooking(info)
    if not public(info, "table") then return false end
    return info.professionID == 185 or info.parentProfessionID == 185 or isCookingName(clean(info.professionName))
end

local function itemID(link)
    return public(link, "string") and tonumber(link:match("item:(%d+)")) or nil
end

-- API moderne / modern API
local function captureModern()
    local trade = C_TradeSkillUI
    if not trade or not trade.GetAllRecipeIDs or not read(trade.IsTradeSkillReady) then return end
    if read(trade.IsTradeSkillLinked) or read(trade.IsTradeSkillGuild)
        or read(trade.IsTradeSkillGuildMember) or read(trade.IsNPCCrafting) then return false end
    if not isCooking(read(trade.GetBaseProfessionInfo)) and not isCooking(read(trade.GetChildProfessionInfo)) then return false end
    local ids = read(trade.GetAllRecipeIDs)
    if type(ids) ~= "table" or #ids == 0 then return end

    local snapshot = {recipes = {}, timestamp = time(), partial = false, source = "moderne"}
    for _, id in ipairs(ids) do
        local info = read(trade.GetRecipeInfo, id)
        if type(info) ~= "table" or type(info.learned) ~= "boolean" then
            snapshot.partial = true
        elseif info.learned then
            local recipe = {id = id, name = clean(info.name), ingredients = {}}
            local schematic = read(trade.GetRecipeSchematic, id, false)
            if schematic and type(schematic.reagentSlotSchematics) == "table" then
                for _, slot in ipairs(schematic.reagentSlotSchematics) do
                    local options = {}
                    for _, reagent in ipairs(slot.reagents or {}) do
                        if public(reagent.itemID, "number") and reagent.itemID > 0 then
                            options[#options + 1] = reagent.itemID
                        end
                    end
                    if #options > 0 then
                        recipe.ingredients[#recipe.ingredients + 1] = {ids = options,
                            quantity = public(slot.quantityRequired, "number") and slot.quantityRequired or nil,
                            optional = slot.required == false}
                    end
                end
            end
            snapshot.recipes[#snapshot.recipes + 1] = recipe
        end
    end
    if snapshot.partial and #snapshot.recipes == 0 then return end
    return snapshot
end

-- API classique (fenêtre de métier ouverte) / classic API (trade window open)
local function captureClassic()
    if not GetTradeSkillLine or not GetNumTradeSkills or not GetTradeSkillInfo then return end
    if not isCookingName(clean(read(GetTradeSkillLine))) then return false end
    local count = read(GetNumTradeSkills)
    if not public(count, "number") or count == 0 then return end
    local snapshot = {recipes = {}, timestamp = time(), partial = false, source = "classique"}
    for index = 1, count do
        local name, kind, _, isExpanded = read(GetTradeSkillInfo, index)
        if kind == "header" then
            -- Une catégorie repliée masque ses recettes. / A collapsed header hides recipes.
            if isExpanded == false then snapshot.partial = true end
        elseif clean(name) then
            local recipe = {id = itemID(read(GetTradeSkillItemLink, index)), name = clean(name), ingredients = {}}
            local reagents = read(GetTradeSkillNumReagents, index)
            for reagent = 1, public(reagents, "number") and reagents or 0 do
                local reagentName, _, quantity = read(GetTradeSkillReagentInfo, index, reagent)
                local id = itemID(read(GetTradeSkillReagentItemLink, index, reagent))
                if id or clean(reagentName) then
                    recipe.ingredients[#recipe.ingredients + 1] = {ids = id and {id} or nil,
                        names = clean(reagentName) and {clean(reagentName)} or nil,
                        quantity = public(quantity, "number") and quantity or nil}
                end
            end
            snapshot.recipes[#snapshot.recipes + 1] = recipe
        end
    end
    return snapshot
end

function addon.captureCooking()
    local snapshot = captureModern()
    if snapshot == nil then snapshot = captureClassic() end
    if type(snapshot) ~= "table" then return end
    table.sort(snapshot.recipes, function(a, b)
        if a.id and b.id and a.id ~= b.id then return a.id < b.id end
        return (a.name or "") < (b.name or "")
    end)
    addon.characterData().cooking = snapshot
end

function addon.appendCooking(lines)
    read(addon.captureCooking)
    local cooking = addon.characterData().cooking
    addon.section(lines, T("Cuisine — recettes connues"))
    if not cooking then
        lines[#lines + 1] = T("Ouvre ta fenêtre Cuisine, puis actualise l’export.")
        return
    end
    lines[#lines + 1] = T("Dernier relevé de la fenêtre Cuisine : %s", addon.utc(cooking.timestamp))
        .. (cooking.partial and (" " .. T("(partiel : déplie toutes les catégories et retire les filtres)")) or "")
    for _, recipe in ipairs(cooking.recipes) do
        local ingredients = {}
        for _, slot in ipairs(recipe.ingredients or {}) do
            local options = {}
            local names = type(slot.names) == "table" and slot.names or {}
            for position, id in ipairs(slot.ids or {}) do
                options[#options + 1] = addon.itemName(id) or names[position] or T("objet #%d", id)
            end
            if not slot.ids then
                for _, name in ipairs(names) do options[#options + 1] = name end
            end
            ingredients[#ingredients + 1] = tostring(slot.quantity or "?") .. " × " .. table.concat(options, " " .. T("ou") .. " ")
                .. (slot.optional and (" " .. T("(facultatif)")) or "")
        end
        lines[#lines + 1] = ("- %s%s%s"):format(recipe.name or T("Titre indisponible"),
            recipe.id and (" (#%d)"):format(recipe.id) or "",
            #ingredients > 0 and (addon.colon() .. table.concat(ingredients, ", ")) or "")
    end
    if #cooking.recipes == 0 then lines[#lines + 1] = T("Aucune recette connue dans ce relevé.") end
end
