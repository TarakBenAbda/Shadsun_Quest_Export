# Architecture technique — Shadsun Quest Export 3.0

Auteur : Tarak Ben Abda – décembre 2026

Add-on Lua 5.1 pour WoW Forever (interface 16001). Ordre de chargement : `ShadsunQuestExport.toc`. Aucune globale hors SavedVariables, commandes et liaisons (contrôlé par `src/tests/check_globals.sh`).

## Données enregistrées

| SavedVariables | Portée | Contenu |
|---|---|---|
| `ShadsunQuestExportSettings` | compte | réglages (langue, repère, passage automatique, donjons…) |
| `ShadsunQuestExportLibrary` | compte | bibliothèque de packs (moteur 2.0), dossiers, guides partagés |
| `ShadsunQuestExportCharacter` | personnage | guides personnels et progression (`routes`, `current`, étapes `done`, `skipped`, `doneAhead`), banque (`bank`), affichage (`ui`), donjon (`dungeonRun`, `lastDungeonSummary`, `dungeonManual`), équipement manuel (`gearSets`), référence Delta (`exportRef`), positions des fenêtres |
| `ShadsunQuestExportTurnIns` | personnage | quêtes rendues datées |

La 3.0 n'ajoute que des clés facultatives : un fichier 2.x se charge tel quel (pas de migration destructive). Les nouvelles clés sont créées à la première utilisation.

## Modules ajoutés en 3.0

| Fichier | Rôle |
|---|---|
| `Route/Parser.lua` | lecture et écriture v1/v2 : champs, drapeaux, conditions (`R.ParseCondition`), directives, lignes `>`, validation (`R.Link`, `R.CountIssues`) |
| `Route/Logic.lua` | logique à trois états : état des quêtes (`QuestState`, événements de la session), objets possédés (`Owned`), conditions (`Eval`), fin observée (`Observed`), statut (`Status`), variantes (`Variants`) |
| `Route/Navigator.lua` | utilise `Logic` : passage automatique, étapes en avance, `Skip` avec motif, `ResetStep` ; événements regroupés (QUEST_ACCEPTED et QUEST_TURNED_IN immédiats, sacs et journal différés) |
| `Route/StepView.lua` | sections structurées du cadre, préférences d'affichage par personnage |
| `Comm.lua` | liens (`GetQuestLink`, `C_QuestLog.GetQuestLink`, `GetItemInfo`), jetons `{{quest:ID}}`, découpe 255 caractères sans couper un lien, messages composés, canal Recherche de groupe, insertion via `ChatFrameUtil.OpenChat` ou `ChatFrame_OpenChat` |
| `Dungeon.lua` | détection (`GetInstanceInfo`), objectifs (guide + journal), état, morts de boss (`BOSS_KILL`, `ENCOUNTER_END` réussi, enregistrés seulement en instance ; le journal de combat est interdit aux add-ons sur Forever et n'est jamais utilisé), alertes, résumé, section d'export |
| `GearGoals.lua` | objectifs d'équipement (guide + manuels), état porté / sacs / banque / manquant |
| `Delta.lua` | instantané de référence, section Changements, section État du guide |
| `UI/MessagesWindow.lua`, `UI/DungeonWindow.lua`, `UI/GearWindow.lua` | fenêtres correspondantes |

## Principes

- **Lecture seule** du jeu : aucune action protégée. « Cibler » passe par le bouton sécurisé existant (`Route/Target.lua`), modifié hors combat seulement ; l'objectif choisi dans la fenêtre du donjon ne fait que changer les noms qu'il cible.
- **Aucun envoi automatique** : `Comm.Insert` ouvre la zone de saisie avec le texte ; `SendChatMessage` n'est jamais appelé.
- **Rien d'inventé** : une API absente ou une donnée indisponible donne « inconnu » ; une étape inconnue n'est ni validée ni sautée.
- **Intégrations facultatives** : TomTom, QuestieDB, `GetQuestLink`, `ChatFrameUtil`, `GetInstanceInfo`, `CombatLogGetCurrentEventInfo` sont détectés à l'usage et appelés sous `pcall` (`addon.read`).
- **Valeurs secrètes** : sur Forever (moteur récent), certaines API renvoient en instance ou en combat des valeurs illisibles par les add-ons ; `addon.read` les remplace par `nil` (« inconnu »), elles ne sont jamais comparées.
- **Événements plutôt que scrutation** : seule la minuterie de distance existante (0,5 s) tourne en continu ; le reste réagit aux événements, regroupés.
- **Erreurs** : interceptées et journalisées (`addon.recordError`, `/shadsun diag`), jamais affichées en erreur Lua.

## Tests

`src/tests/` : client simulé strict (`wowmock.lua`, méthodes de widgets en liste blanche), `harness.lua`, trois suites (`run_tests.lua` 1.x, `run_engine_tests.lua` moteur 2.0, `run_v3_tests.lua` 3.0), globales, traductions, outils Python. Ce n'est pas le jeu : tout reste à confirmer en jeu.
