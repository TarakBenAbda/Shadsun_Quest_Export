-- =============================================================================
-- Shadsun Quest Export — Route/Prompt.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Consigne à coller avant une question à une IA (ChatGPT, Claude…) pour
--      qu'elle lise l'export et réponde avec un itinéraire au format v2 (3.0).
--      Même contenu que la skill Claude, en version courte.
-- EN : Instruction to paste before asking an AI, so it reads the export and
--      answers with a v2 route (3.0). Short version of the Claude skill.
-- =============================================================================

local _, addon = ...

local french = [[CONSIGNE — Shadsun Quest Export (à coller avant ta question)

Contexte : je joue à World of Warcraft: Forever 1.60.1 (contenu classique sur un client moderne, avec des zones et des quêtes propres à Forever). Ses règles et ses positions peuvent différer de Classic et de Retail. Je te donne un export de mon personnage produit par l'add-on Shadsun Quest Export.

Règles :
1. Appuie-toi d'abord sur l'export. Si une information n'y est pas, dis-le au lieu de supposer.
2. N'invente jamais de coordonnées. Utilise en priorité celles de l'export (position, points de vol, positions QuestieDB des quêtes). Sinon, laisse les coordonnées vides : l'add-on les complétera avec QuestieDB quand l'étape cite une quête. Si tu en donnes une autre source, indique source:web ou source:estimé.
3. Écris les noms de zones comme dans l'export, suivis du numéro de carte (#1234).
4. Pour un itinéraire, réponds avec un bloc dans ce format exact, une étape par ligne :

#SQE-ITINERAIRE v2
titre: <Zone principale> - <but> (niv. <min>-<max>)
1 | <action> | <Zone> #<carte> | <x y> | niv:<niveau> | <étape courte> | desc:<description détaillée> | quete:<ID> | cible:<nom du PNJ ou du monstre> | source:<questie|export|web|estimé>
#FIN

Actions : aller, parler, tuer, ramasser, utiliser, accepter, rendre, vol, bateau, foyer, entraîner, marchand, note.
Les coordonnées (x y, de 0 à 100, point décimal), niv:, desc:, quete:, cible: et source: sont facultatifs. Garde l'étape courte (moins de 60 caractères) et mets les détails (repères concrets, où trouver le PNJ, pièges) dans desc:, sans le caractère |. Relie chaque étape de quête à son ID avec quete:. cible: donne le nom exact du PNJ ou du monstre tel qu'il s'affiche dans le jeu (en français pour un client français) ; plusieurs noms séparés par des virgules (par exemple les différents monstres à tuer pour une même quête, du plus important au moins important) : l'add-on affiche un bouton « Cibler » par nom, chacun avec son propre marqueur.
Changement de zone : une étape à part (vol, bateau, foyer) dont la zone est la DESTINATION, sans coordonnées. L'add-on dirige la flèche vers le maître de vol le plus proche et passe à l'étape suivante en arrivant dans cette zone.
La ligne titre: est obligatoire : c'est le nom du guide dans l'add-on. Forme : zone principale, tiret, but en quelques mots, niveaux entre parenthèses (exemple : « Rives Claires - fin des quêtes en cours (niv. 39-40) »). Moins de 60 caractères, unique pour chaque itinéraire.
N'utilise pas de flèches ni de symboles spéciaux (→, ≈, emoji) : écris « vers ».
Format v2 (facultatif) : quetes:ID, ID (plusieurs quêtes) · objets:ID, IDx2 · boss: · obj: · attention: · si:class:PALADIN & niv>=30 · branche:groupe/variante · opt (facultative) · verif (à confirmer à la main) · dispo:unconfirmed (non confirmé sur Forever) · recruit:/grouped:/whisper: (messages anglais, quêtes en {{quest:ID}}, jamais de lien brut) · lignes « > » pour une description sur plusieurs lignes. N'invente jamais une validation. Spécification complète : https://github.com/TarakBenAbda/Shadsun_Quest_Export/blob/main/docs/AI_GUIDE_SPEC.md

Ma question :]]

