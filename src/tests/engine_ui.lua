-- =============================================================================
-- Shadsun Quest Export — tests/engine_ui.lua (chargé par run_engine_tests.lua)
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Interface 2.0 : bibliothèque (vide à l'installation, recherche,
--      dossiers, filtres, liste virtualisée), import par collage, aperçu,
--      cadre de suivi (Fait, Passer), listes déroulantes. Données fictives.
-- EN : 2.0 UI tests; synthetic data only.
-- =============================================================================
local E = SQE_TESTS
local M, H = E.M, E.H
local check, note, block, boot, has, errors, lastError, findButton = H.check, H.note, H.block, H.boot, H.has, H.errors, H.lastError, H.findButton

local function readFile(path)
    local handle = assert(io.open(path, "rb"))
    local text = handle:read("*a")
    handle:close()
    return text
end

local function visibleRows(list)
    local count = 0
    for _, row in ipairs(list.rows) do if row:IsShown() then count = count + 1 end end
    return count
end

-- =============================================================================
block("Interface : bibliothèque sur installation neuve")
local ns = boot({extra = function() H.richAPI(); H.tomtomAPI(); H.movementAPI() end})
local panel = ns.ShowTab("guides")
check("Sous-onglets Bibliothèque, Aperçu, Importer présents", findButton("Bibliothèque") and findButton("Aperçu") and findButton("Importer"))
check("Bibliothèque vide affichée avec une aide", #panel.entries == 0 and has(panel.statusText.__text, "Bibliothèque vide"))

block("Interface : import par collage")
ns.ShowGuidesView("import")
local importer = ns.GuideImporter()
local fixture = readFile(E.HERE .. "fixtures/demo_pack.json")
importer.box:SetText(("#SQE-GUIDE-PACK v1\n" .. fixture .. "\n#END"):gsub("|", "||"))
findButton("Analyser"):Click()
M.RunTimers()
check("Analyse découpée : aperçu affiché (pack, langues, données ≠ parcours vérifié)", importer.tx and importer.tx.ok
    and has(importer.report.__text, "example.synthetic") and has(importer.report.__text, "enUS") and has(importer.report.__text, "vérifié en jeu"),
    importer.report.__text)
importer.commitButton:Click()
check("Importer : pack enregistré, message de confirmation", ShadsunQuestExportLibrary.packs["example.synthetic"] ~= nil
    and has(importer.report.__text, "Pack importé"))
importer.box:SetText('#SQE-GUIDE-PACK v1\n{"schemaVersion":1,"packId":"bad","revision":"1","game":"FOREVER","sourceLocale":"frFR","texts":{},"guides":[{"guideId":"g","titleKey":"t","steps":[{"id":"a","order":1,"actions":[{"id":"x","type":"note"}],"prerequisites":["zz"]}]}]}\n#END')
findButton("Analyser"):Click(); M.RunTimers()
check("Pack invalide : erreurs par chemin, quarantaine proposée, import impossible", importer.tx and not importer.tx.ok
    and has(importer.report.__text, "$.guides[0].steps[0].prerequisites[0]") and findButton("Mettre en quarantaine"):IsShown()
    and not importer.commitButton:IsEnabled())
findButton("Annuler l'import"):Click()

block("Interface : collage rapide d'un gros texte (sans gel)")
-- Fragments collés sans retours à la ligne, caractère par caractère dans la même image (OnChar).
-- Fragments pasted without line breaks, character by character within one frame (OnChar).
local big = table.concat(ns.Import.Fragment("#SQE-GUIDE-PACK v1\n" .. string.rep(" ", 1500) .. fixture .. "\n#END", 1024), "\n"):gsub("\n", "")
findButton("Coller"):Click()
check("Zone de collage limitée en octets (aperçu seulement)", importer.box.__maxBytes == 2000, importer.box.__maxBytes)
for i = 1, #big do
    local b = big:byte(i)
    if b < 0x80 or b >= 0xC0 then
        local j = i + 1
        while j <= #big and big:byte(j) >= 0x80 and big:byte(j) < 0xC0 do j = j + 1 end
        importer.box:__fire("OnChar", big:sub(i, j - 1))
    end
end
importer.box:__fire("OnUpdate")
check("Collage rapide : texte complet conservé hors de la zone", importer.pasted == big and has(importer.report.__text, "Texte collé"),
    tostring(importer.pasted and #importer.pasted) .. " vs " .. #big .. " " .. tostring(importer.report.__text))
findButton("Analyser"):Click(); M.RunTimers()
check("Fragments sans retours à la ligne : pack reconstitué et analysé", importer.tx and importer.tx.ok and importer.tx.kind == "pack",
    importer.report.__text)
findButton("Annuler l'import"):Click()
M.now = M.now + 1
importer.box:__fire("OnChar", "x"); importer.box:__fire("OnUpdate")
check("Saisie courte : la zone redevient la référence", importer.pasted == nil)
findButton("Effacer"):Click()

block("Interface : recherche, dossiers, filtres")
local synth = E.synthPack
for i = 1, 3 do
    local pack = synth(ns, {packId = "test.ui" .. i, title = "Guide UI " .. i})
    pack.guides[1].steps[1].actions[1] = ns.Json.NewObject({id = "a1", type = "acceptQuest", questId = 900100 + i, textKey = "s1",
        npc = ns.Json.NewObject({names = ns.Json.NewObject({frFR = "Marchand Fictif" .. i})})})
    pack.guides[1].steps[1].zoneMapId = 2548
    local tx = ns.Import.AnalyzePack(pack)
    ns.Import.Commit(tx.id, "import")
end
ns.Nav.Save(ns.Route.Parse("#SQE-ITINERAIRE v1\ntitre: Pêche personnelle\n1 | aller | Rives Claires #2548 | 10 10 | Lac | quete:900555\n#FIN"))
ns.ShowGuidesView("library")
panel.state.mode = "all"; panel.render()
check("Tout : packs et guide personnel listés", #panel.entries == 5, #panel.entries)
check("Recherche : texte d'aide court et limité à la case (rien ne déborde sur la liste voisine)",
    panel.search.placeholder.__point and panel.search.placeholder.__point[1] == "RIGHT"
    and #(panel.search.placeholder:GetText() or "") <= 30, panel.search.placeholder:GetText())
panel.search:SetText("900102")
check("Recherche par numéro de quête", #panel.entries == 1 and panel.entries[1].title == "Guide UI 2")
panel.search:SetText("marchand fictif3")
check("Recherche par PNJ (sans accents ni majuscules)", #panel.entries == 1 and panel.entries[1].title == "Guide UI 3")
panel.search:SetText("rives claires")
check("Recherche par zone (nom de carte)", #panel.entries >= 4)
panel.search:SetText("peche")
check("Recherche dans les guides personnels (accents ignorés)", #panel.entries == 1 and panel.entries[1].kind == "personal")
panel.search:SetText("")
panel.state.kind = "pack"; panel.render()
check("Filtre de type : packs seulement", #panel.entries == 4)
panel.state.kind = "all"; panel.state.mode = "folder"; panel.state.folder = nil; panel.render()
local folder = ns.Store.CreateFolder("Montée de niveau")
ns.Store.Place("pack:test.ui1/g", folder)
panel.render()
local folderEntry
for _, entry in ipairs(panel.entries) do if entry.dir and entry.dir.id == folder then folderEntry = entry end end
check("Dossier affiché en tête, avec son nombre d'éléments", folderEntry and folderEntry.count == 1 and panel.entries[1].dir ~= nil)
panel.openItem(folderEntry)
check("Ouvrir un dossier : fil d'Ariane et contenu", #panel.entries == 1 and panel.entries[1].key == "pack:test.ui1/g")
findButton("Dossier parent"):Click()
check("Dossier parent : retour à la racine", panel.state.folder == nil)

block("Interface : sélection, favoris, suppression confirmée")
panel.state.mode = "all"; panel.render()
panel.selectedKey = "pack:test.ui2/g"; panel.render()
check("Guide de pack : lecture seule (Renommer désactivé), provenance affichée", not findButton("Renommer"):IsEnabled()
    and has(panel.statusText.__text, "lecture seule"))
findButton("Favori"):Click()
panel.state.mode = "favorites"; panel.render()
check("Favoris", #panel.entries == 1 and panel.entries[1].key == "pack:test.ui2/g")
panel.state.mode = "all"; panel.render()
panel.selectedKey = "pack:test.ui2/g"; panel.render()
findButton("Dupliquer"):Click()
local adaptation = ns.Nav.Routes()[1]
check("Dupliquer un guide de pack : adaptation personnelle, original intact", has(adaptation.title, "(adaptation)")
    and #adaptation.steps == 5 and ShadsunQuestExportLibrary.packs["test.ui2"] ~= nil)
panel.selectedKey = "pack:test.ui3/g"; panel.render()
findButton("Supprimer le guide"):Click()
check("Suppression d'un pack : confirmation d'abord", ShadsunQuestExportLibrary.packs["test.ui3"] ~= nil)
findButton("Confirmer la suppression"):Click()
check("Suppression confirmée : seulement ce pack", ShadsunQuestExportLibrary.packs["test.ui3"] == nil and ShadsunQuestExportLibrary.packs["test.ui2"] ~= nil)

block("Interface : aperçu et suivi d'un guide de pack")
panel.selectedKey = "pack:test.ui1/g"; panel.render()
findButton("Voir les étapes"):Click()
local preview = ns.GuidePreview()
check("Aperçu : guide complet listé avec l'état des étapes", preview.key == "pack:test.ui1/g" and preview.frame:IsShown())
findButton("Suivre ce guide"):Click()
local route = ns.Nav.Active()
check("Suivre : guide de pack actif", route and route.engine and route.packId == "test.ui1")
check("Cadre de suivi : boutons « Fait » et « Passer… » visibles pour un guide de pack",
    findButton("Fait"):IsShown() and findButton("Passer…"):IsShown())
findButton("Fait"):Click()
check("Fait sur une quête non acceptée : second clic demandé", ns.Nav.Active().current == 1 and has(M.printed[#M.printed], "Clique de nouveau"))
findButton("Fait"):Click()
check("Second clic : confirmé, étape suivante", ns.Nav.Active().current == 2)
local skip = findButton("Passer…")
skip:Click()
local reason
for _, row in ipairs(skip.menu.rows) do if row:IsShown() and has(row:GetFontString().__text, "Pas le temps") then reason = row end end
reason:Click()
local record = ShadsunQuestExportCharacter.progress["test.ui1/g@1"]
check("Passer… (liste déroulante) : motif enregistré, étape non « faite »", record.steps.s2.s == "skipped_manual" and record.steps.s2.r == "Pas le temps")
ns.ShowGuidesView("preview", "pack:test.ui1/g")
preview.selected = 4; preview.render()
findButton("Reprendre à cette étape"):Click()
check("Aperçu : point de reprise choisi", ns.Nav.Active().current == 4)

block("Interface : liste virtualisée (1 000 guides)")
local routes = ShadsunQuestExportCharacter.routes
for i = 1, 1000 do routes[#routes + 1] = {id = "v" .. i, title = ("Guide virtuel %04d"):format(i), steps = {{action = "note", text = "x"}}} end
local before = #M.allFrames
panel.state.mode = "all"; ns.ShowGuidesView("library")
panel.list:SetHeight(400)
local t0 = os.clock()
panel.render()
note(("Bibliothèque de %d éléments : rendu en %.1f ms (simulé)"):format(#panel.entries, (os.clock() - t0) * 1000))
check("1 000 guides : tous comptés, mais un nombre fixe de lignes créées", #panel.entries >= 1000 and visibleRows(panel.list) <= 12
    and #M.allFrames - before < 200, ("%d lignes visibles, %d cadres créés"):format(visibleRows(panel.list), #M.allFrames - before))
panel.list.offset = 990; panel.list:Render()
check("Défilement jusqu'à la fin de la liste", panel.list.rows[1].item ~= nil and visibleRows(panel.list) <= 12)

block("Interface : listes déroulantes et anglais")
ns.ShowTab("options")
check("Options : listes déroulantes (plus de bouton à cliquer plusieurs fois)", findButton("Suivre strictement") == nil
    and findButton("Proposer un réalignement") ~= nil)
local overflow = H.overflowingButtons()
check("Aucun texte de bouton qui dépasse", #overflow == 0, table.concat(overflow, " ; "))
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Interface : anglais (client enUS)")
ns = boot({extra = function() H.richAPI() end, locale = "enUS"})
ns.ShowTab("guides")
check("Sous-onglets traduits", findButton("Library") and findButton("Preview") and findButton("Import"))
ns.ShowGuidesView("import")
local enImporter = ns.GuideImporter()
check("Import en anglais", findButton("Analyse") and enImporter.commitButton.__fontstring.__text == "Confirm import"
    and findButton("Cancel import") ~= nil)
ns.ShowTab("options")
check("Options en anglais (listes déroulantes)", findButton("Suggest a realignment") ~= nil)
local enOverflow = H.overflowingButtons()
check("Aucun texte de bouton qui dépasse (anglais)", #enOverflow == 0, table.concat(enOverflow, " ; "))
check("Aucune erreur interceptée (anglais)", errors(ns) == 0, lastError(ns))


block("Interface : description détaillée d'une étape de pack (2.2.0)")
ns = boot({extra = function() H.richAPI(); H.tomtomAPI(); H.movementAPI() end})
local J = ns.Json
local detailed = J.NewObject({schemaVersion = 1, packId = "test.details", revision = "1", game = "FOREVER", sourceLocale = "frFR",
    texts = J.NewObject({frFR = J.NewObject({t = "Détails", s1 = "Aller au ponton", d1 = "Longe la rivière, le ponton est derrière l'auberge."}),
        enUS = J.NewObject({s1 = "Go to the pier", d1 = "Follow the river, the pier is behind the inn."})}),
    guides = J.NewArray({J.NewObject({guideId = "g", titleKey = "t", steps = J.NewArray({
        J.NewObject({id = "s1", order = 1, detailsKey = "d1", actions = J.NewArray({J.NewObject({id = "a1", type = "note", textKey = "s1"})})}),
        J.NewObject({id = "s2", order = 2, details = "Texte direct.", actions = J.NewArray({J.NewObject({id = "a2", type = "note", text = "Étape 2"})})})})})})})
local dtx = ns.Import.AnalyzePack(detailed)
check("Pack avec detailsKey et details : valide, sans avertissement de champ inconnu", dtx.ok and #dtx.report.warnings == 0,
    dtx.report.warnings[1] and dtx.report.warnings[1].message)
ns.Import.Commit(dtx.id, "import")
ns.Nav.ActivateKey("pack:test.details/g")
local tf = ns.TrackerFrame()
check("Guide de pack : description sous l'étape (texte du pack)", tf.details:IsShown() and has(tf.details.__text, "derrière l'auberge"))
ns.GuideRuntime.Done(true)
check("Description directe (champ details) affichée", has(tf.details.__text, "Texte direct."))
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))
