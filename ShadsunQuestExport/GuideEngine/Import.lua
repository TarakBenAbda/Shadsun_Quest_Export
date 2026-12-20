-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Import.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Import et export des packs natifs, en jeu, par collage de texte.
--      1. Détection de l'enveloppe (#SQE-GUIDE-PACK v1, #SQE-PACK-PART v1,
--         #SQE-PACK-TEXTS v1, #SQE-GUIDE-PATCH v1…), marqueurs lus hors des
--         chaînes JSON (le JSON est lu d'abord, #END est vérifié après).
--      2. Analyse : JSON strict, validation du contrat, empreintes, contrôle
--         d'intégrité, conflits avec la bibliothèque, index léger, aperçu.
--      3. Validation définitive (commit) seulement après confirmation, en un
--         seul bloc : un échec ne modifie rien. Aucun écrasement : une même
--         révision au contenu différent est gardée à côté (choix explicite).
--      Fragments : identifiant de transaction, numéro, total, empreinte du
--      texte complet et de chaque morceau ; ordre quelconque ; doublon
--      identique ignoré, doublon divergent refusé ; rien n'est importé avant
--      réception et vérification de tous les morceaux.
--      Le contenu importé est une donnée : jamais exécuté.
-- EN : In-game paste import/export of native packs: envelope detection,
--      strict analysis, conflicts, atomic commit, fragments, quarantine,
--      translation overlays, export. Imported content is never executed.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Import = {}
addon.Import = Import

local Json, Schema = addon.Json, addon.Schema

Import.HEADERS = {
    ["#SQE-GUIDE-PACK v1"] = "pack", ["#SQE-PACK-PART v1"] = "part", ["#SQE-PACK-TEXTS v1"] = "texts",
    ["#SQE-GUIDE-PATCH v1"] = "patch", ["#SQE-EXPORT v2"] = "export",
}
local transactions, txCounter = {}, 0

local function now() return (time and time()) or 0 end

-- Texte d'une zone de saisie : « | » est doublé par le jeu. / EditBox text.
function Import.FromEditBox(text)
    return ((text or ""):gsub("||", "|"))
end

-- -----------------------------------------------------------------------------
-- Enveloppes / envelopes
-- -----------------------------------------------------------------------------
-- Lit une ou plusieurs enveloppes successives. Renvoie une liste
-- {kind, value, text, error}. / Reads one or several envelopes.
function Import.ParseAll(text, opts)
    if type(opts) ~= "table" then opts = nil end
    local items, position = {}, 1
    text = text or ""
    if text:sub(1, 3) == "\239\187\191" then position = 4 end
    while true do
        local start = text:find("%S", position)
        if not start then break end
        local lineEnd = text:find("\n", start) or (#text + 1)
        local header = text:sub(start, lineEnd - 1):gsub("%s+$", "")
        local kind = Import.HEADERS[header]
        local jsonStart
        if not kind then
            -- Collage sans retours à la ligne : en-tête collé au JSON. / Paste without line breaks: header glued to JSON.
            for h, k in pairs(Import.HEADERS) do
                if text:sub(start, start + #h - 1) == h and text:find("^%s*{", start + #h) then kind, header = k, h; break end
            end
            if kind then lineEnd = start + #header - 1 end
        end
        if kind then
            jsonStart = lineEnd + 1
        elseif header:match("^#SQE%-ITINERAIRE v1") or header:match("^#SQE%-ROUTE v1") then
            items[#items + 1] = {kind = "route", text = text:sub(start)}
            break
        elseif text:sub(start, start) == "{" then
            kind, jsonStart = "json", start
        else
            items[#items + 1] = {kind = "unknown", error = {code = "unknown_format",
                message = T("Format non reconnu : le texte doit commencer par un en-tête #SQE-… ou par « { ».")}}
            break
        end
        local value, finish = Json.Decode(text, {start = jsonStart, partial = true, yield = opts and opts.yield})
        if not value then
            items[#items + 1] = {kind = kind, error = finish}
            break
        end
        if kind == "json" then
            if Schema.isObject(value) and value.patchId ~= nil then kind = "patch"
            elseif Schema.isObject(value) and value.tx ~= nil and value.part ~= nil then kind = "part"
            elseif Schema.isObject(value) and value.guides ~= nil then kind = "pack"
            else kind = "unknown" end
        end
        items[#items + 1] = {kind = kind, value = value, text = text:sub(jsonStart, finish - 1)}
        local after = text:find("%S", finish)
        if after then
            local marker = text:sub(after, after + 3)
            if marker == "#END" or marker == "#FIN" then
                position = after + 4
                local tail = text:sub(position, position):match("^[%a%d]")
                if tail then items[#items].error = {code = "bad_end_marker", message = T("Marqueur de fin invalide.")}; break end
            elseif text:sub(after, after + 4) == "#SQE-" or kind == "json" then
                position = after
            else
                items[#items].error = {code = "trailing_data", message = T("Texte en trop après le JSON (marqueur #END attendu).")}
                break
            end
        else
            break
        end
    end
    return items
end

local function errorText(err)
    if type(err) ~= "table" then return tostring(err) end
    return ("%s (%s, %s %s)"):format(err.message or "?", err.path or "$", T("position"), tostring(err.position or "?"))
end
Import.ErrorText = errorText

-- -----------------------------------------------------------------------------
-- Index léger pour la recherche / lightweight search index
-- -----------------------------------------------------------------------------
local function normalize(text)
    if type(text) ~= "string" then return "" end
    if addon.Zones and addon.Zones.Normalize then return addon.Zones.Normalize(text) end
    return text:lower()
end
Import.Normalize = normalize

function Import.BuildIndex(pack, report)
    local guides = {}
    local statusById = {}
    for _, info in ipairs(report and report.guides or {}) do statusById[info.guideId or ""] = info end
    for _, guide in ipairs(pack.guides) do
        local titles, search = {}, {}
        for locale, map in pairs(pack.texts or {}) do
            if type(map) == "table" and type(map[guide.titleKey]) == "string" then
                titles[locale] = addon.Texts.Sanitize(map[guide.titleKey])
                search[#search + 1] = normalize(map[guide.titleKey])
            end
        end
        local zones, zoneSeen, quests, questSeen, npcs = {}, {}, {}, {}, {}
        local levelMin, levelMax = guide.level and guide.level.min, guide.level and guide.level.max
        local function addZone(id)
            if type(id) == "number" and not zoneSeen[id] then zoneSeen[id] = true; zones[#zones + 1] = id end
        end
        local function addNpc(npc)
            if type(npc) ~= "table" then return end
            for _, name in pairs(type(npc.names) == "table" and npc.names or {}) do npcs[#npcs + 1] = normalize(name) end
            if npc.nameKey then
                for _, map in pairs(pack.texts or {}) do
                    if type(map) == "table" and type(map[npc.nameKey]) == "string" then npcs[#npcs + 1] = normalize(map[npc.nameKey]) end
                end
            end
            if npc.npcId then npcs[#npcs + 1] = "#" .. npc.npcId end
        end
        for _, step in ipairs(guide.steps) do
            addZone(step.zoneMapId)
            for _, action in ipairs(step.actions or {}) do
                if type(action.coords) == "table" then addZone(action.coords.mapId) end
                addZone(action.mapId); addZone(action.toMapId)
                if type(action.questId) == "number" and not questSeen[action.questId] then
                    questSeen[action.questId] = true; quests[#quests + 1] = action.questId
                end
                addNpc(action.npc)
                for _, npc in ipairs(type(action.targets) == "table" and action.targets or {}) do addNpc(npc) end
            end
        end
        for _, word in ipairs(guide.categories or {}) do search[#search + 1] = normalize(word) end
        for _, word in ipairs(guide.tags or {}) do search[#search + 1] = normalize(word) end
        local info = statusById[guide.guideId] or {}
        guides[#guides + 1] = {
            guideId = guide.guideId, titleKey = guide.titleKey, titles = titles, steps = #guide.steps,
            zones = zones, levelMin = levelMin, levelMax = levelMax, factions = guide.factions, classes = guide.classes,
            categories = guide.categories, tags = guide.tags, folder = guide.folder, internal = guide.internal == true,
            status = info.status or "playable", unsupported = info.unsupported or 0, unverified = info.unverified or 0,
            search = table.concat(search, " "), npcs = table.concat(npcs, " "),
            quests = #quests > 0 and (" " .. table.concat(quests, " ") .. " ") or "",
        }
    end
    return {guides = guides}
end

-- -----------------------------------------------------------------------------
-- Analyse d'un pack / pack analysis
-- -----------------------------------------------------------------------------
local function packTitle(pack)
    local meta = type(pack.metadata) == "table" and pack.metadata or {}
    if meta.titleKey then
        local text = addon.Texts.Resolve(pack, meta.titleKey)
        if text then return addon.Texts.Sanitize(text) end
    end
    if type(meta.title) == "string" then return addon.Texts.Sanitize(meta.title) end
    return pack.packId
end
Import.PackTitle = packTitle

local function newTx(kind)
    txCounter = txCounter + 1
    local id = "t" .. txCounter
    local tx = {id = id, kind = kind, created = now()}
    transactions[id] = tx
    return tx
end

function Import.Get(id) return transactions[id] end
function Import.Cancel(id) transactions[id] = nil end

-- Analyse sans rien modifier. Renvoie la transaction (tx.ok, tx.report…).
-- Analyses without changing anything.
function Import.AnalyzePack(pack, jsonText, opts)
    local tx = newTx("pack")
    tx.pack = pack
    local chunked = opts and opts.yield
    local report = Schema.ValidatePack(pack, chunked and 1000 or nil)
    report.yieldEvery = nil
    tx.report = report
    if report.ok then
        tx.hashes = Schema.Hashes(pack, opts and opts.yield and 4096 or nil)
        if not tx.hashes then report:error("$", "encode_failed", T("Forme canonique impossible à calculer."))
        else Schema.CheckIntegrity(pack, tx.hashes, report) end
    end
    tx.ok = report.ok
    tx.title = Schema.isObject(pack) and Schema.isString(pack.packId) and packTitle(pack) or "?"
    if not tx.ok then return tx end
    tx.json = Json.Encode(pack, nil, chunked and 3000 or nil)
    tx.index = Import.BuildIndex(pack, report)
    local library = addon.Store.Library()
    local existing = library.packs[pack.packId]
    tx.conflict = "new"
    if type(existing) == "table" and type(existing.revisions) == "table" then
        local same = existing.revisions[pack.revision]
        if same and same.hashes and same.hashes.content == tx.hashes.content then
            tx.conflict = "identical"
        else
            for key, revision in pairs(existing.revisions) do
                if revision.hashes and revision.hashes.content == tx.hashes.content then
                    tx.conflict, tx.identicalKey = "identical", key
                end
            end
            if tx.conflict ~= "identical" then
                tx.conflict = same and "same_revision" or "update"
                tx.currentRevision = existing.current
            end
        end
    end
    local meta = type(pack.metadata) == "table" and pack.metadata or {}
    tx.preview = {
        title = tx.title, packId = pack.packId, revision = pack.revision, author = meta.author,
        rights = meta.rights or meta.license, provenance = meta.provenance, locales = report.locales,
        guides = report.counts.guides, steps = report.counts.steps, actions = report.counts.actions,
        playable = report.counts.playable, partial = report.counts.partial, manual = report.counts.manual,
        unsupported = report.counts.unsupported, unverified = report.counts.unverified,
        warnings = #report.warnings, bytes = #tx.json, coverage = report.coverage, conflict = tx.conflict,
        testOnly = meta.testOnly == true, externalRefs = #report.externalRefs,
    }
    return tx
end

-- Analyse d'un texte collé (une ou plusieurs enveloppes).
-- Analyses pasted text (one or several envelopes).
function Import.AnalyzeText(text, opts)
    if type(opts) ~= "table" then opts = nil end
    local items = Import.ParseAll(text, opts)
    -- Réponse d'IA : explication avant le bloc, ignorée. / AI answer: preamble ignored.
    if items[1] and items[1].kind == "unknown" and items[1].error and items[1].error.code == "unknown_format" then
        local at = (text or ""):find("\n#SQE%-[%u%-]+ v%d")
        if at then
            local tx = Import.AnalyzeText(text:sub(at + 1), opts)
            if type(tx) == "table" then tx.preamble = true end
            return tx
        end
    end
    if #items == 0 then return {ok = false, kind = "empty", message = T("Rien à importer : la zone est vide.")} end
    local first = items[1]
    for _, item in ipairs(items) do
        if item.error then
            return {ok = false, kind = item.kind, message = errorText(item.error), error = item.error}
        end
    end
    if first.kind == "pack" then
        local tx = Import.AnalyzePack(first.value, first.text, opts)
        if #items > 1 then tx.extra = #items - 1 end
        return tx
    elseif first.kind == "part" then
        local last
        for _, item in ipairs(items) do
            if item.error then return {ok = false, kind = "part", message = errorText(item.error)} end
            if item.kind ~= "part" then return {ok = false, kind = "part", message = T("Fragments mélangés avec un autre contenu.")} end
            last = Import.AddPart(item.value)
            if not last.ok then return last end
        end
        if last.complete then
            local tx = Import.AnalyzeText(last.text, opts)
            if type(tx) == "table" then tx.fromParts = last.tx end
            return tx
        end
        return last
    elseif first.kind == "texts" then
        return Import.AnalyzeTexts(first.value)
    elseif first.kind == "patch" then
        return {ok = true, kind = "patch", value = first.value, text = first.text}
    elseif first.kind == "route" then
        return {ok = true, kind = "route", text = first.text}
    elseif first.kind == "export" then
        return {ok = false, kind = "export", message = T("C'est un export pour une IA, pas un guide à importer.")}
    end
    return {ok = false, kind = "unknown", message = T("Contenu JSON non reconnu (ni pack, ni fragment, ni patch).")}
end

-- -----------------------------------------------------------------------------
-- Validation définitive / commit
-- choice : "import" (nouveau pack), "new_version", "keep_both", "cancel".
-- -----------------------------------------------------------------------------
local function ensureFolderPath(root, path)
    local parent = root
    for _, name in ipairs(type(path) == "table" and path or {}) do
        if type(name) == "string" and name ~= "" then
            local found
            for _, folder in ipairs(addon.Store.Children(parent)) do
                if folder.name == name then found = folder.id end
            end
            parent = found or addon.Store.CreateFolder(name, parent)
        end
    end
    return parent
end

function Import.Commit(id, choice, folderId)
    local tx = transactions[id]
    if not tx or tx.kind ~= "pack" then return {ok = false, message = T("Transaction inconnue ou expirée : analyse à refaire.")} end
    if not tx.ok then return {ok = false, message = T("Pack invalide : rien n'a été importé.")} end
    if choice == "cancel" then transactions[id] = nil; return {ok = true, cancelled = true, message = T("Import annulé : bibliothèque inchangée.")} end
    if tx.conflict == "identical" then
        transactions[id] = nil
        if tx.fromParts then addon.Store.Library().pending[tx.fromParts] = nil end
        return {ok = true, unchanged = true, message = T("Ce pack est déjà dans la bibliothèque (contenu identique) : rien à faire.")}
    end
    if (tx.conflict == "same_revision" or tx.conflict == "update") and choice ~= "new_version" and choice ~= "keep_both" then
        return {ok = false, message = T("Choix requis : nouvelle version, conserver les deux, ou annuler.")}
    end
    local pack, library = tx.pack, addon.Store.Library()
    local result
    local ok, err = pcall(function()
        -- Préparation complète hors place. / Full staging first.
        local key = pack.revision
        if tx.conflict == "same_revision" then key = pack.revision .. "#" .. tx.hashes.content:sub(1, 8) end
        local meta = type(pack.metadata) == "table" and pack.metadata or {}
        local entry = {
            json = tx.json, hashes = tx.hashes, revision = pack.revision, key = key, importedAt = now(),
            sourceLocale = pack.sourceLocale, locales = tx.report.locales, title = tx.title,
            meta = {author = type(meta.author) == "string" and meta.author or nil,
                rights = type(meta.rights) == "string" and meta.rights or nil,
                license = type(meta.license) == "string" and meta.license or nil,
                provenance = type(meta.provenance) == "string" and meta.provenance or nil,
                allowExport = meta.allowExport ~= false, testOnly = meta.testOnly == true},
            status = tx.preview.partial > 0 and "partial" or "playable",
            counts = {guides = tx.preview.guides, steps = tx.preview.steps, unsupported = tx.preview.unsupported,
                unverified = tx.preview.unverified, warnings = tx.preview.warnings},
            index = tx.index, bytes = #tx.json,
        }
        local old = library.packs[pack.packId]
        local staged = {packId = pack.packId, revisions = {}, current = old and old.current}
        if type(old) == "table" and type(old.revisions) == "table" then
            for k, v in pairs(old.revisions) do staged.revisions[k] = v end
        end
        staged.revisions[key] = entry
        if not staged.current or tx.conflict == "new" or choice == "new_version" then staged.current = key end
        -- Rangement : dossier choisi, puis chemin proposé par le guide.
        local placements = {}
        for _, guide in ipairs(tx.index.guides) do
            placements[addon.Store.PackKey(pack.packId, guide.guideId)] = guide.folder
        end
        -- Application (affectations simples, ne peuvent pas échouer à moitié).
        library.packs[pack.packId] = staged
        for itemKey, path in pairs(placements) do
            if library.placements[itemKey] == nil or folderId then
                library.placements[itemKey] = ensureFolderPath(folderId, path)
            end
        end
        result = {ok = true, packId = pack.packId, revision = key, guides = tx.preview.guides, current = staged.current == key}
    end)
    if not ok then
        addon.recordError("Import.Commit", err)
        return {ok = false, message = T("Échec pendant l'enregistrement : bibliothèque inchangée.") .. " " .. tostring(err)}
    end
    if tx.fromParts then library.pending[tx.fromParts] = nil end
    transactions[id] = nil
    if addon.Registry then addon.Registry.Invalidate(pack.packId) end
    addon.Store.Log("import", ("%s %s"):format(pack.packId, result.revision), {guides = result.guides})
    result.message = T("Pack importé : %s (révision %s, %d guide(s)).", tx.title, result.revision, result.guides)
    return result
end

-- Données invalides mais lisibles : gardées en quarantaine, non jouables.
-- Invalid but readable data: kept in quarantine, not playable.
function Import.Quarantine(id)
    local tx = transactions[id]
    if not tx or tx.kind ~= "pack" then return {ok = false, message = T("Transaction inconnue ou expirée.")} end
    local encoded = Json.Encode(tx.pack)
    local library = addon.Store.Library()
    local first = tx.report.errors[1]
    library.quarantine[#library.quarantine + 1] = {kind = "pack", json = encoded, at = now(),
        packId = Schema.isObject(tx.pack) and tx.pack.packId or nil, errors = #tx.report.errors,
        reason = first and (first.path .. " : " .. first.message) or "?"}
    transactions[id] = nil
    return {ok = true, message = T("Données mises en quarantaine (non jouables) ; la bibliothèque n'a pas changé.")}
end

-- -----------------------------------------------------------------------------
-- Fragments / fragments
-- -----------------------------------------------------------------------------
function Import.AddPart(part)
    local isString, isInt = Schema.isString, Schema.isInt
    local function bad(message) return {ok = false, kind = "part", message = message} end
    if not Schema.isObject(part) then return bad(T("Fragment illisible.")) end
    if not isString(part.tx) or not part.tx:match("^[%w%-_]+$") or #part.tx > 64 then return bad(T("Fragment : identifiant de transaction invalide.")) end
    if not (isInt(part.part) and isInt(part.total) and part.part >= 1 and part.total >= 1 and part.part <= part.total and part.total <= 100000) then
        return bad(T("Fragment : numéro ou total invalide."))
    end
    if not isString(part.sha256) or not part.sha256:match("^%x+$") or #part.sha256 ~= 64 then return bad(T("Fragment : empreinte du texte complet absente.")) end
    if (part.encoding or "text") ~= "text" then return bad(T("Fragment : encodage non pris en charge.")) end
    if not isString(part.data) then return bad(T("Fragment : contenu absent.")) end
    if part.partSha256 ~= nil and addon.Sha256.Hex(part.data) ~= part.partSha256 then
        return bad(T("Fragment %d/%d altéré (empreinte incorrecte) : refusé.", part.part, part.total))
    end
    local pending = addon.Store.Library().pending
    local entry = pending[part.tx]
    if entry and (entry.total ~= part.total or entry.sha256 ~= part.sha256:lower()) then
        return bad(T("Fragment incompatible avec la transaction en cours (total ou empreinte différents) : refusé."))
    end
    if not entry then
        entry = {total = part.total, sha256 = part.sha256:lower(), parts = {}, started = now()}
        pending[part.tx] = entry
    end
    local previous = entry.parts[part.part]
    if previous and previous ~= part.data then
        return bad(T("Fragment %d/%d reçu deux fois avec un contenu différent : refusé.", part.part, part.total))
    end
    entry.parts[part.part] = part.data
    local received = 0
    for index = 1, entry.total do if entry.parts[index] then received = received + 1 end end
    local status = {ok = true, kind = "part", tx = part.tx, received = received, total = entry.total, complete = false,
        message = T("Fragments reçus : %d/%d. Colle les suivants (dans n'importe quel ordre).", received, entry.total)}
    if received == entry.total then
        local pieces = {}
        for index = 1, entry.total do pieces[index] = entry.parts[index] end
        local full = table.concat(pieces)
        if addon.Sha256.Hex(full) ~= entry.sha256 then
            pending[part.tx] = nil
            return bad(T("Tous les fragments sont là, mais l'empreinte du texte complet est incorrecte : rien n'a été importé."))
        end
        status.complete, status.text = true, full
        status.message = T("Fragments complets et vérifiés (%d).", entry.total)
    end
    return status
end

function Import.PendingParts()
    local list = {}
    for tx, entry in pairs(addon.Store.Library().pending) do
        local received = 0
        for index = 1, entry.total or 0 do if entry.parts and entry.parts[index] then received = received + 1 end end
        list[#list + 1] = {tx = tx, received = received, total = entry.total, started = entry.started}
    end
    return list
end

function Import.DropPending(tx) addon.Store.Library().pending[tx] = nil end

-- Découpe un texte en fragments importables (bornes UTF-8 respectées).
-- Splits a text into importable fragments (UTF-8 boundaries kept).
function Import.Fragment(text, size, txId)
    size = math.max(1024, math.min(size or 200000, addon.REGISTRY.limits.maxFragmentBytes))
    local sha = addon.Sha256.Hex(text)
    txId = txId or ("x" .. sha:sub(1, 12))
    local pieces, position = {}, 1
    while position <= #text do
        local finish = math.min(#text, position + size - 1)
        while finish < #text and finish > position do
            local b = text:byte(finish + 1)
            if b < 0x80 or b >= 0xC0 then break end
            finish = finish - 1
        end
        pieces[#pieces + 1] = text:sub(position, finish)
        position = finish + 1
    end
    local out = {}
    for index, data in ipairs(pieces) do
        local part = Json.NewObject({tx = txId, part = index, total = #pieces, sha256 = sha, partSha256 = addon.Sha256.Hex(data),
            encoding = "text", data = data})
        out[index] = "#SQE-PACK-PART v1\n" .. Json.Encode(part) .. "\n#END"
    end
    return out
end

-- -----------------------------------------------------------------------------
-- Traductions ajoutées après l'import / late translations
-- #SQE-PACK-TEXTS v1 : {schemaVersion, packId, revision, topologyHash, locale, texts}
-- -----------------------------------------------------------------------------
function Import.AnalyzeTexts(value)
    local tx = newTx("texts")
    local function fail(message) tx.ok, tx.message = false, message; return tx end
    if not Schema.isObject(value) or value.schemaVersion ~= 1 then return fail(T("Traduction : schemaVersion 1 attendu.")) end
    if not Schema.isString(value.locale) or not value.locale:match("^%l%l%u%u$") then return fail(T("Traduction : locale invalide.")) end
    if not Schema.isObject(value.texts) then return fail(T("Traduction : objet texts attendu.")) end
    local pack = addon.Store.Library().packs[value.packId or ""]
    local revision = pack and pack.revisions and pack.revisions[value.revision or ""]
    if not revision then return fail(T("Traduction : pack ou révision absent de la bibliothèque.")) end
    if value.topologyHash ~= revision.hashes.topology then
        return fail(T("Traduction refusée : elle a été préparée pour une autre topologie du pack."))
    end
    local count, invalid = 0, 0
    for key, text in pairs(value.texts) do
        if type(key) == "string" and type(text) == "string" then count = count + 1 else invalid = invalid + 1 end
    end
    if invalid > 0 then return fail(T("Traduction : %d entrée(s) invalide(s).", invalid)) end
    tx.ok, tx.value, tx.count = true, value, count
    tx.message = T("Traduction %s : %d texte(s) pour %s (révision %s). Topologie, identifiants et progression inchangés.",
        value.locale, count, revision.title or value.packId, value.revision)
    return tx
end

function Import.CommitTexts(id)
    local tx = transactions[id]
    if not tx or tx.kind ~= "texts" or not tx.ok then return {ok = false, message = T("Transaction inconnue ou invalide.")} end
    local value = tx.value
    local library = addon.Store.Library()
    library.translations[value.packId] = library.translations[value.packId] or {}
    local byRevision = library.translations[value.packId]
    byRevision[value.revision] = byRevision[value.revision] or {}
    local staged = {}
    for key, text in pairs(byRevision[value.revision][value.locale] or {}) do staged[key] = text end
    for key, text in pairs(value.texts) do staged[key] = text end
    byRevision[value.revision][value.locale] = staged
    transactions[id] = nil
    if addon.Registry then addon.Registry.Invalidate(value.packId) end
    return {ok = true, message = tx.message}
end

-- -----------------------------------------------------------------------------
-- Export / export
-- -----------------------------------------------------------------------------
function Import.ExportPack(packId, revisionKey)
    local pack = addon.Store.Library().packs[packId]
    local entry = pack and pack.revisions and pack.revisions[revisionKey or pack.current]
    if not entry then return nil, T("Pack introuvable.") end
    if entry.meta and entry.meta.allowExport == false then
        return nil, T("Le créateur de ce pack n'autorise pas son export.")
    end
    return "#SQE-GUIDE-PACK v1\n" .. entry.json .. "\n#END"
end

-- Guide personnel v1 → pack natif (pour partager ou convertir).
-- Personal v1 route → native pack.
local V1_TO_NATIVE = {go = "navigate", talk = "interact", kill = "questObjective", loot = "questObjective",
    use = "useItem", accept = "acceptQuest", turnin = "turnInQuest", fly = "fly", boat = "transport",
    hearth = "useHearthstone", train = "trainSkill", shop = "vendorHint", note = "note"}

function Import.RouteToPack(route, packId)
    local locale = addon.Texts.DisplayLocale()
    local texts = Json.NewObject({})
    local steps = Json.NewArray({})
    texts["guide.title"] = route.title or T("Sans titre")
    for index, step in ipairs(route.steps or {}) do
        local kind = V1_TO_NATIVE[step.action] or "note"
        local action = Json.NewObject({id = ("a%d"):format(index), type = kind, textKey = ("s%d"):format(index)})
        texts[("s%d"):format(index)] = step.text ~= "" and step.text or addon.Route.ActionLabel(step.action)
        if step.mapID and step.x and step.y then
            action.coords = Json.NewObject({kind = "map_percent", mapId = step.mapID, x = step.x, y = step.y,
                verification = "unverified", source = step.source or "v1"})
        end
        if kind == "questObjective" or kind == "acceptQuest" or kind == "turnInQuest" then
            if step.quest then action.questId = step.quest else action.type = "note" end
        end
        if kind == "useItem" then action.type = "manual" end
        if (kind == "fly" or kind == "transport" or kind == "useHearthstone") then
            if step.mapID then action.toMapId = step.mapID end
            if kind == "transport" then action.mode = "boat" end
            if not step.mapID and kind ~= "useHearthstone" then action.type = "note" end
            action.coords = nil
        end
        if step.target and step.target ~= "" then
            local targets = Json.NewArray({})
            for name in step.target:gmatch("[^,]+") do
                name = name:match("^%s*(.-)%s*$")
                if name ~= "" then targets[#targets + 1] = Json.NewObject({names = Json.NewObject({[locale] = name})}) end
            end
            if #targets > 0 and (action.type == "questObjective" or action.type == "note") then
                if action.type == "note" then action.type = "target" end
                action.targets = targets
            end
        end
        local native = Json.NewObject({id = ("s%d"):format(index), order = index, actions = Json.NewArray({action})})
        if step.details and step.details ~= "" then
            texts[("s%d.details"):format(index)] = step.details
            native.detailsKey = ("s%d.details"):format(index)
        end
        if step.mapID then native.zoneMapId = step.mapID end
        steps[#steps + 1] = native
    end
    return Json.NewObject({schemaVersion = 1, packId = packId or ("personal." .. (route.id or "guide")):gsub("[^%w%._%-]", "-"),
        revision = "1", game = "FOREVER", sourceLocale = locale,
        metadata = Json.NewObject({title = route.title or T("Sans titre"), author = UnitName and UnitName("player") or nil,
            provenance = "Shadsun Quest Export v1 route"}),
        texts = Json.NewObject({[locale] = texts}),
        guides = Json.NewArray({Json.NewObject({guideId = "main", titleKey = "guide.title", steps = steps})})})
end

-- -----------------------------------------------------------------------------
-- Suppression volontaire d'une révision ou d'un pack / voluntary deletion
-- -----------------------------------------------------------------------------
function Import.DeleteRevision(packId, revisionKey)
    local library = addon.Store.Library()
    local pack = library.packs[packId]
    if not pack or not pack.revisions[revisionKey] then return false end
    pack.revisions[revisionKey] = nil
    if pack.current == revisionKey then
        pack.current = nil
        local latest
        for key, entry in pairs(pack.revisions) do
            if not latest or (entry.importedAt or 0) > (pack.revisions[latest].importedAt or 0) then latest = key end
        end
        pack.current = latest
    end
    if not next(pack.revisions) then library.packs[packId] = nil end
    if addon.Registry then addon.Registry.Invalidate(packId) end
    addon.Store.Log("delete", packId .. " " .. revisionKey)
    return true
end

function Import.SetCurrentRevision(packId, revisionKey)
    local pack = addon.Store.Library().packs[packId]
    if not pack or not pack.revisions[revisionKey] then return false end
    pack.current = revisionKey
    if addon.Registry then addon.Registry.Invalidate(packId) end
    return true
end
