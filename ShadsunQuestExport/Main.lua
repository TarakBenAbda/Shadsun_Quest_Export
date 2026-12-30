-- =============================================================================
-- Shadsun Quest Export — Main.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Démarrage (validation des données), commande /shadsun, événements de
--      relevé (quêtes, maître de vol, cuisine), suivi d'itinéraire et
--      libellés des raccourcis clavier.
-- EN : Startup, /shadsun command, capture events, route tracking and key
--      binding labels.
-- =============================================================================

local addonName, addon = ...
local T = addon.T
addon.author = "Shadsun"
local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
local version = addon.text(addon.read(getMetadata, addonName, "Version")) or "?"
addon.version = version

-- preset : "summary" | "all" | "none" | nil ; focus : sélectionner le texte ;
-- force : recalculer toutes les sections (sinon cache de 20 s).
local function refreshExport(preset, focus, force)
    local data = addon.characterData()
    if preset or type(data.exportSelection) ~= "table" then
        data.exportSelection = addon.exportSelection(preset or "summary")
    end
    local selection = addon.completeSelection(data.exportSelection)
    local exportText, errorMessage, lineCount = addon.BuildExport(version, selection, force)
    if not exportText then
        addon.message(errorMessage)
        return
    end
    -- L'export Complet devient la référence du Delta. / Full becomes the Delta reference.
    if preset == "all" then addon.Delta.SetReference() end
    addon.ShowExport(exportText, selection, refreshExport, focus, lineCount)
end
addon.refreshExport = refreshExport

function addon.ShowDiagnostic()
    addon.ShowText(addon.BuildDiagnostic(version), T("Diagnostic — sélectionne puis Ctrl+C"), refreshExport)
end

local function help()
    return T("Commandes : /shadsun export · resume · complet · route · guides · importer · fait · passer · realigner · ia · patch · suite · donjon · bilan · equipement · messages · suivant · precedent · pause · stop · consigne · reset · options · lang fr|en|auto · diag")
end

-- Minuscules (y compris « É »), puis « é », « è », « ê » → « e ».
-- Lower-case (including « É »), then accented e → e.
local function normalizeCommand(input)
    local command = (input or ""):match("^%s*(.-)%s*$"):lower()
    command = command:gsub("\195\137", "\195\169"):gsub("\195[\168\169\170]", "e")
    return command
end

