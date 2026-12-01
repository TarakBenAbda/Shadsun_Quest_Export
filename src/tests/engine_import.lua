-- =============================================================================
-- Shadsun Quest Export — tests/engine_import.lua (chargé par run_engine_tests.lua)
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Import en jeu : enveloppes, aperçu, conflits, commit atomique,
--      fragments, quarantaine, traductions ajoutées, export. Données fictives.
-- EN : In-game import tests; synthetic data only.
-- =============================================================================
local E = SQE_TESTS
local M, H = E.M, E.H
local check, note, block, boot, has, errors, lastError = H.check, H.note, H.block, H.boot, H.has, H.errors, H.lastError

local function readFile(path)
    local handle = assert(io.open(path, "rb"))
    local text = handle:read("*a")
    handle:close()
    return text
end
local FIXTURE = readFile(E.HERE .. "fixtures/demo_pack.json")

-- Pack fictif construit en Lua / synthetic pack builder
local function synthPack(ns, opts)
    opts = opts or {}
    local J = ns.Json
    local steps, texts = {}, {["g.title"] = opts.title or "Guide de test", ["g2.title"] = "Guide suivant fictif"}
    for i = 1, opts.steps or 5 do
        texts["s" .. i] = ("Étape fictive %d"):format(i)
        steps[i] = J.NewObject({id = "s" .. i, order = i, actions = J.NewArray({J.NewObject({id = "a" .. i, type = "note", textKey = "s" .. i})})})
    end
    local guides = {J.NewObject({guideId = "g", titleKey = "g.title", level = J.NewObject({min = 10, max = 20}),
        factions = J.NewArray({"Alliance"}), steps = J.NewArray(steps)})}
    for extra = 2, opts.guides or 1 do
        guides[#guides + 1] = J.NewObject({guideId = "g" .. extra, titleKey = "g2.title",
            steps = J.NewArray({J.NewObject({id = "x1", order = 1, actions = J.NewArray({J.NewObject({id = "xa", type = "note", textKey = "s1"})})})})})
    end
    return J.NewObject({schemaVersion = 1, packId = opts.packId or "test.synth", revision = opts.revision or "1",
        game = "FOREVER", sourceLocale = "frFR", metadata = J.NewObject({title = opts.packTitle or "Pack fictif", author = "Tests", testOnly = true}),
        texts = J.NewObject({frFR = J.NewObject(texts)}), guides = J.NewArray(guides)})
end
E.synthPack = synthPack

local function envelope(ns, pack) return "#SQE-GUIDE-PACK v1\n" .. ns.Json.Encode(pack) .. "\n#END" end

-- =============================================================================
block("Import : installation neuve et pack fictif")
local ns = boot()
check("Installation neuve : bibliothèque vide (aucun guide embarqué)", #ns.Registry.Items() == 0
    and next(ShadsunQuestExportLibrary.packs) == nil)
local tx = ns.Import.AnalyzeText(ns.Import.FromEditBox(("#SQE-GUIDE-PACK v1\n" .. FIXTURE .. "\n#END"):gsub("|", "||")))
check("Fixture fictive : analyse valide, aperçu complet", tx.ok and tx.preview.guides == 1 and tx.preview.steps == 1
    and tx.preview.locales[1] == "enUS" and tx.preview.locales[2] == "frFR" and tx.preview.testOnly and tx.conflict == "new",
    tx.message or (tx.report and tx.report.errors[1] and tx.report.errors[1].message))
check("Aucune écriture avant confirmation", next(ShadsunQuestExportLibrary.packs) == nil)
local result = ns.Import.Commit(tx.id, "import")
check("Commit : pack enregistré, guide listé dans la bibliothèque", result.ok and #ns.Registry.Items() == 1
    and ns.Registry.Items()[1].key == "pack:example.synthetic/demo" and ns.Registry.Items()[1].readOnly, result.message)
local pack = ns.Registry.Load("example.synthetic")
check("Contenu décodé à la demande", pack and pack.guides[1].guideId == "demo")
M.locale = "enUS"; ShadsunQuestExportSettings.language = "en"
check("Titre selon la langue d'affichage (EN)", ns.Registry.Items()[1].title == "Fictional guide")
ShadsunQuestExportSettings.language = "fr"; M.locale = "frFR"
check("Titre selon la langue d'affichage (FR)", ns.Registry.Items()[1].title == "Guide fictif")

