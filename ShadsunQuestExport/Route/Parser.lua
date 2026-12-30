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
    -- 3.0 (#SQE-ROUTE v2, aussi accepté en v1) / 3.0 fields
    quetes = "quests", quests = "quests",
    boss = "boss", bosses = "boss",
    objets = "items", objet = "items", items = "items", item = "items",
    obj = "objective", objectif = "objective", objective = "objective",
    attention = "warning", avertissement = "warning", warn = "warning", warning = "warning",
    recrutement = "recruit", recruit = "recruit", lfg = "recruit",
    groupe = "grouped", grouped = "grouped",
    mp = "whisper", chuchoter = "whisper", whisper = "whisper",
    si = "condition", ["if"] = "condition", condition = "condition",
    branche = "branch", branch = "branch",
    dispo = "availability", availability = "availability", avail = "availability",
    confiance = "confidence", conf = "confidence", confidence = "confidence",
    donjon = "dungeon", dungeon = "dungeon",
}
-- Champs sans valeur / value-less flags
local flagWords = {
    opt = "optional", facultatif = "optional", facultative = "optional", optional = "optional",
    verif = "verify", verifier = "verify", verify = "verify", manuel = "verify", manual = "verify",
}
R.fieldKeys = fieldKeys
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

local function addList(step, key, value)
    step[key] = step[key] or {}
    step[key][#step[key] + 1] = value
end

local function parseField(step, field, description)
    local flag = flagWords[norm(field)]
    if flag == "optional" then step.optional = true; return end
    if flag == "verify" then step.verify = true; return end
    local key, value = field:match("^([%a\195\128-\195\191]+)%s*:%s*(.-)$")
    local internal = key and fieldKeys[norm(key)]
    if not internal then
        if key and step.v2 and not field:find("{{", 1, true) and not field:match("^%a+:%d") then
            issue(step, "warning", "Champ inconnu « %s » : gardé dans le texte.", key)
        end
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
    elseif internal == "quests" then
        for id in value:gmatch("[^,;%s]+") do
            local number = tonumber(id)
            if number and number > 0 and number == math.floor(number) then
                addList(step, "quests", number)
            else
                issue(step, "error", "Identifiant de quête incorrect : %s", id)
            end
        end
        if step.quests and not step.quest then step.quest = step.quests[1] end
    elseif internal == "boss" then
        for name in (value .. ","):gmatch("(.-),") do
            name = addon.text(name)
            if name then addList(step, "bosses", name) end
        end
    elseif internal == "items" then
        for entry in value:gmatch("[^,;]+") do
            local id, count = entry:match("^%s*(%d+)%s*[x×:]?%s*(%d*)%s*$")
            if id then
                addList(step, "items", {id = tonumber(id), count = tonumber(count) or 1})
            else
                issue(step, "error", "Identifiant d'objet incorrect : %s", trim(entry))
            end
        end
    elseif internal == "objective" or internal == "warning" then
        local text = addon.text(value)
        if text then addList(step, internal == "objective" and "objectives" or "warnings", text) end
    elseif internal == "recruit" or internal == "grouped" or internal == "whisper" then
        step.messages = step.messages or {}
        step.messages[internal] = addon.text(value)
    elseif internal == "condition" then
        local condition, err = R.ParseCondition(value)
        if condition then step.condition = condition; step.conditionText = trim(value)
        else issue(step, "error", "Condition impossible à lire : %s (%s)", value, err or "?") end
    elseif internal == "branch" then
        step.branch = addon.text(value)
    elseif internal == "availability" then
        local word = norm(value)
        if word == "nonconfirmee" or word == "non confirmee" or word == "unconfirmed" or word == "inconnue" then
            step.availability = "unconfirmed"
        elseif word == "confirmee" or word == "confirmed" then
            step.availability = "confirmed"
        else
            issue(step, "warning", "Disponibilité inconnue « %s » (attendu : unconfirmed ou confirmed).", value)
        end
    elseif internal == "confidence" then
        local word = norm(value)
        local map = {haute = "high", high = "high", moyenne = "medium", medium = "medium", basse = "low", faible = "low", low = "low"}
        step.confidence = map[word]
        if not step.confidence then issue(step, "warning", "Niveau de confiance inconnu « %s » (high, medium, low).", value) end
    elseif internal == "dungeon" then
        step.dungeon = addon.text(value)
    end
end

-- Conditions : termes séparés par « & », chacun peut commencer par « ! ».
-- quest:ID (dans le journal ou rendue), active:ID, ready:ID, done:ID,
-- level>=N, level<=N, class:PALADIN, race:Human, faction:Alliance,
-- item:ID[:N], zone:#mapID. / Conditions: "&"-separated terms, "!" negates.
local conditionKinds = {quest = true, active = true, ready = true, done = true, class = true, race = true,
    faction = true, item = true, zone = true, noquest = true, noitem = true}
function R.ParseCondition(text)
    local terms = {}
    for raw in ((text or "") .. "&"):gmatch("(.-)&") do
        local term = trim(raw)
        if term ~= "" then
            local negate = false
            if term:sub(1, 1) == "!" then negate, term = true, trim(term:sub(2)) end
            local op, number = term:match("^[Nn][Ii][Vv]%s*([<>]=?)%s*(%d+)$")
            if not op then op, number = term:match("^[Ll][Ee]?[Vv][Ee]?[Ll]%s*([<>]=?)%s*(%d+)$") end
            if op then
                terms[#terms + 1] = {kind = "level", op = op, value = tonumber(number), negate = negate}
            else
                local kind, value = term:match("^(%a+)%s*:%s*(.-)$")
                kind = kind and kind:lower()
                if not kind or not conditionKinds[kind] or value == "" then return nil, term end
                if kind == "noquest" then kind, negate = "quest", not negate end
                if kind == "noitem" then kind, negate = "item", not negate end
                local entry = {kind = kind, negate = negate}
                if kind == "quest" or kind == "active" or kind == "ready" or kind == "done" then
                    entry.id = tonumber(value)
                    if not entry.id then return nil, term end
                elseif kind == "item" then
                    local id, count = value:match("^(%d+)%s*:?%s*(%d*)$")
                    if not id then return nil, term end
                    entry.id, entry.count = tonumber(id), tonumber(count) or 1
                elseif kind == "zone" then
                    entry.id = tonumber(value:match("%d+"))
                    if not entry.id then return nil, term end
                else
                    entry.value = value:upper():gsub("%s", "")
                end
                terms[#terms + 1] = entry
            end
        end
    end
    if #terms == 0 then return nil, "vide" end
    return terms
end

local function parseStepLine(line, number, v2)
    local fields = {}
    for field in (line .. "|"):gmatch("(.-)|") do fields[#fields + 1] = trim(field) end
    local step = {issues = {}, v2 = v2 or nil}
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
    step.v2 = nil
    return step
end

-- Directives de guide (v2) : @donjon, @objectif, @equipement, @message.
-- Guide directives (v2): @dungeon, @objective, @gear, @message.
local directiveWords = {
    donjon = "dungeon", dungeon = "dungeon",
    objectif = "objective", objective = "objective",
    equipement = "gear", gear = "gear", stuff = "gear",
    message = "message", msg = "message",
}
local function directiveFields(rest)
    local fields = {}
    for field in (rest .. "|"):gmatch("(.-)|") do fields[#fields + 1] = trim(field) end
    return fields
end

local function keyValues(fields, from)
    local values, free = {}, {}
    for index = from, #fields do
        local field = fields[index]
        local key, value = field:match("^([%a\195\128-\195\191]+)%s*:%s*(.-)$")
        local flag = flagWords[norm(field)]
        if flag then values[flag] = true
        elseif key then values[norm(key)] = trim(value)
        elseif field ~= "" then free[#free + 1] = field end
    end
    return values, free
end

local function parseDirective(route, line)
    local word, rest = line:match("^@(%a+)%s*:?%s*(.*)$")
    local kind = word and directiveWords[norm(word)]
    route.issues = route.issues or {}
    local function problem(level, key, ...)
        route.issues[#route.issues + 1] = {level = level, key = key, args = {...}}
    end
    if not kind then problem("warning", "Directive inconnue : %s", line); return end
    local fields = directiveFields(rest)
    if kind == "dungeon" then
        local key = fields[1]
        if not key or key == "" then problem("error", "@donjon sans identifiant : %s", line); return end
        local values = keyValues(fields, 2)
        route.dungeons = route.dungeons or {}
        route.dungeons[key] = route.dungeons[key] or {key = key, objectives = {}}
        local dungeon = route.dungeons[key]
        dungeon.name = values.nom or values.name or dungeon.name or key
        dungeon.instance = tonumber(values.instance or "") or dungeon.instance
        dungeon.wing = values.aile or values.wing or dungeon.wing
    elseif kind == "objective" then
        local key, label = fields[1], fields[2]
        if not key or key == "" or not label or label == "" then problem("error", "@objectif incomplet (donjon | libellé | …) : %s", line); return end
        local values = keyValues(fields, 3)
        local objective = {label = label, dungeon = key, optional = values.optional or nil, verify = values.verify or nil,
            quest = tonumber(values.quete or values.quest or ""), npc = values.pnj or values.npc,
            boss = values.boss, where = values.lieu or values.where or values.salle or values.room,
            tier = values.tier, note = values.note}
        local item = values.objet or values.item
        if item then
            local id, count = item:match("^(%d+)%s*[x×:]?%s*(%d*)$")
            if not id then problem("error", "Identifiant d'objet incorrect : %s", item) else objective.item, objective.count = tonumber(id), tonumber(count) or 1 end
        end
        if (values.quete or values.quest) and not objective.quest then problem("error", "Identifiant de quête incorrect : %s", values.quete or values.quest) end
        local coords = values.coords or values.coord
        if coords then
            local map = tonumber(coords:match("#(%d+)") or "")
            local x, y = R.ParseCoords((coords:gsub("#%d+", "")))
            if x and map then objective.mapID, objective.x, objective.y = map, x, y
            else problem("error", "Coordonnées incorrectes : %s", coords) end
        end
        if not (objective.quest or objective.item or objective.boss or objective.npc) then
            objective.manual = true
        end
        route.pendingObjectives = route.pendingObjectives or {}
        route.pendingObjectives[#route.pendingObjectives + 1] = objective
    elseif kind == "gear" then
        local set = fields[1]
        local values = keyValues(fields, 2)
        local id = tonumber((values.objet or values.item or ""):match("^(%d+)") or "")
        if not set or set == "" or not id then problem("error", "@equipement incomplet (ensemble | item:ID | …) : %s", line); return end
        route.gear = route.gear or {}
        route.gear[#route.gear + 1] = {set = set, id = id, slot = values.emplacement or values.slot, source = values.source,
            boss = values.boss, dungeon = values.donjon or values.dungeon, tier = values.tier, note = values.note}
    elseif kind == "message" then
        local which = norm(fields[1] or "")
        local map = {recrutement = "recruit", recruit = "recruit", lfg = "recruit", groupe = "grouped", grouped = "grouped",
            mp = "whisper", chuchoter = "whisper", whisper = "whisper"}
        local text = table.concat(fields, " | ", 2)
        if not map[which] or text == "" then problem("error", "@message incomplet (recruit|grouped|whisper | texte) : %s", line); return end
        route.messages = route.messages or {}
        route.messages[map[which]] = text
    end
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
        local rawTrim = trim(raw)
        local line = rawTrim:gsub("^[-%*]%s+", "")
        local lower = norm(line)
        if line:match("^#%s*[Ss][Qq][Ee]") then
            inBlock, found = true, true
            route.steps = {}
            if line:match("[Vv]%s*2%s*$") then route.version = 2 end
        elseif inBlock and rawTrim:match("^>") then
            -- Suite de la description de l'étape précédente (multiligne).
            -- Continuation of the previous step description (multi-line).
            local last = route.steps[#route.steps]
            local text = rawTrim:gsub("^>%s?", "")
            if last then last.details = last.details and (last.details .. "\n" .. text) or text
            else route.ignored = route.ignored + 1 end
        elseif inBlock and line:match("^@%a") then
            parseDirective(route, line)
        elseif inBlock and (lower == "fin" or lower == "end") and line:match("^#") then
            inBlock = false
        elseif inBlock then
            local key, value = line:match("^(%a+)%s*:%s*(.+)$")
            if key and (norm(key) == "titre" or norm(key) == "title") and not line:find("|", 1, true) then
                route.title = trim(value)
            elseif key and (norm(key) == "perso" or norm(key) == "personnage" or norm(key) == "character") and not line:find("|", 1, true) then
                route.character = trim(value)
            elseif line:find("|", 1, true) then
                route.steps[#route.steps + 1] = parseStepLine(line, #route.steps + 1, route.version == 2)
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
    R.Link(route)
    return route
end

-- Références entre directives et étapes. / Cross-references.
function R.Link(route)
    route.issues = route.issues or {}
    for _, objective in ipairs(route.pendingObjectives or {}) do
        local dungeon = route.dungeons and route.dungeons[objective.dungeon]
        if dungeon then dungeon.objectives[#dungeon.objectives + 1] = objective
        else route.issues[#route.issues + 1] = {level = "error", key = "@objectif : donjon « %s » non déclaré par @donjon.", args = {objective.dungeon}} end
    end
    route.pendingObjectives = nil
    for _, step in ipairs(route.steps) do
        if step.dungeon and not (route.dungeons and route.dungeons[step.dungeon]) then
            issue(step, "warning", "Donjon « %s » non déclaré par @donjon.", step.dungeon)
        end
    end
    -- Une branche dont aucune étape n'a de condition ne peut pas être choisie.
    -- A branch where no step has a condition cannot be selected.
    local branches = {}
    for _, step in ipairs(route.steps) do
        if step.branch then
            branches[step.branch] = branches[step.branch] or {count = 0, conditions = 0}
            branches[step.branch].count = branches[step.branch].count + 1
            if step.condition then branches[step.branch].conditions = branches[step.branch].conditions + 1 end
        end
    end
    for name, info in pairs(branches) do
        if info.conditions == 0 then
            route.issues[#route.issues + 1] = {level = "warning", key = "Branche « %s » sans condition (si:) : elle sera toujours suivie.", args = {name}}
        end
    end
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
    for _, item in ipairs(route.issues or {}) do
        if item.level == "error" then errors = errors + 1 elseif item.level == "warning" then warnings = warnings + 1 end
    end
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
local v2Fields = {"quests", "bosses", "items", "objectives", "warnings", "messages", "condition", "branch", "availability",
    "confidence", "dungeon", "optional", "verify"}
local function usesV2(route)
    if route.version == 2 or route.dungeons or route.gear or route.messages or route.character then return true end
    for _, step in ipairs(route.steps or {}) do
        for _, field in ipairs(v2Fields) do if step[field] ~= nil then return true end end
        if step.details and step.details:find("\n", 1, true) then return true end
    end
    return false
end
R.UsesV2 = usesV2

local function clean(text) return (tostring(text or ""):gsub("|", "/")) end

function R.ToText(route, withState)
    local english = addon.Lang() == "en"
    local v2 = usesV2(route)
    local version = v2 and "v2" or "v1"
    local lines = {(english and "#SQE-ROUTE " or "#SQE-ITINERAIRE ") .. version}
    if route.title then lines[#lines + 1] = (english and "title: " or "titre: ") .. route.title end
    if route.character then lines[#lines + 1] = (english and "character: " or "perso: ") .. route.character end
    for which, text in pairs(route.messages or {}) do lines[#lines + 1] = "@message " .. which .. " | " .. text end
    local keys = {}
    for key in pairs(route.dungeons or {}) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local d = route.dungeons[key]
        lines[#lines + 1] = ("@dungeon %s | name:%s%s%s"):format(key, clean(d.name), d.instance and (" | instance:" .. d.instance) or "",
            d.wing and (" | wing:" .. clean(d.wing)) or "")
        for _, o in ipairs(d.objectives or {}) do
            local parts = {"@objective " .. key, clean(o.label)}
            if o.quest then parts[#parts + 1] = "quest:" .. o.quest end
            if o.item then parts[#parts + 1] = "item:" .. o.item .. ((o.count or 1) > 1 and (":" .. o.count) or "") end
            if o.boss then parts[#parts + 1] = "boss:" .. clean(o.boss) end
            if o.npc then parts[#parts + 1] = "npc:" .. clean(o.npc) end
            if o.where then parts[#parts + 1] = "where:" .. clean(o.where) end
            if o.mapID and o.x then parts[#parts + 1] = ("coords:%.1f %.1f #%d"):format(o.x, o.y, o.mapID) end
            if o.tier then parts[#parts + 1] = "tier:" .. clean(o.tier) end
            if o.optional then parts[#parts + 1] = "opt" end
            if o.verify then parts[#parts + 1] = "verify" end
            lines[#lines + 1] = table.concat(parts, " | ")
        end
    end
    for _, g in ipairs(route.gear or {}) do
        local parts = {"@gear " .. clean(g.set), "item:" .. g.id}
        for _, key in ipairs({"slot", "source", "boss", "dungeon", "tier", "note"}) do
            if g[key] then parts[#parts + 1] = key .. ":" .. clean(g[key]) end
        end
        lines[#lines + 1] = table.concat(parts, " | ")
    end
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
        local continuation
        if step.details and step.details ~= "" then
            if v2 and step.details:find("\n", 1, true) then continuation = step.details
            else fields[#fields + 1] = "desc:" .. step.details:gsub("|", "/") end
        end
        if step.quests and #step.quests > 1 then fields[#fields + 1] = "quests:" .. table.concat(step.quests, ",") end
        if step.bosses then fields[#fields + 1] = "boss:" .. clean(table.concat(step.bosses, ", ")) end
        if step.items then
            local list = {}
            for _, item in ipairs(step.items) do list[#list + 1] = item.id .. ((item.count or 1) > 1 and ("x" .. item.count) or "") end
            fields[#fields + 1] = "items:" .. table.concat(list, ",")
        end
        for _, text in ipairs(step.objectives or {}) do fields[#fields + 1] = "obj:" .. clean(text) end
        for _, text in ipairs(step.warnings or {}) do fields[#fields + 1] = "warn:" .. clean(text) end
        for _, which in ipairs({"recruit", "grouped", "whisper"}) do
            if step.messages and step.messages[which] then fields[#fields + 1] = which .. ":" .. clean(step.messages[which]) end
        end
        if step.conditionText then fields[#fields + 1] = "if:" .. clean(step.conditionText) end
        if step.branch then fields[#fields + 1] = "branch:" .. clean(step.branch) end
        if step.availability then fields[#fields + 1] = "avail:" .. step.availability end
        if step.confidence then fields[#fields + 1] = "conf:" .. step.confidence end
        if step.dungeon then fields[#fields + 1] = "dungeon:" .. clean(step.dungeon) end
        if step.optional then fields[#fields + 1] = "opt" end
        if step.verify then fields[#fields + 1] = "verify" end
        if withState then
            local state = index < (route.current or 1) and (english and "done" or "fait")
                or index == (route.current or 1) and (english and "current" or "en cours")
                or (english and "todo" or "a faire")
            fields[#fields + 1] = (english and "state:" or "etat:") .. state
        end
        lines[#lines + 1] = table.concat(fields, " | ")
        if continuation then
            for text in (continuation .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = "> " .. clean(text) end
        end
    end
    lines[#lines + 1] = english and "#END" or "#FIN"
    return table.concat(lines, "\n")
end
