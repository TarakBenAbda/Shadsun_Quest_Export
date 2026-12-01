-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Texts.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Textes des packs par clé stable et par langue. Ordre de repli :
--      traduction ajoutée après l'import → texte du pack dans la langue
--      d'affichage → enGB/enUS (l'un pour l'autre) → langue source → toute
--      langue disponible. Le repli est signalé. Les noms utilisés pour le
--      ciblage suivent la langue du CLIENT (pas la langue d'affichage).
--      Nettoyage d'affichage : liens cliquables |H…|h et codes |K retirés,
--      couleurs conservées, glyphes hors police remplacés.
-- EN : Pack texts by stable key and locale with a visible fallback chain;
--      targeting names follow the client locale; display sanitising.
-- =============================================================================

local _, addon = ...
local Texts = {}
addon.Texts = Texts

function Texts.DisplayLocale()
    return addon.Lang() == "fr" and "frFR" or "enUS"
end

function Texts.ClientLocale()
    local ok, locale = pcall(GetLocale)
    return ok and type(locale) == "string" and locale or "enUS"
end

-- Chaîne de langues à essayer. / Locales to try, in order.
function Texts.Chain(locale, sourceLocale)
    local chain, seen = {}, {}
    local function add(value) if value and not seen[value] then seen[value] = true; chain[#chain + 1] = value end end
    add(locale)
    if locale == "enGB" then add("enUS") elseif locale == "enUS" then add("enGB") end
    add(sourceLocale)
    return chain
end

-- Retire les liens cliquables et séquences d'échappement non affichables.
-- Strips clickable links and non-display escape sequences.
function Texts.Sanitize(text)
    if type(text) ~= "string" then return text end
    text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|K.-|k", ""):gsub("|A.-|a", "")
    return addon.displayable(text)
end

-- overlay : traductions ajoutées (locale → clé → texte), facultatif.
-- Renvoie texte, locale utilisée, vrai si repli.
function Texts.Resolve(pack, key, locale, overlay)
    if type(key) ~= "string" or type(pack) ~= "table" then return nil end
    locale = locale or Texts.DisplayLocale()
    local texts = type(pack.texts) == "table" and pack.texts or {}
    for index, candidate in ipairs(Texts.Chain(locale, pack.sourceLocale)) do
        local extra = overlay and overlay[candidate]
        local value = (type(extra) == "table" and extra[key]) or (type(texts[candidate]) == "table" and texts[candidate][key])
        if type(value) == "string" then return value, candidate, index > 1 end
    end
    for candidate, map in pairs(texts) do
        if type(map) == "table" and type(map[key]) == "string" then return map[key], candidate, true end
    end
    return nil
end

-- Nom d'un PNJ pour le ciblage : langue du client d'abord.
-- NPC name for targeting: client locale first.
function Texts.NpcName(pack, npc, overlay)
    if type(npc) ~= "table" then return nil end
    local client = Texts.ClientLocale()
    if type(npc.names) == "table" then
        for _, candidate in ipairs(Texts.Chain(client, pack and pack.sourceLocale)) do
            if type(npc.names[candidate]) == "string" then return npc.names[candidate], candidate ~= client end
        end
    end
    if npc.nameKey then
        local value, used = Texts.Resolve(pack, npc.nameKey, client, overlay)
        if value then return value, used ~= client end
    end
    if type(npc.npcId) == "number" and addon.Questie and addon.Questie.NpcName then
        local name = addon.Questie.NpcName(npc.npcId)
        if name then return name, false end
    end
    return nil
end