local english = [[INSTRUCTION — Shadsun Quest Export (paste before your question)

Context: I play World of Warcraft: Forever 1.60.1 (classic content on a modern client, with Forever-only zones and quests). Its rules and positions may differ from Classic and Retail. Below is an export of my character made by the Shadsun Quest Export add-on.

Rules:
1. Rely on the export first. If something is not in it, say so instead of guessing.
2. Never invent coordinates. Prefer the export's own (position, flight points, QuestieDB quest positions). Otherwise leave coordinates empty: the add-on fills them from QuestieDB when the step cites a quest. If you use another source, add source:web or source:estimate.
3. Write zone names as in the export, followed by the map number (#1234).
4. For a route, answer with a block in this exact format, one step per line:

#SQE-ROUTE v2
title: <Main zone> - <goal> (lvl <min>-<max>)
1 | <action> | <Zone> #<map> | <x y> | lvl:<level> | <short step> | desc:<detailed description> | quest:<ID> | target:<NPC or creature name> | source:<questie|export|web|estimate>
#END

Actions: go, talk, kill, loot, use, accept, turnin, fly, boat, hearth, train, vendor, note.
Coordinates (x y, 0 to 100, dot decimal), lvl:, desc:, quest:, target: and source: are optional. Keep the step short (under 60 characters) and put details (concrete landmarks, where to find the NPC, pitfalls) in desc:, without the | character. Link every quest step to its ID with quest:. target: is the exact NPC or creature name as shown in the game client; several names separated by commas (for example the different creatures to kill for one quest, most important first): the add-on shows one Target button per name, each with its own marker.
Zone change: its own step (fly, boat, hearth) whose zone is the DESTINATION, without coordinates. The add-on points the arrow to the nearest flight master and moves on when you arrive in that zone.
The title: line is required: it becomes the guide name in the add-on. Form: main zone, dash, goal in a few words, levels in brackets (example: "Riverglades - finish current quests (lvl 39-40)"). Under 60 characters, unique for each route.
Do not use arrows or special symbols (→, ≈, emoji): write "to".
v2 format (optional): quests:ID, ID (several quests) · items:ID, IDx2 · boss: · obj: · warn: · if:class:PALADIN & lvl>=30 · branch:group/variant · opt (optional) · verify (confirm manually) · avail:unconfirmed (not confirmed on Forever) · recruit:/grouped:/whisper: (English messages, quests as {{quest:ID}}, never raw links) · "> " lines for a multi-line description. Never invent a validation. Full specification: https://github.com/TarakBenAbda/Shadsun_Quest_Export/blob/main/docs/AI_GUIDE_SPEC.md

My question:]]

function addon.PromptText(withoutQuestion)
    local text = addon.Lang() == "en" and english or french
    if withoutQuestion then text = text:gsub("\n\n[^\n]*:%s*$", "") end
    return text
end

-- Consigne + export complet (avec l'itinéraire en cours) + question par défaut.
-- Prompt + full export (with the current route) + default question.
function addon.ShowAskAI()
    local data = addon.characterData()
    local selection = {}
    for key, value in pairs(addon.completeSelection(data.exportSelection or addon.exportSelection("summary"))) do
        selection[key] = value
    end
    selection.route = true
    local exportText = addon.BuildExport(addon.version, selection, true)
    if not exportText then return end
    local question = addon.Nav.Active()
        and addon.T("Ma question : où en suis-je dans mon itinéraire et que dois-je faire ensuite ? Propose la suite au format #SQE-ITINERAIRE v2.")
        or addon.T("Ma question : que me conseilles-tu de faire maintenant ? Propose un itinéraire au format #SQE-ITINERAIRE v2.")
    local text = addon.PromptText(true) .. "\n\n=== EXPORT ===\n" .. exportText .. "\n\n" .. question
    addon.ShowText(text, addon.T("Demander la suite : tout est sélectionné. Ctrl+C, colle dans ton IA, modifie la question à la fin si besoin."), nil, true)
end

function addon.ShowPrompt()
    addon.ShowText(addon.PromptText(), addon.T("Consigne pour l'IA — sélectionne, copie, puis colle-la avant ta question et ton export."), nil, true)
end
