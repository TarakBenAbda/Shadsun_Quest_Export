-- =============================================================================
-- Shadsun Quest Export — tests/engine_ai.lua (chargé par run_engine_tests.lua)
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Export IA v2 (rapide, étendu, complet ciblé, fermeture des
--      dépendances, inconnues explicites, sans guide) et patchs (lecture
--      dans une réponse d'IA, validation, aperçu, application, reprise,
--      annuler, rétablir, retour arrière, idempotence, refus). Données
--      fictives uniquement.
-- EN : AI export v2 and patch tests; synthetic data only.
-- =============================================================================
local E = SQE_TESTS
local M, H = E.M, E.H
local check, note, block, boot, has, errors, lastError, findButton = H.check, H.note, H.block, H.boot, H.has, H.errors, H.lastError, H.findButton

local function gameAPI()
    M.quests, M.items, M.hearth = {}, {[5000] = 2}, nil
    _G.UnitFactionGroup = function() return "Alliance" end
    _G.UnitClass = function() return "Paladin", "PALADIN" end
    _G.UnitRace = function() return "Humain", "Human" end
    _G.UnitLevel = function() return 15 end
    _G.UnitName = function() return "Personnage Fictif" end
    _G.C_QuestLog = {
        GetLogIndexForQuestID = function(id) local q = M.quests[id]; return q and q.inLog and 3 or nil end,
        IsComplete = function(id) local q = M.quests[id]; return q and q.complete or false end,
        IsFailed = function() return false end,
        IsQuestFlaggedCompleted = function(id) local q = M.quests[id]; return q and q.turned or false end,
        GetQuestObjectives = function(id) local q = M.quests[id]; return q and q.objectives or nil end,
        GetNumQuestLogEntries = function() return 1, 1 end,
        GetInfo = function(i) if i == 1 then return {questID = 900010, title = "Quête fictive", level = 14} end end,
    }
    _G.GetItemCount = function(id) return M.items[id] or 0 end
    _G.GetBindLocation = function() return M.hearth end
    H.movementAPI()
end

local function aiPack(ns, revision)
    local J = ns.Json
    local A, O = J.NewArray, J.NewObject
    local steps = {}
    local specs = {
        {"s1", {type = "acceptQuest", questId = 900010}},
        {"s2", {type = "note"}},
        {"s3", {type = "note"}, {prerequisites = A({"s1"})}},
        {"s4", {type = "note"}, {prerequisites = A({"s3"})}},
        {"s5", {type = "note"}},
        {"s6", {type = "collectItem", itemId = 5000, count = 3}},
        {"s7", {type = "note"}},
        {"s8", {type = "note"}},
    }
    local texts = {["g.title"] = "Guide IA fictif", ["g2.title"] = "Suite fictive", ["x"] = "Suite"}
    for i, spec in ipairs(specs) do
        local action = O({id = spec[1] .. "a", textKey = spec[1]})
        for k, v in pairs(spec[2]) do action[k] = v end
        local step = O({id = spec[1], order = i, actions = A({action})})
        for k, v in pairs(spec[3] or {}) do step[k] = v end
        steps[i] = step
        texts[spec[1]] = "Étape IA " .. i
    end
    return O({schemaVersion = 1, packId = "test.ai", revision = revision or "1", game = "FOREVER", sourceLocale = "frFR",
        metadata = O({title = "Pack IA", testOnly = true}), texts = O({frFR = O(texts)}),
        guides = A({O({guideId = "g", titleKey = "g.title", transitions = A({O({to = O({guideId = "g2"})})}), steps = A(steps)}),
            O({guideId = "g2", titleKey = "g2.title", steps = A({O({id = "x1", order = 1, actions = A({O({id = "x1a", type = "note", textKey = "x"})})})})})})})
end

local function decodeExport(ns, text)
    local body = text:match("#SQE%-EXPORT v2\n(.-)\n#END$")
    return body and ns.Json.Decode(body)
end

local function hasUnknown(doc, path)
    for _, p in ipairs(doc.coverage.unknownFields) do if p == path then return true end end
    return false
end

-- =============================================================================
block("Export IA v2 : sans guide")
local ns = boot({extra = gameAPI})
local doc, text, info = ns.AIContext.Build({type = "whereAmI", mode = "quick"})
local parsed = decodeExport(ns, text)
check("Enveloppe #SQE-EXPORT v2 + JSON strict relisible", parsed ~= nil and parsed.schemaVersion == 2 and parsed.game == "FOREVER")
check("Sans guide : guide null, note explicite, contexte vide", parsed.guide == ns.Json.null and #parsed.context.upcomingSteps == 0
    and has(table.concat(parsed.coverage.notes, " "), "Aucun guide suivi"))
