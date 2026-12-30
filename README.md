# Shadsun Quest Export

**English** · [Français](#français)

A **World of Warcraft Forever** add-on (English and French interface): a standalone **guide engine** (no guide included, you import your own packs), a character export for an AI assistant (ChatGPT, Claude), and step-by-step guidance with TomTom.

Created by Shadsun (Tarak Ben Abda).

<p align="center"><img src="src/docs/logo.png" width="220" alt="Shadsun Quest Export logo"></p>

## What the add-on does

- **Character export**: active quests (with QuestieDB positions, quest level, turn-in NPC), quest history, position and hearthstone, flight points, professions, talents, gear, stats, bags, reputations, mounts, action bars, macros and more. 25 categories to tick, Full / Quick / Delta modes (Delta: only what changed since the last Full export), token estimate, one click to select the text.
- **Ask the AI**: "Ask the AI what's next" builds a ready-to-paste message (instructions + export + current route).
- **Smart progression (3.0)**: `#SQE-ROUTE v2` routes with several quests per step, wanted items, conditions, class or spec variants, optional and to-verify steps, unconfirmed availability, multi-line descriptions; auto-validation of quests and items, including steps done ahead; nothing is validated without observation.
- **Group messages (3.0)**: recruitment, once grouped and leader whisper with real in-game quest links, edited by you and placed in the chat box; you press Enter (never sent automatically).
- **Dungeon assistant (3.0)**: live checklist (a killed boss is never an obtained item), discreet alerts, run summary when leaving. **Equipment goals**: T0, T0.5, BiS sets with equipped / bags / bank / missing status.
- **Routes**: paste the route block written by the AI (`#SQE-ROUTE v2`, `v1` or `#SQE-ITINERAIRE`). The add-on checks it, fills missing coordinates with QuestieDB, then guides you step by step: TomTom arrow (or the game's own waypoint), automatic step advance on arrival, quest accepted or turned in, zone change after a flight or a boat.
- **Guide engine (2.0)**: uncapped library with folders, search and filters; import of native guide packs (`#SQE-GUIDE-PACK v1`) by paste, in fragments if needed; multi-action steps, precise quest objectives, prerequisites, parallel and optional objectives, bounded loops, transitions; nothing is assumed when data is unknown. **No guide ships with the add-on.**
- **AI loop (2.0)**: contextual export `#SQE-EXPORT v2`, reversible AI patches `#SQE-GUIDE-PATCH v1` with local validation, preview, undo and rollback.
- **Realignment (2.0)**: factual gaps (zone, hearthstone, missing quest, level…), three ranked resume options with an explained score, catch-up route through verified links only.
- **Personal guides**: save your routes without limit, name them, resume them later.
- **Target buttons**: one secure "Target" button per NPC or creature of the step, each with its own raid marker. You click; the add-on never targets on its own.
- **Language**: follows the game client (French or English), switchable in Options or with `/shadsun lang en`.
- QuestieDB and TomTom are optional but strongly recommended.

## Installation

Updating from 2.x: quit the game, replace the `ShadsunQuestExport` folder (do not touch `WTF`): guides, progress and settings are kept.

1. Download the latest version from the **[releases page](https://github.com/TarakBenAbda/Shadsun_Quest_Export/releases/latest)**: `Shadsun_Quest_Export_vX.Y.Z_WoW_Forever.zip`.
2. Unzip it into `World of Warcraft\_forever_\Interface\AddOns\` (you must get a `ShadsunQuestExport` folder there).
3. In game: `/shadsun`, or the minimap button.

## Using it with an AI

The [`IA`](IA) folder holds one file per kind of AI (French text; the AI answers in your language and the add-on reads both route formats):

- **Claude**: [`wow-forever-coach.skill`](IA/wow-forever-coach.skill), to add in Claude's settings, in the skills section.
- **ChatGPT**: [`Instructions-ChatGPT-Shadsun-Quest-Export.txt`](IA/Instructions-ChatGPT-Shadsun-Quest-Export.txt), to paste into a ChatGPT project's instructions.
- **Any other AI**: [`Consigne-IA-Shadsun-Quest-Export.md`](IA/Consigne-IA-Shadsun-Quest-Export.md), to paste at the start of the conversation or into its custom instructions. The "AI instructions" button in the add-on gives a shorter version.

**The simplest way:** give your AI this link: <https://github.com/TarakBenAbda/Shadsun_Quest_Export/blob/main/docs/AI_GUIDE_SPEC.md> (full v2 format, dungeons, messages, gear, importable examples).

These files are also attached to every release.

Documentation: [AI guide specification](docs/AI_GUIDE_SPEC.md) · [route format v2](docs/FORMAT-ITINERAIRE-v2.md) · [examples](docs/exemples) · [user guide](docs/USER-GUIDE.md) · [data contract](docs/CONTRACT-v1.md) · [registry](docs/REGISTRY-v1.md) · [protected file import](docs/PROTECTED-FILE-IMPORT.md) · [schemas](schemas) · [changelog](ShadsunQuestExport/CHANGELOG-EN.md).

Report a problem: open an [issue](https://github.com/TarakBenAbda/Shadsun_Quest_Export/issues) with a screenshot and, if possible, the output of `/shadsun diag`.

License: GPL v3. Zone names (English and French) are generated from QuestieDB and Questie translations, both GPL-3.0. World of Warcraft is a trademark of Blizzard Entertainment. This project is neither affiliated with nor endorsed by Blizzard.

---

## Français

Add-on **World of Warcraft Forever** (interface en français et en anglais) : un **moteur de guides** autonome (aucun guide inclus, tu importes tes propres packs), l'export de ton personnage pour une IA (ChatGPT, Claude) et le suivi étape par étape avec TomTom.

Créé par Shadsun (Tarak Ben Abda).

<p align="center"><img src="src/docs/logo.png" width="220" alt="Logo Shadsun Quest Export"></p>

## Ce que fait l'add-on

- **Export du personnage** :
  - quêtes actives, avec positions QuestieDB, niveau de quête et PNJ à qui rendre ;
  - historique des quêtes, position et pierre de foyer, points de vol ;
  - métiers, talents, équipement, statistiques, sacs, réputations, montures, barres d'action, macros, etc.
  - 25 catégories à cocher, modes Complet / Rapide / Delta (Delta : seulement ce qui a changé depuis le dernier export Complet), estimation du nombre de jetons, sélection du texte en un clic.
- **Demander la suite à l'IA** : un message prêt à coller (consigne + export + itinéraire en cours).
- **Progression intelligente (3.0)** : itinéraires `#SQE-ITINERAIRE v2` avec plusieurs quêtes par étape, objets voulus, conditions, variantes de classe ou de spécialisation, étapes facultatives et à vérifier, disponibilité non confirmée, descriptions sur plusieurs lignes ; validation automatique des quêtes et des objets, y compris des étapes faites en avance ; rien n'est validé sans observation.
- **Messages de groupe (3.0)** : recrutement, une fois groupé et message au chef, avec de vrais liens de quêtes fabriqués dans le jeu, modifiables et placés dans la zone de saisie du chat ; c'est toi qui appuies sur Entrée (jamais d'envoi automatique).
- **Assistant de donjon (3.0)** : liste vivante (un boss tué ne vaut jamais un objet obtenu), alertes discrètes, résumé à la sortie. **Objectifs d'équipement** : ensembles T0, T0.5, BiS avec l'état porté / sacs / banque / manquant.
- **Itinéraires** : colle le bloc écrit par l'IA (`#SQE-ITINERAIRE v2`, `v1` ou `#SQE-ROUTE`). L'add-on le vérifie, complète les coordonnées manquantes avec QuestieDB, puis te guide étape par étape :
  - flèche TomTom (ou repère du jeu) ;
  - passage automatique à l'arrivée, à l'acceptation ou à la remise d'une quête ;
  - changement de zone après un vol ou un bateau.
- **Moteur de guides (2.0)** : bibliothèque sans plafond avec dossiers, recherche et filtres ; import de packs natifs (`#SQE-GUIDE-PACK v1`) par collage, en fragments si besoin ; étapes à plusieurs actions, objectifs de quête précis, prérequis, objectifs parallèles et facultatifs, boucles bornées, transitions ; rien n'est supposé quand une donnée est inconnue. **Aucun guide n'est fourni avec l'add-on.**
- **Boucle IA (2.0)** : export contextualisé `#SQE-EXPORT v2`, patchs d'IA réversibles `#SQE-GUIDE-PATCH v1` avec validation locale, aperçu, annulation et retour arrière.
- **Réalignement (2.0)** : écarts constatés (zone, foyer, quête manquante, niveau…), trois options de reprise classées par un score expliqué, trajet de rattrapage par liaisons vérifiées seulement.
- **Guides personnels** : tes itinéraires enregistrés sans limite, nommés, à reprendre plus tard.
- **Boutons « Cibler »** : un bouton sécurisé par PNJ ou monstre de l'étape, chacun avec son marqueur. C'est toi qui cliques ; l'add-on ne cible jamais tout seul.
- **Langue** : celle du client du jeu (français ou anglais), modifiable dans Options ou avec `/shadsun lang fr`.
- QuestieDB et TomTom sont facultatifs mais fortement conseillés.

## Installation

Mise à jour depuis la 2.x : quitte le jeu, remplace le dossier `ShadsunQuestExport` (sans toucher à `WTF`) : guides, progression et réglages sont gardés.

1. Télécharge la dernière version sur la **[page des versions](https://github.com/TarakBenAbda/Shadsun_Quest_Export/releases/latest)** : `Shadsun_Quest_Export_vX.Y.Z_WoW_Forever.zip`.
2. Décompresse-le dans `World of Warcraft\_forever_\Interface\AddOns\` (tu dois obtenir un dossier `ShadsunQuestExport`).
3. En jeu : `/shadsun`, ou le bouton de la minicarte.

## Utilisation avec une IA

Le dossier [`IA`](IA) contient un fichier par type d'IA :

- **Claude** : [`wow-forever-coach.skill`](IA/wow-forever-coach.skill), à ajouter dans les paramètres de Claude, section des skills.
- **ChatGPT** : [`Instructions-ChatGPT-Shadsun-Quest-Export.txt`](IA/Instructions-ChatGPT-Shadsun-Quest-Export.txt), à coller dans les instructions d'un projet ChatGPT.
- **Toute autre IA** : [`Consigne-IA-Shadsun-Quest-Export.md`](IA/Consigne-IA-Shadsun-Quest-Export.md), à coller au début de la conversation ou dans ses instructions personnalisées. Le bouton « Consigne pour l'IA » de l'add-on en donne une version courte.

**Le plus simple :** donne ce lien à ton IA : <https://github.com/TarakBenAbda/Shadsun_Quest_Export/blob/main/docs/AI_GUIDE_SPEC.md> (format v2 complet, donjons, messages, équipement, exemples importables).

Ces fichiers sont aussi joints à chaque page de version.

Documentation : [spécification pour les IA](docs/AI_GUIDE_SPEC.md) · [format d'itinéraire v2](docs/FORMAT-ITINERAIRE-v2.md) · [exemples](docs/exemples) · [architecture](docs/ARCHITECTURE.md) · [contribuer](CONTRIBUTING.md) · [publication](docs/PUBLICATION.md) · [guide d'utilisation](docs/GUIDE-UTILISATEUR.md) · [contrat des données](docs/CONTRAT-v1.md) · [registre](docs/REGISTRE-v1.md) · [import de fichiers protégés](docs/IMPORT-FICHIERS-PROTEGES.md) · [schémas](schemas) · [journal des modifications](ShadsunQuestExport/CHANGELOG.md) · [lisez-moi de l'add-on](ShadsunQuestExport/LISEZ-MOI.txt) · [rapport de validation 2.0](docs/RAPPORT-VALIDATION-2.0.md).

Signaler un problème : ouvre un [ticket](https://github.com/TarakBenAbda/Shadsun_Quest_Export/issues) avec une capture d'écran et, si possible, le résultat de `/shadsun diag`.

Licence : GPL v3. Les noms de zones (anglais et français) sont générés à partir de QuestieDB et des traductions de Questie, tous deux sous GPL-3.0. World of Warcraft est une marque de Blizzard Entertainment. Ce projet n'est ni affilié à Blizzard ni approuvé par Blizzard.

## Développement

- Tests hors jeu (client simulé, Lua 5.1 ; ce n'est pas le jeu) :
  - `cd src/tests && lua5.1 run_tests.lua && lua5.1 run_engine_tests.lua && lua5.1 run_v3_tests.lua && sh check_globals.sh && python3 check_traductions.py`
  - `python3 src/tests/test_tools.py` (outils Python, parité Lua/Python, schémas, zip)
  - `python3 tools/gen_registry_lua.py --check && python3 tools/gen_schemas.py --check && python3 tools/build_ai_files.py --check`
  Ils tournent aussi sur GitHub à chaque modification, avec le contrôle du zip (`tools/check_zip.py` : moteur seul, aucun pack, aucune fixture).
- Registre des actions et conditions : la source unique est `schemas/registry-v1.json` ; `tools/gen_registry_lua.py` et `tools/gen_schemas.py` en dérivent le registre Lua, les schémas et les tableaux de la documentation.
- Préparer un pack : `python3 tools/validate_pack.py pack.json`, puis `python3 tools/prepare_pack.py pack.json --out sortie` (texte à coller, fragments, rapport). Traductions : `tools/localize_pack.py`. Autres formats : `tools/import_pack.py` (clé saisie de façon masquée, jamais enregistrée).
- Fichiers pour les IA : la source est `IA/wow-forever-coach/SKILL.md`. Après l'avoir modifiée, lancer `python3 tools/build_ai_files.py` : il refait le `.skill` et la consigne générique.
- Publication : onglet « Actions » > « Publier une version » > « Run workflow ». La version publiée est celle de `ShadsunQuestExport.toc` ; la page de version contient le zip de l'add-on et `sqe-version.json` (version et empreinte SHA-256), destiné à l'application de mise à jour.
