-- =============================================================================
-- Shadsun Quest Export — Route/Parser.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Lecture et écriture du format d'itinéraire v1, en français ou en
--      anglais. On peut coller toute la réponse d'une IA : seul le bloc entre
--      « #SQE-ITINERAIRE v1 » (ou « #SQE-ROUTE v1 ») et « #FIN » (ou « #END »)
--      est lu. Sans bloc, les lignes « /way » sont reprises une par une.
--      Ligne d'étape : n | action | zone #carte | x y | champ:valeur … | texte
-- EN : Reads and writes the v1 route format, in French or English.
-- =============================================================================

local _, addon = ...
local R = {}
addon.Route = R
local T = addon.T

-- Actions : clé interne → mots acceptés (FR / EN, sans accents ni casse).
-- Actions: internal key → accepted words (FR / EN).
local actionWords = {
    go = {"aller", "va", "aller a", "go", "goto", "go to", "move", "travel", "deplacement"},
    talk = {"parler", "voir", "talk", "speak", "interact"},
    kill = {"tuer", "vaincre", "kill", "defeat", "slay"},
    loot = {"ramasser", "recolter", "collecter", "fouiller", "loot", "collect", "gather", "pick up"},
    use = {"utiliser", "use"},
    accept = {"accepter", "prendre la quete", "accept", "pick up quest"},
    turnin = {"rendre", "livrer", "remettre", "turnin", "turn in", "hand in", "deliver"},
    fly = {"vol", "voler", "prendre le vol", "fly", "flight", "take flight"},
    boat = {"bateau", "navire", "zeppelin", "tram", "boat", "ship"},
    hearth = {"foyer", "pierre de foyer", "hearth", "hearthstone"},
    train = {"entrainer", "apprendre", "maitre", "train", "learn", "trainer"},
    shop = {"acheter", "vendre", "marchand", "reparer", "buy", "sell", "vendor", "repair"},
    note = {"note", "info", "autre", "remarque", "other"},
}
local actionByWord = {}
for key, words in pairs(actionWords) do
    for _, word in ipairs(words) do actionByWord[word] = key end
end

-- Libellés affichés / displayed labels (français de référence).
R.actionLabels = {
    go = "aller", talk = "parler", kill = "tuer", loot = "ramasser", use = "utiliser", accept = "accepter",
    turnin = "rendre", fly = "vol", boat = "bateau", hearth = "foyer", train = "entraîner", shop = "marchand",
    note = "note",
}
local actionEnglish = {
    go = "go", talk = "talk", kill = "kill", loot = "loot", use = "use", accept = "accept", turnin = "turnin",
    fly = "fly", boat = "boat", hearth = "hearth", train = "train", shop = "vendor", note = "note",
}

local fieldKeys = {
    niv = "level", niveau = "level", lvl = "level", level = "level",
    quete = "quest", quest = "quest", q = "quest",
    source = "source", src = "source",
    etat = "state", state = "state", status = "state",
    cible = "target", target = "target", pnj = "target", npc = "target", mob = "target",
    desc = "details", description = "details", details = "details", detail = "details",
}
local sourceWords = {
    questie = "questie", export = "export", jeu = "export", game = "export",
    web = "web", wowhead = "web", site = "web",
    estime = "estimate", estimee = "estimate", estimate = "estimate", estimated = "estimate", guess = "estimate",
}
local stateWords = {
    fait = "done", faite = "done", done = "done", termine = "done", terminee = "done",
    ["en cours"] = "current", current = "current", actuelle = "current",
    ["a faire"] = "todo", todo = "todo",
}

local function trim(text) return (text or ""):match("^%s*(.-)%s*$") end
local function norm(text) return addon.Zones.Normalize(text) end

