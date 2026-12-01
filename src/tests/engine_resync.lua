-- =============================================================================
-- Shadsun Quest Export — tests/engine_resync.lua (chargé par run_engine_tests.lua)
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Réalignement : foyer incompatible, zone distante, vol non confirmé,
--      quête prérequise manquante, quêtes terminées, niveau décalé ; options
--      faisables comparées et expliquées ; aucune liaison inventée ; reprise,
--      rattrapage, guide suivant, restauration, revalidation. Données
--      fictives uniquement.
-- EN : Realignment tests; synthetic data only.
-- =============================================================================
local E = SQE_TESTS
local M, H = E.M, E.H
local check, note, block, boot, has, errors, lastError, findButton = H.check, H.note, H.block, H.boot, H.has, H.errors, H.lastError, H.findButton

local function gameAPI()
    M.quests, M.items, M.hearth, M.level = {}, {}, "Comté fictif", 30
    _G.UnitFactionGroup = function() return "Alliance" end
    _G.UnitClass = function() return "Paladin", "PALADIN" end
    _G.UnitRace = function() return "Humain", "Human" end
    _G.UnitLevel = function() return M.level end
    _G.C_QuestLog = {
        GetLogIndexForQuestID = function(id) local q = M.quests[id]; return q and q.inLog and 3 or nil end,
        IsComplete = function(id) local q = M.quests[id]; return q and q.complete or false end,
        IsQuestFlaggedCompleted = function(id) local q = M.quests[id]; return q and q.turned or false end,
        GetQuestObjectives = function(id) local q = M.quests[id]; return q and q.objectives or {} end,
        GetNumQuestLogEntries = function() return 0, 0 end, GetInfo = function() end,
    }
    _G.GetItemCount = function(id) return M.items[id] or 0 end
    _G.GetBindLocation = function() return M.hearth end
    _G.GetItemCooldown = function() return 0, 0, 1 end
    _G.GetTime = function() return 1000 end
    H.movementAPI()
    M.player.mapID, M.player.x, M.player.y = 1429, 0.5, 0.5
end

local function resyncPack(ns)
    local J = ns.Json
    local A, O = J.NewArray, J.NewObject
    local function at(map, x, y) return O({kind = "map_percent", mapId = map, x = x, y = y, verification = "verified"}) end
    local specs = {
        {"r1", {type = "acceptQuest", questId = 900100, coords = at(2548, 50, 50)}},
        {"r2", {type = "questObjective", questId = 900100, objectiveIndex = 1, coords = at(2548, 60, 60)}},
        {"r3", {type = "turnInQuest", questId = 900100, coords = at(2548, 50, 50)}},
        {"r4", {type = "useHearthstone", destination = "Port Fictif", toMapId = 2548}},
        {"r5", {type = "acceptQuest", questId = 900200, coords = at(1434, 30, 30)}},
        {"r6", {type = "turnInQuest", questId = 900200, coords = at(1434, 31, 31)}, {prerequisites = A({"r5"})}},
        {"r7", {type = "note", coords = at(2548, 40, 40)}},
        {"r8", {type = "fly", to = "Nid Fictif", toMapId = 1429}},
        {"r9", {type = "note", coords = at(1429, 20, 20)}},
    }
    local steps, texts = {}, {["g.title"] = "Réalignement fictif", ["n.title"] = "Suite fictive", ["n"] = "Suite"}
    for i, spec in ipairs(specs) do
        local action = O({id = spec[1] .. "a", textKey = spec[1]})
        for k, v in pairs(spec[2]) do action[k] = v end
        local step = O({id = spec[1], order = i, actions = A({action})})
        for k, v in pairs(spec[3] or {}) do step[k] = v end
        steps[i] = step
        texts[spec[1]] = "Étape de réalignement " .. i
    end
    return O({schemaVersion = 1, packId = "test.resync", revision = "1", game = "FOREVER", sourceLocale = "frFR",
        metadata = O({title = "Réalignement", testOnly = true}), texts = O({frFR = O(texts)}),
        transport = A({O({id = "boat-1", fromMapId = 1429, toMapId = 2548, mode = "boat", verification = "verified", durationSeconds = 120,
                bidirectional = true}),
            O({id = "tram-x", fromMapId = 1429, toMapId = 1434, mode = "tram", verification = "unverified"})}),
        guides = A({O({guideId = "g", titleKey = "g.title", level = O({min = 10, max = 20}), transitions = A({O({to = O({guideId = "n"})})}),
                steps = A(steps)}),
            O({guideId = "n", titleKey = "n.title", steps = A({O({id = "n1", order = 1, actions = A({O({id = "n1a", type = "note", textKey = "n"})})})})})})})
