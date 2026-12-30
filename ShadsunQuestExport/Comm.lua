-- =============================================================================
-- Shadsun Quest Export — Comm.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Messages de groupe avec de vrais liens de quêtes et d'objets.
--      - Les liens sont fabriqués dans le client (GetQuestLink, GetItemInfo) à
--        partir des jetons {{quest:ID}} et {{item:ID}} : jamais de lien brut
--        venu d'une IA. Lien impossible : nom en texte simple + avertissement.
--      - Trois messages : recrutement, une fois groupé, message au chef. Ceux
--        du guide sont prioritaires ; sinon ils sont composés à partir des
--        quêtes actives du donjon (déjà rendues exclues) et des objets visés.
--      - Le message est seulement placé dans la zone de saisie du chat : le
--        joueur le relit, le modifie et appuie lui-même sur Entrée. Aucun
--        envoi automatique. 255 caractères au plus par message, sans jamais
--        couper un lien.
-- EN : Group messages with real quest/item links built in the client from
--      {{quest:ID}} / {{item:ID}} tokens; only placed in the chat edit box,
--      never sent automatically; 255-character parts, links never cut.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Comm = {}
addon.Comm = Comm

Comm.MAX = 255

-- -----------------------------------------------------------------------------
-- Liens / links
-- -----------------------------------------------------------------------------
local function questTitle(id)
    local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and addon.read(C_QuestLog.GetTitleForQuestID, id)
    if type(title) == "string" and title ~= "" then return title end
    if addon.Questie and addon.Questie.Available and addon.Questie.Available() then
        local quest = addon.Questie.Quest(id)
        if quest and quest.name then return quest.name end
    end
end

-- Lien de quête natif, ou nom en texte simple. Renvoie texte, lien?, avertissement?
-- Native quest link, or plain name. Returns text, isLink, warning.
function Comm.QuestLink(id)
    id = tonumber(id)
    if not id then return "[?]", false, T("Identifiant de quête invalide.") end
    local link
    local getLink = rawget(_G, "GetQuestLink") or (C_QuestLog and C_QuestLog.GetQuestLink)
    if getLink then link = addon.read(getLink, id) end
    if type(link) == "string" and link:find("|Hquest:", 1, true) then return link, true end
    local name = questTitle(id)
    return "[" .. (name or T("Quête %d", id)) .. "]", false,
        T("Lien impossible pour la quête %d (souvent : pas dans ton journal) : nom en texte simple.", id)
end

function Comm.ItemLink(id)
    id = tonumber(id)
    if not id then return "[?]", false end
    local name, link = addon.read(rawget(_G, "GetItemInfo") or (C_Item and C_Item.GetItemInfo), id)
    if type(link) == "string" and link:find("|Hitem:", 1, true) then return link, true end
    name = name or (addon.itemName and addon.itemName(id))
    return "[" .. (name or T("Objet %d", id)) .. "]", false,
        T("Lien impossible pour l'objet %d (pas encore en mémoire du jeu) : nom en texte simple.", id)
end