local function issue(step, level, key, ...)
    step.issues[#step.issues + 1] = {level = level, key = key, args = {...}}
    if level == "error" then step.hasError = true end
end

-- « 42.5 65.1 », « 42,5 65,1 », « 42.5, 65.1 », « (42.5 ; 65.1) »
function R.ParseCoords(text)
    text = trim(text):gsub("^%(", ""):gsub("%)$", "")
    if text == "" then return nil end
    local a, b, c, d = text:match("^(%d+),(%d+)%s+(%d+),(%d+)$")
    local x, y
    if a then
        x, y = tonumber(a .. "." .. b), tonumber(c .. "." .. d)
    else
        local cleaned = text:gsub("[,;]", " ")
        local first, second = cleaned:match("^(%d+%.?%d*)%s+(%d+%.?%d*)$")
        x, y = tonumber(first), tonumber(second)
    end
    if not x or not y then return nil, "unreadable" end
    if x < 0 or x > 100 or y < 0 or y > 100 then return nil, "range" end
    return x, y
end

-- « Rives Claires #2548 », « #2548 », « Riverglades »
local function parseZone(step, text)
    text = trim(text)
    if text == "" then return end
    local name, id = text:match("^(.-)%s*#(%d+)$")
    if id then
        step.mapID = tonumber(id)
        name = trim(name)
        if name ~= "" then
            step.zoneName = name
            if not addon.Zones.Matches(name, step.mapID) then
                issue(step, "warning", "Le nom « %s » ne correspond pas à la carte #%d : le numéro est utilisé.", name, step.mapID)
            end
        end
    else
        step.zoneName = text
        step.mapID = addon.Zones.Resolve(text)
        if not step.mapID then issue(step, "warning", "Zone inconnue : %s", text) end
    end
end

local function parseField(step, field, description)
    local key, value = field:match("^([%a\195\128-\195\191]+)%s*:%s*(.-)$")
    local internal = key and fieldKeys[norm(key)]
    if not internal then
        if field ~= "" then description[#description + 1] = field end
        return
    end
    if internal == "level" then
        step.level = value:gsub("%s", "")
    elseif internal == "quest" then
        step.quest = tonumber(value:match("%d+"))
    elseif internal == "source" then
        step.source = sourceWords[norm(value)] or norm(value)
    elseif internal == "state" then
        step.state = stateWords[norm(value)]
    elseif internal == "target" then
        step.target = addon.text(value)
    elseif internal == "details" then
        -- Plusieurs « desc: » s'ajoutent. / Several "desc:" fields are joined.
        local text = addon.text(value)
        if text then step.details = step.details and (step.details .. " " .. text) or text end
    end
end

local function parseStepLine(line, number)
    local fields = {}
    for field in (line .. "|"):gmatch("(.-)|") do fields[#fields + 1] = trim(field) end
    local step = {issues = {}}
    local index = 1
    if fields[1] and fields[1]:match("^%d+%.?$") then
        step.number = tonumber(fields[1]:match("%d+"))
        index = 2
    end
    step.number = step.number or number

    local actionText = fields[index] or ""
    step.action = actionByWord[norm(actionText)]
    if not step.action then
        step.action = "go"
        if actionText ~= "" then
            issue(step, "warning", "Action inconnue « %s » : traitée comme « aller ».", actionText)
        end
    end
    parseZone(step, fields[index + 1] or "")

    local coordText = fields[index + 2] or ""
    local description = {}
    local x, y = R.ParseCoords(coordText)
    if x then
        step.x, step.y = x, y
    elseif coordText ~= "" then
        local _, reason = R.ParseCoords(coordText)
        if reason == "range" then
            issue(step, "error", "Coordonnées hors de la carte : %s", coordText)
        elseif coordText:match("^[%d%s%.,;%(%)]+$") then
            issue(step, "error", "Coordonnées illisibles : %s", coordText)
        else
            -- Pas une coordonnée : champ libre. / Not a coordinate: free field.
            parseField(step, coordText, description)
        end
    end
    for position = index + 3, #fields do parseField(step, fields[position], description) end
    step.text = table.concat(description, " — ")

    if step.x and not step.mapID then
        issue(step, "error", "Coordonnées sans carte connue : l'étape sera affichée sans repère.")
        step.x, step.y = nil, nil
    end
    if step.source == "web" or step.source == "estimate" then
        issue(step, "info", "Coordonnée à vérifier (source : %s).", step.source == "web" and "web" or T("estimée"))
    end
    return step
end

-- « /way #2548 55.0 72.8 Benjy » ou « /way Rives Claires 55 72.8 Benjy »
local function parseWayLine(line, number)
    local rest = line:match("^/way%s+(.+)$")
    if not rest then return end
    local step = {issues = {}, number = number, action = "go"}
    local id, after = rest:match("^#(%d+)%s+(.+)$")
    local zone
    if id then
        step.mapID = tonumber(id)
    else
        zone, after = rest:match("^(.-)%s+(%d+[%.,]?%d*[%s,]+%d+[%.,]?%d*.*)$")
        if zone and trim(zone) ~= "" then parseZone(step, zone) end
        after = after or rest
    end
    local a, b, text = (after or ""):match("^(%d+[%.,]?%d*)[%s,]+(%d+[%.,]?%d*)%s*(.*)$")
    if a then
        step.x, step.y = tonumber((a:gsub(",", "."))), tonumber((b:gsub(",", ".")))
    end
    step.text = trim(text)
    if not step.x then issue(step, "error", "Coordonnées illisibles : %s", rest) end
    if step.x and not step.mapID then
        -- Sans zone : carte actuelle du joueur. / No zone: player's current map.
        step.mapID = C_Map and addon.read(C_Map.GetBestMapForUnit, "player")
        if not step.mapID then issue(step, "error", "Coordonnées sans carte connue : l'étape sera affichée sans repère.") end
    end
    return step
end

-- Une seule ligne d'étape (modification dans l'onglet Itinéraire).
-- A single step line (editing in the Route tab).
function R.ParseStep(line, number)
    line = addon.displayable((line or ""):gsub("||", "|"))
    if not line:find("|", 1, true) then return nil end
    return parseStepLine(addon.Zones.Normalize(line) ~= "" and line or "", number or 1)
end

-- Une étape seule, écrite au format v1. / One step written in v1 format.
function R.StepToText(step, index)
    local text = R.ToText({steps = {step}}, false)
    local line = text:match("\n(.-)\n")
    return line and line:gsub("^1 |", tostring(index or 1) .. " |") or ""
end

function R.Parse(text)
    local route = {version = 1, steps = {}, ignored = 0}
    if type(text) ~= "string" then return route end
    -- Une zone de saisie de WoW double le caractère « | » (« || ») : on le
    -- rétablit avant de découper. Symboles absents de la police remplacés.
    -- WoW edit boxes escape « | » as « || »: restore it before splitting.
    text = addon.displayable(text:gsub("||", "|"))
    local lines = {}
    for line in (text:gsub("\r", "") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end

    local inBlock, found = false, false
    for _, raw in ipairs(lines) do
        local line = trim(raw):gsub("^[-%*]%s+", "")
        local lower = norm(line)
        if line:match("^#%s*[Ss][Qq][Ee]") then
            inBlock, found = true, true
            route.steps = {}
        elseif inBlock and (lower == "fin" or lower == "end") and line:match("^#") then
            inBlock = false
        elseif inBlock then
            local key, value = line:match("^(%a+)%s*:%s*(.+)$")
            if key and (norm(key) == "titre" or norm(key) == "title") and not line:find("|", 1, true) then
                route.title = trim(value)
            elseif line:find("|", 1, true) then
                route.steps[#route.steps + 1] = parseStepLine(line, #route.steps + 1)
            elseif line ~= "" and not line:match("^```") then
                route.ignored = route.ignored + 1
            end
        end
    end

    if not found then
        -- Repli : liste de commandes /way. / Fallback: /way command list.
        for _, raw in ipairs(lines) do
            local step = parseWayLine(trim(raw), #route.steps + 1)
            if step then route.steps[#route.steps + 1] = step end
        end
        route.fromWay = #route.steps > 0
    end
    for index, step in ipairs(route.steps) do step.number = index end
    return route
end

-- Complète ou contrôle les positions avec QuestieDB.
-- Fills or checks positions with QuestieDB.
local function questiePoint(step)
    if not step.quest or not addon.Questie.Available() then return end
    local quest = addon.Questie.Quest(step.quest)
    if not quest then return end
    if step.action == "accept" or step.action == "talk" then return quest.giver end
    if step.action == "turnin" then return quest.ender end
    if step.action == "kill" or step.action == "loot" or step.action == "use" then return quest.objectives[1] end
end

-- Titre de secours quand l'IA n'en donne pas : zone principale et niveaux.
-- Fallback title when the AI gives none: main zone and level range.
function R.DefaultTitle(route)
    local counts, best, bestCount, low, high = {}, nil, 0, nil, nil
    for _, step in ipairs(route.steps or {}) do
        local name = (step.mapID and addon.Zones.Name(step.mapID)) or step.zoneName
        if name and name ~= "" then
            counts[name] = (counts[name] or 0) + 1
            if counts[name] > bestCount then best, bestCount = name, counts[name] end
        end
        for value in tostring(step.level or ""):gmatch("%d+") do
            value = tonumber(value)
            low = (not low or value < low) and value or low
            high = (not high or value > high) and value or high
        end
    end
    if not best then return nil end
    if low then
        local levels = low == high and tostring(low) or (low .. "-" .. high)
        return T("%s (niv. %s)", best, levels)
    end
    return best
end

function R.Enrich(route)
    for _, step in ipairs(route.steps) do
        local point = questiePoint(step)
        if point then
            if not step.x then
                step.mapID, step.x, step.y, step.source = point.mapID, point.x, point.y, "questie"
                issue(step, "info", "Position complétée par QuestieDB.")
            elseif step.source ~= "questie" and step.source ~= "export" and step.mapID == point.mapID then
                local distance = math.sqrt((step.x - point.x) ^ 2 + (step.y - point.y) ^ 2)
                if distance > 8 then
                    issue(step, "warning", "QuestieDB indique %s %s pour cette étape.",
                        ("%.1f"):format(point.x), ("%.1f"):format(point.y))
                end
            end
        end
    end
    if not route.title or route.title == "" then
        route.title = R.DefaultTitle(route)
        route.titleGuessed = route.title ~= nil
    end
    return route
end

function R.CountIssues(route)
    local errors, warnings = 0, 0
    for _, step in ipairs(route.steps or {}) do
        for _, item in ipairs(step.issues or {}) do
            if item.level == "error" then errors = errors + 1 elseif item.level == "warning" then warnings = warnings + 1 end
        end
    end
    return errors, warnings
end

function R.ActionLabel(action)
    return T(R.actionLabels[action] or "aller")
end

-- Écriture au format v1, dans la langue de l'add-on. / Writes the v1 format.
function R.ToText(route, withState)
    local english = addon.Lang() == "en"
    local lines = {english and "#SQE-ROUTE v1" or "#SQE-ITINERAIRE v1"}
    if route.title then lines[#lines + 1] = (english and "title: " or "titre: ") .. route.title end
    for index, step in ipairs(route.steps or {}) do
        local zone = ""
        if step.mapID then
            zone = (addon.Zones.Name(step.mapID) or step.zoneName or "") .. " #" .. step.mapID
        elseif step.zoneName then
            zone = step.zoneName
        end
        local fields = {
            tostring(index),
            english and actionEnglish[step.action] or R.actionLabels[step.action] or "aller",
            zone,
            step.x and ("%.1f %.1f"):format(step.x, step.y) or "",
        }
        if step.level then fields[#fields + 1] = (english and "lvl:" or "niv:") .. step.level end
        if step.text and step.text ~= "" then fields[#fields + 1] = step.text end
        if step.quest then fields[#fields + 1] = (english and "quest:" or "quete:") .. step.quest end
        if step.target then fields[#fields + 1] = (english and "target:" or "cible:") .. step.target end
        if step.source then fields[#fields + 1] = "source:" .. step.source end
        if step.details and step.details ~= "" then fields[#fields + 1] = "desc:" .. step.details:gsub("|", "/") end
        if withState then
            local state = index < (route.current or 1) and (english and "done" or "fait")
                or index == (route.current or 1) and (english and "current" or "en cours")
                or (english and "todo" or "a faire")
            fields[#fields + 1] = (english and "state:" or "etat:") .. state
        end
        lines[#lines + 1] = table.concat(fields, " | ")
    end
    lines[#lines + 1] = english and "#END" or "#FIN"
    return table.concat(lines, "\n")
end
