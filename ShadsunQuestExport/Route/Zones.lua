-- =============================================================================
-- Shadsun Quest Export — Route/Zones.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Le numéro de carte (UiMapID) est la clé ; le nom ne sert qu'à
--      l'affichage. Reconnaît un nom de zone en français ou en anglais
--      (table intégrée + noms fournis par le client), sans tenir compte des
--      accents, de la casse ni des apostrophes.
-- EN : The UiMapID is the key; names are for display only. Resolves a zone
--      name in French or English (built-in table + client names).
-- =============================================================================

local _, addon = ...
local Z = {}
addon.Zones = Z

local accents = {
    ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["á"] = "a", ["ç"] = "c", ["é"] = "e", ["è"] = "e", ["ê"] = "e",
    ["ë"] = "e", ["î"] = "i", ["ï"] = "i", ["í"] = "i", ["ô"] = "o", ["ö"] = "o", ["ó"] = "o", ["ù"] = "u",
    ["û"] = "u", ["ü"] = "u", ["ú"] = "u", ["ÿ"] = "y", ["ñ"] = "n", ["œ"] = "oe", ["æ"] = "ae",
    ["À"] = "a", ["Â"] = "a", ["Ç"] = "c", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Î"] = "i", ["Ô"] = "o",
    ["Û"] = "u", ["Œ"] = "oe",
}

-- « Hautes-terres d’Arathi » → « hautes terres d arathi »
function Z.Normalize(name)
    if type(name) ~= "string" then return "" end
    local text = name:gsub("[\195\197][\128-\191]", function(char) return accents[char] or char end)
    text = text:gsub("\226\128[\152\153]", "'"):lower()
    text = text:gsub("[%-'%.,]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
    return text
end

local index -- nom normalisé → UiMapID

local function add(name, mapID)
    local key = Z.Normalize(name)
    if key ~= "" and not index[key] then index[key] = mapID end
    -- Variante sans article initial : « Les Paluns » → « paluns ».
    local short = key:gsub("^les ", ""):gsub("^la ", ""):gsub("^le ", ""):gsub("^l ", ""):gsub("^the ", "")
    if short ~= key and short ~= "" and not index[short] then index[short] = mapID end
end

local function build()
    index = {}
    -- 1. Noms du client (langue du jeu, y compris les cartes propres à Forever).
    --    Client names (game language, including Forever-only maps).
    if C_Map and C_Map.GetMapInfo then
        for mapID = 1, 3000 do
            local info = addon.read(C_Map.GetMapInfo, mapID)
            if type(info) == "table" and addon.text(info.name) then add(info.name, mapID) end
        end
    end
    -- 2. Table intégrée anglais / français. / Built-in English / French table.
    for mapID, names in pairs(addon.ZoneNames or {}) do
        if names[1] then add(names[1], mapID) end
        if names[2] then add(names[2], mapID) end
    end
end

function Z.Resolve(name)
    if not index then build() end
    return index[Z.Normalize(name)]
end

-- Nom d'une carte dans la langue demandée ("fr" | "en"), sinon celui du client.
-- Map name in the requested language, otherwise the client's.
function Z.Name(mapID, language)
    local names = addon.ZoneNames and addon.ZoneNames[mapID]
    if names then
        if (language or addon.Lang()) == "en" and names[1] then return names[1] end
        if (language or addon.Lang()) == "fr" and names[2] then return names[2] end
    end
    local info = addon.mapInfo(mapID)
    return info and addon.text(info.name) or (names and (names[2] or names[1])) or nil
end

-- Deux noms désignent-ils la même carte ? / Do two names point to the same map?
function Z.Matches(name, mapID)
    local resolved = Z.Resolve(name)
    return resolved == nil or resolved == mapID
end

function Z.Reset() index = nil end
