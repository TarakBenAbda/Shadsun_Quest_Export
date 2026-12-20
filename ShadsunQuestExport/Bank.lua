-- =============================================================================
-- Shadsun Quest Export — Bank.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Contenu de la banque (emplacements principaux et sacs de banque).
--      Le jeu ne donne ce contenu que pendant qu'une fenêtre de banque est
--      ouverte : il est relevé à l'ouverture et à chaque changement, puis
--      conservé avec le personnage. L'export indique la date du relevé ;
--      sans visite à la banque, il le dit au lieu d'inventer.
-- EN : Bank contents (main slots and bank bags), captured while the bank is
--      open, kept with the character and exported with the capture date.
-- =============================================================================
local _, addon = ...
local T = addon.T
local read, public, clean = addon.read, addon.public, addon.text

local Bank = {}
addon.Bank = Bank
local isOpen = false

-- Conteneurs de la banque, sans jamais confondre avec le trousseau.
-- Bank containers, never mistaken for the keyring.
function Bank.Containers()
    local index = Enum and Enum.BagIndex or {}
    local list, seen = {}, {}
    -- Conteneurs portés (sac à dos, sacs 1-4, sac de composants) : jamais la banque.
    -- Carried containers (backpack, bags 1-4, reagent bag): never the bank.
    local carried = {}
    local lastCarried = NUM_BAG_SLOTS or 4
    for bag = 0, lastCarried do carried[bag] = true end
    if public(index.ReagentBag, "number") then
        carried[index.ReagentBag] = true
        if index.ReagentBag > lastCarried then lastCarried = index.ReagentBag end
    end
    if public(rawget(_G, "NUM_TOTAL_EQUIPPED_BAG_SLOTS"), "number") and NUM_TOTAL_EQUIPPED_BAG_SLOTS > lastCarried then
        for bag = lastCarried + 1, NUM_TOTAL_EQUIPPED_BAG_SLOTS do carried[bag] = true end
        lastCarried = NUM_TOTAL_EQUIPPED_BAG_SLOTS
    end
    local function add(bag)
        if public(bag, "number") and not seen[bag] and not carried[bag] and bag ~= index.Keyring and not addon.IsKeyring(bag) then
            seen[bag] = true
            list[#list + 1] = bag
        end
    end
    if public(index.Bank, "number") then add(index.Bank)
    elseif public(rawget(_G, "BANK_CONTAINER"), "number") then add(BANK_CONTAINER)
    else add(-1) end -- ignoré si c'est le trousseau (Forever) / skipped if it is the keyring
    local numbered = false
    for i = 1, 8 do
        if public(index["BankBag_" .. i], "number") then add(index["BankBag_" .. i]); numbered = true end
    end
    if not numbered then
        local first = lastCarried + 1
        for bag = first, first + (NUM_BANKBAGSLOTS or 6) - 1 do add(bag) end
    end
    return list
end

local function readContainer(api, bag)
    local count = read(api.GetContainerNumSlots, bag)
    if not public(count, "number") or count <= 0 then return nil end
    local container = {bag = bag, slots = count, free = read(api.GetContainerNumFreeSlots, bag),
        name = clean(read(api.GetBagName, bag)), items = {}, partial = false}
    for slot = 1, count do
        local ok, item = pcall(api.GetContainerItemInfo, bag, slot)
        if ok and public(item, "table") and public(item.itemID, "number") then
            local link = public(item.hyperlink, "string") and item.hyperlink or nil
            container.items[#container.items + 1] = {slot = slot, id = item.itemID,
                count = public(item.stackCount, "number") and item.stackCount or 1,
                variant = link and link:match("|H(item:[^|]+)|h") or nil,
                name = addon.itemName(item.itemID, link)}
        elseif not ok or not public(item, "nil") then
            container.partial = true
        end
    end
    return container
end

-- Relevé de la banque (seulement si elle est ouverte). / Capture while open.
function Bank.Capture()
    if not isOpen then return false end
    local api = C_Container
    if not api or not api.GetContainerItemInfo then return false end
    local containers = {}
    for _, bag in ipairs(Bank.Containers()) do
        local container = readContainer(api, bag)
        if container then containers[#containers + 1] = container end
    end
    -- Aucun emplacement lisible : la banque n'est pas vraiment ouverte, on
    -- garde le relevé précédent. / Nothing readable: keep the previous capture.
    if #containers == 0 then return false end
    addon.characterData().bank = {at = time and time() or 0, containers = containers}
    addon.ClearExportCache()
    return true
end

function Bank.IsOpen() return isOpen end

-- Dernier relevé, sans les conteneurs qui ne sont pas la banque (relevés
-- enregistrés par la 2.2.0 avec le sac de composants). / Last capture,
-- without non-bank containers saved by 2.2.0 (reagent bag).
function Bank.Snapshot()
    local snapshot = addon.characterData().bank
    if type(snapshot) ~= "table" or type(snapshot.containers) ~= "table" then return nil end
    local allowed = {}
    for _, bag in ipairs(Bank.Containers()) do allowed[bag] = true end
    local containers = {}
    for _, container in ipairs(snapshot.containers) do
        if allowed[container.bag] then containers[#containers + 1] = container end
    end
    return {at = snapshot.at, containers = containers}
end

function Bank.OnOpened()
    isOpen = true
    Bank.Capture()
    -- Certains sacs de banque arrivent un peu après l'ouverture.
    -- Some bank bags arrive shortly after opening.
    if C_Timer and C_Timer.After then
        C_Timer.After(0.5, function()
            local ok, err = pcall(Bank.Capture)
            if not ok then addon.recordError("Bank", err) end
        end)
    end
end

function Bank.OnClosed() isOpen = false end

function Bank.OnChanged() if isOpen then Bank.Capture() end end

-- Total par objet, trié par nom. / Totals per item, sorted by name.
function Bank.Totals(snapshot)
    local byId, list = {}, {}
    for _, container in ipairs(snapshot and snapshot.containers or {}) do
        for _, item in ipairs(container.items or {}) do
            local entry = byId[item.id]
            if not entry then
                entry = {id = item.id, name = item.name or addon.itemName(item.id), count = 0}
                byId[item.id] = entry
                list[#list + 1] = entry
            end
            entry.count = entry.count + (item.count or 1)
        end
    end
    table.sort(list, function(a, b)
        local x, y = (a.name or ""):lower(), (b.name or ""):lower()
        if x ~= y then return x < y end
        return a.id < b.id
    end)
    return list
end

local function containerLabel(container, mainBag)
    if container.name then return container.name end
    if container.bag == mainBag then return T("Banque") end
    return T("Sac de banque")
end

function addon.appendBank(lines)
    addon.section(lines, T("Banque (dernier relevé)"))
    if isOpen then Bank.Capture() end
    local snapshot = Bank.Snapshot()
    if not snapshot then
        lines[#lines + 1] = T("Aucun relevé : ouvre ta banque une fois (parle à un banquier), puis exporte de nouveau.")
        return
    end
    lines[#lines + 1] = T("Relevé : %s%s", addon.utc(snapshot.at),
        isOpen and (" " .. T("(banque ouverte)")) or (" " .. T("(le contenu a pu changer depuis la dernière visite)")))
    local mainBag = Bank.Containers()[1]
    local total, used = 0, 0
    for _, container in ipairs(snapshot.containers) do
        total = total + container.slots
        used = used + #container.items
        lines[#lines + 1] = T("%s (conteneur %d) | %s places libres sur %d", containerLabel(container, mainBag), container.bag,
            public(container.free, "number") and tostring(container.free) or T("indisponible"), container.slots)
        for _, item in ipairs(container.items) do
            lines[#lines + 1] = T("- Case %d : %s (#%d) × %d%s", item.slot, item.name or addon.itemName(item.id) or T("Nom indisponible"),
                item.id, item.count or 1, item.variant and (" | " .. item.variant) or "")
        end
        if container.partial then lines[#lines + 1] = T("(relevé partiel : certaines cases n'ont pas pu être lues)") end
    end
    local totals = Bank.Totals(snapshot)
    lines[#lines + 1] = T("Total par objet (%d objets différents, %d cases occupées sur %d) :", #totals, used, total)
    for _, entry in ipairs(totals) do
        lines[#lines + 1] = ("- %s (#%d) × %d"):format(entry.name or T("Nom indisponible"), entry.id, entry.count)
    end
end
