-- =============================================================================
-- Shadsun Quest Export — tests/run_engine_tests.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Tests hors jeu du moteur 2.0 (bibliothèque, migration, JSON, import,
--      moteur, IA, réalignement), client simulé strict. Données fictives
--      uniquement. Ce n'est pas le jeu : à confirmer en jeu.
-- EN : Offline tests for the 2.0 engine; synthetic data only. Not the game.
-- Usage : lua5.1 run_engine_tests.lua [dossier ShadsunQuestExport]
-- =============================================================================
local HERE = arg[0]:match("^(.*[/\\])") or "./"
local ADDON = arg[1] or (HERE .. "../../ShadsunQuestExport")
local M = dofile(HERE .. "wowmock.lua")
local H = dofile(HERE .. "harness.lua")(HERE, ADDON, M)
local check, note, block, boot, has = H.check, H.note, H.block, H.boot, H.has
local errors, lastError, findButton = H.errors, H.lastError, H.findButton
local richAPI, questieAPI, tomtomAPI, movementAPI = H.richAPI, H.questieAPI, H.tomtomAPI, H.movementAPI
_G.SQE_TESTS = {M = M, H = H, HERE = HERE, ADDON = ADDON}

print(string.rep("=", 70))
print(" Shadsun Quest Export " .. tostring(H.TOC_VERSION) .. " — tests du moteur 2.0 (client simulé)")
print(string.rep("=", 70))

-- Itinéraires v1 synthétiques / synthetic v1 routes
local function v1Route(i, steps)
    local route = {title = ("Guide fictif %d"):format(i), created = 1764000000 + i, current = 1, steps = {}}
    for s = 1, steps or 3 do
        route.steps[s] = {action = "go", text = ("Étape %d.%d"):format(i, s), mapID = 2548, x = 10 + s, y = 20 + s}
    end
    return route
end
local function savedWith(n, extra)
    local routes = {}
    for i = 1, n do routes[i] = v1Route(i) end
    local char = {schema = 2, routes = routes}
    for k, v in pairs(extra or {}) do char[k] = v end
    return {char = char}
end

-- =============================================================================
block("JSON strict et forme canonique")
local ns = boot()
local J = ns.Json
local value = J.Decode('{"b":[1,2.5,-0,1e3,{"x":null}],"a":"é\\u00e9\\ud83d\\ude00","d":{},"e":[]}')
check("Lecture et écriture canonique (clés triées, [] et {} distincts)",
    J.Encode(value) == '{"a":"ééé😀","b":[1,2.5,0,1000,{"x":null}],"d":{},"e":[]}' or
    J.Encode(value) == '{"a":"éé😀","b":[1,2.5,0,1000,{"x":null}],"d":{},"e":[]}', J.Encode(value))
check("null distinct d'un champ absent", value.b[5].x == J.null and value.b[5].y == nil)
local cases = {
    {'{"a":1,"a":2}', "duplicate_key", "$.a"}, {'[1,]', "unexpected_character"}, {'{"a":01}', "expected_comma"},
    {'"\1"', "control_character"}, {'[NaN]', "unexpected_character"}, {'{} x', "trailing_data"},
    {'"\\ud800"', "lone_surrogate"}, {'"\255"', "invalid_utf8"}, {'[1.]', "bad_number"},
    {'{"guides":[{"steps":[{"id":1,"id":2}]}]}', "duplicate_key", "$.guides[0].steps[0].id"},
}
for _, case in ipairs(cases) do
    local result, err = J.Decode(case[1])
    check(("Refus : %s → %s"):format(case[1]:gsub("%c", "?"), case[2]), result == nil and err and err.code == case[2]
        and (not case[3] or err.path == case[3]), err and (err.code .. " " .. err.path))
end
local deep = string.rep("[", 70) .. string.rep("]", 70)
check("Profondeur maximale bornée (64)", select(2, J.Decode(deep)).code == "too_deep")
check("Nombres : forme la plus courte", J.Encode(J.Decode("[0.1,45.2,1e-7,123456789.125]")) == "[0.1,45.2,1e-07,123456789.125]")
check("Échappements canoniques", J.Encode({"a\"b\\c\n\t\1"}) == '["a\\"b\\\\c\\n\\t\\u0001"]')
check("Texte hostile conservé comme texte, jamais exécuté",
    J.Decode('{"x":"]] os.exit() --[[ /run RunScript(\\"x\\")"}').x == ']] os.exit() --[[ /run RunScript("x")')

