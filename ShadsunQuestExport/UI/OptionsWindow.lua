-- =============================================================================
-- Shadsun Quest Export — UI/OptionsWindow.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Onglet Options (réglages communs au compte) : langue, repère et
--      flèche, passage automatique, suivi à l'écran, bouton de ciblage.
--      2.0 : listes déroulantes pour tous les choix ; stratégie des guides,
--      fenêtres d'export IA, préférences (solo, donjons, métiers).
-- EN : Options tab (account-wide): language, waypoint and arrow, auto-advance,
--      on-screen tracker, target button; 2.0 guide strategy and AI export.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W

local function build(parent)
    local settings = addon.settings()
    local left, right = 16, 370
    local function section(text, x, y)
        local title = W.Section(parent, text)
        title:SetPoint("TOPLEFT", x, y)
        return title
    end
    local function check(label, tooltip, key, x, y, default, onChange)
        local box = W.Check(parent, label, 340, tooltip, function(checked)
            addon.settings()[key] = checked
            if onChange then onChange(checked) end
        end)
        box:SetPoint("TOPLEFT", x - 4, y)
        local value = addon.settings()[key]
        if value == nil then value = default end
        box:SetChecked(value)
        return box
    end
    local function refreshRoute()
        addon.Nav.Refresh()
    end

    -- Colonne gauche / left column ----------------------------------------------
    section(T("Langue de l'add-on"), left, -8)
    local language = W.Dropdown(parent, {
        {"auto", T("Automatique (langue du jeu)")}, {"fr", "Français"}, {"en", "English"},
    }, function() return addon.settings().language end, function(value) addon.settings().language = value end, 200)
    language:SetPoint("TOPLEFT", left, -28)
    local reload = W.Button(parent, T("Appliquer (recharger)"), function() ReloadUI() end, 120, {primary = true})
    reload:SetPoint("TOPLEFT", left, -56)

    section(T("Repère et flèche"), left, -96)
    local nav = W.Dropdown(parent, {
        {"auto", T("Automatique (TomTom, sinon repère natif)")}, {"tomtom", T("TomTom uniquement")},
        {"native", T("Repère natif de la carte")}, {"none", T("Aucun (coordonnées seules)")},
    }, function() return addon.settings().nav or "auto" end, function(value)
        addon.settings().nav = value
        refreshRoute()
    end, 260)
    nav:SetPoint("TOPLEFT", left, -116)
    check(T("La flèche suit l'itinéraire (prioritaire)"),
        T("Si Questie ou un autre add-on redirige la flèche de TomTom pendant un itinéraire, elle revient sur l'étape actuelle."),
        "arrowPriority", left, -144, true)
    check(T("Toutes les étapes sur la carte du monde"),
        T("Ajoute un point TomTom (sans flèche) pour chaque étape restante. TomTom requis."),
        "mapPins", left, -168, false, refreshRoute)

    section(T("Passage automatique à l'étape suivante"), left, -206)
    check(T("À l'arrivée sur le point"),
        T("Étapes « aller » et celles sans quête liée : en arrivant sur le point. Vol, bateau et foyer : en arrivant dans la zone de l'étape."),
        "autoArrive", left, -226, true)
    local radius = W.Dropdown(parent, {{10, "10 m"}, {15, "15 m"}, {25, "25 m"}, {40, "40 m"}},
        function() return addon.settings().arriveDistance or 15 end,
        function(value) addon.settings().arriveDistance = value end, 70)
    radius:SetPoint("TOPLEFT", left + 250, -226)
    check(T("Selon la quête liée"), T("Accepter, rendre ou terminer les objectifs de la quête citée par l'étape."),
        "autoQuest", left, -250, true)
    check(T("Sauter les étapes déjà faites"),
        T("Au démarrage et à chaque étape : les quêtes déjà rendues, acceptées ou terminées sont passées."),
        "skipDone", left, -274, true)

    section(T("Guides (moteur 2.0)"), left, -312)
    local strategyLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    strategyLabel:SetPoint("TOPLEFT", left, -334)
    strategyLabel:SetText(T("Stratégie :"))
    local strategy = W.Dropdown(parent, {{"strict", T("Suivre strictement")}, {"realign", T("Proposer un réalignement")},
        {"ai", T("Optimisé IA (export à la demande)")}}, function() return addon.settings().guideStrategy or "realign" end,
        function(value) addon.settings().guideStrategy = value end, 220,
        T("Strict : aucune proposition. Réalignement : diagnostic local proposé quand tu t'écartes du guide. IA : le réalignement prépare aussi un export pour ton IA."))
    strategy:SetPoint("LEFT", strategyLabel, "RIGHT", 8, 0)
    local windowLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    windowLabel:SetPoint("TOPLEFT", left, -360)
    windowLabel:SetText(T("Export IA rapide :"))
    local before = W.Dropdown(parent, {{10, T("10 étapes passées")}, {20, T("20 étapes passées")}, {40, T("40 étapes passées")}},
        function() return addon.settings().aiPrevious or 20 end, function(value) addon.settings().aiPrevious = value end, 130)
    before:SetPoint("LEFT", windowLabel, "RIGHT", 8, 0)
    local after = W.Dropdown(parent, {{30, T("30 à venir")}, {60, T("60 à venir")}, {120, T("120 à venir")}},
        function() return addon.settings().aiUpcoming or 60 end, function(value) addon.settings().aiUpcoming = value end, 100)
    after:SetPoint("LEFT", before, "RIGHT", 4, 0)
    local function mode(label, key, y)
        local box = W.Check(parent, label, 300, T("Préférence lue par les conditions « modeIs » des packs et par le réalignement."), function(checked)
            local settings = addon.settings()
            settings.guideModes = type(settings.guideModes) == "table" and settings.guideModes or {}
            settings.guideModes[key] = checked
            if addon.GuideRuntime then addon.GuideRuntime.OnEvent("SETTINGS") end
        end)
        box:SetPoint("TOPLEFT", left - 4, y)
        local modes = addon.settings().guideModes
        box:SetChecked(type(modes) == "table" and modes[key] == true)
    end
    mode(T("Je joue en solo"), "solo", -386)
    mode(T("J'inclus les donjons"), "dungeons", -410)
    mode(T("J'inclus les métiers"), "professions", -434)

    -- Colonne droite / right column -----------------------------------------------
    section(T("Suivi à l'écran"), right, -8)
    check(T("Afficher le cadre de suivi"), nil, "showTracker", right, -28, true, function() addon.UpdateTracker() end)
    check(T("Masquer en combat"), nil, "hideInCombat", right, -52, false, function() addon.UpdateTracker() end)
    check(T("Masquer en donjon et en raid"), nil, "hideInInstance", right, -76, false, function() addon.UpdateTracker() end)
    local previewLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewLabel:SetPoint("TOPLEFT", right, -106)
    previewLabel:SetText(T("Étapes suivantes affichées :"))
    local preview = W.Dropdown(parent, {{0, "0"}, {1, "1"}, {2, "2"}, {3, "3"}},
        function() return addon.settings().previewCount or 2 end,
        function(value) addon.settings().previewCount = value; addon.UpdateTracker() end, 60)
    preview:SetPoint("LEFT", previewLabel, "RIGHT", 8, 0)
    check(T("Son et message à chaque étape"), nil, "announce", right, -130, true)
    check(T("Afficher la description des étapes"),
        T("Texte détaillé sous l'étape courte, quand l'itinéraire ou le guide en fournit une."),
        "showStepDetails", right, -154, true, function() addon.UpdateTracker() end)

    section(T("Ciblage"), right, -194)
    check(T("Bouton « Cibler » sous le cadre de suivi"),
        T("Cible le PNJ ou le monstre de l'étape quand tu cliques (ou par raccourci). Mis à jour hors combat."),
        "targetButton", right, -214, true, function() addon.UpdateTarget() end)
    local markerLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    markerLabel:SetPoint("TOPLEFT", right, -244)
    markerLabel:SetText(T("Marqueur posé sur la cible :"))
    local marker = W.Dropdown(parent, addon.MarkerOptions(), function()
        local value = addon.settings().targetMarker
        if value == nil then value = 1 end
        return value
    end, function(value) addon.settings().targetMarker = value; addon.UpdateTarget() end, 110)
    marker:SetPoint("LEFT", markerLabel, "RIGHT", 8, 0)

    section(T("Guides importés"), right, -284)
    local arrivalLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    arrivalLabel:SetPoint("TOPLEFT", right, -308)
    arrivalLabel:SetText(T("Point non vérifié :"))
    local arrival = W.Dropdown(parent, {{"auto", T("Valider à l'arrivée")}, {"confirm", T("Demander une confirmation")}},
        function() return addon.settings().unverifiedArrival or "auto" end,
        function(value) addon.settings().unverifiedArrival = value end, 170,
        T("Coordonnées pas encore vérifiées dans le jeu : valider l'étape en arrivant (comme RestedXP) ou attendre ton clic sur « Fait »."))
    arrival:SetPoint("LEFT", arrivalLabel, "RIGHT", 8, 0)

    -- Affichage du cadre (3.0), enregistré par personnage. / Tracker display (per character).
    section(T("Affichage du cadre (par personnage)"), right, -344)
    local function prefs() return addon.StepView.Prefs() end
    local function apply() addon.UpdateTracker() end
    local modeBox = W.Dropdown(parent, {{"detailed", T("Détaillé")}, {"compact", T("Compact")}},
        function() return prefs().mode end, function(value) prefs().mode = value; apply() end, 100,
        T("Compact : étape, objectifs et avertissements seulement."))
    modeBox:SetPoint("TOPLEFT", right, -364)
    local sizes = {}
    for size = 10, 16 do sizes[#sizes + 1] = {size, T("Texte %d", size)} end
    local sizeBox = W.Dropdown(parent, sizes, function() return prefs().fontSize end,
        function(value) prefs().fontSize = value; apply() end, 80)
    sizeBox:SetPoint("LEFT", modeBox, "RIGHT", 4, 0)
    local sectionsBox = W.Dropdown(parent, function()
        local list = {{"__none", T("Sections…")}}
        for _, entry in ipairs(addon.StepView.SECTIONS) do
            list[#list + 1] = {entry[1], (prefs().hidden[entry[1]] and "[ ] " or "[x] ") .. T(entry[2])}
        end
        return list
    end, function() return "__none" end, function(value)
        if value == "__none" then return end
        prefs().hidden[value] = not prefs().hidden[value] or nil
        apply()
    end, 120, T("Cocher ou décocher les sections affichées sous l'étape."))
    sectionsBox:SetPoint("LEFT", sizeBox, "RIGHT", 4, 0)
    local opacities = {}
    for _, value in ipairs({0.4, 0.6, 0.75, 0.88, 1}) do opacities[#opacities + 1] = {value, T("Opacité %d %%", math.floor(value * 100 + 0.5))} end
    local opacityBox = W.Dropdown(parent, opacities, function() return prefs().opacity end,
        function(value) prefs().opacity = value; apply() end, 120)
    opacityBox:SetPoint("TOPLEFT", right, -390)
    local contrastBox = W.Dropdown(parent, {{"normal", T("Contraste normal")}, {"high", T("Contraste élevé")}},
        function() return prefs().contrast end, function(value) prefs().contrast = value; apply() end, 130)
    contrastBox:SetPoint("LEFT", opacityBox, "RIGHT", 4, 0)

    section(T("Donjons"), right, -424)
    check(T("Mode donjon (objectifs et morts de boss)"), T("Suit les fins de rencontre (BOSS_KILL, ENCOUNTER_END) dans une instance, sans aucune action ni journal de combat."),
        "dungeonMode", right, -444, true, function() addon.Dungeon.UpdateEvents() end)
    check(T("Alertes discrètes dans le chat"), T("Boss tué mais objet absent, quête prête, objectifs obligatoires manqués."),
        "dungeonAlerts", right, -468, true)
    check(T("Résumé du donjon à la sortie"), nil, "dungeonSummaryAuto", right, -492, true)

    local note = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", left, 18)
    note:SetPoint("BOTTOMRIGHT", -16, 18)
    note:SetJustifyH("LEFT")
    note:SetText(T("Raccourcis (étape suivante, précédente, fenêtre, cibler) : Échap > Options > Raccourcis > Shadsun Quest Export."))
end

addon.RegisterTab("options", "Options", 4, build, nil, "Interface\\Icons\\INV_Misc_Gear_01")

function addon.ToggleOptions() addon.ToggleTab("options") end