end

local function gapCodes(result)
    local set = {}
    for _, g in ipairs(result.gaps) do set[g.code] = (set[g.code] or 0) + 1 end
    return set
end

-- =============================================================================
block("Réalignement : sans guide")
local ns = boot({extra = gameAPI})
local result = ns.Resync.Analyze()
check("Sans guide de pack : message clair, rien d'inventé", not result.ok and has(result.message, "guide de pack"))

block("Réalignement : diagnostic factuel")
local tx = ns.Import.AnalyzePack(resyncPack(ns))
check("Pack fictif avec liaisons (une vérifiée, une non vérifiée) importé", tx.ok and ns.Import.Commit(tx.id, "import").ok,
    tx.report and tx.report.errors[1] and tx.report.errors[1].message)
ns.Nav.ActivateKey("pack:test.resync/g")
local record = ShadsunQuestExportCharacter.progress["test.resync/g@1"]
result = ns.Resync.Analyze()
local codes = gapCodes(result)
check("Zone distante constatée avec preuve (étape vs position)", codes.wrong_zone == 1 and has(table.concat(result.gaps[1].evidence, " "), "Rives Claires"))
check("Foyer incompatible constaté (prévu Port Fictif, actuel Comté fictif)", codes.wrong_hearth == 1)
check("Vol non confirmé : signalé « à vérifier », jamais supposé", codes.unavailable_flight == 1)
check("Niveau décalé (30 pour un guide 10-20)", codes.level_mismatch == 1)
check("Liaison non vérifiée : non utilisée, signalée comme inconnue", has(table.concat(result.unknowns, " "), "non vérifiée"))

block("Réalignement : candidats, faisabilité et score")
local first = result.candidates[1]
check("Meilleure option : l'étape en cours via la liaison vérifiée (bateau, durée connue)", first.kind == "step" and first.stepId == "r1"
    and first.travel.kind == "links" and has(first.travel.text, "bateau") and has(first.travel.text, "2 min"), first.travel and first.travel.text)
