-- =============================================================================
-- Shadsun Quest Export — Data.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Accès protégés aux API, erreurs interceptées, mise en forme commune et
--      validation des SavedVariables (schéma + réparations).
-- EN : Protected API access, captured errors, shared formatting helpers and
--      SavedVariables validation (schema + repairs).
-- =============================================================================

local _, addon = ...

addon.SCHEMA = 3 -- 3 : identifiants stables des guides (2.0) / stable guide IDs

-- -----------------------------------------------------------------------------
-- Erreurs interceptées / captured errors (lues par /shadsun diag)
-- -----------------------------------------------------------------------------
addon.diag = { errors = 0, recent = {} }

function addon.recordError(source, err)
    local diag = addon.diag
    diag.errors = diag.errors + 1
    local message = tostring(err):gsub("^.-AddOns[\\/]ShadsunQuestExport[\\/]", "")
    table.insert(diag.recent, 1, ("%s : %s"):format(tostring(source or "?"), message))
    if #diag.recent > 15 then diag.recent[#diag.recent] = nil end
end

-- Conserve les retours multiples ; une erreur d'API est comptée puis absorbée.
-- Keeps multiple returns; an API error is counted, then swallowed.
-- Valeurs secrètes (client Forever, moteur récent : en instance et en combat,
-- certaines API renvoient des valeurs illisibles par les add-ons) : remplacées
-- par nil, donc traitées comme « inconnu ». / Secret values become nil.
local function unsecret(count, ...)
    local values = {...}
    for index = 1, count do
        if issecretvalue(values[index]) then values[index] = nil end
    end
    return unpack(values, 1, count)
end

function addon.result(ok, ...)
    if ok then
        if type(issecretvalue) == "function" then return unsecret(select("#", ...), ...) end
        return ...
    end
    addon.recordError("API", (...))
end

function addon.read(fn, ...)
    if type(fn) == "function" then
        return addon.result(pcall(fn, ...))
    end
end

-- -----------------------------------------------------------------------------
-- Valeurs publiques et texte / public values and text
-- -----------------------------------------------------------------------------
function addon.public(value, kind)
    return (not issecretvalue or not issecretvalue(value)) and type(value) == kind
end

function addon.text(value)
    if addon.public(value, "string") then
        -- Espaces insécables (U+00A0, U+202F) → espace simple : sinon « %s » ne
        -- les reconnaît pas (ex. « 40 - 51 Dégâts » dans les infobulles).
        -- Non-breaking spaces → plain space so that patterns match.
        local cleaned = value:gsub("\194\160", " "):gsub("\226\128\175", " ")
        cleaned = cleaned:gsub("%s+", " "):match("^%s*(.-)%s*$")
        if cleaned ~= "" then return cleaned end
    end
end

-- Texte sans codes couleur ni icônes (|cAARRGGBB, |r, |T…|t).
-- Text without colour codes or inline icons.
function addon.plain(value)
    local cleaned = addon.text(value)
    if not cleaned then return end
    cleaned = cleaned:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    return addon.text(cleaned)
end

-- Codes de grammaire du jeu : « |4singulier:pluriel; » selon le nombre.
-- Game grammar codes: « |4singular:plural; » chosen by count.
function addon.grammar(text, count)
    if type(text) ~= "string" then return text end
    return (text:gsub("|4([^:;]*):([^;]*);", function(singular, plural)
        return count == 1 and singular or plural
    end))
end

