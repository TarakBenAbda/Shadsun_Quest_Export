-- =============================================================================
-- Shadsun Quest Export — QuestLog.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Journal de quêtes, liste des catégories et assemblage de l'export
--      (sections mises en cache quelques secondes).
-- EN : Quest log, category list and export assembly (sections cached
--      for a few seconds).
-- =============================================================================

local _, addon = ...
local T = addon.T

local function oneLine(value, fallback)
    local line = addon.text(value)
    return line or fallback
end

local function formatObjective(objective)
    local count = type(objective.numRequired) == "number" and objective.numRequired or nil
    -- Codes de grammaire « |4singulier:pluriel; » résolus. / Grammar codes resolved.
    local description = oneLine(addon.grammar(objective.text, count), T("Objectif sans libellé"))
    local progress = ""

    -- WoW inclut parfois déjà le compteur dans le libellé localisé.
    if type(objective.numFulfilled) == "number" and count and count > 0 then
        local counter = ("%d/%d"):format(objective.numFulfilled, count)
        if not description:find("%f[%d]" .. counter .. "%f[^%d]") then
            progress = " (" .. counter .. ")"
        end
    end

    local marker = objective.finished and "[x]" or "[ ]"
    return ("  %s %s%s"):format(marker, description, progress)
end

-- « Benjy Wheeler — Rives Claires #2548 55.0 72.8 »
local function pointText(point)
    if not point then return end
    addon.cite(point.mapID)
    local zone = addon.Zones.Name(point.mapID) or "?"
    local where = ("%s #%d %.1f %.1f"):format(zone, point.mapID, point.x, point.y)
    if point.count and point.count > 1 then where = where .. " " .. T("(centre de %d positions)", point.count) end
    local name = point.name or "?"
    if point.from then name = name .. " " .. T("(sur %s)", point.from) end
    return name .. " — " .. where
end

