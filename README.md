# Shadsun Quest Export

**English** · [Français](#français)

A **World of Warcraft Forever** add-on (English and French interface) that exports your character for an AI assistant (ChatGPT, Claude) and follows the routes it gives back, step by step, with TomTom.

Created by Shadsun (Tarak Ben Abda).

<p align="center"><img src="src/docs/logo.png" width="128" alt="Shadsun Quest Export logo"></p>

## What the add-on does

- **Character export**: active quests (with QuestieDB positions, quest level, turn-in NPC), quest history, position and hearthstone, flight points, professions, talents, gear, stats, bags, reputations, mounts, action bars, macros and more. 21 categories to tick, presets, token estimate, one click to select the text.
- **Ask the AI**: "Ask the AI what's next" builds a ready-to-paste message (instructions + export + current route).
- **Routes**: paste the route block written by the AI (`#SQE-ROUTE v1` or `#SQE-ITINERAIRE v1`). The add-on checks it, fills missing coordinates with QuestieDB, then guides you step by step: TomTom arrow (or the game's own waypoint), automatic step advance on arrival, quest accepted or turned in, zone change after a flight or a boat.
- **Guides**: save up to 30 routes, name them, resume them later.
- **Target buttons**: one secure "Target" button per NPC or creature of the step, each with its own raid marker. You click; the add-on never targets on its own.
- **Language**: follows the game client (French or English), switchable in Options or with `/shadsun lang en`.
- QuestieDB and TomTom are optional but strongly recommended.

## Installation

1. Download the latest version from the **[releases page](https://github.com/TarakBenAbda/Shadsun_Quest_Export/releases/latest)**: `Shadsun_Quest_Export_vX.Y.Z_WoW_Forever.zip`.
2. Unzip it into `World of Warcraft\_forever_\Interface\AddOns\` (you must get a `ShadsunQuestExport` folder there).
3. In game: `/shadsun`, or the minimap button.

## Using it with an AI

- **ChatGPT**: create a project and paste [these instructions](src/docs/Instructions-ChatGPT-Shadsun-Quest-Export.txt) into its instructions (French text; the add-on and the AI handle both languages).
- **Claude**: add the [wow-forever-coach skill](src/docs/skill-wow-forever-coach-SKILL.md).
- **Any other AI**: the "AI instructions" button in the add-on gives a text to paste at the start of the conversation.

Documentation: [changelog](ShadsunQuestExport/CHANGELOG-EN.md) · [French changelog](ShadsunQuestExport/CHANGELOG.md).

Report a problem: open an [issue](https://github.com/TarakBenAbda/Shadsun_Quest_Export/issues) with a screenshot and, if possible, the output of `/shadsun diag`.

License: GPL v3. Zone names (English and French) are generated from QuestieDB and Questie translations, both GPL-3.0. World of Warcraft is a trademark of Blizzard Entertainment. This project is neither affiliated with nor endorsed by Blizzard.

---

## Français

Add-on **World of Warcraft Forever** (interface en français et en anglais) qui exporte ton personnage pour une IA (ChatGPT, Claude) et suit, étape par étape avec TomTom, les itinéraires qu'elle te renvoie.

Créé par Shadsun (Tarak Ben Abda).

<p align="center"><img src="src/docs/logo.png" width="128" alt="Logo Shadsun Quest Export"></p>

## Ce que fait l'add-on

- **Export du personnage** :
  - quêtes actives, avec positions QuestieDB, niveau de quête et PNJ à qui rendre ;
  - historique des quêtes, position et pierre de foyer, points de vol ;
  - métiers, talents, équipement, statistiques, sacs, réputations, montures, barres d'action, macros, etc.
  - 21 catégories à cocher, préréglages, estimation du nombre de jetons, sélection du texte en un clic.
- **Demander la suite à l'IA** : un message prêt à coller (consigne + export + itinéraire en cours).
- **Itinéraires** : colle le bloc écrit par l'IA (`#SQE-ITINERAIRE v1` ou `#SQE-ROUTE v1`). L'add-on le vérifie, complète les coordonnées manquantes avec QuestieDB, puis te guide étape par étape :
  - flèche TomTom (ou repère du jeu) ;
  - passage automatique à l'arrivée, à l'acceptation ou à la remise d'une quête ;
  - changement de zone après un vol ou un bateau.
- **Guides** : jusqu'à 30 itinéraires enregistrés, nommés, à reprendre plus tard.
- **Boutons « Cibler »** : un bouton sécurisé par PNJ ou monstre de l'étape, chacun avec son marqueur. C'est toi qui cliques ; l'add-on ne cible jamais tout seul.
- **Langue** : celle du client du jeu (français ou anglais), modifiable dans Options ou avec `/shadsun lang fr`.
- QuestieDB et TomTom sont facultatifs mais fortement conseillés.

## Installation

1. Télécharge la dernière version sur la **[page des versions](https://github.com/TarakBenAbda/Shadsun_Quest_Export/releases/latest)** : `Shadsun_Quest_Export_vX.Y.Z_WoW_Forever.zip`.
2. Décompresse-le dans `World of Warcraft\_forever_\Interface\AddOns\` (tu dois obtenir un dossier `ShadsunQuestExport`).
3. En jeu : `/shadsun`, ou le bouton de la minicarte.

## Utilisation avec une IA

- **ChatGPT** : crée un projet et colle [ces instructions](src/docs/Instructions-ChatGPT-Shadsun-Quest-Export.txt) dans ses instructions.
- **Claude** : ajoute le [skill wow-forever-coach](src/docs/skill-wow-forever-coach-SKILL.md).
- **Toute autre IA** : le bouton « Consigne pour l'IA » de l'add-on donne un texte à coller au début de la conversation.

Documentation : [journal des modifications](ShadsunQuestExport/CHANGELOG.md) · [lisez-moi de l'add-on](ShadsunQuestExport/LISEZ-MOI.txt).

Signaler un problème : ouvre un [ticket](https://github.com/TarakBenAbda/Shadsun_Quest_Export/issues) avec une capture d'écran et, si possible, le résultat de `/shadsun diag`.

Licence : GPL v3. Les noms de zones (anglais et français) sont générés à partir de QuestieDB et des traductions de Questie, tous deux sous GPL-3.0. World of Warcraft est une marque de Blizzard Entertainment. Ce projet n'est ni affilié à Blizzard ni approuvé par Blizzard.

## Développement

- Tests hors jeu (client simulé, Lua 5.1) : `cd src/tests && lua5.1 run_tests.lua && sh check_globals.sh && python3 check_traductions.py`. Ils tournent aussi sur GitHub à chaque modification.
- Publication : onglet « Actions » > « Publier une version » > « Run workflow ». La version publiée est celle de `ShadsunQuestExport.toc` ; la page de version contient le zip de l'add-on et `sqe-version.json` (version et empreinte SHA-256), destiné à l'application de mise à jour.