block("Import : doublons, conflits et versions")
tx = ns.Import.AnalyzeText(FIXTURE)
check("Même pack, même contenu : reconnu identique", tx.ok and tx.conflict == "identical")
result = ns.Import.Commit(tx.id, "import")
check("Ré-import identique : idempotent, rien d'ajouté", result.ok and result.unchanged and #ns.Registry.Items() == 1)
local changed = FIXTURE:gsub("Guide fictif", "Guide fictif modifié")
tx = ns.Import.AnalyzeText(changed)
check("Même révision, contenu différent : conflit détecté", tx.ok and tx.conflict == "same_revision")
result = ns.Import.Commit(tx.id, "import")
check("Conflit sans choix explicite : refusé, rien de modifié", not result.ok
    and ns.Store.Library().packs["example.synthetic"].revisions["1"] ~= nil)
result = ns.Import.Commit(tx.id, "keep_both")
local revs = 0
for _ in pairs(ShadsunQuestExportLibrary.packs["example.synthetic"].revisions) do revs = revs + 1 end
check("Conserver les deux : l'original reste courant, aucune perte", result.ok and revs == 2
    and ShadsunQuestExportLibrary.packs["example.synthetic"].current == "1")
local v2 = FIXTURE:gsub('"revision": "1"', '"revision": "2"')
tx = ns.Import.AnalyzeText(v2)
result = ns.Import.Commit(tx.id, "new_version")
check("Nouvelle révision : devient courante, anciennes conservées",
    result.ok and ShadsunQuestExportLibrary.packs["example.synthetic"].current == "2"
    and ShadsunQuestExportLibrary.packs["example.synthetic"].revisions["1"] ~= nil)
tx = ns.Import.AnalyzeText(v2:gsub('"revision": "2"', '"revision": "3"'))
result = ns.Import.Commit(tx.id, "cancel")
check("Annuler : bibliothèque inchangée", result.ok and result.cancelled
    and ShadsunQuestExportLibrary.packs["example.synthetic"].revisions["3"] == nil)

block("Import : refus atomiques et contenu hostile")
local before = ns.Json.Encode(ShadsunQuestExportLibrary.packs)
local bads = {
    {'#SQE-GUIDE-PACK v1\n{"a":1,"a":2}\n#END', "clé dupliquée"},
    {"#SQE-GUIDE-PACK v1\n{\"schemaVersion\":1\n#END", "JSON tronqué (interruption)"},
    {FIXTURE:gsub('"schemaVersion": 1', '"schemaVersion": 9'), "version inconnue"},
    {FIXTURE:gsub('"guides": %[', '"guides": [], "x": ['), "pack vide"},
    {FIXTURE:gsub('"order": 1', '"order": 0'), "order invalide"},
    {"#SQE-GUIDE-PACK v1\n" .. FIXTURE .. "\n#END de trop", "marqueur de fin suivi de texte"},
    {"\255\254 binaire", "UTF-8 invalide / format inconnu"},
}
for _, case in ipairs(bads) do
    local t = ns.Import.AnalyzeText(case[1])
    local committed = t.ok and ns.Import.Commit(t.id, "new_version")
    check("Refus : " .. case[2], not t.ok and not committed, t.message)
end
check("Après tous les refus : bibliothèque strictement inchangée", ns.Json.Encode(ShadsunQuestExportLibrary.packs) == before)
local hostile = synthPack(ns, {packId = "test.hostile"})
hostile.texts.frFR["s1"] = "]] RunScript('x') os.exit() |Hitem:1|h[lien]|h |cffff0000rouge|r /run print(1)"
tx = ns.Import.AnalyzePack(hostile)
result = ns.Import.Commit(tx.id, "import")
local loaded = ns.Registry.Load("test.hostile")
check("Texte hostile importé comme simple texte (jamais exécuté)", result.ok and loaded.texts.frFR.s1:find("RunScript", 1, true) ~= nil)
check("Affichage : lien cliquable retiré, couleur conservée", ns.Texts.Sanitize(loaded.texts.frFR.s1):find("|H", 1, true) == nil
    and has(ns.Texts.Sanitize(loaded.texts.frFR.s1), "[lien]") and has(ns.Texts.Sanitize(loaded.texts.frFR.s1), "|cffff0000"))
local cyc = synthPack(ns, {packId = "test.cycle"})
cyc.guides[1].steps[1].prerequisites = ns.Json.NewArray({"s2"})
cyc.guides[1].steps[2].prerequisites = ns.Json.NewArray({"s1"})
tx = ns.Import.AnalyzePack(cyc)
check("Cycle de dépendances : refusé avec le chemin", not tx.ok and tx.report.errors[1].code == "dependency_cycle"
    and tx.report.errors[1].path == "$.guides[0].steps")
result = ns.Import.Quarantine(tx.id)
check("Quarantaine : données gardées, non jouables, bibliothèque inchangée",
    result.ok and ShadsunQuestExportLibrary.quarantine[#ShadsunQuestExportLibrary.quarantine].packId == "test.cycle"
    and ShadsunQuestExportLibrary.packs["test.cycle"] == nil)
local unknown = synthPack(ns, {packId = "test.unknown"})
unknown.guides[1].steps[1].actions[2] = ns.Json.NewObject({id = "u1", type = "teleportMagic", textKey = "s1"})
tx = ns.Import.AnalyzePack(unknown)
check("Action inconnue : import possible, guide « partiel », jamais validée en silence",
    tx.ok and tx.preview.unsupported == 1 and tx.preview.partial == 1)
ns.Import.Cancel(tx.id)

block("Import : fragments")
local big = synthPack(ns, {packId = "test.big", steps = 600})
local text = envelope(ns, big)
local parts = ns.Import.Fragment(text, 8000)
check("Découpage en fragments", #parts > 5, #parts)
local shuffled = {}
for i = #parts, 1, -1 do shuffled[#shuffled + 1] = parts[i] end
local status
for i = 1, #shuffled - 1 do status = ns.Import.AnalyzeText(shuffled[i]) end
check("Fragments en ordre inversé : progression, rien importé", status.ok and status.received == #parts - 1
    and ShadsunQuestExportLibrary.packs["test.big"] == nil)
local dup = ns.Import.AnalyzeText(shuffled[2])
check("Doublon identique : ignoré sans erreur", dup.ok and dup.received == #parts - 1)
local divergent = shuffled[2]:gsub('"data":"', '"data":"X', 1)
local div = ns.Import.AnalyzeText(divergent)
check("Doublon divergent ou altéré : refusé", not div.ok)
saved = {char = ShadsunQuestExportCharacter, settings = ShadsunQuestExportSettings, library = ShadsunQuestExportLibrary}
ns = boot(nil, saved)
check("Rechargement entre deux fragments : progression conservée", ns.Import.PendingParts()[1].received == #parts - 1)
local final = ns.Import.AnalyzeText(shuffled[#shuffled])
check("Dernier fragment : texte complet vérifié puis analysé", final.ok and final.kind == "pack" and final.preview.steps == 600)
result = ns.Import.Commit(final.id, "import")
check("Commit après fragments : pack importé, transaction en attente supprimée",
    result.ok and ShadsunQuestExportLibrary.packs["test.big"] and #ns.Import.PendingParts() == 0)
local allInOne = ns.Import.Fragment(envelope(ns, synthPack(ns, {packId = "test.allin", steps = 300})), 4000)
local multi = ns.Import.AnalyzeText(table.concat(allInOne, "\n"))
check("Tous les fragments collés d'un coup", multi.ok and multi.kind == "pack" and multi.preview.steps == 300)
ns.Import.Cancel(multi.id)
local broken = ns.Import.Fragment(envelope(ns, synthPack(ns, {packId = "test.broken", steps = 200})), 4000, "txbroken")
for i = 1, #broken do
    broken[i] = broken[i]:gsub('"sha256":"%x+"', '"sha256":"' .. string.rep("0", 64) .. '"')
end
local last
for i = 1, #broken do last = ns.Import.AnalyzeText(broken[i]) end
check("Empreinte complète incorrecte : rien importé, transaction abandonnée", not last.ok
    and ShadsunQuestExportLibrary.packs["test.broken"] == nil and ShadsunQuestExportLibrary.pending.txbroken == nil)

block("Import : traductions ajoutées et export")
local mono = synthPack(ns, {packId = "test.mono"})
tx = ns.Import.AnalyzePack(mono)
ns.Import.Commit(tx.id, "import")
local entry = ns.Registry.PackEntry("test.mono")
local texts = ns.Json.NewObject({schemaVersion = 1, packId = "test.mono", revision = "1", topologyHash = entry.hashes.topology,
    locale = "enUS", texts = ns.Json.NewObject({["g.title"] = "Test guide", s1 = "Fictional step 1"})})
local ttx = ns.Import.AnalyzeText("#SQE-PACK-TEXTS v1\n" .. ns.Json.Encode(texts) .. "\n#END")
check("Traduction pour la bonne topologie : acceptée", ttx.ok and ttx.count == 2, ttx.message)
result = ns.Import.CommitTexts(ttx.id)
local p2, overlay = ns.Registry.Load("test.mono")
check("Traduction ajoutée sans toucher au pack (topologie et empreintes inchangées)", result.ok
    and ns.Texts.Resolve(p2, "s1", "enUS", overlay) == "Fictional step 1"
    and ns.Registry.PackEntry("test.mono").hashes.topology == entry.hashes.topology)
local text2, used, fallback = ns.Texts.Resolve(p2, "s2", "enUS", overlay)
check("Texte non traduit : repli sur la langue source, signalé", text2 == "Étape fictive 2" and used == "frFR" and fallback)
texts.topologyHash = string.rep("a", 64)
ttx = ns.Import.AnalyzeText("#SQE-PACK-TEXTS v1\n" .. ns.Json.Encode(texts) .. "\n#END")
check("Traduction pour une autre topologie : refusée", not ttx.ok)
local exported = ns.Import.ExportPack("test.mono")
local re = ns.Import.AnalyzeText(exported)
check("Export puis ré-import : contenu identique (déterministe)", re.ok and re.conflict == "identical")
local route = {title = "Mon guide v1", id = "p1", steps = {
    {action = "accept", text = "Prendre la quête", mapID = 2548, x = 55, y = 72.8, quest = 94614},
    {action = "kill", text = "Murlocs", quest = 94614, target = "Oracle aileron-fangeux, Guerrier aileron-fangeux"},
    {action = "fly", text = "Vol", mapID = 1437}, {action = "note", text = "Fin"}}}
local converted = ns.Import.RouteToPack(route)
local ctx = ns.Import.AnalyzePack(ns.Json.Decode(ns.Json.Encode(converted)))
check("Guide personnel v1 → pack natif valide", ctx.ok and ctx.preview.steps == 4, ctx.report and ctx.report.errors[1] and ctx.report.errors[1].message)
ns.Import.Cancel(ctx.id)
check("Suppression volontaire d'une révision", ns.Import.DeleteRevision("test.mono", "1") and ShadsunQuestExportLibrary.packs["test.mono"] == nil)

-- Parité Lua / Python des fragments / fragment parity
local python = io.popen("command -v python3 2>/dev/null"):read("*l")
if python and python ~= "" then
    local sample = envelope(ns, synthPack(ns, {packId = "test.parity", steps = 50}))
    local file = os.tmpname()
    local handle = io.open(file, "wb"); handle:write(sample); handle:close()
    local cmd = ("python3 -c \"import sys; sys.path.insert(0, '%s'); import sqe_pack as S; t=open('%s',encoding='utf-8').read(); print('\\n'.join(S.fragments(t, 3000)))\"")
        :format(E.HERE .. "../../tools", file)
    local out = io.popen(cmd):read("*a")
    os.remove(file)
    check("Fragments identiques entre l'outil Python et l'add-on", out:gsub("%s+$", "") == table.concat(ns.Import.Fragment(sample, 3000), "\n"))
else
    note("python3 absent : parité des fragments non testée ici")
end
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))
