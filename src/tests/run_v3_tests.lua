-- =============================================================================
-- Shadsun Quest Export — tests/run_v3_tests.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Tests hors jeu de la 3.0 (format v2, conditions, branches, validation
--      automatique, messages et liens, mode donjon, objectifs d'équipement,
--      exports Complet / Rapide / Delta, persistance, migration, absence de
--      TomTom et de Questie). Client simulé strict, données fictives. Ce n'est
--      pas le jeu : à confirmer en jeu.
-- EN : Offline 3.0 tests on the strict simulated client. Not the game.
-- Usage : lua5.1 run_v3_tests.lua [dossier ShadsunQuestExport]
-- =============================================================================
local HERE = arg[0]:match("^(.*[/\\])") or "./"
local ADDON = arg[1] or (HERE .. "../../ShadsunQuestExport")
local M = dofile(HERE .. "wowmock.lua")
local H = dofile(HERE .. "harness.lua")(HERE, ADDON, M)
local check, block, boot, has = H.check, H.block, H.boot, H.has
local errors, lastError, findButton = H.errors, H.lastError, H.findButton
local richAPI, questieAPI, tomtomAPI, movementAPI = H.richAPI, H.questieAPI, H.tomtomAPI, H.movementAPI

print(string.rep("=", 70))
print(" Shadsun Quest Export " .. tostring(H.TOC_VERSION) .. " — tests 3.0 (client simulé)")
print(string.rep("=", 70))

