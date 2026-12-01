-- =============================================================================
-- Shadsun Quest Export — UI/OptionsWindow.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Onglet Options (réglages communs au compte) : langue, repère et
--      flèche, passage automatique, suivi à l'écran, bouton de ciblage.
-- EN : Options tab (account-wide): language, waypoint and arrow, auto-advance,
--      on-screen tracker, target button.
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
    local language = W.Cycle(parent, {
        {"auto", T("Automatique (langue du jeu)")}, {"fr", "Français"}, {"en", "English"},
    }, function() return addon.settings().language end, function(value) addon.settings().language = value end, 200)
    language:SetPoint("TOPLEFT", left, -28)
    local reload = W.Button(parent, T("Appliquer (recharger)"), function() ReloadUI() end, 120, {primary = true})
    reload:SetPoint("TOPLEFT", left, -56)

    section(T("Repère et flèche"), left, -96)
    local nav = W.Cycle(parent, {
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
    local radius = W.Cycle(parent, {{10, "10 m"}, {15, "15 m"}, {25, "25 m"}, {40, "40 m"}},
        function() return addon.settings().arriveDistance or 15 end,
        function(value) addon.settings().arriveDistance = value end, 70)
    radius:SetPoint("TOPLEFT", left + 250, -226)
    check(T("Selon la quête liée"), T("Accepter, rendre ou terminer les objectifs de la quête citée par l'étape."),
        "autoQuest", left, -250, true)
    check(T("Sauter les étapes déjà faites"),
        T("Au démarrage et à chaque étape : les quêtes déjà rendues, acceptées ou terminées sont passées."),
        "skipDone", left, -274, true)

    -- Colonne droite / right column -----------------------------------------------
    section(T("Suivi à l'écran"), right, -8)
    check(T("Afficher le cadre de suivi"), nil, "showTracker", right, -28, true, function() addon.UpdateTracker() end)
    check(T("Masquer en combat"), nil, "hideInCombat", right, -52, false, function() addon.UpdateTracker() end)
    check(T("Masquer en donjon et en raid"), nil, "hideInInstance", right, -76, false, function() addon.UpdateTracker() end)
    local previewLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewLabel:SetPoint("TOPLEFT", right, -106)
    previewLabel:SetText(T("Étapes suivantes affichées :"))
    local preview = W.Cycle(parent, {{0, "0"}, {1, "1"}, {2, "2"}, {3, "3"}},
        function() return addon.settings().previewCount or 2 end,
        function(value) addon.settings().previewCount = value; addon.UpdateTracker() end, 60)
    preview:SetPoint("LEFT", previewLabel, "RIGHT", 8, 0)
    check(T("Son et message à chaque étape"), nil, "announce", right, -130, true)

    section(T("Ciblage"), right, -170)
    check(T("Bouton « Cibler » sous le cadre de suivi"),
        T("Cible le PNJ ou le monstre de l'étape quand tu cliques (ou par raccourci). Mis à jour hors combat."),
        "targetButton", right, -190, true, function() addon.UpdateTarget() end)
    local markerLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    markerLabel:SetPoint("TOPLEFT", right, -220)
    markerLabel:SetText(T("Marqueur posé sur la cible :"))
    local marker = W.Cycle(parent, addon.MarkerOptions(), function()
        local value = addon.settings().targetMarker
        if value == nil then value = 1 end
        return value
    end, function(value) addon.settings().targetMarker = value; addon.UpdateTarget() end, 110)
    marker:SetPoint("LEFT", markerLabel, "RIGHT", 8, 0)

    local note = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", left, 18)
    note:SetPoint("BOTTOMRIGHT", -16, 18)
    note:SetJustifyH("LEFT")
    note:SetText(T("Raccourcis (étape suivante, précédente, fenêtre, cibler) : Échap > Options > Raccourcis > Shadsun Quest Export."))
end

addon.RegisterTab("options", "Options", 4, build, nil, "Interface\\Icons\\INV_Misc_Gear_01")

function addon.ToggleOptions() addon.ToggleTab("options") end