-- Mémorise les cartes citées par la section en cours (référentiel en fin d'export).
-- Records maps cited by the current section (reference table at the end).
function addon.cite(mapID)
    if addon.citing and addon.public(mapID, "number") and mapID > 0 then addon.citing[mapID] = true end
    return mapID
end

-- 12345 → « 12 345 »
function addon.thousands(number)
    local digits = tostring(math.floor(number or 0))
    local formatted = digits:reverse():gsub("(%d%d%d)", "%1 "):reverse()
    return (formatted:gsub("^ ", ""))
end

function addon.section(lines, title)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "== " .. title .. " =="
end

function addon.utc(timestamp)
    if type(timestamp) ~= "number" then return addon.T("date indisponible") end
    return date("!%Y-%m-%d %H:%M:%S", timestamp) .. " UTC"
end

function addon.itemName(id, link)
    if addon.public(link, "string") then
        local name = addon.text(link:match("|h%[(.-)%]|h"))
        if name then return name end
    end
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    return addon.text(addon.read(getInfo, id))
end

function addon.mapInfo(mapID)
    if addon.public(mapID, "number") and C_Map then
        return addon.read(C_Map.GetMapInfo, mapID)
    end
end

function addon.continent(mapID)
    -- Remonter la hiérarchie UI plutôt que deviner par le nom localisé.
    -- Walk up the UI map tree instead of guessing from localized names.
    local continentType = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
    for _ = 1, 12 do
        local info = addon.mapInfo(mapID)
        if not info then return end
        if info.mapType == continentType then return mapID, addon.text(info.name) end
        mapID = info.parentMapID
        if not addon.public(mapID, "number") or mapID <= 0 then return end
    end
end

-- -----------------------------------------------------------------------------
-- SavedVariables : validation et migration / validation and migration
-- -----------------------------------------------------------------------------
local function keepTable(owner, key)
    if type(owner[key]) ~= "table" then owner[key] = nil end
    return owner[key]
end

function addon.initDatabase()
    local data = type(ShadsunQuestExportCharacter) == "table" and ShadsunQuestExportCharacter or {}
    ShadsunQuestExportCharacter = data

    local selection = keepTable(data, "exportSelection")
    if selection then
        for key, value in pairs(selection) do
            if type(value) ~= "boolean" then selection[key] = nil end
        end
    end
    if type(data.minimapAngle) ~= "number" then data.minimapAngle = nil end

    local point = keepTable(data, "windowPoint")
    if point and (type(point[1]) ~= "string" or type(point[3]) ~= "number" or type(point[4]) ~= "number") then
        data.windowPoint = nil
    end

    local last = keepTable(data, "lastFlight")
    if last then
        if type(last.timestamp) ~= "number" then data.lastFlight = nil
        elseif type(last.destinations) ~= "table" then last.destinations = nil end
    end

    local cooking = keepTable(data, "cooking")
    if cooking and (type(cooking.recipes) ~= "table" or type(cooking.timestamp) ~= "number") then
        data.cooking = nil
    end

    local continents = keepTable(data, "flightContinents")
    if continents then
        for key, group in pairs(continents) do
            if type(group) ~= "table" or type(group.points) ~= "table" then
                continents[key] = nil
            else
                if type(group.name) ~= "string" then group.name = "Continent indéterminé" end
                if type(group.mapID) ~= "number" then group.mapID = nil end
                for pointKey, node in pairs(group.points) do
                    if type(node) ~= "table" or type(node.name) ~= "string" then group.points[pointKey] = nil end
                end
            end
        end
    end

    local turnIns = type(ShadsunQuestExportTurnIns) == "table" and ShadsunQuestExportTurnIns or {}
    for questID, timestamp in pairs(turnIns) do
        if type(questID) ~= "number" or type(timestamp) ~= "number" then turnIns[questID] = nil end
    end
    ShadsunQuestExportTurnIns = turnIns

    -- Guides personnels : identifiants stables, guide actif par clé (2.0).
    -- Migration additive et idempotente ; échec = données inchangées.
    if addon.Store then addon.Store.MigrateCharacter(data) end
    if addon.Store then addon.Store.Library() end

    data.schema = addon.SCHEMA
    return data
end

function addon.characterData()
    if type(ShadsunQuestExportCharacter) ~= "table" then return addon.initDatabase() end
    return ShadsunQuestExportCharacter
end

function addon.message(text)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffd8b46aShadsun Quest Export|r : " .. tostring(text))
    end
end

-- -----------------------------------------------------------------------------
-- Texte affichable par la police du jeu / text the game font can display
-- La police (FRIZQT) couvre l'alphabet latin et la ponctuation Windows-1252.
-- Les flèches, symboles mathématiques et emoji collés depuis une IA
-- s'affichent en carrés : on les remplace ou on les retire.
-- The game font covers Latin letters and Windows-1252 punctuation; arrows,
-- maths symbols and emoji pasted from an AI are replaced or removed.
-- -----------------------------------------------------------------------------
local glyphs = {
    ["→"] = "»", ["⇒"] = "»", ["➔"] = "»", ["➜"] = "»", ["⟶"] = "»", ["↦"] = "»",
    ["←"] = "«", ["⇐"] = "«", ["↔"] = "<>", ["⇄"] = "<>", ["↑"] = "^", ["↓"] = "v",
    ["≈"] = "~", ["≃"] = "~", ["≥"] = ">=", ["≤"] = "<=", ["≠"] = "!=", ["−"] = "-",
    ["✓"] = "[x]", ["✔"] = "[x]", ["✗"] = "[ ]", ["✘"] = "[ ]", ["★"] = "*", ["☆"] = "*",
    ["▶"] = ">", ["►"] = ">", ["◀"] = "<", ["●"] = "·", ["◦"] = "·", ["▪"] = "-", ["■"] = "-",
    ["\226\128\175"] = " ", ["\226\128\137"] = " ", ["\226\128\139"] = "",
}
-- Ponctuation Windows-1252 sur 3 octets (affichable) / 3-byte cp1252 punctuation
local allowed3 = {
    ["€"] = true, ["‚"] = true, ["„"] = true, ["…"] = true, ["†"] = true, ["‡"] = true, ["‰"] = true,
    ["‹"] = true, ["›"] = true, ["‘"] = true, ["’"] = true, ["“"] = true, ["”"] = true, ["•"] = true,
    ["–"] = true, ["—"] = true, ["™"] = true,
}

function addon.displayable(text)
    if type(text) ~= "string" then return text end
    text = text:gsub("[\240-\247][\128-\191][\128-\191][\128-\191]", "")       -- emoji (4 octets)
    text = text:gsub("[\224-\239][\128-\191][\128-\191]", function(char)        -- 3 octets
        if allowed3[char] then return char end
        return glyphs[char] or ""
    end)
    return (text:gsub("  +", " "))
end