SLASH_SHADSUNQUESTEXPORT1 = "/shadsun"
SlashCmdList.SHADSUNQUESTEXPORT = function(input)
    local command, argument = normalizeCommand(input):match("^(%S*)%s*(.-)$")
    if command == "" or command == "export" then
        refreshExport(nil, true, true)
    elseif command == "resume" or command == "summary" then
        refreshExport("summary", true, true)
    elseif command == "complet" or command == "tout" or command == "historique" or command == "all" then
        refreshExport("all", true, true)
    elseif command == "delta" then
        refreshExport("delta", true, true)
    elseif command == "diag" then
        addon.ShowDiagnostic()
    elseif command == "route" or command == "itineraire" then
        addon.ToggleRouteWindow()
    elseif command == "suivant" or command == "next" then
        addon.Nav.Next()
    elseif command == "precedent" or command == "prev" or command == "previous" then
        addon.Nav.Prev()
    elseif command == "stop" or command == "arreter" then
        addon.Nav.Stop()
    elseif command == "reset" or command == "reinitialiser" then
        addon.ResetWindow()
        local data = addon.characterData()
        data.trackerPoint, data.trackerWidth, data.trackerHeight = nil, nil, nil
        addon.message(T("Fenêtre et cadre de suivi remis à leur taille et à leur place d'origine (/reload pour le cadre de suivi)."))
    elseif command == "pause" then
        if addon.Nav.IsPaused() then addon.Nav.Resume() else addon.Nav.Pause() end
    elseif command == "consigne" or command == "prompt" then
        addon.ShowPrompt()
    elseif command == "options" then
        addon.ToggleOptions()
    elseif command == "guides" then
        addon.ToggleGuides()
    elseif command == "importer" or command == "import" then
        addon.ShowGuidesView("import")
    elseif command == "bibliotheque" or command == "library" then
        addon.ShowGuidesView("library")
    elseif command == "fait" or command == "done" then
        local route = addon.Nav.Active()
        if route and route.engine then
            local result = addon.GuideRuntime.Done(argument == "!" or argument == "confirmer" or argument == "confirm")
            if result and result.needsConfirm then
                addon.message(T("Pas encore observé : %s. Tape /shadsun fait confirmer pour valider quand même.", table.concat(result.reasons, ", ")))
            end
        else
            addon.Nav.Next()
        end
    elseif command == "passer" or command == "skip" then
        local route = addon.Nav.Active()
        if route and route.engine then addon.GuideRuntime.Skip(argument ~= "" and argument or T("Autre raison")) end
    elseif command == "realigner" or command == "realign" then
        addon.ShowGuidesView("resync")
    elseif command == "patch" then
        addon.ShowGuidesView("patches")
    elseif command == "ia" or command == "ai" then
        if addon.ShowAIExport then addon.ShowAIExport("whereAmI", "quick") end
    elseif command == "donjon" or command == "dungeon" then
        addon.ShowDungeon()
    elseif command == "bilan" or command == "recap" then
        addon.ShowDungeonSummary()
    elseif command == "equipement" or command == "gear" then
        addon.ShowGearGoals()
    elseif command == "messages" or command == "msg" then
        addon.ShowMessages()
    elseif command == "suite" or command == "ask" then
        addon.ShowAskAI()
    elseif command == "lang" or command == "langue" then
        if argument == "fr" or argument == "en" or argument == "auto" then
            addon.settings().language = argument
            addon.message(T("Langue enregistrée : %s. Tape /reload pour l'appliquer.", argument))
        else
            addon.message(T("Langue actuelle : %s (réglage : %s). Usage : /shadsun lang fr|en|auto",
                addon.Lang(), addon.settings().language))
        end
    else
        addon.message(help())
    end
end

-- Libellés de la fenêtre Raccourcis (Bindings.xml). / Key binding labels.
local function bindingLabels()
    BINDING_HEADER_SHADSUNQE = "Shadsun Quest Export"
    BINDING_NAME_SHADSUNQE_NEXT = T("Itinéraire : étape suivante")
    BINDING_NAME_SHADSUNQE_PREV = T("Itinéraire : étape précédente")
    BINDING_NAME_SHADSUNQE_WINDOW = T("Itinéraire : ouvrir la fenêtre")
    _G["BINDING_NAME_CLICK ShadsunQuestExportTargetButton:LeftButton"] = T("Itinéraire : cibler le PNJ ou le monstre de l'étape")
    for index = 2, 4 do
        _G["BINDING_NAME_CLICK ShadsunQuestExportTargetButton" .. index .. ":LeftButton"] = T("Itinéraire : cibler la cible n° %d de l'étape", index)
    end
end

-- -----------------------------------------------------------------------------
-- Événements / events
-- -----------------------------------------------------------------------------
local cookingPending, questLogPending = false, false
local function later(delay, flag, fn)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, fn)
    else
        fn()
    end
end

local function refreshCooking()
    if cookingPending then return end
    cookingPending = true
    later(0.5, nil, function()
        cookingPending = false
        addon.read(addon.captureCooking)
        addon.ClearExportCache()
    end)
end

