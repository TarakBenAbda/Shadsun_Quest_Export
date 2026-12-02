-- =============================================================================
-- Shadsun Quest Export — tests/engine_runtime.lua (chargé par run_engine_tests.lua)
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Moteur d'exécution : familles d'actions et de conditions, états,
--      parallèles, boucles bornées, transitions, langue, rechargement,
--      migration de révision, navigation unique. Données fictives.
-- EN : Execution engine tests; synthetic data only.
-- =============================================================================
local E = SQE_TESTS
local M, H = E.M, E.H
local check, note, block, boot, has, errors, lastError = H.check, H.note, H.block, H.boot, H.has, H.errors, H.lastError

-- API de jeu simulées / mocked game APIs ----------------------------------------
local function gameAPI()
    M.quests, M.items, M.faction, M.hearth = {}, {}, "Alliance", nil
    _G.UnitFactionGroup = function() return M.faction end
    _G.UnitClass = function() return "Paladin", "PALADIN" end
    _G.UnitRace = function() return "Humain", "Human" end
    _G.C_QuestLog = {
        GetLogIndexForQuestID = function(id) local q = M.quests[id]; return q and q.inLog and 3 or nil end,
        IsComplete = function(id) local q = M.quests[id]; return q and q.complete or false end,
        IsQuestFlaggedCompleted = function(id) local q = M.quests[id]; return q and q.turned or false end,
        GetQuestObjectives = function(id) local q = M.quests[id]; return q and q.objectives or {} end,
        GetNumQuestLogEntries = function() return 0, 0 end, GetInfo = function() end,
    }
    _G.GetItemCount = function(id) return M.items[id] or 0 end
    _G.GetBindLocation = function() return M.hearth end
    H.movementAPI()
    H.tomtomAPI()
end
local function quest(id, fields) M.quests[id] = M.quests[id] or {}; for k, v in pairs(fields) do M.quests[id][k] = v end end

-- Pack fictif « familles » / synthetic "families" pack ----------------------------
local function familiesPack(ns, revision)
    local J = ns.Json
    local A, O = J.NewArray, J.NewObject
    local function step(id, order, actions, extra)
        local s = O({id = id, order = order, actions = A(actions)})
        for k, v in pairs(extra or {}) do s[k] = v end
        return s
    end
    local npc = O({names = O({frFR = "Garde fictif", enUS = "Fictional guard"})})
    local steps = {
        step("s1", 1, {O({id = "a1", type = "acceptQuest", questId = 900001, textKey = "t.accept", npc = npc}),
            O({id = "a1n", type = "navigate", textKey = "t.go", coords = O({kind = "map_percent", mapId = 2548, x = 50, y = 50,
                radius = 20, radiusUnit = "yards", verification = "verified"})})}),
        step("s2", 2, {O({id = "a2", type = "questObjective", questId = 900001, objectiveIndex = 1, textKey = "t.kill",
            targets = A({O({names = O({frFR = "Créature fictive", enUS = "Fictional creature"})})}),
            coords = O({kind = "map_percent", mapId = 2548, x = 60, y = 60, verification = "verified"})})}),
        step("s3", 3, {O({id = "a3", type = "turnInQuest", questId = 900001, textKey = "t.turnin", npc = npc})}),
        step("s4", 4, {O({id = "a4", type = "note", textKey = "t.horde"})}, {eligibility = O({op = "factionIs", faction = "Horde"})}),
        step("s5", 5, {O({id = "a5", type = "note", textKey = "t.aura"})}, {eligibility = O({op = "hasAura", spellId = 12345})}),
        step("s6", 6, {O({id = "a6", type = "collectItem", itemId = 5000, count = 3, textKey = "t.collect"})},
            {parallel = O({kind = "persistent"}), labels = A({"collecte"})}),
        step("s7", 7, {O({id = "a7", type = "note", textKey = "t.note"})}),
        step("s8", 8, {O({id = "a8", type = "note", textKey = "t.after"})}, {prerequisites = A({"label:collecte"})}),
        step("s9", 9, {O({id = "a9", type = "note", textKey = "t.optional"})}, {optional = true}),
        step("s10", 10, {O({id = "a10", type = "fly", toMapId = 1437, textKey = "t.fly"})}),
        step("s11", 11, {O({id = "a11", type = "teleportMagic", textKey = "t.unknown"})}),
        step("s12", 12, {O({id = "a12", type = "note", textKey = "t.end"})}),
    }
    local texts = O({frFR = O({["g.title"] = "Familles fictives", ["t.accept"] = "Accepter la quête fictive", ["t.go"] = "Aller au garde",
        ["t.kill"] = "Vaincre 3 créatures fictives", ["t.turnin"] = "Rendre la quête fictive", ["t.horde"] = "Étape Horde",
        ["t.aura"] = "Étape à effet", ["t.collect"] = "Ramasser 3 objets fictifs", ["t.note"] = "Lire la note", ["t.after"] = "Après la collecte",
        ["t.optional"] = "Étape facultative", ["t.fly"] = "Voler vers la zone fictive", ["t.unknown"] = "Action inconnue", ["t.end"] = "Fin",
        ["n.title"] = "Guide suivant fictif", ["n.s"] = "Début du suivant"}),
        enUS = O({["g.title"] = "Fictional families", ["t.accept"] = "Accept the fictional quest"})})
    return O({schemaVersion = 1, packId = "test.families", revision = revision or "1", game = "FOREVER", sourceLocale = "frFR",
        metadata = O({title = "Familles", testOnly = true}), texts = texts,
        guides = A({O({guideId = "fam", titleKey = "g.title", transitions = A({O({to = O({guideId = "next"})})}), steps = A(steps)}),
            O({guideId = "next", titleKey = "n.title", internal = true, steps = A({step("n1", 1, {O({id = "n1a", type = "note", textKey = "n.s"})})})})})})
