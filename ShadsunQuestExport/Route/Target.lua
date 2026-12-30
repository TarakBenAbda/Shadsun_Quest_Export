-- =============================================================================
-- Shadsun Quest Export — Route/Target.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Bouton « Cibler » de l'étape actuelle. Cibler est une action protégée :
--      l'add-on ne cible jamais tout seul. Il prépare un bouton sécurisé
--      (SecureActionButtonTemplate, macro /targetexact) que le joueur clique,
--      ou déclenche par son raccourci clavier ; c'est ce clic qui cible.
--      Noms : champ « cible: » de l'étape, sinon QuestieDB (donneur pour
--      accepter/parler, destinataire pour rendre, créatures de l'objectif pour
--      tuer, source du butin pour ramasser). Le bouton n'est modifié que hors
--      combat (règle du jeu) : une mise à jour demandée en combat attend la
--      fin du combat.
--      Marqueur : SetRaidTarget est protégé sur WoW Forever (un appel depuis
--      le code de l'add-on déclenche « bloqué à cause d'une action réservée à
--      l'IU de Blizzard »). Le marqueur passe donc lui aussi par le clic du
--      joueur : la macro finit par la commande du jeu /tm (marqueur de cible),
--      seulement si une cible a été trouvée. « /tm 0 » puis « /tm n » : le
--      marqueur reste posé même si on clique deux fois (pas d'effet bascule).
--      (1.7.5 passait par /click sur un bouton raidtarget : sans effet en jeu.)
--      Plusieurs cibles (champ « cible: A, B, C ») : un bouton par nom, les
--      uns sous les autres (4 au plus), chacun avec son propre marqueur
--      (le marqueur choisi, puis les suivants : étoile, cercle, losange…).
-- EN : « Target » button for the current step: a secure macro button the
--      player clicks (protected action). Updated out of combat only.
--      SetRaidTarget is protected on Forever: the marker is set by the
--      player's click through the game's /tm command in the macro.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local buttons, pending = {}, false

local MAX_NAMES = 4

-- Noms à cibler pour une étape. / Names to target for a step.
function addon.TargetNames(step)
    local names, seen = {}, {}
    local function add(name)
        name = addon.text(name)
        if name and not seen[name] and #names < MAX_NAMES then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    if not step then return names end
    -- Cible choisie dans la fenêtre du donjon (3.0), pour l'étape en cours.
    -- Target chosen in the dungeon window, for the current step.
    local override = addon.targetOverride
    if override and override.step == step then
        for _, name in ipairs(override.names) do add(name) end
        if #names > 0 then return names end
    end
    if step.target then
        for name in (step.target .. ","):gmatch("(.-),") do add(name) end
    end
    if #names == 0 and step.quest and addon.Questie.Available() then
        local quest = addon.Questie.Quest(step.quest)
        if quest then
            if step.action == "accept" or step.action == "talk" then
                add(quest.giver and quest.giver.name)
            elseif step.action == "turnin" then
                add(quest.ender and quest.ender.name)
            elseif step.action == "kill" or step.action == "loot" or step.action == "use" then
                for _, point in ipairs(quest.objectives or {}) do add(point.from or point.name) end
            end
        end
    end
    return names
end

function addon.TargetMarker()
    local marker = tonumber(addon.settings().targetMarker)
    if marker == nil then marker = 1 end
    if marker < 0 or marker > 8 then marker = 0 end
    return math.floor(marker)
end

-- Macro : chaque /targetexact essaie un nom ; le dernier trouvé reste ciblé.
-- Avec un marqueur : /cleartarget d'abord (pour ne jamais marquer l'ancienne
-- cible si personne n'est trouvé), puis /tm seulement s'il y a une cible.
-- Macro: each /targetexact tries one name; with a marker, clear first so the
-- old target is never marked, then /tm only if a target exists.
function addon.TargetMacro(names, marker)
    local lines = {}
    if marker and marker > 0 then lines[1] = "/cleartarget" end
    for _, name in ipairs(names) do lines[#lines + 1] = "/targetexact " .. name end
    if marker and marker > 0 then
        lines[#lines + 1] = "/tm [exists] 0"
        lines[#lines + 1] = "/tm [exists] " .. marker
    end
    return table.concat(lines, "\n")
end

-- Marqueur du n-ième nom : le marqueur choisi, puis les suivants (1 à 8).
-- Marker for the n-th name: the chosen one, then the next ones (1 to 8).
function addon.MarkerFor(index)
    local base = addon.TargetMarker()
    if base == 0 then return 0 end
    return (base - 1 + (index - 1)) % 8 + 1
end

-- Nom global du bouton n° index (le 1er garde son nom pour le raccourci).
-- Global name of button #index (the 1st keeps its name for the key binding).
local function buttonName(index)
    return index == 1 and "ShadsunQuestExportTargetButton" or ("ShadsunQuestExportTargetButton" .. index)
end

local function create(index)
    local button = CreateFrame("Button", buttonName(index), UIParent, "SecureActionButtonTemplate,BackdropTemplate")
    button:SetSize(200, 22)
    button:SetFrameStrata("MEDIUM")
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("type", "macro")
    button:SetBackdrop(W.PANEL_BACKDROP)
    button:SetBackdropColor(0.55 * W.GOLD[1], 0.25 * W.GOLD[2], 0.15, 0.95)
    button:SetBackdropBorderColor(W.GOLD[1], W.GOLD[2], W.GOLD[3], 1)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", 6, 0)
    icon:SetTexture(W.ActionIcon("kill"))
    button.icon = icon
    local text = button:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    text:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    text:SetPoint("RIGHT", -6, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    button.label = text
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetColorTexture(1, 1, 1, 0.10)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM", 0, -4)
        GameTooltip:SetText(T("Cibler"))
        GameTooltip:AddLine(T("Clique (ou utilise le raccourci) pour cibler : %s.", self.targetName or ""), 1, 1, 1, true)
        GameTooltip:AddLine(T("Fonctionne seulement si la cible est assez proche."), 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:Hide()
    buttons[index] = button
    return button
end

-- Libellés des marqueurs : noms du jeu (RAID_TARGET_n), sinon français.
-- Marker labels: game names, else French.
local markerNames = {"Étoile", "Cercle", "Losange", "Triangle", "Lune", "Carré", "Croix", "Crâne"}
function addon.MarkerOptions()
    local options = {{0, T("Aucun")}}
    for index = 1, 8 do
        local icon = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index .. ":14|t "
        options[#options + 1] = {index, icon .. (addon.text(_G["RAID_TARGET_" .. index]) or T(markerNames[index]))}
    end
    return options
end

-- Met à jour les boutons pour l'étape actuelle (hors combat seulement).
-- Updates the buttons for the current step (out of combat only).
function addon.UpdateTarget()
    if addon.read(InCombatLockdown) then
        pending = true
        return
    end
    pending = false
    if not buttons[1] then create(1) end
    local step = addon.Nav.Step()
    local names = step and addon.settings().targetButton ~= false and addon.TargetNames(step) or {}
    local tracker = addon.TrackerFrame and addon.TrackerFrame()
    if not tracker or not tracker:IsShown() then names = {} end
    for index = 1, math.max(#names, #buttons) do
        local button = buttons[index] or create(index)
        local name = names[index]
        if name then
            local marker = addon.MarkerFor(index)
            button.targetName = name
            button:SetAttribute("macrotext", addon.TargetMacro({name}, marker))
            if marker > 0 then
                button.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. marker)
            else
                button.icon:SetTexture(W.ActionIcon("kill"))
            end
            button.label:SetText(T("Cibler : %s", name))
            button:Show()
        else
            button.targetName = nil
            button:SetAttribute("macrotext", "")
            button:Hide()
        end
    end
    addon.PlaceTargetButton()
end

-- Position sous le cadre de suivi, les uns sous les autres, en coordonnées
-- absolues : les boutons sécurisés ne sont pas ancrés à un cadre non
-- sécurisé (évite les blocages en combat). Placés hors combat seulement.
-- Stacked under the tracker in absolute coordinates (no anchor to an
-- insecure frame); out of combat only.
function addon.PlaceTargetButton()
    if not buttons[1] or addon.read(InCombatLockdown) then return end
    local tracker = addon.TrackerFrame and addon.TrackerFrame()
    if not tracker then return end
    local left, bottom, width = tracker:GetLeft(), tracker:GetBottom(), tracker:GetWidth()
    if not left or not bottom then return end
    local scale = (tracker:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    for index, button in ipairs(buttons) do
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * scale, (bottom - 2) * scale - (index - 1) * 24)
        button:SetWidth(math.max(120, (width or 200) * scale))
    end
end

-- Fin du combat : appliquer la mise à jour en attente.
-- End of combat: apply the pending update.
function addon.OnCombatEnded()
    if pending then addon.UpdateTarget() end
end

function addon.TargetButton(index) return buttons[index or 1] end