-- Journal de quêtes simulé et modifiable / editable simulated quest log
local function questWorld()
    M.log = {} -- [id] = {title, ready}
    M.flagged = {}
    M.bags = {} -- [itemID] = count
    M.equipped = {}
    M.instanceInfo = nil
    M.channels = {}
    M.chat = nil
    M.leader = nil
    richAPI()
    local log = _G.C_QuestLog
    local function entries()
        local list = {{isHeader = true, title = M.header or "Rives Claires"}}
        local ids = {}
        for id in pairs(M.log) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do list[#list + 1] = {title = M.log[id].title, questID = id} end
        return list
    end
    log.GetNumQuestLogEntries = function() local e = entries(); return #e, #e - 1 end
    log.GetInfo = function(i) return entries()[i] end
    log.GetLogIndexForQuestID = function(id)
        for i, e in ipairs(entries()) do if e.questID == id then return i end end
    end
    log.IsComplete = function(id) return M.log[id] and M.log[id].ready or false end
    log.IsQuestFlaggedCompleted = function(id) return M.flagged[id] or false end
    log.GetTitleForQuestID = function(id) return (M.log[id] and M.log[id].title) or (M.titles and M.titles[id]) end
    log.GetQuestObjectives = function(id) if M.log[id] then return {{text = "Objet : 0/1", numFulfilled = M.log[id].ready and 1 or 0, numRequired = 1}} end return {} end
    log.GetAllCompletedQuestIDs = function() local t = {}; for id in pairs(M.flagged) do t[#t + 1] = id end; return t end
    _G.C_Item = {GetItemCount = function(id) return M.bags[id] or 0 end, GetItemIconByID = function(id) return 1000 + id end}
    _G.GetItemCount = function(id) return M.bags[id] or 0 end
    local container = _G.C_Container
    container.GetContainerItemInfo = function(bag, slot)
        if bag ~= 0 then return nil end
        local ids = {}
        for id in pairs(M.bags) do ids[#ids + 1] = id end
        table.sort(ids)
        local id = ids[slot]
        if id and M.bags[id] > 0 then return {itemID = id, stackCount = M.bags[id]} end
    end
    _G.GetInventoryItemID = function(_, slot) return M.equipped[slot] end
    _G.GetItemInfo = function(id)
        local names = {[16727] = "Lightforge Helm", [12345] = "Scarshield Badge", [7000] = "Heavy Boots"}
        if names[id] and not (M.noLinks) then
            return names[id], "|cff0070dd|Hitem:" .. id .. "::::::::60:::::|h[" .. names[id] .. "]|h|r"
        end
    end
    _G.GetQuestLink = function(id)
        if M.noLinks or not M.log[id] then return nil end
        return "|cffffff00|Hquest:" .. id .. ":60|h[" .. M.log[id].title .. "]|h|r"
    end
    _G.GetInstanceInfo = function()
        local i = M.instanceInfo
        if not i then return "Rives Claires", "none", 0, "", 5, 0, false, 0 end
        return i.name, i.type or "party", 1, "Normal", 5, 0, false, i.id or 229
    end
    _G.GetChannelList = function()
        local list = {}
        for _, c in ipairs(M.channels) do list[#list + 1] = c[1]; list[#list + 1] = c[2]; list[#list + 1] = false end
        return unpack(list)
    end
    _G.ChatFrameUtil = {OpenChat = function(text) M.chat = text end}
    _G.SendChatMessage = function() M.sent = (M.sent or 0) + 1 end
    _G.IsInGroup = function() return M.leader ~= nil end
    _G.IsInRaid = function() return false end
    _G.GetNumSubgroupMembers = function() return 2 end
    _G.UnitIsGroupLeader = function(unit) return unit == "party1" end
    _G.UnitExists = function() return false end
    _G.UnitIsPlayer = function() return false end
    local baseName = _G.UnitName
    _G.UnitName = function(unit) if unit == "party1" then return M.leader end return baseName(unit) end
    _G.issecretvalue = function(value) return M.secrets ~= nil and M.secrets[value] == true end
end

local function bootWorld(opts, sv)
    opts = opts or {}
    local extra = opts.extra
    opts.extra = function()
        questWorld()
        if opts.tomtom ~= false then tomtomAPI() end
        if opts.questie then questieAPI() end
        movementAPI()
        if extra then extra() end
    end
    return boot(opts, sv)
end

-- =============================================================================
block("Compatibilité #SQE-ROUTE v1")
local ns = bootWorld()
check("Démarrage sans erreur", ns and errors(ns) == 0, ns and lastError(ns))
local R = ns.Route
local v1 = R.Parse("#SQE-ITINERAIRE v1\ntitre: Guide v1\n1 | accepter | Rives Claires #2548 | 55 72.8 | quete:94615 | desc: Parler au PNJ\n2 | aller | Rives Claires #2548 | 10 10 | Point\n#FIN")
check("v1 lu : 2 étapes, version 1, sans erreur", #v1.steps == 2 and v1.version == 1 and R.CountIssues(v1) == 0)
check("v1 réécrit en v1 (aucun champ v2)", R.ToText(v1):find("#SQE-ITINERAIRE v1", 1, true) ~= nil and not R.ToText(v1):find("v2", 1, true))
check("v1 : champ inconnu toléré sans avertissement", #R.Parse("#SQE-ITINERAIRE v1\n1 | aller | #2548 | 10 10 | truc: machin\n#FIN").steps[1].issues == 0)

-- =============================================================================
block("Nouveau format v2 : champs, directives, multiligne")
local guide = table.concat({
    "#SQE-ITINERAIRE v2",
    "titre: Profondeurs de Blackrock (essai)",
    "@donjon brd | nom: Blackrock Depths | instance: 230 | aile: Prison",
    "@objectif brd | Insigne de Scarshield | objet:12345 | boss: Scarshield Quartermaster | tier: T0.5",
    "@objectif brd | Rendre Thorium | quete:4201 | pnj: Lokhtos | lieu: Grim Guzzler",
    "@objectif brd | Tuer l'ambassadeur | boss: Ambassador Flamelash | opt",
    "@objectif brd | Ouvrir la porte | verif | coords:45.5 30.2 #1585",
    "@equipement T0.5 | objet:16727 | emplacement: Tête | source: quête | boss: Dragon",
    "@message recruit | LFG BRD for {{quest:4201}}",
    "1 | accepter | Rives Claires #2548 | 55 72.8 | quetes:4201, 4202 | obj: Accepter les deux quêtes | attention: Escorte fragile | recruit: LFG {{quest:4201}} please",
    "> - Parler à Lokhtos",
    "> 1. Prendre l'escorte",
    "> ! Ne pas lâcher le PNJ",
    "2 | ramasser | Rives Claires #2548 | 20 20 | objets: 12345x2, 7000 | boss: Scarshield Quartermaster | dispo: unconfirmed | conf: low | donjon: brd",
    "3 | aller | Rives Claires #2548 | 30 30 | si: class:PALADIN & niv>=30 | branche: classe/paladin | Chemin paladin",
    "4 | aller | Rives Claires #2548 | 40 40 | si: class:MAGE | branche: classe/mage | Chemin mage",
    "5 | aller | Rives Claires #2548 | 50 50 | opt | Détour facultatif",
    "6 | parler | Rives Claires #2548 | 60 60 | verif | Parler au garde",
    "#FIN"}, "\n")
local route = R.Parse(guide)
local s1, s2, s3, s4, s5, s6 = route.steps[1], route.steps[2], route.steps[3], route.steps[4], route.steps[5], route.steps[6]
check("Version 2 et 6 étapes", route.version == 2 and #route.steps == 6)
check("Plusieurs quêtes par étape", s1.quests and #s1.quests == 2 and s1.quest == 4201)
check("Objectifs et avertissements séparés", s1.objectives[1] == "Accepter les deux quêtes" and s1.warnings[1] == "Escorte fragile")
check("Message propre à l'étape", s1.messages and s1.messages.recruit == "LFG {{quest:4201}} please")
check("Description multiligne (> …)", s1.details and select(2, s1.details:gsub("\n", "")) == 2)
check("Objets voulus avec quantités", s2.items[1].id == 12345 and s2.items[1].count == 2 and s2.items[2].id == 7000 and s2.items[2].count == 1)
check("Boss, disponibilité non confirmée, confiance, donjon", s2.bosses[1] == "Scarshield Quartermaster" and s2.availability == "unconfirmed"
    and s2.confidence == "low" and s2.dungeon == "brd")
check("Conditions lues (2 termes)", s3.condition and #s3.condition == 2 and s3.branch == "classe/paladin")
check("Étapes facultative et à vérifier", s5.optional and s6.verify)
local brd = route.dungeons and route.dungeons.brd
check("@donjon et 4 @objectif reliés", brd and brd.name == "Blackrock Depths" and brd.instance == 230 and #brd.objectives == 4)
check("Objectif manuel (sans quête ni objet) et coordonnées", brd.objectives[4].manual and brd.objectives[4].mapID == 1585 and brd.objectives[4].x == 45.5)
check("@equipement et @message", route.gear[1].id == 16727 and route.gear[1].set == "T0.5" and route.messages.recruit:find("{{quest:4201}}", 1, true))
check("Aucune erreur d'import", R.CountIssues(route) == 0)
local again = R.Parse(R.ToText(route))
check("Aller-retour texte : mêmes étapes, champs et directives", #again.steps == 6 and again.version == 2 and #again.steps[1].quests == 2
    and again.steps[1].details == s1.details and again.steps[2].items[1].count == 2 and again.steps[3].conditionText == s3.conditionText
    and #again.dungeons.brd.objectives == 4 and again.gear[1].id == 16727 and again.messages.recruit == route.messages.recruit
    and again.steps[5].optional and again.steps[6].verify)

-- =============================================================================
block("Validation de l'import (données seulement)")
local bad = R.Parse(table.concat({"#SQE-ITINERAIRE v2",
    "@objectif inconnu | Rien | quete:12",
    "@objectif brd | Mauvais | objet:abc",
    "@truc | x",
    "1 | aller | #2548 | 150 20 | quetes: 12, abc",
    "2 | aller | #2548 | 10 10 | si: lune:pleine",
    "3 | aller | #2548 | 10 10 | champinconnu: x",
    "4 | aller | #2548 | 10 10 | branche: a/b",
    "#FIN"}, "\n"))
local errorsCount, warningsCount = R.CountIssues(bad)
check("Erreurs détectées (coordonnées, ID, condition, référence)", errorsCount >= 4, tostring(errorsCount))
check("Avertissements (directive et champ inconnus, branche sans condition)", (warningsCount or 0) >= 3, tostring(warningsCount))
local injected = R.Parse("#SQE-ITINERAIRE v2\n1 | aller | #2548 | 10 10 | os.exit() ; loadstring('x')() | desc: ]] print('x') --\n#FIN")
check("Texte importé gardé comme texte, jamais exécuté", injected.steps[1].text:find("os.exit", 1, true) ~= nil and errors(ns) == 0)
local before = #ns.Nav.Routes()
ns.Nav.Save(R.Parse(guide))
local saved = #ns.Nav.Routes()
local broken = R.Parse("rien d'importable")
check("Un import illisible ne touche pas aux guides enregistrés", #broken.steps == 0 and #ns.Nav.Routes() == saved and saved == before + 1)

-- =============================================================================
block("Validation automatique et étapes en avance")
ns = bootWorld()
R = ns.Route
ns.Nav.Save(R.Parse(table.concat({"#SQE-ITINERAIRE v2",
    "1 | accepter | #2548 | 10 10 | quetes: 101, 102",
    "2 | aller | #2548 | 20 20 | Point sans quête",
    "3 | ramasser | #2548 | 30 30 | objets: 7000x2",
    "4 | rendre | #2548 | 40 40 | quete:103",
    "5 | aller | #2548 | 50 50 | dispo: unconfirmed | quete:104",
    "6 | aller | #2548 | 60 60 | Fin", "#FIN"}, "\n")))
local active = ns.Nav.Active()
M.log[101] = {title = "Q101"}
M.FireEvent("QUEST_ACCEPTED", 101)
check("Une seule des deux quêtes acceptée : l'étape reste", active.current == 1)
M.log[102] = {title = "Q102"}
M.FireEvent("QUEST_ACCEPTED", 102)
check("Les deux quêtes acceptées : étape suivante", active.current == 2)
M.flagged[103] = true
M.FireEvent("QUEST_TURNED_IN", 103)
check("Quête de l'étape 4 rendue en avance : marquée faite en avance", active.steps[4].done and active.steps[4].doneAhead)
check("Étape 2 sans quête : jamais validée seule", active.current == 2 and not active.steps[2].done)
ns.Nav.Next()
check("Étape 3 (objets) en cours", active.current == 3)
M.bags[7000] = 1
M.FireEvent("BAG_UPDATE_DELAYED"); M.RunTimers()
check("1 objet sur 2 : pas de validation", active.current == 3)
M.bags[7000] = 2
M.FireEvent("BAG_UPDATE_DELAYED"); M.RunTimers()
check("2 objets sur 2 : étape 4 déjà faite sautée, arrivée à l'étape 5", active.current == 5, tostring(active.current))
M.flagged[104] = true
M.FireEvent("QUEST_TURNED_IN", 104)
check("Disponibilité non confirmée : jamais validée automatiquement", active.current == 5 and ns.RouteLogic.Status(active.steps[5]) == "unconfirmed")
ns.settings().autoQuest = false
ns.Nav.Go(1)
M.log[101] = nil; M.FireEvent("QUEST_ACCEPTED", 101)
check("Passage automatique désactivable", active.current == 1)
ns.settings().autoQuest = true
check("Aucune erreur", errors(ns) == 0, lastError(ns))

-- =============================================================================
block("Conditions, variantes, facultatif, à vérifier")
ns = bootWorld()
R = ns.Route
ns.Nav.Save(R.Parse(table.concat({"#SQE-ITINERAIRE v2",
    "1 | aller | #2548 | 10 10 | Départ",
    "2 | aller | #2548 | 20 20 | si: class:MAGE | branche: classe/mage | Mage seulement",
    "3 | aller | #2548 | 30 30 | si: class:PALADIN | branche: classe/paladin | Paladin",
    "4 | aller | #2548 | 40 40 | opt | Facultatif",
    "5 | parler | #2548 | 50 50 | verif | À confirmer",
    "6 | aller | #2548 | 60 60 | si: done:999 | Après la 999",
    "#FIN"}, "\n")))
active = ns.Nav.Active()
local L = ns.RouteLogic
check("Condition fausse (classe) → non applicable", L.Status(active.steps[2]) == "inapplicable")
check("Condition vraie → à faire", L.Status(active.steps[3]) == "todo")
ns.Nav.Next()
check("Étape non applicable sautée sans être marquée faite", active.current == 3 and not active.steps[2].done)
local variants = L.Variants(active)
check("Variante identifiée : paladin", #variants == 1 and variants[1].chosen[1] == "paladin")
check("Facultative et à vérifier signalées", L.Status(active.steps[4]) == "optional" and L.Status(active.steps[5]) == "verify")
local savedQL = _G.C_QuestLog.IsQuestFlaggedCompleted
_G.C_QuestLog.IsQuestFlaggedCompleted = function() return nil end
check("Information indisponible → « à vérifier », jamais validée", L.Eval(active.steps[6].condition) == nil and L.Status(active.steps[6]) == "unknown")
_G.C_QuestLog.IsQuestFlaggedCompleted = savedQL
ns.Nav.Skip("Pas le temps")
check("Passer avec un motif : motif gardé, non faite", active.steps[3].skipped == "Pas le temps" and not active.steps[3].done and active.current == 4)
ns.Nav.ResetStep(3)
check("Réinitialiser une étape", not active.steps[3].skipped)
ns.UpdateTracker()
local tracker = ns.TrackerFrame()
check("Cadre : statut et sections structurées", tracker and tracker:IsShown() and has(tracker.details:GetText(), "Statut"))
check("Menu Actions et bouton Messages présents", tracker.actions:IsShown() and tracker.messages ~= nil)
check("Aucune erreur", errors(ns) == 0, lastError(ns))

-- =============================================================================
block("Liens de quêtes et messages de groupe")
ns = bootWorld()
local C = ns.Comm
M.log[4201] = {title = "Disharmony of Fire"}
local link, isLink = C.QuestLink(4201)
check("Vrai lien de quête créé dans le client", isLink and link:find("|Hquest:4201", 1, true) ~= nil)
local plain, isLink2, warn = C.QuestLink(4999)
check("Lien impossible : nom en texte simple + avertissement", not isLink2 and plain:sub(1, 1) == "[" and warn ~= nil)
local text, warnings = C.Render("LFG {{quest:4201}} + {{item:16727}} + {{quest:4999}}")
check("Jetons {{quest:ID}} et {{item:ID}} remplacés", text:find("|Hquest:4201", 1, true) and text:find("|Hitem:16727", 1, true) and #warnings == 1)
local long = string.rep("word ", 40) .. C.QuestLink(4201) .. " " .. string.rep("more ", 30)
local parts = C.Split(long)
local intact = true
for _, part in ipairs(parts) do
    if #part > 255 then intact = false end
    local opens = select(2, part:gsub("|H", ""))
    local closes = select(2, part:gsub("|h", ""))
    if opens * 2 ~= closes then intact = false end
end
check("Découpe ≤ 255 caractères sans jamais couper un lien", #parts >= 2 and intact)
check("Texte simple pour la copie", C.Plain(C.QuestLink(4201)) == "[Disharmony of Fire]")
ns.Nav.Save(ns.Route.Parse(guide))
M.instanceInfo = {name = "Blackrock Depths", id = 230}
M.header = "Blackrock Depths"
local recruit = C.Build("recruit", ns.Nav.Step(), ns.Nav.Active())
check("Message du guide prioritaire (étape)", recruit.custom and recruit.text:find("|Hquest:4201", 1, true))
local grouped = C.Build("grouped", ns.Nav.Step(), ns.Nav.Active())
check("Message composé en anglais, sans « Hi »", grouped.text:find("^Can we please") ~= nil and not grouped.text:find("^Hi"))
check("Quête active du donjon citée en lien", grouped.text:find("|Hquest:4201", 1, true) ~= nil)
M.flagged[4201] = true; M.log[4201] = nil
local afterTurnIn = C.Context(ns.Nav.Step(), ns.Nav.Active())
check("Quête déjà rendue exclue du message", #afterTurnIn.quests == 0)
check("Canal Recherche de groupe absent : message clair", select(1, C.Insert("x", "lfg")) == false)
M.channels = {{1, "General"}, {4, "LookingForGroup"}}
check("Canal Recherche de groupe détecté par son nom", C.LFGChannel() == 4)
local ok = C.Insert("LFG BRD", "lfg")
check("Insertion dans la zone de saisie (/4), jamais envoyé", ok and M.chat == "/4 LFG BRD" and not M.sent)
C.Insert("hello", "party")
check("Groupe : /p", M.chat == "/p hello")
check("Chuchoter sans chef ni cible : refus clair", select(1, C.Insert("x", "whisper")) == false)
M.leader = "Thrall"
C.Insert("room?", "whisper")
check("Chuchoter au chef du groupe", M.chat == "/w Thrall room?")
ns.ShowMessages()
local win = ns.MessagesFrame()
check("Fenêtre Messages : 3 messages modifiables", win and win:IsShown() and win.rows.recruit and win.rows.grouped and win.rows.whisper)
win.rows.grouped.area.box:SetText("Can we please kill {{quest:4201}}?")
win.Insert("grouped")
check("Texte modifié inséré (pas envoyé)", M.chat and M.chat:find("^/p Can we please kill") and not M.sent)
check("Aucune erreur", errors(ns) == 0, lastError(ns))

-- =============================================================================
block("Mode donjon")
ns = bootWorld()
ns.Nav.Save(ns.Route.Parse(guide))
M.log[4201] = {title = "Disharmony of Fire"}
M.instanceInfo = nil
ns.Dungeon.OnZone()
check("Pas de donjon détecté hors instance", ns.Dungeon.Instance() == nil)
ns.Dungeon.SetManual("brd")
check("Sélection manuelle du donjon du guide", ns.Dungeon.Current() and ns.Dungeon.Current().name == "Blackrock Depths")
ns.Dungeon.SetManual("auto")
M.instanceInfo = {name = "Blackrock Depths", id = 230}
M.header = "Blackrock Depths"
ns.Dungeon.OnZone()
local current = ns.Dungeon.Current()
check("Donjon détecté (instance 230) avec les objectifs du guide", current and current.fromGuide and #current.objectives >= 4)
local D = ns.Dungeon
local function stateOf(label)
    for _, o in ipairs(D.Current().objectives) do if o.label == label then return D.State(o, D.Current().run) end end
end
check("Objet pas encore obtenu : en cours", stateOf("Insigne de Scarshield") == "progress")
check("Quête active : en cours (compteur réel)", stateOf("Rendre Thorium") == "progress")
check("Boss facultatif : gris", stateOf("Tuer l'ambassadeur") == "optional")
check("Journal de combat jamais inscrit (interdit sur Forever)", #M.forbidden == 0)
M.FireEvent("BOSS_KILL", 1234, "Scarshield Quartermaster")
check("Boss tué ≠ objet obtenu : rouge", stateOf("Insigne de Scarshield") == "missing")
M.printed = {}
M.RunTimers()
local alerted = false
for _, line in ipairs(M.printed) do if line:find("Scarshield Quartermaster", 1, true) then alerted = true end end
check("Alerte discrète : boss tué mais objet absent", alerted)
M.secrets = {["Ambassador Flamelash"] = true}
M.FireEvent("ENCOUNTER_END", 99, "Ambassador Flamelash", 1, 5, 1)
check("Nom de boss secret : ignoré, jamais comparé", stateOf("Tuer l'ambassadeur") == "optional" and errors(ns) == 0)
M.secrets = nil
M.FireEvent("ENCOUNTER_END", 99, "Ambassador Flamelash", 1, 5, 0)
check("Rencontre perdue (ENCOUNTER_END échec) : boss pas compté", stateOf("Tuer l'ambassadeur") == "optional")
M.FireEvent("ENCOUNTER_END", 99, "Ambassador Flamelash", 1, 5, 1)
check("Rencontre réussie (ENCOUNTER_END) : boss tué", stateOf("Tuer l'ambassadeur") == "done")
M.secrets = {[2]= true}
local savedLevel = _G.UnitLevel
_G.UnitLevel = function() return 2 end
check("Valeur secrète (niveau) : condition « à vérifier », sans erreur", ns.RouteLogic.Eval({{kind = "level", op = ">=", value = 1}}) == nil)
_G.UnitLevel = savedLevel
M.secrets = nil
M.bags[12345] = 1
check("Objet ramassé : vert", stateOf("Insigne de Scarshield") == "done")
M.log[4201].ready = true
check("Quête prête : verte", stateOf("Rendre Thorium") == "done")
D.Toggle("manual", 4)
check("Objectif à vérifier confirmé à la main", stateOf("Ouvrir la porte") == "done")
ns.ShowDungeon()
check("Fenêtre des objectifs ouverte", ns.DungeonFrame():IsShown() and #ns.DungeonFrame().list.items >= 4)
ns.settings().dungeonAlerts = false
M.instanceInfo = nil
ns.Dungeon.OnZone()
local last = ns.characterData().lastDungeonSummary
check("Aucune action interdite en instance", #M.forbidden == 0)
check("Sortie du donjon : résumé gardé et ouvert tout seul", last and last.name == "Blackrock Depths" and ns.DungeonSummaryFrame() and ns.DungeonSummaryFrame():IsShown())
check("Résumé : quête à rendre, équipement obtenu", #last.turnIn == 1 and #last.gear == 1)
check("Aucune erreur", errors(ns) == 0, lastError(ns))

-- =============================================================================
block("Objectifs d'équipement")
local G = ns.GearGoals
check("Objectif du guide listé", #G.Goals() >= 1 and G.Goals()[1].id == 16727)
check("Manquant (jamais « à acheter »)", G.Status(16727).state == "missing")
M.equipped[1] = 16727
check("Porté", G.Status(16727).state == "equipped")
M.equipped[1] = nil
ns.characterData().bank = {at = 1764300000, containers = {{bag = -1, slots = 24, free = 23, items = {{id = 16727, count = 1}}}}}
local st = G.Status(16727)
check("À la banque avec la date du relevé", st.state == "bank" and st.bankAt == 1764300000)
check("Ajout manuel par lien", G.Add("Prot", "|cff|Hitem:7000::|h[Heavy Boots]|h|r", "Pieds") and #G.Goals() == 2)
check("Ajout en double refusé", not G.Add("Prot", "7000"))
ns.ShowGearGoals()
check("Fenêtre d'équipement", ns.GearFrame():IsShown() and #ns.GearFrame().list.items == 2)
check("Retrait manuel", G.Remove("Prot", 7000) and #G.Goals() == 1)

-- =============================================================================
block("Exports Complet, Rapide, Delta")
ns.refreshExport("all", false, true)
local full = H.exportText()
check("Complet : version, état du guide, donjon, équipement", has(full, "Shadsun Quest Export v") and has(full, "== État de l'export et du guide ==")
    and has(full, "== Donjon ==") and has(full, "== Objectifs d'équipement =="))
check("Complet : référence enregistrée", ns.characterData().exportRef ~= nil)
ns.refreshExport("summary", false, true)
check("Rapide : pas de banque ni de Delta", not has(H.exportText(), "== Banque") and not has(H.exportText(), "(Delta)"))
M.log[555] = {title = "Nouvelle quête"}
M.flagged[103] = true
M.bags[7000] = 3
M.equipped[5] = 7000
ns.refreshExport("delta", false, true)
local delta = H.exportText()
if os.getenv("SQE_DEBUG") then print(delta:match("== Changements.-\n==") or delta) end
check("Delta : contexte pour l'IA", has(delta, "ce qui n'est pas cité n'a pas changé"))
check("Delta : quête acceptée et rendue, objets, équipement", has(delta, "Nouvelle quête (ID 555)") and has(delta, "Quêtes rendues : ")
    and has(delta, "(ID 7000) +3") and has(delta, "Changements d'équipement : 1"))
check("Delta : pas de catégories lourdes", not has(delta, "== Historique des quêtes") and not has(delta, "== Sacs portés"))
check("Aucune erreur", errors(ns) == 0, lastError(ns))

-- =============================================================================
block("Persistance, changement de personnage, migration")
local sv = {char = ShadsunQuestExportCharacter, settings = ShadsunQuestExportSettings, library = ShadsunQuestExportLibrary}
ns.StepView.Prefs().fontSize = 15
ns.StepView.Prefs().mode = "compact"
ns = bootWorld(nil, sv)
check("Après redémarrage : guide, étapes et réglages d'affichage gardés", #ns.Nav.Routes() >= 1 and ns.StepView.Prefs().fontSize == 15
    and ns.StepView.Prefs().mode == "compact")
check("Après redémarrage : dernier résumé et référence Delta gardés", ns.characterData().lastDungeonSummary ~= nil and ns.characterData().exportRef ~= nil)
ns.UpdateTracker()
local _, size = ns.TrackerFrame().text:GetFont()
check("Taille du texte appliquée au cadre", size == 15)
local other = bootWorld()
check("Autre personnage : données séparées", #other.Nav.Routes() == 0 and other.StepView.Prefs().fontSize == 12)
local old = {char = {schema = 2, routes = {{title = "Ancien 2.3.2", current = 2, steps = {
    {action = "go", text = "A", mapID = 2548, x = 10, y = 10, done = true},
    {action = "accept", text = "B", mapID = 2548, x = 20, y = 20, quest = 33},
    {action = "go", text = "C", mapID = 2548, x = 30, y = 30}}}}}}
ns = bootWorld(nil, old)
check("Migration d'un guide 2.3.2 : progression gardée", ns.Nav.Routes()[1] and ns.Nav.Routes()[1].current == 2 and ns.Nav.Routes()[1].steps[1].done)
check("Migration : étape v1 évaluée par la nouvelle logique", ns.RouteLogic.Status(ns.Nav.Routes()[1].steps[3]) == "todo")
check("Aucune erreur", errors(ns) == 0, lastError(ns))

-- =============================================================================
block("Sans TomTom, sans Questie, sans API de liens")
ns = bootWorld({tomtom = false, extra = function() _G.GetQuestLink = nil; _G.ChatFrameUtil = nil; _G.GetInstanceInfo = nil end})
ns.Nav.Save(ns.Route.Parse(guide))
ns.UpdateTracker()
check("Cadre affiché sans TomTom", ns.TrackerFrame():IsShown())
check("Lien impossible : texte simple", select(2, ns.Comm.QuestLink(4201)) == false)
check("Insertion impossible : message clair", select(1, ns.Comm.Insert("x", "party")) == false)
check("Mode donjon sans GetInstanceInfo : rien de cassé", ns.Dungeon.Instance() == nil)
ns.ShowDungeon(); ns.ShowGearGoals(); ns.ShowMessages(); ns.ShowDungeonSummary()
ns.refreshExport("all", false, true)
check("Export complet sans erreur", has(H.exportText(), "== État de l'export et du guide =="))
check("Aucune erreur Lua interceptée", errors(ns) == 0, lastError(ns))
ns = bootWorld({questie = true})
ns.Nav.Save(ns.Route.Parse(guide))
ns.UpdateTracker()
check("Avec Questie : aucune erreur", errors(ns) == 0, lastError(ns))

-- =============================================================================
block("Anglais")
ns = bootWorld({locale = "enUS"})
ns.Nav.Save(ns.Route.Parse(guide))
ns.UpdateTracker()
ns.ShowMessages(); ns.ShowDungeon(); ns.ShowGearGoals()
ns.ShowTab("options")
check("Options 3.0 : aucun bouton ne déborde", #H.overflowingButtons() == 0)
check("Interface 3.0 traduite (boutons)", findButton("Insert in chat") and findButton("Copy text") and findButton("Messages"))
check("Aucune erreur", errors(ns) == 0, lastError(ns))

-- =============================================================================
block("Exemples de la documentation (docs/exemples)")
ns = bootWorld()
for _, name in ipairs({"01-montee-de-niveau-v2.txt", "02-donjon-v2.txt", "03-variantes-v2.txt"}) do
    local handle = io.open(HERE .. "../../docs/exemples/" .. name, "r")
    check("Exemple présent : " .. name, handle ~= nil)
    if handle then
        local content = handle:read("*a"); handle:close()
        local parsed = ns.Route.Parse(content)
        local e = ns.Route.CountIssues(parsed)
        check("Exemple importable sans erreur : " .. name, #parsed.steps > 0 and e == 0 and parsed.title ~= nil, tostring(e))
        check("Aller-retour identique : " .. name, #ns.Route.Parse(ns.Route.ToText(parsed)).steps == #parsed.steps)
    end
end

os.exit(H.summary() == 0 and 0 or 1)
