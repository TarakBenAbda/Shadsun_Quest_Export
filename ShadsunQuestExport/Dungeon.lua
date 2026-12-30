-- =============================================================================
-- Shadsun Quest Export — Dungeon.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Mode donjon (2.5).
--      - Détection du donjon (GetInstanceInfo) et choix manuel possible.
--      - Objectifs : ceux du guide (@donjon / @objectif), sinon composés à
--        partir des quêtes actives rangées sous le nom du donjon dans le
--        journal. Questie n'est jamais requis.
--      - Liste vivante : vert = fait, jaune = en cours, rouge = obligatoire
--        manquant, gris = facultatif, indisponible ou ignoré. Un boss tué
--        n'est jamais compté comme un objet obtenu : seul l'inventaire compte.
--      - Morts de boss : BOSS_KILL et ENCOUNTER_END (réussite). Le journal de
--        combat n'est jamais utilisé : sur Forever, son inscription est
--        interdite aux add-ons et bloquée par le jeu (3.0.1). Lecture seule.
--      - Alertes discrètes (dans le chat, désactivables) : boss tué mais objet
--        absent, quête prête à rendre, obligatoire incomplet en sortant.
--      - Résumé du donjon : fait, manqué, équipement obtenu, quêtes à rendre,
--        suites, raisons d'y retourner. Ouvert à la demande, et tout seul à la
--        sortie ; le dernier résumé est gardé pour l'export.
-- EN : Dungeon mode: detection or manual choice, guide or quest-log
--      objectives, live colour-coded checklist (a boss kill is never an item),
--      read-only boss kill tracking, discreet alerts, run summary (on demand
--      and automatically on leaving), kept for the export.
-- =============================================================================

local _, addon = ...
local T = addon.T
local D = {}
addon.Dungeon = D

local function data() return addon.characterData() end
local function copy(source)
    local result = {}
    for key, value in pairs(source) do result[key] = value end
    return result
end

local function norm(text) return addon.Import.Normalize(tostring(text or "")):gsub("[%s%p]", "") end

-- -----------------------------------------------------------------------------
-- Détection / detection
-- -----------------------------------------------------------------------------
function D.Instance()
    if not GetInstanceInfo then return nil end
    local name, instanceType, difficultyID, difficultyName, _, _, _, instanceID = addon.read(GetInstanceInfo)
    if instanceType ~= "party" and instanceType ~= "raid" then return nil end
    return {name = name, type = instanceType, id = instanceID, difficulty = difficultyName or difficultyID}
end

-- Définitions de donjon de l'itinéraire actif. / Active route dungeon definitions.
local function routeDungeons()
    local route = addon.Nav and addon.Nav.Active()
    return (route and not route.engine and route.dungeons) or {}, route
end