check("null ≠ false ≠ liste vide : foyer inconnu (null), vols inconnus ([] + couverture unknown)",
    parsed.world.hearthstone.destination == ns.Json.null and hasUnknown(parsed, "world.hearthstone.destination")
    and #parsed.world.flightPaths.known == 0 and parsed.world.flightPaths.coverage == "unknown")
check("Données absentes listées (expérience : API absente)", hasUnknown(parsed, "character.xp"))
check("Quêtes actives avec objectifs illisibles marqués null", parsed.quests.active[1].questId == 900010
    and parsed.quests.active[1].objectives == ns.Json.null)
check("Instantané mémorisé pour valider les patchs", ShadsunQuestExportCharacter.lastAIExport.snapshotId == parsed.snapshotId)
check("Aucune donnée de connexion ni clé dans l'export", not text:lower():find("password") and not text:lower():find("passphrase"))

block("Export IA v2 : guide de pack, fenêtres et dépendances")
local tx = ns.Import.AnalyzePack(aiPack(ns))
ns.Import.Commit(tx.id, "import")
ns.Nav.ActivateKey("pack:test.ai/g")
local record = ShadsunQuestExportCharacter.progress["test.ai/g@1"]
ns.GuideRuntime.GoTo("s5")
ShadsunQuestExportSettings.aiPrevious, ShadsunQuestExportSettings.aiUpcoming = 1, 1
doc, text, info = ns.AIContext.Build({type = "resync", mode = "quick", question = "Où aller ?"})
parsed = decodeExport(ns, text)
local function ids(list) local out = {} for _, s in ipairs(list) do out[#out + 1] = s.id or s.stepId end return table.concat(out, ",") end
check("Rapide : fenêtre réglable (1 avant, 1 après)", ids(parsed.context.previousSteps) == "s4" and ids(parsed.context.upcomingSteps) == "s5,s6",
    ids(parsed.context.previousSteps) .. " | " .. ids(parsed.context.upcomingSteps))
check("Fermeture transitive des prérequis hors fenêtre (s4 → s3 → s1)", has(ids(parsed.context.dependencyClosure), "s3")
    and has(ids(parsed.context.dependencyClosure), "s1") and parsed.context.dependencyClosure[1].outsideWindow == true)
check("Guide : identifiants, révision, empreinte, étape courante", parsed.guide.packId == "test.ai" and parsed.guide.revision == "1"
    and #parsed.guide.contentHash == 64 and parsed.guide.currentStepId == "s5")
check("Étapes : état, actions typées, texte résolu", parsed.context.upcomingSteps[2].actions[1].type == "collectItem"
    and parsed.context.upcomingSteps[1].actions[1].text == "Étape IA 5" and parsed.context.upcomingSteps[1].state ~= nil)
check("Objets cités par les étapes : quantité observée", parsed.inventory.relevantItems[1].itemId == 5000 and parsed.inventory.relevantItems[1].count == 2)
check("Transition vers le guide suivant indiquée", parsed.context.nextGuide.guideId == "g2" and parsed.context.nextGuide.inLibrary == true)
check("Demande, question et préférences", parsed.request.type == "resync" and parsed.request.question == "Où aller ?"
    and parsed.preferences.strategy == "realign")
doc, text = ns.AIContext.Build({mode = "extended"})
parsed = decodeExport(ns, text)
check("Étendu : guide complet (8 étapes)", #parsed.context.previousSteps + #parsed.context.upcomingSteps == 8)
doc, text, info = ns.AIContext.Build({mode = "full"})
parsed = decodeExport(ns, text)
check("Complet ciblé : guide suivant inclus avec ses étapes", parsed.context.relatedGuides[1].guideId == "g2"
    and parsed.context.relatedGuides[1].steps[1].id == "x1")
note(("Taille des exports : %d octets (complet ciblé, 2 guides fictifs)"):format(info.bytes))
local contract = ShadsunQuestExportCharacter.lastAIExport
ShadsunQuestExportSettings.aiPrevious, ShadsunQuestExportSettings.aiUpcoming = 20, 60

-- =============================================================================
block("Patch : lecture dans une réponse d'IA")
local function patchText(fields)
    local J = ns.Json
    local base = J.NewObject({packId = "test.ai", guideId = "g", revision = "1", contentHash = contract.contentHash,
        snapshotId = contract.snapshotId, stepId = "s5"})
    local p = J.NewObject({schemaVersion = 1, patchId = "p-test-1", base = base, title = "Réalignement fictif",
        reason = "Foyer à vérifier", operations = J.NewArray({
            J.NewObject({op = "CHECKPOINT", stepId = "s5"}),
            J.NewObject({op = "INSERT_BEFORE", anchorStepId = "s5", steps = J.NewArray({J.NewObject({id = "p001",
                actions = J.NewArray({J.NewObject({id = "p001a", type = "note", text = "Vérifier le foyer dans le jeu.", completion = "manual"})})})})}),
            J.NewObject({op = "REQUIRE", stepId = "s5", condition = J.NewObject({op = "hearthDestinationKnown"}), onUnknown = "block"}),
            J.NewObject({op = "RESUME", guideId = "g", stepId = "s5"}),
        }), warnings = J.NewArray({"Aucun trajet alternatif vérifié."})})
    for k, v in pairs(fields or {}) do p[k] = v end
    return "Voici mon analyse : ton foyer est inconnu.\n\n```text\n#SQE-GUIDE-PATCH v1\n" .. J.Encode(p) .. "\n#END\n```\nBon jeu !", p
end
local answer = patchText()
local value, err, meta = ns.PatchParser.Parse(answer)
check("Explication et balises de code autour du bloc ignorées", value ~= nil and meta.preamble == true, err and err.message)
local report = ns.PatchValidator.Validate(value)
check("Validation locale : patch valide, pas de revalidation requise", report.ok and not report.needsRevalidation,
    report.errors[1] and report.errors[1].message)
local preview = table.concat(report.preview, "\n")
check("Aperçu : ajout, condition, reprise et point de reprise", has(preview, "+ 5. [p001]") and has(preview, "condition ajoutée")
    and has(preview, "reprise") and has(preview, "point de reprise"), preview)
local libraryJson = ShadsunQuestExportLibrary.packs["test.ai"].revisions["1"].json
check("Analyse seule : rien n'est appliqué", ns.PatchEngine.Info("test.ai/g@1").active == 0 and #ns.Nav.Active().steps == 8)

block("Patch : application, exécution, reprise")
local result = ns.PatchEngine.Apply(report)
local route = ns.Nav.Active()
check("Appliqué : étape temporaire insérée et devenue l'étape en cours", result.ok and #route.steps == 9
    and route.steps[route.current].stepId == "p001", result.message)
check("Guide de référence intact (données du pack inchangées)", ShadsunQuestExportLibrary.packs["test.ai"].revisions["1"].json == libraryJson)
check("Point de reprise de la progression et journal", #record.checkpoints >= 1 and ns.PatchEngine.Journal("test.ai/g@1")[1].kind == "applied")
ns.GuideRuntime.Done(true)
route = ns.Nav.Active()
check("Étape suivante : condition du patch inconnue (foyer) → bloque, avec raison", route.steps[route.current].stepId == "s5"
    and route.steps[route.current].state == "unknown" and has(route.steps[route.current].blockedReason or "", "condition du patch"))
M.hearth = "Ville fictive"
ns.GuideRuntime.Evaluate(true)
route = ns.Nav.Active()
check("Foyer connu : la condition est remplie, l'étape redevient à faire", route.steps[route.current].state == "pending")
check("Ré-appliquer le même patch : idempotent", ns.PatchEngine.Apply(report).unchanged == true and ns.PatchEngine.Info("test.ai/g@1").active == 1)
local _, other = patchText({title = "Autre contenu"})
local conflict = ns.PatchValidator.Validate(other)
check("Même identifiant, contenu différent : refusé", (not conflict.ok or not ns.PatchEngine.Apply(conflict).ok)
    and ns.PatchEngine.Info("test.ai/g@1").active == 1)

block("Patch : annuler, rétablir, revenir en arrière")
result = ns.PatchEngine.Undo("test.ai/g@1")
route = ns.Nav.Active()
check("Annuler : surcouche retirée, guide d'origine (8 étapes), curseur valide", result.ok and #route.steps == 8
    and route.steps[route.current].stepId == "s5")
result = ns.PatchEngine.Redo("test.ai/g@1")
check("Rétablir : patch remis", result.ok and #ns.Nav.Active().steps == 9)
result = ns.PatchEngine.Rollback("test.ai/g@1")
check("Revenir à l'état d'avant : surcouche retirée et progression restaurée", result.ok and #ns.Nav.Active().steps == 8
    and record.cursor == "s5" and record.steps.p001 == nil)

block("Patch : reprise vers une étape plus loin (étapes contournées non faites)")
local J = ns.Json
local _, jump = patchText({patchId = "p-jump", operations = J.NewArray({
    J.NewObject({op = "INSERT_BEFORE", anchorStepId = "s5", steps = J.NewArray({J.NewObject({id = "j1",
        actions = J.NewArray({J.NewObject({id = "j1a", type = "note", text = "Trajet temporaire", completion = "manual"})})})})}),
    J.NewObject({op = "RESUME", guideId = "g", stepId = "s7"})})})
report = ns.PatchValidator.Validate(jump)
ns.PatchEngine.Apply(report)
ns.GuideRuntime.Done(true)
route = ns.Nav.Active()
check("Après les étapes temporaires : reprise à s7, s5 et s6 non marquées faites", route.steps[route.current].stepId == "s7"
    and record.steps.s5 == nil and record.steps.s6 == nil, route.steps[route.current].stepId)
ns.PatchEngine.Rollback("test.ai/g@1")

block("Patch : refus (aucune application partielle)")
local function refused(fields, code, label)
    local _, p = patchText(fields)
    local r = ns.PatchValidator.Validate(p)
    local found = false
    for _, e in ipairs(r.errors) do if e.code == code then found = true end end
    check(label, not r.ok and found, r.errors[1] and (r.errors[1].code .. " " .. r.errors[1].message) or "accepté")
    return r
end
local before = #ns.Nav.Active().steps
refused({base = J.NewObject({packId = "test.ai", guideId = "g", revision = "1", contentHash = string.rep("0", 64), snapshotId = contract.snapshotId})},
    "stale_reference", "Référence obsolète (empreinte différente) : refusé")
refused({operations = J.NewArray({J.NewObject({op = "TELEPORT", stepId = "s5"})})}, "unknown_operation", "Opération inconnue : refusée")
refused({operations = J.NewArray({J.NewObject({op = "NOTE", id = "n1", anchorStepId = "s5", text = "x", color = "red"})})}, "unknown_field", "Champ inconnu : refusé")
refused({operations = J.NewArray({J.NewObject({op = "SKIP", stepId = "s3", reason = "trop long"})})}, "dependency_required",
    "Sauter une étape dont une autre dépend : refusé")
refused({operations = J.NewArray({J.NewObject({op = "MOVE", stepId = "s4", beforeStepId = "s3"})})}, "dependency_order",
    "Déplacer une étape avant son prérequis : refusé")
refused({operations = J.NewArray({J.NewObject({op = "INSERT_AFTER", anchorStepId = "s2", steps = J.NewArray({J.NewObject({id = "s3",
    actions = J.NewArray({J.NewObject({id = "zz", type = "note", text = "x"})})})})})})}, "duplicate_id", "Identifiant en double : refusé")
refused({operations = J.NewArray({J.NewObject({op = "REQUIRE", stepId = "s5", condition = J.NewObject({op = "factionIs", faction = "Horde"})})})},
    "faction_mismatch", "Faction incohérente avec le personnage : refusée")
refused({operations = J.NewArray({J.NewObject({op = "REQUIRE", stepId = "s5", condition = J.NewObject({op = "false"})})})},
    "impossible_condition", "Condition impossible : refusée")
refused({operations = J.NewArray({J.NewObject({op = "WAYPOINT", id = "w1", anchorStepId = "s5", label = "Repère",
    coords = J.NewObject({kind = "map_percent", mapId = 2548, x = 150, y = 20})})})}, "invalid_coordinates", "Coordonnées invalides : refusées")
refused({operations = J.NewArray({J.NewObject({op = "INSERT_BEFORE", anchorStepId = "zz9", steps = J.NewArray({J.NewObject({id = "q1",
    actions = J.NewArray({J.NewObject({id = "q1a", type = "note", text = "x"})})})})})})}, "missing_reference", "Ancre inconnue : refusée")
local hostile = answer:gsub("Vérifier le foyer dans le jeu%.", "/run DoEmote('dance')")
local hv, herr = ns.PatchParser.Parse(hostile)
check("Tentative de code dans un texte : refusée à la lecture", hv == nil and herr.code == "code_attempt", herr and herr.message)
check("Rien n'a été appliqué après les refus", #ns.Nav.Active().steps == before and ns.PatchEngine.Info("test.ai/g@1").active == 0)

block("Patch : avertissements")
local _, unverified = patchText({patchId = "p-way", operations = J.NewArray({J.NewObject({op = "WAYPOINT", id = "w2", anchorStepId = "s5",
    label = "Repère du pont", coords = J.NewObject({kind = "map_percent", mapId = 2548, x = 40, y = 41, verification = "unverified"})})})})
report = ns.PatchValidator.Validate(unverified)
local warned = false
for _, w in ipairs(report.warnings) do if w.code == "unverified_coordinates" then warned = true end end
check("Repère non vérifié : accepté avec avertissement", report.ok and warned)
ns.PatchEngine.Apply(report)
route = ns.Nav.Active()
local wstep = route.steps[route.current]
check("Repère non vérifié : présenté comme non vérifié, confirmation manuelle", wstep.stepId == "w2" and has(wstep.text, "(point non vérifié)")
    and not wstep.arrivalPoint, wstep.text)
ns.PatchEngine.Rollback("test.ai/g@1")
local _, old = patchText({patchId = "p-old", base = J.NewObject({packId = "test.ai", guideId = "g", revision = "1",
    contentHash = contract.contentHash, snapshotId = "snap-ancien", stepId = "s5"})})
report = ns.PatchValidator.Validate(old)
check("Instantané différent : valide mais revalidation demandée", report.ok and report.needsRevalidation)

block("Interface : export IA et patchs")
ns.ShowGuidesView("ai")
check("Sous-onglets Export IA et Patchs", findButton("Export IA") and findButton("Patchs"))
findButton("Générer l'export"):Click()
local aiText = ns.AIExportView().box:GetText()
check("Générer : consigne + export v2 dans la zone, informations affichées", has(aiText, "CONSIGNE") and has(aiText, "#SQE-EXPORT v2")
    and has(ns.AIExportView().info.__text, "Export v2 prêt"))
ns.OpenPatchText(patchText({patchId = "p-ui", base = J.NewObject({packId = "test.ai", guideId = "g", revision = "1",
    contentHash = contract.contentHash, snapshotId = "snap-ancien", stepId = "s5"})}))
local pv = ns.PatchView()
check("Coller une réponse : analyse et aperçu affichés", pv.report and pv.report.ok and has(pv.reportBox:GetText(), "Aperçu des changements"))
pv.applyButton:Click()
check("Instantané différent : premier clic = demande de confirmation", ns.PatchEngine.Info("test.ai/g@1").active == 0
    and has(pv.reportBox:GetText(), "clique de nouveau"))
pv.applyButton:Click()
check("Second clic : patch appliqué", ns.PatchEngine.Info("test.ai/g@1").active == 1)
findButton("Annuler le dernier patch"):Click()
check("Bouton Annuler : patch retiré", ns.PatchEngine.Info("test.ai/g@1").active == 0)
ns.ShowGuidesView("import")
local importer = ns.GuideImporter()
importer.box:SetText(answer:gsub("|", "||"))
findButton("Analyser"):Click(); M.RunTimers()
check("Un patch collé dans Importer ouvre le sous-onglet Patchs", ns.PatchView().report ~= nil)
local overflow = H.overflowingButtons()
check("Aucun texte de bouton qui dépasse", #overflow == 0, table.concat(overflow, " ; "))
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Patch : même identifiant, contenu différent (application directe)")
local applied = ns.PatchEngine.Store("test.ai/g@1", true)
applied.active[1] = {patchId = "p-dup", title = "x", json = "{}", hash = "aaa"}
local fake = {ok = true, target = {packId = "test.ai", guideId = "g", revision = "1", gkey = "test.ai/g@1"},
    patch = ns.Json.NewObject({schemaVersion = 1, patchId = "p-dup", operations = ns.Json.NewArray({})})}
check("Identifiant déjà actif avec un autre contenu : refusé", not ns.PatchEngine.Apply(fake).ok and #applied.active == 1)
applied.active = {}

block("Interface IA : anglais (client enUS)")
ns = boot({extra = gameAPI, locale = "enUS"})
ns.ShowGuidesView("ai")
check("Sous-onglets traduits (AI export, Patches)", findButton("AI export") and findButton("Patches") and findButton("Generate export"))
ns.ShowGuidesView("patches")
check("Boutons de patch traduits", findButton("Apply patch") and findButton("Undo last patch") and findButton("Back to previous state"))
local enDoc, enText = ns.AIContext.Build({type = "explain"})
check("Consigne et libellé de demande en anglais", has(ns.AIContext.PromptText(), "INSTRUCTION") and enDoc.request.label == "Explain the steps")
local enOverflow = H.overflowingButtons()
check("Aucun texte de bouton qui dépasse (anglais)", #enOverflow == 0, table.concat(enOverflow, " ; "))
check("Aucune erreur interceptée (anglais)", errors(ns) == 0, lastError(ns))