block("SHA-256")
local S = ns.Sha256
check("Vecteurs FIPS 180-4 (vide, abc, 1000 × a)",
    S.Hex("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
    and S.Hex("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    and S.Hex(string.rep("a", 1000)) == "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3")
check("Calcul par morceaux identique", S.New():Update("ab"):Update("c"):Final() == S.Hex("abc"))
note("Moteur SHA-256 du banc de tests : " .. S.backend .. " (le client utilise la bibliothèque bit quand elle existe)")

-- =============================================================================
block("Bibliothèque : volumes et migration sans perte")
for _, n in ipairs({0, 1, 30, 31, 119, 500, 1000}) do
    local t0 = os.clock()
    ns = boot(nil, savedWith(n, n > 0 and {activeRoute = math.min(n, 7), routePaused = true} or nil))
    local routes = ns.Nav.Routes()
    local ids, unique = {}, true
    for _, route in ipairs(routes) do
        if not route.id or ids[route.id] then unique = false end
        ids[route.id or "?"] = true
    end
    local active, index = ns.Nav.Active()
    local okActive = n == 0 and active == nil or (active and index == math.min(n, 7) and active.title == ("Guide fictif %d"):format(math.min(n, 7)))
    check(("%d guide(s) : tous conservés, identifiants uniques, guide actif retrouvé"):format(n),
        #routes == n and unique and okActive and ShadsunQuestExportCharacter.schema == 3,
        ("%d/%d, unique=%s, actif=%s"):format(#routes, n, tostring(unique), tostring(index)))
    if n > 0 then
        check(("%d guide(s) : copie de récupération (schéma, nombre, actif) et pause conservée"):format(n),
            ShadsunQuestExportCharacter.migrationBackup and ShadsunQuestExportCharacter.migrationBackup.count == n
            and ShadsunQuestExportCharacter.migrationBackup.activeRoute == math.min(n, 7) and ns.Nav.IsPaused())
    end
    -- Ajouts : aucune purge. / Additions: no purge.
    ns.Nav.AddGuide(v1Route(9001))
    ns.Nav.Save(v1Route(9002))
    if n > 0 then ns.Nav.Duplicate(5 <= n and 5 or 1) end
    local expected = n + 2 + (n > 0 and 1 or 0)
    check(("%d guide(s) : ajouter, enregistrer, dupliquer → %d, rien de supprimé"):format(n, expected),
        #ns.Nav.Routes() == expected and ns.Nav.Routes()[#ns.Nav.Routes()].title == (n > 0 and ("Guide fictif %d"):format(n) or "Guide fictif 9001"))
    note(("%d guides : chargement + migration + 3 ajouts en %.1f ms (simulé)"):format(n, (os.clock() - t0) * 1000))
end
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Migration : idempotence, corruption partielle, doublons, retour arrière")
local sv = savedWith(3, {activeRoute = 2})
sv.char.routes[2].id = "dup"; sv.char.routes[3].id = "dup"
sv.char.routes[4] = "texte corrompu"
sv.char.routes.bizarre = {steps = {}}
ns = boot(nil, sv)
local routes = ns.Nav.Routes()
check("Entrées illisibles mises en quarantaine, jamais effacées",
    #routes == 3 and #ShadsunQuestExportCharacter.routesQuarantine == 2)
check("Doublon d'identifiant : le second reçoit un nouvel identifiant", routes[2].id == "dup" and routes[3].id ~= "dup")
local snapshot = {}
for i, route in ipairs(routes) do snapshot[i] = route.id end
local saved = {char = ShadsunQuestExportCharacter, settings = ShadsunQuestExportSettings, library = ShadsunQuestExportLibrary}
ns = boot(nil, saved)
local same = true
for i, route in ipairs(ns.Nav.Routes()) do if route.id ~= snapshot[i] then same = false end end
check("Rechargement : migration idempotente (mêmes identifiants, rien en double)", same and #ns.Nav.Routes() == 3
    and #ShadsunQuestExportCharacter.routesQuarantine == 2)
check("Retour arrière 1.x possible : routes toujours une liste v1, activeRoute numérique recalculé",
    type(ShadsunQuestExportCharacter.routes[1].steps) == "table" and ShadsunQuestExportCharacter.activeRoute == 2)
ns.Nav.Delete(1)
check("Suppression volontaire : seul ce guide disparaît, le guide actif garde sa clé",
    #ns.Nav.Routes() == 2 and select(2, ns.Nav.Active()) == 1 and ShadsunQuestExportCharacter.activeRoute == 1)
check("Les guides purgés par une ancienne version ne sont pas inventés (rien de recréé)",
    #ns.Nav.Routes() == 2)

block("Dossiers imbriqués")
local Store = ns.Store
local a = Store.CreateFolder("Leveling")
local b = Store.CreateFolder("Kalimdor", a)
local c = Store.CreateFolder("Rives", b)
check("Création et fil d'Ariane", #Store.Path(c) == 3 and Store.Path(c)[1].name == "Leveling")
check("Déplacement interdit dans un descendant (pas de cycle)", select(1, Store.MoveFolder(a, c)) == false)
local key = Store.PersonalKey(ns.Nav.Routes()[1].id)
Store.Place(key, c)
check("Rangement d'un guide personnel", Store.FolderOf(key) == c)
Store.DeleteFolder(b)
check("Suppression d'un dossier : contenu remonté au parent, aucun guide supprimé",
    ShadsunQuestExportLibrary.folders[c].parent == a and Store.FolderOf(key) == c and #ns.Nav.Routes() == 2)
check("Renommage", Store.RenameFolder(a, "Montée de niveau") and ShadsunQuestExportLibrary.folders[a].name == "Montée de niveau")
ShadsunQuestExportLibrary.folders[a].parent = c -- boucle forcée / forced loop
saved = {char = ShadsunQuestExportCharacter, settings = ShadsunQuestExportSettings, library = ShadsunQuestExportLibrary}
ns = boot(nil, saved)
check("Boucle de dossiers réparée au chargement (remontée à la racine)", ns.Store.Library().folders[a].parent == nil
    or ns.Store.Library().folders[c].parent == nil)
local shared = ns.Store.ShareToAccount(ns.Nav.Routes()[1].id)
local copyId = ns.Store.CopySharedToCharacter(shared)
check("Partage explicite compte → personnage (copies)", ShadsunQuestExportLibrary.shared[shared] and copyId and #ns.Nav.Routes() == 3)
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

-- =============================================================================
-- Lots suivants : fichiers de tests chargés ici / next lots
-- =============================================================================
for _, file in ipairs({"engine_import.lua", "engine_runtime.lua", "engine_ui.lua", "engine_ai.lua", "engine_resync.lua", "engine_perf.lua"}) do
    local handle = io.open(HERE .. file, "r")
    if handle then
        handle:close()
        local chunk, err = loadfile(HERE .. file)
        check("Fichier de tests lisible : " .. file, chunk ~= nil, err)
        if chunk then chunk() end
    end
end

os.exit(H.summary() == 0 and 0 or 1)