-- Remplace les jetons {{quest:ID}} et {{item:ID}}. / Replaces tokens.
function Comm.Render(template)
    local warnings, seen = {}, {}
    local text = tostring(template or ""):gsub("|", "")
    text = text:gsub("{{%s*(%a+)%s*:%s*(%d+)%s*}}", function(kind, id)
        kind = kind:lower()
        local value, _, warning
        if kind == "quest" or kind == "quete" then value, _, warning = Comm.QuestLink(id)
        elseif kind == "item" or kind == "objet" then value, _, warning = Comm.ItemLink(id)
        else return "{{" .. kind .. ":" .. id .. "}}" end
        if warning and not seen[warning] then seen[warning] = true; warnings[#warnings + 1] = warning end
        return value
    end)
    return text, warnings
end

-- Texte lisible (liens → [Nom]) pour la copie. / Plain text for copying.
function Comm.Plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"))
end

-- Découpe en messages de 255 caractères sans couper un lien.
-- Splits into 255-character messages without cutting a link.
function Comm.Split(text, max)
    max = max or Comm.MAX
    local tokens = {}
    local position = 1
    while position <= #text do
        local s, e = text:find("|c%x%x%x%x%x%x%x%x|H.-|h.-|h|r", position)
        if not s then s, e = text:find("|H.-|h.-|h", position) end
        local chunk = s and text:sub(position, s - 1) or text:sub(position)
        for word in chunk:gmatch("%S+%s*") do tokens[#tokens + 1] = word end
        if chunk:match("^%s+") and #tokens > 0 then tokens[#tokens] = tokens[#tokens] end
        if not s then break end
        local trailing = text:sub(e + 1):match("^%s*") or ""
        tokens[#tokens + 1] = text:sub(s, e) .. trailing
        position = e + 1 + #trailing
    end
    local parts, current = {}, ""
    for _, token in ipairs(tokens) do
        if #current + #token > max and current ~= "" then
            parts[#parts + 1] = current:match("^(.-)%s*$")
            current = ""
        end
        current = current .. token
    end
    if current:match("%S") then parts[#parts + 1] = current:match("^(.-)%s*$") end
    return parts
end

-- -----------------------------------------------------------------------------
-- Messages composés / composed messages
-- -----------------------------------------------------------------------------
local function joinList(list)
    if #list == 0 then return "" end
    if #list == 1 then return list[1] end
    return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

-- Contexte : quêtes actives (non rendues) et objets visés de l'étape et du donjon.
-- Context: active (not turned in) quests and wanted items of the step and dungeon.
function Comm.Context(step, route)
    local logic = addon.RouteLogic
    local quests, optional, items, bosses, npcs, tiers = {}, {}, {}, {}, {}, {}
    local seenQuest, seenItem, seenBoss, seenNpc = {}, {}, {}, {}
    local function addQuest(id, isOptional)
        if not id or seenQuest[id] then return end
        local completed, inLog = logic.QuestState(id)
        if completed or not inLog then return end
        seenQuest[id] = true
        if isOptional then optional[#optional + 1] = id else quests[#quests + 1] = id end
    end
    local function addItem(id, tier)
        if not id or seenItem[id] then return end
        seenItem[id] = true
        local owned = logic.Owned(id)
        if owned and owned > 0 then return end
        items[#items + 1] = id
        if tier then tiers[tier] = true end
    end
    local function addName(list, seen, name)
        if name and name ~= "" and not seen[name] then seen[name] = true; list[#list + 1] = name end
    end
    local dungeon = addon.Dungeon and addon.Dungeon.Current and addon.Dungeon.Current()
    if dungeon then
        for _, o in ipairs(dungeon.objectives or {}) do
            if not o.ignored then
                addQuest(o.quest, o.optional)
                if o.item then addItem(o.item, o.tier) end
                addName(bosses, seenBoss, o.boss)
                if o.npc and o.quest and seenQuest[o.quest] then addName(npcs, seenNpc, o.npc) end
            end
        end
    end
    if step then
        for _, id in ipairs(logic.QuestList(step) or {}) do addQuest(id, step.optional) end
        for _, item in ipairs(step.items or {}) do addItem(item.id) end
        for _, name in ipairs(step.bosses or {}) do addName(bosses, seenBoss, name) end
    end
    local tierList = {}
    for tier in pairs(tiers) do tierList[#tierList + 1] = tier end
    table.sort(tierList)
    return {dungeon = dungeon, quests = quests, optional = optional, items = items, bosses = bosses, npcs = npcs, tiers = tierList}
end

local function tokens(ids, kind)
    local list = {}
    for _, id in ipairs(ids) do list[#list + 1] = "{{" .. kind .. ":" .. id .. "}}" end
    return list
end

-- Modèle anglais (jamais « Hi ») ; le guide peut fournir le sien.
-- English template (never "Hi"); the guide may provide its own.
function Comm.Template(kind, step, route)
    local custom = (step and step.messages and step.messages[kind]) or (route and route.messages and route.messages[kind])
    if custom then return custom, true end
    local c = Comm.Context(step, route)
    local place = c.dungeon and (c.dungeon.name or c.dungeon.key) or (step and step.zoneName) or nil
    local questTokens = tokens(c.quests, "quest")
    local optionalTokens = tokens(c.optional, "quest")
    local itemTokens = tokens(c.items, "item")
    local tierText = #c.tiers > 0 and (" for my " .. table.concat(c.tiers, "/")) or ""
    if kind == "recruit" then
        local parts = {"LFG " .. (place or "dungeon")}
        if #questTokens > 0 then parts[#parts + 1] = "for " .. joinList(questTokens) end
        if #c.bosses > 0 then parts[#parts + 1] = "+ " .. joinList(c.bosses) end
        return table.concat(parts, " ") .. tierText .. ", DPS/tank ready"
    elseif kind == "grouped" then
        local asks = {}
        if #questTokens > 0 then asks[#asks + 1] = "do " .. joinList(questTokens) end
        if #c.npcs > 0 then asks[#asks + 1] = "stop at " .. joinList(c.npcs) end
        if #c.bosses > 0 then asks[#asks + 1] = "kill " .. joinList(c.bosses) end
        if #asks == 0 then asks[1] = "do " .. (place or "this run") end
        local text = "Can we please " .. joinList(asks) .. tierText .. "?"
        if #optionalTokens > 0 then text = text .. " Optional if time: " .. joinList(optionalTokens) .. "." end
        if #itemTokens > 0 and tierText == "" then text = text .. " Looking for " .. joinList(itemTokens) .. "." end
        return text
    else
        local text = "Room for one more in " .. (place or "your group") .. "?"
        if #questTokens > 0 then text = text .. " I have " .. joinList(questTokens) .. "." end
        return text
    end
end

function Comm.Build(kind, step, route)
    local template, custom = Comm.Template(kind, step, route)
    local text, warnings = Comm.Render(template)
    return {text = text, warnings = warnings, parts = Comm.Split(text), custom = custom, template = template}
end

-- -----------------------------------------------------------------------------
-- Canaux et insertion dans le chat / channels and chat insertion
-- -----------------------------------------------------------------------------
local LFG_NAMES = {"lookingforgroup", "recherchedegroupe", "recherchegroupe", "lfg", "lookingforgroupe"}

function Comm.LFGChannel()
    local list = {addon.read(GetChannelList)}
    for index = 1, #list, 3 do
        local number, name = list[index], list[index + 1]
        if type(number) == "number" and type(name) == "string" then
            local key = addon.Import.Normalize(name):gsub("[%s%-_]", "")
            for _, wanted in ipairs(LFG_NAMES) do
                if key:find(wanted, 1, true) then return number, name end
            end
        end
    end
end

-- Chef du groupe (pour le message privé). / Group leader (for the whisper).
function Comm.LeaderName()
    if IsInGroup and addon.read(IsInGroup) then
        local prefix, count = "party", (GetNumSubgroupMembers and addon.read(GetNumSubgroupMembers)) or 4
        if IsInRaid and addon.read(IsInRaid) then prefix, count = "raid", 40 end
        for index = 1, count do
            local unit = prefix .. index
            if UnitIsGroupLeader and addon.read(UnitIsGroupLeader, unit) then return addon.read(UnitName, unit) end
        end
    end
    local target = UnitExists and addon.read(UnitExists, "target") and addon.read(UnitIsPlayer, "target") and addon.read(UnitName, "target")
    return target or nil
end

Comm.CHANNELS = {
    {"none", "Zone de saisie seulement"}, {"party", "Groupe"}, {"raid", "Raid"},
    {"whisper", "Chuchoter (chef ou cible)"}, {"lfg", "Recherche de groupe"},
}

-- Prépare la zone de saisie du chat ; le joueur appuie lui-même sur Entrée.
-- Fills the chat edit box; the player presses Enter themselves.
function Comm.Insert(text, channel)
    local prefix = ""
    if channel == "party" then prefix = "/p "
    elseif channel == "raid" then prefix = "/raid "
    elseif channel == "whisper" then
        local name = Comm.LeaderName()
        if not name then return false, T("Aucun chef de groupe ni joueur ciblé pour le message privé.") end
        prefix = "/w " .. name .. " "
    elseif channel == "lfg" then
        local number = Comm.LFGChannel()
        if not number then return false, T("Canal Recherche de groupe introuvable : rejoins-le (/join LookingForGroup) ou choisis un autre canal.") end
        prefix = "/" .. number .. " "
    end
    local util = rawget(_G, "ChatFrameUtil")
    local ok
    if type(util) == "table" and type(util.OpenChat) == "function" then
        ok = pcall(util.OpenChat, prefix .. text)
    elseif type(rawget(_G, "ChatFrame_OpenChat")) == "function" then
        ok = pcall(ChatFrame_OpenChat, prefix .. text)
    end
    if not ok then return false, T("Impossible d'ouvrir le chat : utilise « Copier le texte ».") end
    return true, T("Message placé dans le chat : relis-le, puis appuie sur Entrée pour l'envoyer.")
end