function D.Options()
    local list = {{"auto", T("Détection automatique")}}
    local dungeons = routeDungeons()
    local keys = {}
    for key in pairs(dungeons) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do list[#list + 1] = {key, dungeons[key].name or key} end
    return list
end

function D.SetManual(key)
    data().dungeonManual = (key ~= "auto") and key or nil
    D.Refresh()
end

local function matchDefinition(instance)
    local dungeons = routeDungeons()
    local manual = data().dungeonManual
    if manual and dungeons[manual] then return dungeons[manual] end
    if not instance then return nil end
    local wanted = norm(instance.name)
    for _, def in pairs(dungeons) do
        if (def.instance and tonumber(def.instance) == instance.id)
            or (def.name and norm(def.name) == wanted) or norm(def.key) == wanted then
            return def
        end
    end
end

-- Quêtes actives rangées sous l'en-tête du donjon. / Active quests under the header.
function D.LogQuests(name)
    local log = C_QuestLog
    local result = {}
    if not name or not log or not log.GetNumQuestLogEntries or not log.GetInfo then return result end
    local wanted = norm(name)
    local count = addon.read(log.GetNumQuestLogEntries) or 0
    local inside = false
    for index = 1, count do
        local entry = addon.read(log.GetInfo, index)
        if entry and entry.isHeader then
            local header = norm(entry.title)
            inside = header ~= "" and (header == wanted or header:find(wanted, 1, true) ~= nil or wanted:find(header, 1, true) ~= nil)
        elseif entry and inside and entry.questID and entry.questID > 0 and not entry.isHidden then
            result[#result + 1] = {quest = entry.questID, label = entry.title}
        end
    end
    return result
end

-- Donjon courant (guide ou journal). / Current dungeon (guide or log).
function D.Current()
    local instance = D.Instance()
    local def = matchDefinition(instance)
    if not def and not instance then return nil end
    local run = D.Run(instance, def)
    local objectives = {}
    if def then
        for _, o in ipairs(def.objectives or {}) do objectives[#objectives + 1] = copy(o) end
    end
    -- Quêtes du journal absentes du guide (facultatif : Questie non requis).
    -- Log quests missing from the guide.
    local known = {}
    for _, o in ipairs(objectives) do if o.quest then known[o.quest] = true end end
    for _, q in ipairs(D.LogQuests((def and def.name) or (instance and instance.name))) do
        if not known[q.quest] then objectives[#objectives + 1] = {label = q.label, quest = q.quest, fromLog = true} end
    end
    for index, o in ipairs(objectives) do
        o.index = index
        o.ignored = run and run.ignored[index] or nil
    end
    return {key = def and def.key or norm(instance and instance.name), name = (def and def.name) or (instance and instance.name),
        wing = def and def.wing, instance = instance, objectives = objectives, run = run, fromGuide = def ~= nil}
end

-- -----------------------------------------------------------------------------
-- Passage dans le donjon / run state
-- -----------------------------------------------------------------------------
function D.Run(instance, def)
    local d = data()
    local key = (def and def.key) or (instance and norm(instance.name))
    if not key then return d.dungeonRun end
    local run = d.dungeonRun
    if type(run) ~= "table" or run.key ~= key then
        run = {key = key, name = (def and def.name) or (instance and instance.name), started = addon.read(time),
            killed = {}, manual = {}, ignored = {}, alerted = {}, startItems = {}}
        d.dungeonRun = run
    end
    run.killed = run.killed or {}; run.manual = run.manual or {}; run.ignored = run.ignored or {}; run.alerted = run.alerted or {}
    return run
end

-- État d'un objectif : done, progress, missing, optional, ignored, unavailable.
-- Objective state.
function D.State(o, run)
    local logic = addon.RouteLogic
    if o.ignored then return "ignored", T("ignoré") end
    if run and run.manual[o.index] then return "done", T("confirmé à la main") end
    if o.item then
        local owned = logic.Owned(o.item)
        local wanted = o.count or 1
        if owned and owned >= wanted then return "done", T("obtenu (%d/%d)", owned, wanted) end
        local killed = o.boss and run and run.killed[norm(o.boss)]
        if killed then return o.optional and "optional" or "missing", T("boss tué, objet absent (%s/%d)", owned or "?", wanted) end
        return o.optional and "optional" or "progress", T("à obtenir (%s/%d)", owned or "?", wanted)
    end
    if o.quest then
        local completed, inLog, ready = logic.QuestState(o.quest)
        if completed then return "done", T("rendue") end
        if ready then return "done", T("prête à rendre") end
        if inLog then
            local objectives = C_QuestLog and addon.read(C_QuestLog.GetQuestObjectives, o.quest)
            local counters = {}
            for _, objective in ipairs(objectives or {}) do
                if objective.numRequired and objective.numRequired > 0 then
                    counters[#counters + 1] = (objective.numFulfilled or 0) .. "/" .. objective.numRequired
                end
            end
            return "progress", #counters > 0 and T("en cours (%s)", table.concat(counters, ", ")) or T("en cours")
        end
        if completed == nil then return "unavailable", T("état inconnu") end
        return o.optional and "unavailable" or "missing", T("quête pas dans le journal")
    end
    if o.boss then
        if run and run.killed[norm(o.boss)] then return "done", T("boss tué") end
        return o.optional and "optional" or "progress", T("à tuer")
    end
    return o.optional and "optional" or "progress", T("à confirmer à la main")
end

D.COLORS = {done = "|cff5fd35f", progress = "|cffffd24a", missing = "|cffff5f5f",
    optional = "|cff9a9a9a", ignored = "|cff9a9a9a", unavailable = "|cff9a9a9a"}

function D.Toggle(kind, index)
    local current = D.Current()
    if not current or not current.run then return end
    local list = current.run[kind]
    list[index] = not list[index] or nil
    D.Refresh()
end

-- -----------------------------------------------------------------------------
-- Événements (lecture seule) / events (read-only)
-- -----------------------------------------------------------------------------
local function alertsOn() return addon.settings().dungeonAlerts ~= false end

local function alert(run, key, text)
    if not alertsOn() or run.alerted[key] then return end
    run.alerted[key] = true
    addon.message("|cffffb347" .. text .. "|r")
end

function D.OnBossKilled(name)
    local instance = D.Instance()
    if not instance or not name then return end
    local current = D.Current()
    if not current then return end
    local run = current.run
    local key = norm(name)
    if run.killed[key] then return end
    run.killed[key] = true
    -- L'objet arrive après le butin : vérification différée.
    -- Loot comes after the kill: delayed check.
    local function check()
        local now = D.Current()
        if not now then return end
        for _, o in ipairs(now.objectives) do
            if o.item and o.boss and norm(o.boss) == key and not o.ignored then
                local owned = addon.RouteLogic.Owned(o.item)
                if owned ~= nil and owned < (o.count or 1) then
                    alert(now.run, "loot" .. o.index, T("%s tué, mais %s n'est pas dans tes sacs : vérifie le butin (à ramasser à la main).",
                        name, addon.itemName and addon.itemName(o.item) or T("objet %d", o.item)))
                end
            end
        end
        D.Refresh()
    end
    if C_Timer and C_Timer.After then C_Timer.After(8, check) else check() end
end

function D.OnQuestLog()
    local current = D.Instance() and D.Current()
    if not current then return end
    for _, o in ipairs(current.objectives) do
        if o.quest and not o.ignored then
            local completed, _, ready = addon.RouteLogic.QuestState(o.quest)
            if ready and not completed then
                alert(current.run, "ready" .. o.quest, T("Quête prête : %s. Rends-la au bon PNJ (parfois dans le donjon).", o.label or o.quest))
            end
        end
    end
    D.Refresh()
end

-- Entrée / sortie : à la sortie, résumé automatique. / Leaving: auto summary.
function D.OnZone()
    local instance = D.Instance()
    local d = data()
    local was = d.dungeonInside
    d.dungeonInside = instance and instance.name or nil
    D.UpdateEvents()
    if instance then
        D.Current()
    elseif was and type(d.dungeonRun) == "table" then
        local summary = D.Summary(true)
        d.lastDungeonSummary = summary
        d.dungeonRun = nil
        if summary and #summary.missed > 0 and alertsOn() then
            addon.message("|cffffb347" .. T("Objectifs obligatoires manqués dans %s : %d (voir le résumé).", summary.name or "?", #summary.missed) .. "|r")
        end
        if addon.settings().dungeonSummaryAuto ~= false and addon.ShowDungeonSummary then addon.ShowDungeonSummary(summary) end
    end
    D.Refresh()
end

-- Événements de fin de rencontre, autorisés aux add-ons (jamais le journal de
-- combat). / Encounter events allowed to add-ons (never the combat log).
local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event, ...)
    local ok, err = pcall(function(...)
        local name, success
        if event == "BOSS_KILL" then
            local _, encounterName = ...
            name, success = encounterName, true
        elseif event == "ENCOUNTER_END" then
            local _, encounterName, _, _, result = ...
            name, success = encounterName, (result == 1 or result == true)
        end
        if type(issecretvalue) == "function" and issecretvalue(name) then return end
        if success and type(name) == "string" and name ~= "" then D.OnBossKilled(name) end
    end, ...)
    if not ok then addon.recordError("Donjon", err) end
end)

-- Inscrit seulement dans une instance. / Registered only inside an instance.
function D.UpdateEvents()
    if D.Instance() and addon.settings().dungeonMode ~= false then
        eventFrame:RegisterEvent("BOSS_KILL")
        eventFrame:RegisterEvent("ENCOUNTER_END")
    else
        eventFrame:UnregisterAllEvents()
    end
end

-- -----------------------------------------------------------------------------
-- Résumé / summary
-- -----------------------------------------------------------------------------
function D.Summary(leaving)
    local current = D.Current()
    if not current and type(data().dungeonRun) == "table" then
        local run = data().dungeonRun
        local dungeons = routeDungeons()
        local def = dungeons[run.key]
        current = {name = run.name, run = run, objectives = {}}
        for index, o in ipairs(def and def.objectives or {}) do
            local item = copy(o)
            item.index, item.ignored = index, run.ignored[index]
            current.objectives[index] = item
        end
    end
    if not current then return data().lastDungeonSummary end
    local summary = {name = current.name, at = addon.read(date, "%Y-%m-%d %H:%M"), leaving = leaving and true or nil,
        done = {}, missed = {}, gear = {}, turnIn = {}, followUps = {}, again = {}, optional = {}}
    for _, o in ipairs(current.objectives) do
        local state, detail = D.State(o, current.run)
        local label = o.label or (o.item and (addon.itemName and addon.itemName(o.item))) or (o.quest and T("Quête %d", o.quest)) or o.boss or "?"
        local line = label .. " — " .. detail
        if state == "done" then
            summary.done[#summary.done + 1] = line
            if o.item then summary.gear[#summary.gear + 1] = label end
        elseif state == "missing" then
            summary.missed[#summary.missed + 1] = line
            summary.again[#summary.again + 1] = label
        elseif state ~= "ignored" then
            summary.optional[#summary.optional + 1] = line
        end
        if o.quest then
            local completed, _, ready = addon.RouteLogic.QuestState(o.quest)
            if ready and not completed then summary.turnIn[#summary.turnIn + 1] = label end
        end
        if o.note and state == "done" then summary.followUps[#summary.followUps + 1] = label .. " : " .. o.note end
    end
    return summary
end

function D.SummaryLines(summary)
    local lines = {}
    if not summary then return {T("Aucun résumé de donjon.")} end
    lines[#lines + 1] = T("Donjon : %s (%s)", summary.name or "?", summary.at or "?")
    local function block(title, list)
        lines[#lines + 1] = T(title) .. " : " .. (#list == 0 and T("aucun") or "")
        for _, line in ipairs(list) do lines[#lines + 1] = "- " .. line end
    end
    block("Fait", summary.done)
    block("Manqué (obligatoire)", summary.missed)
    block("Facultatif ou en cours", summary.optional)
    block("Équipement obtenu", summary.gear)
    block("Quêtes à rendre", summary.turnIn)
    block("Suites", summary.followUps)
    block("Raisons d'y retourner", summary.again)
    return lines
end

-- Section d'export. / Export section.
function addon.appendDungeon(lines)
    local current = D.Instance() and D.Current()
    if current then
        lines[#lines + 1] = T("Donjon en cours : %s%s (objectifs %s)", current.name or "?", current.wing and (" · " .. current.wing) or "",
            current.fromGuide and T("du guide") or T("du journal"))
        for _, o in ipairs(current.objectives) do
            local state, detail = D.State(o, current.run)
            lines[#lines + 1] = ("- [%s] %s — %s%s"):format(state, o.label or o.boss or (o.quest and ("Q" .. o.quest)) or "?", detail,
                o.optional and (" " .. T("(facultatif)")) or "")
        end
    else
        lines[#lines + 1] = T("Pas dans un donjon.")
    end
    local last = data().lastDungeonSummary
    if last then
        lines[#lines + 1] = ""
        lines[#lines + 1] = T("Dernier résumé de donjon :")
        for _, line in ipairs(D.SummaryLines(last)) do lines[#lines + 1] = line end
    end
end

function D.Refresh()
    if addon.DungeonFrame and addon.DungeonFrame() and addon.DungeonFrame():IsShown() then addon.DungeonFrame():Refresh() end
end