-- Positions QuestieDB d'une quête du journal. / QuestieDB positions for a log quest.
local function appendQuestie(lines, questID, isReady)
    local quest = addon.Questie.Quest(questID)
    if not quest then return end
    if quest.level then
        lines[#lines + 1] = "  " .. T("Niveau de quête : %d", quest.level)
            .. (quest.requiredLevel and (" | " .. T("requis : %d", quest.requiredLevel)) or "")
    end
    local ender = pointText(quest.ender)
    if ender then lines[#lines + 1] = "  " .. T("Rendre à : %s", ender) end
    if not isReady then
        for index, point in ipairs(quest.objectives) do
            if index > 3 then break end
            lines[#lines + 1] = "  " .. T("Objectif : %s", pointText(point))
        end
    end
end

local function appendActiveQuests(lines)
    local questLog = C_QuestLog
    if not questLog or not questLog.GetNumQuestLogEntries or not questLog.GetInfo
        or not questLog.GetQuestObjectives or not questLog.IsComplete or not questLog.IsFailed then
        lines[#lines + 1] = T("Quêtes actives : indisponibles.")
        return
    end
    local summaryIndex = #lines + 1
    local withQuestie = addon.Questie.Available()

    local entryCount, journalCount = questLog.GetNumQuestLogEntries()
    local group, lastPrintedGroup = T("Autres quêtes"), nil
    local exported, ready, objectivesPending = 0, 0, 0

    -- Les en-têtes donnent les groupes du journal. Les entrées masquées par
    -- le jeu sont exclues. L'export ne déplie ni ne sélectionne les quêtes.
    for index = 1, entryCount do
        local entry = questLog.GetInfo(index)
        if entry and entry.isHeader then
            group = oneLine(entry.title, T("Autres quêtes"))
        elseif entry and not entry.isHidden and entry.questID and entry.questID > 0 then
            local questID = entry.questID
            if group ~= lastPrintedGroup then
                lines[#lines + 1] = ""
                lines[#lines + 1] = "== " .. group .. " =="
                lastPrintedGroup = group
            end

            local isReady = questLog.IsComplete(questID)
            local status = T("En cours")
            if isReady then
                status = T("À rendre")
                ready = ready + 1
            elseif questLog.IsFailed(questID) then
                status = T("Échouée")
            end
            local title = oneLine(entry.title, T("Titre indisponible"))
            lines[#lines + 1] = ("- [%s] %s (ID %d)"):format(status, title, questID)
            exported = exported + 1

            local objectives = addon.read(questLog.GetQuestObjectives, questID)
            if objectives == nil then
                -- Un résultat nil peut être temporaire. Une table vide est
                -- normale pour certaines quêtes, notamment les livraisons.
                objectivesPending = objectivesPending + 1
                lines[#lines + 1] = "  " .. T("Objectifs indisponibles pour cet export.")
            else
                for _, objective in ipairs(objectives) do
                    lines[#lines + 1] = formatObjective(objective)
                end
            end
            if withQuestie then
                local ok, err = pcall(appendQuestie, lines, questID, isReady)
                if not ok then addon.recordError("QuestieDB", err) end
            end
        end
    end

    table.insert(lines, summaryIndex, T("Quêtes exportées : %d | À rendre : %d", exported, ready))
    local position = summaryIndex + 1
    if withQuestie then
        local version, mode = addon.Questie.Version()
        table.insert(lines, position, T("Positions des quêtes : QuestieDB %s (%s), coordonnées Forever 0–100.",
            tostring(version), tostring(mode or "?")))
        position = position + 1
    end
    if type(journalCount) == "number" and journalCount > exported then
        table.insert(lines, position, T("Le journal compte plus de quêtes. Déplie ses sections et relance l’export si une quête manque."))
    end
    if exported == 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = T("Aucune quête exportable dans le journal.")
    end
    if objectivesPending > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = T("Si des objectifs manquent, attends quelques secondes et clique sur Actualiser.")
    end
end

-- -----------------------------------------------------------------------------
-- Catégories : clé, libellé, fonction, incluse dans Résumé, description.
-- Categories: key, label, function, in Summary preset, description.
-- -----------------------------------------------------------------------------
addon.exportCategories = {
    {"quests", "Quêtes actives", appendActiveQuests, true, "Quêtes du journal, statut et objectifs, plus les 10 dernières remises datées."},
    {"history", "Historique des quêtes", addon.AppendHistory, false, "Toutes les quêtes marquées terminées, avec leur titre quand le jeu le fournit."},
    {"position", "Position et foyer", addon.appendPosition, true, "Zone, coordonnées, lien TomTom, lieu de rappel et temps de recharge de la pierre de foyer."},
    {"flights", "Points de vol", addon.appendFlights, true, "Points de vol relevés en ouvrant la carte chez un maître de vol."},
    {"professions", "Métiers", addon.appendProfessions, true, "Rang et plafond de chaque métier appris."},
    {"talents", "Talents", addon.appendTalents, true, "Talents appliqués et points disponibles."},
    {"weapons", "Armes équipées", addon.appendWeapons, true, "Armes, dégâts, vitesse et DPS de l'infobulle."},
    {"equipment", "Équipement détaillé", addon.appendEquipment, false, "Chaque emplacement équipé avec niveau d'objet et lien complet."},
    {"stats", "Statistiques", addon.appendStats, false, "PV, mana, caractéristiques, armure et pourcentages de combat."},
    {"auras", "Effets actifs", addon.appendAuras, false, "Effets bénéfiques et négatifs en cours."},
    {"bags", "Sacs portés", addon.appendBags, false, "Contenu des sacs portés, case par case, avec les quantités."},
    {"bank", "Banque", addon.appendBank, false, "Contenu de la banque et de ses sacs, relevé à ta dernière visite chez un banquier, avec un total par objet."},
    {"recipes", "Recettes de cuisine", addon.appendCooking, false, "Recettes connues et ingrédients, relevés en ouvrant la fenêtre Cuisine."},
    {"actions", "Barres d’action", addon.appendActions, false, "Sorts, objets et macros placés sur les barres natives."},
    {"macros", "Macros (texte)", addon.appendMacros, false, "Nom et texte complet des macros. À relire avant de partager."},
    {"bindings", "Raccourcis clavier", addon.appendBindings, false, "Touches associées aux commandes du jeu."},
    {"spells", "Grimoire", addon.appendSpellbook, false, "Sorts connus par onglet, avec rang et ID."},
    {"progress", "XP, bourse, monnaies", addon.appendProgress, false, "Expérience, repos, argent et monnaies."},
    {"reputation", "Réputations", addon.appendReputations, false, "Factions visibles dans la fenêtre Réputation."},
    {"collections", "Montures et jouets", addon.appendCollections, false, "Montures et jouets obtenus, si le client les gère."},
    {"addons", "Addons chargés", addon.appendLoadedAddons, false, "Nom et version des add-ons actifs."},
    {"route", "Itinéraire en cours", addon.appendRoute, true, "Itinéraire actif au format v1, avec l'état de chaque étape."},
    {"state", "État du guide", addon.appendExportState, true, "Versions de l'add-on et du jeu, guide actif, étapes faites, passées (motifs), conditions non remplies."},
    {"dungeon", "Donjon", addon.appendDungeonSection, true, "Objectifs du donjon en cours et dernier résumé de donjon."},
    {"gearGoals", "Objectifs d'équipement", addon.appendGearSection, true, "Ensembles visés (T0, BiS…) : porté, sacs, banque ou manquant."},
    {"changes", "Changements (Delta)", addon.appendChanges, false, "Quêtes, équipement, objets et étapes changés depuis le dernier export Complet."},
}

-- Préréglage Delta : contexte minimal + changements. / Delta preset.
local DELTA = {position = true, route = true, state = true, dungeon = true, changes = true}

function addon.exportSelection(preset)
    local selection = {}
    for _, category in ipairs(addon.exportCategories) do
        selection[category[1]] = (preset == "all" and category[1] ~= "changes") or (preset == "summary" and category[4] == true)
            or (preset == "delta" and DELTA[category[1]] == true)
    end
    return selection
end

-- Complète une sélection enregistrée avec les catégories ajoutées depuis.
-- Fills a saved selection with categories added since it was saved.
function addon.completeSelection(selection)
    local defaults = addon.exportSelection("summary")
    for key, value in pairs(defaults) do
        if type(selection[key]) ~= "boolean" then selection[key] = value end
    end
    return selection
end

-- -----------------------------------------------------------------------------
-- Cache des sections : cocher une case ne recalcule que la nouvelle section.
-- Section cache: ticking a box only computes the new section.
-- -----------------------------------------------------------------------------
local cache = {}
local CACHE_SECONDS = 20

function addon.ClearExportCache()
    for key in pairs(cache) do cache[key] = nil end
end

-- Un module facultatif ne doit ni interrompre la copie ni laisser un bloc à moitié écrit.
-- Les cartes citées par la section sont gardées avec elle dans le cache.
-- An optional module must neither break the copy nor leave a half-written block.
local function sectionLines(category, includeAll, force, stats)
    local key = category[1] .. (includeAll and "" or ":court") .. ":" .. addon.Lang()
    local now = addon.read(GetTime) or 0
    local hit = cache[key]
    if not force and hit and now - hit.at < CACHE_SECONDS then return hit.lines, hit.maps end
    local lines, maps = {}, {}
    addon.citing = maps
    local ok, err = pcall(category[3], lines, includeAll)
    addon.citing = nil
    if not ok then
        addon.recordError(category[2], err)
        lines = {}
        addon.section(lines, T(category[2]))
        lines[#lines + 1] = T("Données indisponibles pour cet export. Détail : /shadsun diag")
    end
    cache[key] = {lines = lines, maps = maps, at = now}
    stats.rebuilt = stats.rebuilt + 1
    return lines, maps
end

-- Référentiel des cartes citées : numéro → nom français / anglais.
-- Cited maps reference: number → French / English name.
local function appendMaps(lines, maps)
    local ids = {}
    for mapID in pairs(maps) do ids[#ids + 1] = mapID end
    if #ids == 0 then return end
    table.sort(ids)
    addon.section(lines, T("Cartes citées (numéro : français / anglais)"))
    for _, mapID in ipairs(ids) do
        local french = addon.Zones.Name(mapID, "fr") or "?"
        local english = addon.Zones.Name(mapID, "en") or "?"
        lines[#lines + 1] = ("- #%d : %s / %s"):format(mapID, french, english)
    end
end

function addon.BuildExport(version, selection, force)
    local character = UnitName("player")
    if not character or character == "" or character == UNKNOWNOBJECT then
        return nil, T("Le personnage est en cours de chargement. Réessaie dans un instant.")
    end
    local clock = debugprofilestop
    local started = clock and clock()
    local stats = {rebuilt = 0}

    local class = addon.text(addon.read(UnitClass, "player"))
    local faction = addon.text(addon.read(UnitFactionGroup, "player"))
    local realm = addon.text(addon.read(GetRealmName)) or addon.text(addon.read(GetNormalizedRealmName))
    local _, _, _, interface = addon.read(GetBuildInfo)
    local lines = {
        "Shadsun Quest Export v" .. version .. " — World of Warcraft: Forever"
            .. (interface and (" (interface " .. tostring(interface) .. ")") or ""),
        T("À lire : Forever peut différer de Classic et de Retail. Coordonnées de 0 à 100 ; « Zone #1234 » = numéro de carte ; les relevés partiels sont signalés."),
        T("Export UTC : %s", date("!%Y-%m-%d %H:%M:%S", time())),
        T("Personnage : %s | Niveau : %s", character, tostring(UnitLevel("player"))),
        T("Royaume : %s | Zone actuelle : %s", realm or T("Inconnu"), oneLine(GetZoneText(), T("Inconnue"))),
    }
    if class or faction then
        lines[#lines + 1] = T("Classe : %s | Faction : %s", class or T("indisponible"), faction or T("indisponible"))
    end

    local cited = {}
    for _, category in ipairs(addon.exportCategories) do
        local section, maps
        if selection[category[1]] then
            section, maps = sectionLines(category, true, force, stats)
        elseif category[1] == "history" and selection.quests then
            section, maps = sectionLines(category, false, force, stats)
        end
        for _, line in ipairs(section or {}) do lines[#lines + 1] = line end
        for mapID in pairs(maps or {}) do cited[mapID] = true end
    end
    appendMaps(lines, cited)

    local text = table.concat(lines, "\n")
    addon.lastExport = {ms = started and (clock() - started) or nil, chars = #text, rebuilt = stats.rebuilt}
    return text, nil, #lines
end