end

local function import(ns, pack)
    local tx = ns.Import.AnalyzePack(pack)
    assert(tx.ok, tx.report and tx.report.errors[1] and (tx.report.errors[1].path .. " " .. tx.report.errors[1].message))
    local result = ns.Import.Commit(tx.id, tx.conflict == "new" and "import" or "new_version")
    assert(result.ok, result.message)
end
local function route(ns) return ns.Nav.Active() end
local function cur(ns) local r = route(ns); return r.steps[r.current] end
local function settle(ns) M.RunTimers() end

-- =============================================================================
block("Moteur : activation et navigation unique")
local ns = boot({extra = gameAPI})
import(ns, familiesPack(ns))
check("Activation d'un guide de pack", ns.Nav.ActivateKey("pack:test.families/fam") and route(ns).engine == true
    and ShadsunQuestExportCharacter.activeGuide.kind == "pack" and ShadsunQuestExportCharacter.activeRoute == nil)
check("Bloc à actions multiples : texte, actions, cible depuis le PNJ (langue du client)",
    has(cur(ns).text, "Accepter la quête fictive") and has(cur(ns).text, "(+1 action(s))") and cur(ns).target == "Garde fictif"
    and #cur(ns).actionLines == 2, cur(ns).text)
check("Repère TomTom posé sur le point de l'étape", M.tomtom and M.tomtom.active > 0 and M.tomtom.arrow ~= nil)

block("Moteur : déplacement ≠ quête")
M.player.x, M.player.y = 0.9, 0.9; ns.Nav.Tick()
M.player.x, M.player.y = 0.5, 0.5; ns.Nav.Tick(); settle(ns)
check("Arrivée au point : seul le déplacement est validé, l'étape reste (quête non acceptée)",
    cur(ns).stepId == "s1" and ShadsunQuestExportCharacter.progress["test.families/fam@1"].actions.a1n.s == "complete_observed")
quest(900001, {inLog = true, objectives = {{numFulfilled = 1, numRequired = 3, finished = false}}})
M.FireEvent("QUEST_ACCEPTED", 1, 900001); settle(ns)
check("Quête acceptée (observée) : étape suivante", cur(ns).stepId == "s2", cur(ns).stepId)
check("Objectif précis : compteur affiché", cur(ns).counters == "1/3", cur(ns).counters)
M.player.x, M.player.y = 0.6, 0.6; ns.Nav.Tick(); settle(ns)
check("Arrivée sur la zone de chasse : l'objectif n'est pas validé pour autant", cur(ns).stepId == "s2")
local confirm = ns.GuideRuntime.Done(false)
check("« Fait » sur un objectif observable non rempli : confirmation demandée", confirm and confirm.needsConfirm)
quest(900001, {objectives = {{numFulfilled = 3, numRequired = 3, finished = true}}, complete = true})
M.FireEvent("QUEST_LOG_UPDATE"); settle(ns)
check("Objectif rempli : étape de remise", cur(ns).stepId == "s3")
check("Quête prête mais non rendue : pas « terminée »", cur(ns).state == "pending" and has(cur(ns).blockedReason or "", "") )
quest(900001, {turned = true, inLog = false})
M.FireEvent("QUEST_TURNED_IN", 900001); settle(ns)
local rec = ShadsunQuestExportCharacter.progress["test.families/fam@1"]
check("Remise observée ; étape Horde non applicable passée d'elle-même",
    rec.steps.s3.s == "complete_observed" and rec.steps.s4.s == "skipped_inapplicable" and cur(ns).stepId == "s5")

block("Moteur : inconnu, persistant, dépendances")
check("Condition inconnue (effet illisible) : étape « à vérifier », jamais passée seule",
    cur(ns).state == "unknown" and cur(ns).blockedReason ~= nil, cur(ns).state)
ns.GuideRuntime.Done(); settle(ns)
check("Confirmation du joueur : étape confirmée, objectif persistant suivi en parallèle",
    rec.steps.s5.s == "complete_manual" and cur(ns).stepId == "s7" and #route(ns).parallel >= 1
    and route(ns).parallel[1].stepId == "s6", cur(ns).stepId)
ns.GuideRuntime.Skip("Pas le temps (test)"); settle(ns)
check("Passer avec motif : « passée », jamais « faite »", rec.steps.s7.s == "skipped_manual" and rec.steps.s7.r == "Pas le temps (test)")
check("Prérequis (label) non rempli : étape bloquée avec la raison", cur(ns).stepId == "s8" and cur(ns).state == "blocked"
    and has(cur(ns).blockedReason, "étape 6"), cur(ns).blockedReason)
M.items[5000] = 3
M.FireEvent("BAG_UPDATE_DELAYED"); settle(ns)
check("Objectif persistant rempli : dépendance levée, guide reprend", rec.steps.s6.s == "complete_observed" and cur(ns).stepId == "s8")
M.items[5000] = 0
M.FireEvent("BAG_UPDATE_DELAYED"); settle(ns)
check("Objets vendus ensuite : l'étape figée ne recule pas", rec.steps.s6.s == "complete_observed")

block("Moteur : facultatif, zone, action inconnue, fin et transitions")
ns.GuideRuntime.Done(); settle(ns)
check("Étape facultative : suivie à part, ne bloque pas", cur(ns).stepId == "s10" and (route(ns).parallel[#route(ns).parallel] or {}).optional)
check("Vol : destination en zone, sans coordonnées inventées", cur(ns).mapID == 1437 and cur(ns).x == nil and cur(ns).arrivalZone)
ns.Nav.Tick() -- hors zone : armé / outside: armed
M.player.mapID = 1437; ns.Nav.Tick(); settle(ns)
check("Arrivée dans la zone de destination : étape suivante", cur(ns).stepId == "s11", cur(ns).stepId)
check("Action inconnue : bloquée avec explication", cur(ns).state == "blocked" and has(cur(ns).blockedReason, "non prise en charge"))
ns.GuideRuntime.Done(); settle(ns)
ns.GuideRuntime.Done(); settle(ns)
check("Fin du guide : terminé, guide suivant (interne) proposé et trouvé", route(ns).finished and route(ns).transitions
    and route(ns).transitions[1].guideId == "next" and route(ns).transitions[1].resolvable)

block("Moteur : précédent, suivant, ignorées, reprise")
ns.Store.Library() -- noop
ShadsunQuestExportCharacter.progress["test.families/fam@1"] = nil
ns.GuideRuntime.Rebuild()
quest(900001, {inLog = false, turned = false, complete = false})
check("Progression remise à zéro : première étape", cur(ns).stepId == "s1")
ns.Nav.Next()
rec = ShadsunQuestExportCharacter.progress["test.families/fam@1"]
check("Suivant : avance sans valider, journalisé « ignorée »", cur(ns).stepId == "s2" and rec.steps.s1 == nil and rec.log[1].kind == "ignored")
ns.Nav.Prev()
check("Précédent : relecture de l'étape d'avant", cur(ns).stepId == "s1" and route(ns).review)
ns.GuideRuntime.GoTo("s10")
check("Point de reprise choisi : guide repris à cette étape", cur(ns).stepId == "s10" and not route(ns).review)
for _ = 1, 3 do ns.GuideRuntime.Done(true); settle(ns) end
check("Fin atteinte avec étapes requises ignorées : signalées, guide non « terminé »",
    not route(ns).finished and route(ns).endWithGaps and route(ns).ignored > 0)

block("Moteur : langue, rechargement, suspension, révision")
ShadsunQuestExportSettings.language = "en"
ns.GuideRuntime.Rebuild()
local cursorBefore = ShadsunQuestExportCharacter.progress["test.families/fam@1"].cursor
check("Interface en anglais : titre traduit, progression inchangée", route(ns).title == "Fictional families"
    and ShadsunQuestExportCharacter.progress["test.families/fam@1"].cursor == cursorBefore)
ShadsunQuestExportCharacter.progress["test.families/fam@1"].cursor = "s1"
ns.GuideRuntime.Rebuild()
check("Texte manquant en anglais : repli sur le français", has(cur(ns).text, "Accept the fictional quest"))
M.locale = "enUS"
ns.GuideRuntime.Rebuild()
check("Ciblage : nom dans la langue du client (enUS)", cur(ns).target == "Fictional guard")
M.locale = "frFR"; ShadsunQuestExportSettings.language = "fr"
local saved = {char = ShadsunQuestExportCharacter, settings = ShadsunQuestExportSettings, library = ShadsunQuestExportLibrary}
ns = boot({extra = gameAPI}, saved)
check("Rechargement de l'interface : guide de pack et position retrouvés", route(ns) and route(ns).engine and cur(ns).stepId == "s1")
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\n1 | aller | Rives Claires #2548 | 10 10 | Perso\n#FIN"))
check("Guide personnel démarré : guide de pack suspendu, progression gardée", not route(ns).engine
    and ShadsunQuestExportCharacter.progress["test.families/fam@1"].suspended == true)
ns.Nav.ActivateKey("pack:test.families/fam")
check("Reprise du guide de pack : même position", route(ns).engine and cur(ns).stepId == "s1")
import(ns, familiesPack(ns, "2"))
local newPack = ns.Registry.Load("test.families", "2")
local migrated = ns.Progress.Migrate("test.families", "fam", "1", "2", ns.Registry.FindGuide(newPack, "fam"))
check("Nouvelle révision : migration explicite par identifiants, rien perdu", migrated and #migrated.lost == 0
    and ShadsunQuestExportCharacter.progress["test.families/fam@2"].steps.s10 ~= nil
    and ShadsunQuestExportCharacter.progress["test.families/fam@1"] ~= nil)

block("Moteur : boucle bornée et groupe")
local J = ns.Json
local loopPack = J.NewObject({schemaVersion = 1, packId = "test.loop", revision = "1", game = "FOREVER", sourceLocale = "frFR",
    texts = J.NewObject({frFR = J.NewObject({t = "Boucle", a = "Collecter", b = "Contrôle"})}),
    guides = J.NewArray({J.NewObject({guideId = "l", titleKey = "t", steps = J.NewArray({
        J.NewObject({id = "c1", order = 1, actions = J.NewArray({J.NewObject({id = "c1a", type = "note", textKey = "a"})})}),
        J.NewObject({id = "c2", order = 2, loop = J.NewObject({backTo = "c1", maxIterations = 2,
            ["while"] = J.NewObject({op = "not", arg = J.NewObject({op = "itemCountAtLeast", itemId = 7000, count = 5})})}),
            actions = J.NewArray({J.NewObject({id = "c2a", type = "note", textKey = "b"})})}),
        J.NewObject({id = "g1", order = 3, parallel = J.NewObject({kind = "group", group = "G"}), actions = J.NewArray({J.NewObject({id = "g1a", type = "note", textKey = "a"})})}),
        J.NewObject({id = "g2", order = 4, parallel = J.NewObject({kind = "group", group = "G"}), actions = J.NewArray({J.NewObject({id = "g2a", type = "note", textKey = "b"})})}),
    })})})})
import(ns, loopPack)
ns.Nav.ActivateKey("pack:test.loop/l")
ns.GuideRuntime.Done(); settle(ns); ns.GuideRuntime.Done(); settle(ns)
local lrec = ShadsunQuestExportCharacter.progress["test.loop/l@1"]
check("Boucle : condition vraie → retour au début, tour compté", cur(ns).stepId == "c1" and lrec.loops.c2 == 1)
ns.GuideRuntime.Done(); settle(ns); ns.GuideRuntime.Done(); settle(ns)
ns.GuideRuntime.Done(); settle(ns); ns.GuideRuntime.Done(); settle(ns)
check("Boucle bornée : arrêt après maxIterations, jamais infinie", cur(ns).stepId == "g1" and lrec.loops.c2 == 2
    and (has(lrec.log[1].text, "limite") or has(lrec.log[2] and lrec.log[2].text, "limite")))
check("Groupe parallèle : les étapes du groupe sont actives ensemble", #route(ns).parallel == 1 and route(ns).parallel[1].stepId == "g2")
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Fin de guide : dernière étape applicable affichée (persistant ouvert)")
local ns = boot({extra = function()
    _G.UnitFactionGroup = function() return "Alliance" end
    _G.UnitClass = function() return "Guerrier", "WARRIOR" end
    _G.C_QuestLog = {GetLogIndexForQuestID = function() return nil end, IsQuestFlaggedCompleted = function() return false end,
        IsComplete = function() return false end, GetQuestObjectives = function() return {} end, GetNumQuestLogEntries = function() return 0, 0 end, GetInfo = function() end}
end})
local Af, Of = ns.Json.NewArray, ns.Json.NewObject
local function noteStep(id, order, extra)
    local s = Of({id = id, order = order, actions = Af({Of({id = id .. "a", type = "note", textKey = "t"})})})
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
end
local endPack = Of({schemaVersion = 1, packId = "test.end", revision = "1", game = "FOREVER", sourceLocale = "frFR",
    texts = Of({frFR = Of({g = "Fin", t = "Étape"})}),
    guides = Af({Of({guideId = "e", titleKey = "g", steps = Af({
        noteStep("p1", 1, {parallel = Of({kind = "persistent"}), actions = Af({Of({id = "p1a", type = "acceptQuest", questId = 777, textKey = "t"})})}),
        noteStep("e1", 2),
        noteStep("h1", 3, {eligibility = Of({op = "factionIs", faction = "Horde"})})})})})})
local tx = ns.Import.AnalyzePack(endPack); check("Pack de fin importé", tx.ok and ns.Import.Commit(tx.id, "import").ok)
ns.Nav.ActivateKey("pack:test.end/e"); M.RunTimers()
ns.GuideRuntime.Done(); M.RunTimers()
local infoEnd = ns.GuideRuntime.Info()
check("Persistant ouvert : guide non terminé, étape affichée = dernière applicable (pas l'étape Horde)",
    infoEnd and not infoEnd.finished and ns.GuideRuntime.CurrentStepId() == "e1", ns.GuideRuntime.CurrentStepId())
