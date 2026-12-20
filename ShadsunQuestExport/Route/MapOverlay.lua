-- =============================================================================
-- Shadsun Quest Export — Route/MapOverlay.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Vue « toutes les étapes » du cadre de suivi : un repère TomTom (sans
--      flèche) pour chaque étape restante, sur la carte et la minicarte. Rien
--      n'est dessiné sur la carte du jeu et la carte n'est jamais ouverte :
--      cela fonctionne avec la carte de Blizzard comme avec un add-on de
--      carte, partout où TomTom affiche ses repères. La flèche reste sur
--      l'étape en cours. Un second clic revient à l'affichage normal.
-- EN : Tracker "all steps" view: one TomTom pin (no arrow) per remaining
--      step, on the map and minimap; nothing is drawn on the game map, which
--      is never opened, so it works with any map add-on TomTom supports.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Overlay = {}
addon.MapOverlay = Overlay

function Overlay.IsOn() return addon.routeOverview == true end

function Overlay.Available()
    local tomtom = rawget(_G, "TomTom")
    return type(tomtom) == "table" and type(tomtom.AddWaypoint) == "function"
end

-- Conservé pour compatibilité : plus aucun dessin sur la carte du jeu.
-- Kept for compatibility: nothing is drawn on the game map any more.
function Overlay.Render() end

function Overlay.Set(on)
    if on and not Overlay.Available() then
        addon.routeOverview = nil
        addon.message(T("Afficher toutes les étapes demande l'add-on TomTom (repères sur la carte et la minicarte)."))
        return false
    end
    addon.routeOverview = on and true or nil
    addon.Nav.Refresh()
    if on then
        addon.message(T("Toutes les étapes restantes ont un repère TomTom sur la carte et la minicarte ; la flèche reste sur l'étape en cours. Clique de nouveau pour revenir à l'affichage normal."))
    else
        addon.message(T("Affichage normal : seule l'étape en cours a un repère."))
    end
    return Overlay.IsOn()
end

function Overlay.Toggle() return Overlay.Set(not Overlay.IsOn()) end
