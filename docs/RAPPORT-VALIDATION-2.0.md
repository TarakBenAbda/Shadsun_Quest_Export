# Rapport de validation — Shadsun Quest Export 2.0.0

Created by Tarak Ben Abda – décembre 2026

## 1. Références

| Élément | Valeur |
|---|---|
| Dépôt | `TarakBenAbda/Shadsun_Quest_Export` |
| Commit de référence (1.7.8, branche `main`) | `1b69fc19ae2846fd0a9380560aa1a312f434c5fd` |
| Branche de travail | `feature/sqe-2-guide-engine` (aucune fusion, aucune publication, aucun force-push) |
| Commit testé | `3aec69a9c0e394bee318a71187de0b727aaf4fd6` (ce rapport est ajouté dans le commit suivant) |
| Version | `## Version: 2.0.0`, interface 16001 |
| Environnement de test | Linux, Lua 5.1.5, Python 3.13 ; client WoW simulé (`src/tests/wowmock.lua`) |

**Aucun test n'a été exécuté dans WoW Forever.** Tous les résultats ci-dessous viennent du client simulé (méthodes de widgets en liste blanche, événements, minuteries) et des outils Python. La liste des vérifications à faire en jeu est au paragraphe 8.

## 2. Commits par lot

| Commit | Lot |
|---|---|
| `86d1f2f` | 1 — bibliothèque sans plafond, identifiants stables, migration, JSON strict, SHA-256 |
| `06e7432` | 2 — contrat Guide Pack v1, import/export en jeu, fragments, outils hors jeu |
| `82988d8` | 3 — moteur d'exécution (conditions ternaires, objectifs, dépendances, progression) |
| `1e17eae` | 4 — interface bibliothèque FR/EN, localisation des packs |
| `9300518` | 5 — export IA v2, patchs réversibles, aperçu et retour arrière |
| `7fa0643` | 6 — diagnostic et réalignement |
| `d8935c5`, `84e366c`, `f8b94bd`, `ebcb569`, `3aec69a` | 7 — performance, schémas, contrôle du zip, CI, documentation, découpage de l'analyse |

84 fichiers modifiés depuis 1.7.8 (55 ajoutés, 27 modifiés, 2 déplacés).

## 3. Fichiers principaux