local handlers = {
    ADDON_LOADED = function(name)
        if name == addonName then
            addon.initDatabase()
            addon.settings()
            bindingLabels()
        end
    end,
    PLAYER_LOGIN = function()
        addon.characterData()
        addon.CreateMinimapButton(refreshExport)
        addon.Nav.InitTomTom()
        addon.Nav.Refresh()
        addon.message(("v%s · %s · %s"):format(version, T("Créé par %s", addon.author), T("/shadsun pour l'aide")))
    end,
    QUEST_ACCEPTED = function(...)
        addon.ClearExportCache()
        addon.Nav.OnQuestEvent("QUEST_ACCEPTED", ...)
    end,
    QUEST_TURNED_IN = function(questID, ...)
        addon.RecordTurnIn(questID)
        addon.ClearExportCache()
        addon.Nav.OnQuestEvent("QUEST_TURNED_IN", questID, ...)
    end,
    QUEST_LOG_UPDATE = function()
        -- Regroupé : cet événement arrive en rafales. / Coalesced: fires in bursts.
        if questLogPending then return end
        questLogPending = true
        later(0.3, nil, function()
            questLogPending = false
            addon.Nav.OnQuestEvent("QUEST_LOG_UPDATE")
            addon.Dungeon.OnQuestLog()
        end)
    end,
    TAXIMAP_OPENED = function()
        addon.flightOpened()
        addon.GuideRuntime.OnEvent("TAXIMAP_OPENED")
        addon.ClearExportCache()
    end,
    TAXIMAP_CLOSED = function() addon.flightClosed() end,
    ZONE_CHANGED_NEW_AREA = function()
        addon.Nav.OnZoneChanged()
        addon.GuideRuntime.OnEvent("ZONE_CHANGED_NEW_AREA")
        addon.Dungeon.OnZone()
        addon.UpdateTracker()
    end,
    -- Entrée ou sortie d'instance (chargement). / Instance enter or leave.
    PLAYER_ENTERING_WORLD = function() addon.Dungeon.OnZone() end,
    PLAYER_REGEN_DISABLED = function() addon.UpdateTracker() end,
    PLAYER_REGEN_ENABLED = function()
        addon.OnCombatEnded()
        addon.UpdateTracker()
    end,
    -- Moteur 2.0 : réévaluation regroupée du seul guide actif.
    BAG_UPDATE_DELAYED = function()
        addon.Bank.OnChanged()
        addon.Nav.OnQuestEvent("BAG_UPDATE_DELAYED")
        addon.Dungeon.Refresh()
        if addon.GearGoals then addon.GearGoals.Refresh() end
    end,
    -- Banque : contenu lisible seulement quand elle est ouverte. / Bank readable only while open.
    BANKFRAME_OPENED = function() addon.Bank.OnOpened() end,
    BANKFRAME_CLOSED = function() addon.Bank.OnClosed() end,
    PLAYERBANKSLOTS_CHANGED = function() addon.Bank.OnChanged() end,
    PLAYER_LEVEL_UP = function() addon.GuideRuntime.OnEvent("PLAYER_LEVEL_UP") end,
    SKILL_LINES_CHANGED = function() addon.GuideRuntime.OnEvent("SKILL_LINES_CHANGED") end,
    LEARNED_SPELL_IN_TAB = function() addon.GuideRuntime.OnEvent("LEARNED_SPELL_IN_TAB") end,
    HEARTHSTONE_BOUND = function() addon.GuideRuntime.OnEvent("HEARTHSTONE_BOUND") end,
    UPDATE_FACTION = function() addon.GuideRuntime.OnEvent("UPDATE_FACTION") end,
    TRADE_SKILL_SHOW = refreshCooking,
    TRADE_SKILL_UPDATE = refreshCooking,
    TRADE_SKILL_LIST_UPDATE = refreshCooking,
}

local events = CreateFrame("Frame")
-- Un événement absent de ce client lève une erreur : on l'ignore.
-- An event unknown to this client raises an error: skip it.
for event in pairs(handlers) do
    if not pcall(events.RegisterEvent, events, event) then addon.recordError("RegisterEvent", event) end
end
events:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then self:UnregisterEvent("PLAYER_LOGIN") end
    local ok, err = pcall(handlers[event], ...)
    if not ok then addon.recordError(event, err) end
end)