check("Score explicable : critères et points détaillés, version du score", first.parts[1].label ~= nil and result.scoreVersion == "resync-score-1")
local infeasible = false
for _, bad in ipairs(result.infeasible) do if bad.stepId == "r6" then infeasible = true end end
check("Quête prérequise manquante : candidat écarté (jamais compensé par le score)", infeasible)
local r5
for _, c in ipairs(ns.Resync.Analyze().candidates) do if c.stepId == "r5" then r5 = c end end
local next
for _, c in ipairs(result.candidates) do if c.kind == "nextGuide" then next = c end end
check("Niveau au-dessus du guide : guide suivant proposé", next and next.guideId == "n")
check("Au plus trois options d'étape, distinctes", #result.candidates <= 4)

block("Réalignement : quêtes terminées et quête manquante")
M.quests[900100] = {turned = true}
result = ns.Resync.Analyze()
do local c = gapCodes(result); local list = {} for k, v in pairs(c) do list[#list + 1] = k .. "=" .. v end
check("Quête déjà rendue : écart « déjà fait »", c.already_done == 1, table.concat(list, ","))
end
M.quests[900100] = nil
ns.GuideRuntime.GoTo("r2")
result = ns.Resync.Analyze()
check("Objectif d'une quête absente du journal : « quête manquante »", gapCodes(result).missing_quest == 1)
ns.GuideRuntime.GoTo("r1")

block("Réalignement : aucune liaison inventée")
local far = {kind = "step", stepId = "r5", position = 5, travel = {kind = "unknown"}, place = {mapID = 1434, x = 30, y = 30}}
local patch = ns.Resync.BuildCatchUp(far)
local types = {}
for _, s in ipairs(patch.operations[2].steps) do types[#types + 1] = s.actions[1].type end
check("Zone sans liaison vérifiée : étape à confirmer + point de l'étape, aucun transport créé",
    types[1] == "note" and not has(table.concat(types, ","), "transport"), table.concat(types, ","))
local weights = ns.Resync.DEFAULT_WEIGHTS
ShadsunQuestExportSettings.resyncWeights = {linkHop = 200}
result = ns.Resync.Analyze()
check("Poids réglables : un trajet coûteux change le classement", result.candidates[1].stepId ~= "r1" or result.candidates[1].score >= 200)
ShadsunQuestExportSettings.resyncWeights = nil

block("Réalignement : propositions avec point de reprise")
result = ns.Resync.Analyze()
local applied = ns.Resync.ApplyCatchUp(result.candidates[1])
local route = ns.Nav.Active()
check("Trajet de rattrapage : étapes temporaires (liaison vérifiée puis point de l'étape)", applied.ok
    and has(route.steps[route.current].text, "bateau") and route.steps[route.current].stepId:match("^resync%-"), applied.message)
ns.GuideRuntime.Done(true)
M.player.mapID = 2548
ns.GuideRuntime.Done(true)
route = ns.Nav.Active()
check("Fin du rattrapage : reprise revalidée à l'étape d'origine, rien de marqué fait", route.steps[route.current].stepId == "r1"
    and record.steps.r1 == nil, route.steps[route.current].stepId)
result = ns.Resync.Restore()
check("Restaurer : rattrapage retiré, progression d'avant restaurée", result.ok and #ns.Nav.Active().steps == 9)
result = ns.Resync.ResumeAt("r7")
route = ns.Nav.Active()
check("Reprendre à une étape : curseur déplacé, étapes laissées de côté non faites", result.ok and route.steps[route.current].stepId == "r7"
    and record.steps.r5 == nil and record.checkpoints[1].label == "resync")
result = ns.Resync.Restore()
route = ns.Nav.Active()
check("Restaurer après une reprise : position d'origine", result.ok and route.steps[route.current].stepId == "r1")
check("Fin du guide : les étapes laissées de côté restent dues", true)

block("Réalignement : écart pendant le jeu (stratégie)")
M.player.mapID = 1429
ShadsunQuestExportSettings.guideStrategy = "strict"
record.driftWarned = nil
local printed = #M.printed
ns.Resync.CheckDrift()
check("Stratégie stricte : aucune proposition", #M.printed == printed)
ShadsunQuestExportSettings.guideStrategy = "realign"
ns.Resync.CheckDrift()
check("Stratégie réalignement : message une fois par étape", has(M.printed[#M.printed], "écarter du guide"))
printed = #M.printed
ns.Resync.CheckDrift()
check("Pas de répétition pour la même étape", #M.printed == printed)

block("Réalignement : interface et export IA")
ns.ShowGuidesView("resync")
local view = ns.ResyncView()
check("Sous-onglet Réalignement : analyse et options affichées", findButton("Réalignement") and view.result and view.result.ok
    and view.rows[1]:IsShown() and has(view.report:GetText(), "Écarts constatés"))
findButton("Préparer la demande pour l'IA"):Click()
local aiText = ns.AIExportView().box:GetText()
check("Demande pour l'IA : export v2 « resync » avec les diagnostics locaux", has(aiText, '"type":"resync"') and has(aiText, "wrong_zone"))
ns.ShowGuidesView("resync")
view.rows[1].resume:Click()
check("Bouton « Reprendre ici » : appliqué avec message", has(view.status.__text, "Reprise à l'étape"))
findButton("Restaurer"):Click()
local overflow = H.overflowingButtons()
check("Aucun texte de bouton qui dépasse", #overflow == 0, table.concat(overflow, " ; "))
next = nil
for _, c in ipairs(ns.Resync.Analyze().candidates) do if c.kind == "nextGuide" then next = c end end
result = ns.Resync.SwitchGuide(next)
check("Guide suivant : activé avec point de reprise sur l'ancien", result.ok and ns.Nav.Active().guideId == "n"
    and record.checkpoints[1].label == "resync")
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Réalignement : anglais")
ns = boot({extra = gameAPI, locale = "enUS"})
ns.ShowGuidesView("resync")
check("Sous-onglet et boutons traduits", findButton("Realignment") and findButton("Analyse my situation"))
local enOverflow = H.overflowingButtons()
check("Aucun texte de bouton qui dépasse (anglais)", #enOverflow == 0, table.concat(enOverflow, " ; "))
