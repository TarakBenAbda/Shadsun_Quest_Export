-- =============================================================================
-- Shadsun Quest Export — tests/engine_perf.lua (chargé par run_engine_tests.lua)
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Mesures sur le client simulé (Lua 5.1 de l'ordinateur, pas le jeu) :
--      gros pack fictif (10 000 étapes), import découpé, activation,
--      évaluation, rechargement sans décodage à la connexion, cache borné,
--      mémoire, SHA-256 avec une bibliothèque `bit` signée. Les durées sont
--      indicatives : à confirmer dans WoW Forever.
-- EN : Simulated-client measurements: 10,000-step synthetic pack, chunked
--      import, activation, evaluation, lazy decoding, bounded cache, memory,
--      SHA-256 with a signed `bit` library. Indicative timings only.
-- =============================================================================
local E = SQE_TESTS
local M, H = E.M, E.H
local check, note, block, boot, has, errors, lastError = H.check, H.note, H.block, H.boot, H.has, H.errors, H.lastError

local function ms(t0) return (os.clock() - t0) * 1000 end
local function kb() collectgarbage("collect"); return collectgarbage("count") end

local function bigPack(ns, steps, packId)
    local J = ns.Json
    local A, O = J.NewArray, J.NewObject
    local list, texts = {}, {["g.title"] = "Gros guide fictif"}
    for i = 1, steps do
        local action
        if i % 3 == 0 then
            action = O({id = "a" .. i, type = "navigate", textKey = "t" .. (i % 50),
                coords = O({kind = "map_percent", mapId = 2548, x = (i % 97) + 1, y = (i % 89) + 1, verification = "unverified"})})
        elseif i % 3 == 1 then
            action = O({id = "a" .. i, type = "acceptQuest", questId = 800000 + i, textKey = "t" .. (i % 50)})
        else
            action = O({id = "a" .. i, type = "note", textKey = "t" .. (i % 50)})
        end
        local step = O({id = "s" .. i, order = i, actions = A({action})})
        if i > 1 and i % 10 == 0 then step.prerequisites = A({"s" .. (i - 1)}) end
        list[i] = step
    end
    for k = 0, 49 do texts["t" .. k] = "Texte fictif " .. k end
    return O({schemaVersion = 1, packId = packId or "test.big", revision = "1", game = "FOREVER", sourceLocale = "frFR",
        metadata = O({title = "Gros pack", testOnly = true}), texts = O({frFR = O(texts)}),
        guides = A({O({guideId = "g", titleKey = "g.title", steps = A(list)})})})
end

-- =============================================================================
block("Performance : pack de 10 000 étapes (client simulé)")
local ns = boot()
local baseline = kb()
local pack = bigPack(ns, 10000)
local t0 = os.clock()
local text = "#SQE-GUIDE-PACK v1\n" .. ns.Json.Encode(pack) .. "\n#END"
note(("Pack fictif : %d octets, encodé en %.0f ms"):format(#text, ms(t0)))
pack = nil
t0 = os.clock()
local yields = 0
local co = coroutine.create(function() return ns.Import.AnalyzeText(text, {yield = true}) end)
local slice = os.clock()
local ok, tx = coroutine.resume(co)
local longest = os.clock() - slice
while coroutine.status(co) ~= "dead" do
    yields = yields + 1
    slice = os.clock()
    ok, tx = coroutine.resume(co)
    longest = math.max(longest, os.clock() - slice)
end
local analyzeMs = ms(t0)
note(("Analyse : %.0f ms en %d tranches, la plus longue %.0f ms (le jeu reprend la main entre deux tranches ; SHA-256 arithmétique du banc)"):format(analyzeMs, yields, longest * 1000))
check("10 000 étapes : analyse valide, découpée en tranches", ok and tx.ok and tx.preview.steps == 10000 and yields > 10,
    tx and (tx.message or (tx.report and tx.report.errors[1] and tx.report.errors[1].message)))
t0 = os.clock()
local result = ns.Import.Commit(tx.id, "import")
note(("Enregistrement : %.0f ms"):format(ms(t0)))
check("Import enregistré", result.ok)
tx, text = nil, nil
t0 = os.clock()
check("Activation du gros guide", ns.Nav.ActivateKey("pack:test.big/g"))
local activateMs = ms(t0)
note(("Activation (décodage + vue + première évaluation) : %.0f ms"):format(activateMs))
t0 = os.clock()
for _ = 1, 20 do ns.GuideRuntime.Evaluate(true) end
local evalMs = ms(t0) / 20
note(("Évaluation après un événement : %.2f ms en moyenne (évaluation paresseuse)"):format(evalMs))
check("Évaluation paresseuse : bien plus rapide que l'activation", evalMs < math.max(50, activateMs / 5))
t0 = os.clock()
for _ = 1, 100 do ns.Nav.Tick() end
note(("Mise à jour de la flèche : %.3f ms par appel"):format(ms(t0) / 100))
local memory = kb() - baseline
note(("Mémoire Lua après import et activation : +%.0f Ko (pack conservé en texte + guide décodé)"):format(memory))

block("Performance : rechargement et cache")
local saved = {library = ShadsunQuestExportLibrary, character = ShadsunQuestExportCharacter, settings = ShadsunQuestExportSettings}
t0 = os.clock()
ns = boot(nil, {library = saved.library, char = saved.character, settings = saved.settings})
local loginMs = ms(t0)
note(("Chargement de l'add-on avec ce pack en bibliothèque : %.0f ms"):format(loginMs))
local decoded = ns.Registry.CacheInfo()
check("Connexion : aucun pack décodé tant qu'il n'est pas utilisé", decoded <= 1, decoded)
check("Bibliothèque lisible sans décoder (index léger)", #ns.Registry.Items() == 1 and ns.Registry.Items()[1].steps == 10000)
for i = 1, 5 do
    local small = E.synthPack(ns, {packId = "test.cache" .. i})
    local t = ns.Import.AnalyzePack(small)
    ns.Import.Commit(t.id, "import")
    ns.Registry.Load("test.cache" .. i)
end
local count, limit = ns.Registry.CacheInfo()
check("Cache des packs décodés borné et évictable", count <= limit, ("%d/%d"):format(count, limit))
check("Aucune erreur interceptée", errors(ns) == 0, lastError(ns))

block("Performance : SHA-256 avec une bibliothèque bit signée")
local MOD = 4294967296
local function signed(v) v = v % MOD; if v >= 2147483648 then return v - MOD end return v end
local function bitop(a, b, fn)
    a, b = a % MOD, b % MOD
    local r, p = 0, 1
    for _ = 1, 32 do
        local x, y = a % 2, b % 2
        if fn(x, y) then r = r + p end
        a, b, p = (a - x) / 2, (b - y) / 2, p * 2
    end
    return r
end
local signedBit = {
    band = function(a, b) return signed(bitop(a, b, function(x, y) return x == 1 and y == 1 end)) end,
    bxor = function(a, b) return signed(bitop(a, b, function(x, y) return x ~= y end)) end,
    bnot = function(a) return signed(MOD - 1 - (a % MOD)) end,
    rshift = function(a, n) return signed(math.floor((a % MOD) / 2 ^ n)) end,
    lshift = function(a, n) return signed(((a % MOD) * 2 ^ n) % MOD) end,
}
local nsBit = boot({extra = function() _G.bit = signedBit end})
check("Bibliothèque bit signée : résultats normalisés, empreinte exacte", nsBit.Sha256.backend == "bit"
    and nsBit.Sha256.Hex("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
local nsArith = boot()
check("Sans bibliothèque bit : repli arithmétique, même empreinte", nsArith.Sha256.backend == "arithmetic"
    and nsArith.Sha256.Hex("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
local blob = string.rep("Shadsun", 20000)
t0 = os.clock()
local h1 = nsArith.Sha256.Hex(blob)
note(("SHA-256 de %d octets : %.0f ms (repli arithmétique, simulé)"):format(#blob, ms(t0)))
t0 = os.clock()
local h2 = nsBit.Sha256.Hex(blob)
note(("SHA-256 de %d octets : %.0f ms (bibliothèque bit simulée en Lua ; la bibliothèque native du jeu est bien plus rapide)"):format(#blob, ms(t0)))
check("Même empreinte quel que soit le moteur", h1 == h2)
