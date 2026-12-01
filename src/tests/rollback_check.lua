-- =============================================================================
-- Shadsun Quest Export — tests/rollback_check.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Contrôle du retour arrière 2.0 → 1.7.8 → 2.0 sur client simulé.
--      Usage : lua5.1 rollback_check.lua <dossier ShadsunQuestExport 1.7.8>
--      (par exemple une copie extraite de la branche main ou du zip 1.7.8).
-- EN : Rollback check 2.0 → 1.7.8 → 2.0 on the simulated client.
-- =============================================================================
local HERE = arg[0]:match("^(.*[/\\])") or "./"
local OLD = assert(arg[1], "dossier de l'add-on 1.7.8 attendu")
local NEW = HERE .. "../../ShadsunQuestExport"
local M = dofile(HERE .. "wowmock.lua")
local H2 = dofile(HERE .. "harness.lua")(HERE, NEW, M)
local H1 = dofile(HERE .. "harness.lua")(HERE, OLD, M)
local passed, failed = 0, 0
local function check(label, ok, detail)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print((ok and "  OK    " or "  ÉCHEC ") .. label .. ((not ok and detail) and (" — " .. tostring(detail)) or ""))
end

-- 1. Version 2.0 : 100 guides personnels, un pack, une progression.
local ns = H2.boot()
for i = 1, 100 do
    ns.Nav.Save(ns.Route.Parse(("#SQE-ITINERAIRE v1\ntitre: Guide %03d\n1 | aller | Rives Claires #2548 | 10 10 | Lac\n#FIN"):format(i)))
end
local J = ns.Json
local pack = J.NewObject({schemaVersion = 1, packId = "test.rollback", revision = "1", game = "FOREVER", sourceLocale = "frFR",
    texts = J.NewObject({frFR = J.NewObject({t = "Retour", n = "Note"})}),
    guides = J.NewArray({J.NewObject({guideId = "g", titleKey = "t", steps = J.NewArray({
        J.NewObject({id = "s1", order = 1, actions = J.NewArray({J.NewObject({id = "a1", type = "note", textKey = "n"})})}),
        J.NewObject({id = "s2", order = 2, actions = J.NewArray({J.NewObject({id = "a2", type = "note", textKey = "n"})})})})})})})
local tx = ns.Import.AnalyzePack(pack)
ns.Import.Commit(tx.id, "import")
ns.Nav.ActivateKey("pack:test.rollback/g")
ns.GuideRuntime.Done(true)
local sv = {char = ShadsunQuestExportCharacter, settings = ShadsunQuestExportSettings, library = ShadsunQuestExportLibrary,
    turnIns = ShadsunQuestExportTurnIns}
check("2.0 : 100 guides, pack importé, progression enregistrée", #sv.char.routes == 100 and sv.library.packs["test.rollback"] ~= nil
    and sv.char.progress["test.rollback/g@1"].steps.s1 ~= nil)

-- 2. Retour à 1.7.8 avec les mêmes sauvegardes.
local old = H1.boot(nil, sv)
check("1.7.8 : se charge sans erreur", old ~= nil and (old.diag and old.diag.errors or 0) == 0)
check("1.7.8 : les 100 guides personnels sont lisibles au chargement", #old.Nav.Routes() == 100, #old.Nav.Routes())
print("  INFO  Dans le jeu, 1.7.8 ne déclare pas ShadsunQuestExportLibrary : la bibliothèque des packs du compte n'est pas réécrite par 1.7.8 (packs à réimporter, ou sauvegarde WTF à remettre).")
local after = {char = ShadsunQuestExportCharacter, settings = ShadsunQuestExportSettings, library = sv.library, turnIns = ShadsunQuestExportTurnIns}
check("1.7.8 : progression des packs encore présente dans la sauvegarde", after.char.progress and after.char.progress["test.rollback/g@1"] ~= nil)

-- 3. Retour à 2.0 : rien n'est perdu.
local again = H2.boot(nil, after)
check("Retour à 2.0 : 100 guides, pack et progression retrouvés", #again.Nav.Routes() == 100 and ShadsunQuestExportLibrary.packs["test.rollback"] ~= nil
    and ShadsunQuestExportCharacter.progress["test.rollback/g@1"].steps.s1 ~= nil)
check("Retour à 2.0 : aucune erreur", (again.diag and again.diag.errors or 0) == 0)

-- 4. Limite connue de 1.7.8 : en enregistrant un nouveau guide, elle ne garde que 30 guides.
local old2 = H1.boot(nil, {char = ShadsunQuestExportCharacter, settings = ShadsunQuestExportSettings, library = ShadsunQuestExportLibrary})
old2.Nav.Save(old2.Route.Parse("#SQE-ITINERAIRE v1\ntitre: Nouveau\n1 | aller | Rives Claires #2548 | 10 10 | Lac\n#FIN"))
print(("  INFO  1.7.8 : après « Enregistrer comme guide », %d guides restent (plafond de 1.7.8)"):format(#old2.Nav.Routes()))

print(("Résultat : %d réussis, %d échoués (client simulé)"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