- Add-on : `GuideEngine/` (Json, Sha256, RegistryData, Schema, Texts, Store, Registry, Import, Conditions, Progress, Engine, Runtime, PatchEngine, Resync), `AI/` (ContextBuilder, PatchParser, Validator), `UI/GuideViews.lua`, `UI/AIViews.lua`, `UI/ResyncView.lua`, `Route/GuidesTab.lua` (réécrit), `Route/Navigator.lua`, `Route/Tracker.lua`, `UI/Widgets.lua`, `UI/OptionsWindow.lua`, `Main.lua`, `Data.lua`, `Diagnostics.lua`, `Locale/enUS.lua`.
- Outils : `tools/sqe_pack.py`, `validate_pack.py`, `prepare_pack.py`, `build_pack.py`, `import_pack.py`, `localize_pack.py`, `gen_registry_lua.py`, `gen_schemas.py`, `check_zip.py`, `build_ai_files.py`.
- Contrat : `schemas/registry-v1.json` (source unique), `schemas/*.schema.json` (5 schémas publiés).
- Tests : `src/tests/run_tests.lua`, `run_engine_tests.lua` et `engine_*.lua`, `test_tools.py`, `rollback_check.lua`, `harness.lua`, `fixtures/demo_pack.json` (test seulement).
- Documentation : `docs/` (contrat, registre, guide d'utilisation, fichiers protégés : FR et EN ; ce rapport), README, CHANGELOG, LISEZ-MOI.

## 4. Commandes et résultats

| Commande (depuis la racine du dépôt) | Résultat |
|---|---|
| `cd src/tests && lua5.1 run_tests.lua` | 194 réussis, 0 échoué (suite 1.x : régression v1) |
| `cd src/tests && lua5.1 run_engine_tests.lua` | 283 réussis, 0 échoué, 48 blocs |
| `cd src/tests && sh check_globals.sh` | syntaxe valide, aucune globale écrite hors liste |
| `cd src/tests && python3 check_traductions.py` | toutes les traductions présentes et cohérentes |
| `python3 src/tests/test_tools.py` | 26 réussis, 0 échoué (parité Lua/Python, adaptateurs, schémas, zip) |
| `python3 tools/gen_registry_lua.py --check` | registre Lua identique à la source |
| `python3 tools/gen_schemas.py --check` | schémas et registre publiés à jour |
| `python3 tools/build_ai_files.py --check` | fichiers pour les IA à jour |
| `lua5.1 src/tests/rollback_check.lua <add-on 1.7.8>` | 6 réussis, 0 échoué |
| `python3 tools/check_zip.py <zip 2.0.0>` | moteur seul, aucun pack, aucune fixture, aucun secret |

Les mêmes commandes tournent dans `.github/workflows/tests.yml` (branches `main` et `feature/**`) et avant toute publication (`publier.yml`).

## 5. Couverture des exigences

| Exigence | Où c'est vérifié |
|---|---|
| Bibliothèque vide à l'installation, aucun guide embarqué | `engine_import.lua`, `engine_ui.lua`, `check_zip.py` |
| Aucun plafond : 0, 1, 30, 31, 119, 500, 1000 guides ; aucune purge | `run_engine_tests.lua` (Lot 1), `engine_ui.lua` (1 000 guides affichés) |
| Migration sans perte, idempotente, corruption partielle, doublons, retour arrière | `run_engine_tests.lua` (migration), `rollback_check.lua` |
| Dossiers, sous-dossiers, déplacement sans cycle, suppression confirmée | `run_engine_tests.lua`, `engine_ui.lua` |
| JSON strict, parité Lua/Python, empreintes topologie/textes | `run_engine_tests.lua`, `test_tools.py` |
| Import : conflits, quarantaine, fragments (ordre inversé, doublon divergent, empreinte fausse), atomicité, texte hostile non exécuté | `engine_import.lua`, `test_tools.py` |
| Moteur : actions multiples, objectif précis, quête active ≠ rendue, inconnu, faction/classe, persistant, alternative, boucle bornée, reprise, facultatif, transitions, arrivée ≠ quête | `engine_runtime.lua` |
| Langues : même topologie, bascule FR/EN sans perte, repli, traduction partielle, traduction ajoutée plus tard | `engine_runtime.lua`, `engine_import.lua`, `test_tools.py`, `engine_ui.lua` (interface anglaise) |
| Export IA rapide/étendu/complet, fermeture des dépendances, sans guide, inconnues | `engine_ai.lua` |
| Patchs : correct, obsolète, instantané différent, prérequis obligatoire, opération inconnue, code, aperçu, confirmation, annulation, reprise, retour arrière, idempotence, référence intacte | `engine_ai.lua` |
| Réalignement : foyer incompatible, zone distante, vol non confirmé, quête prérequise manquante, quêtes terminées, niveau décalé, aucune liaison inventée, revalidation | `engine_resync.lua` |
| Fichiers protégés : profil fictif, bonne/mauvaise clé, altération, décompression bornée, clé jamais écrite, échec atomique | `test_tools.py` |
| Performance : 10 000 étapes, liste virtualisée, cache borné, pas de décodage à la connexion | `engine_perf.lua`, `engine_ui.lua` |

## 6. Mesures (client simulé, Lua 5.1 sur ordinateur)

Durées indicatives : le Lua du jeu, la machine et la bibliothèque `bit` du client changent les chiffres.

| Mesure | Valeur |
|---|---|
| Chargement de l'add-on, 30 guides : 1.7.8 / 2.0.0 | 7,1 ms / 17,8 ms (médiane de 5) |
| Chargement + migration + 3 ajouts, 1 000 guides | 22 ms |
| Bibliothèque de 1 005 éléments : rendu | 83 ms ; nombre de lignes créées fixe |
| Pack fictif de 10 000 étapes (1,25 Mo) : analyse découpée | 14,6 s en 441 tranches, tranche la plus longue 75 ms (SHA-256 arithmétique du banc ; plus rapide avec la bibliothèque `bit` du jeu) |
| Activation de ce guide (décodage + vue + évaluation) | 426 ms, en une fois |
| Évaluation après un événement | 0,06 ms (évaluation paresseuse) |
| Mise à jour de la flèche | 0,016 ms par appel |
| Mémoire Lua après import et activation du pack de 10 000 étapes | environ +17 Mo |
| Export IA complet ciblé (2 guides fictifs) | 7,8 Ko |
| Taille du code Lua : 1.7.8 / 2.0.0 | 5 903 / 14 681 lignes |

Correctif trouvé par ces mesures : en Lua 5.1, une coroutine ne peut pas rendre la main à travers `pcall` ; l'analyse découpée d'un gros pack échouait. Le décodage et l'encodage tournent maintenant dans leur propre coroutine.

## 7. Décisions et limites

- **Pas de lecture de fichier dans le jeu** : un add-on ne peut pas ouvrir un fichier du disque. Les packs se préparent avec `tools/prepare_pack.py` et se collent (en fragments si besoin).
- **Fichiers protégés** : registre d'adaptateurs et profil fictif seulement. Aucune compatibilité avec un fichier réel n'est revendiquée avant la recette avec le fichier, la clé et la spécification (voir `docs/IMPORT-FICHIERS-PROTEGES.md`). Pas d'adaptateur Lua pour un texte protégé dans le jeu.
- **Réalignement local** : il n'utilise que les liaisons `verified` d'un pack et la pierre de foyer quand sa destination figure dans le pack. Sans données de transport, il propose une étape à confirmer, jamais un trajet inventé ; un trajet découpé avec repères se demande à l'IA. Les points de vol ne sont connus qu'après ouverture d'une carte de maître de vol.
- **Score** : version `resync-score-1`, poids réglables dans `ShadsunQuestExportSettings.resyncWeights` (pas d'écran dédié).
- **Activation d'un très gros guide** : décodage en une fois (environ 0,4 s mesuré pour 10 000 étapes sur ordinateur).
- **Mémoire** : un pack est conservé en texte JSON dans les sauvegardes du compte ; trois packs décodés au plus en mémoire.
- **Retour à 1.7.8** : 1.7.8 ne déclare pas la bibliothèque des packs (non réécrite par 1.7.8) et ne garde que 30 guides dès qu'on en enregistre un nouveau. Procédure : `docs/GUIDE-UTILISATEUR.md`.
- **Noms officiels** : les noms de PNJ viennent du client (QuestieDB) ou du pack ; l'add-on n'en invente aucun.
- La suite `run_tests.lua` (1.x) garde ses 194 tests ; deux tests y ont été adaptés : suppression avec confirmation, et absence de plafond à 30.

## 8. Vérifications à faire en jeu (WoW Forever, FR puis EN)

1. Installation sur un profil vierge : bibliothèque vide, aucune erreur Lua à la connexion.
2. Installation sur un profil 1.7.8 avec des guides (idéalement plus de 30) : tous retrouvés, guide actif et pause conservés.
3. Onglet Guides : six sous-onglets lisibles, aucun bouton qui déborde, listes déroulantes qui s'ouvrent et se ferment, défilement à la molette de la liste.
4. Import par collage d'un petit pack (fixture fictive) puis d'un pack fragmenté : aperçu, confirmation, `/reload`, pack toujours présent.
5. Fluidité pendant l'analyse d'un gros pack ; ligne « SHA-256 : bit » attendue dans `/shadsun diag`.
6. Suivi d'un guide de pack : acceptation, objectif, remise de quête observés ; « Fait » (second clic), « Passer… » ; flèche TomTom et repère natif ; boutons « Cibler » sur les PNJ d'une étape.
7. Changement de zone loin de l'étape : message de réalignement selon la stratégie ; « Analyser ma situation », « Reprendre ici », « Trajet de rattrapage », « Restaurer ».
8. Export IA : copie avec Ctrl+C d'un long export, collage dans une IA, réponse patch collée dans Patchs, application, annulation, `/reload` (patch conservé).
9. Bascule de langue (`/shadsun lang en`, `/reload`) en cours de guide : progression conservée, textes anglais.
10. Combat : aucun blocage d'action protégée (« Cibler » mis à jour hors combat).
11. Retour éventuel à 1.7.8 selon la procédure, puis retour à 2.0.

## 9. Procédure de retour arrière

1. Joueur : suivre `docs/GUIDE-UTILISATEUR.md` (copie du dossier `WTF`, remise du dossier 1.7.8, ne pas créer de guide au-delà de 30 avec 1.7.8).
2. Dépôt : la branche `main` (1.7.8, `1b69fc1`) n'a pas été modifiée. Abandonner la branche `feature/sqe-2-guide-engine` suffit ; aucune version n'a été publiée.
3. Données : la copie de récupération de l'ancien format est dans `ShadsunQuestExportCharacter.migrationBackup` ; les guides en double ou illisibles éventuels sont dans `routesQuarantine` (rien n'est supprimé).
