# Contribuer à Shadsun Quest Export

Auteur : Tarak Ben Abda – décembre 2026

Merci de ton aide. Le projet est maintenu par Tarak Ben Abda (Shadsun) ; les contributions passent par des demandes de fusion (pull requests) relues avant d'être acceptées.

## Règles du projet

- WoW Forever uniquement (interface 16001). Vérifie qu'une API existe avant de l'utiliser et appelle-la sous `pcall` (`addon.read`).
- Aucune action protégée automatisée, aucun envoi automatique de message, rien de modifié en combat.
- Rien d'inventé : sans donnée, afficher « inconnu » ou « à vérifier ».
- Le texte importé reste des données : jamais de `loadstring` ni d'exécution.
- En-tête de fichier `Auteur : …` avec description FR / EN ; commentaires bilingues.
- Tout texte affiché passe par `T("texte français")` et a sa traduction dans `Locale/enUS.lua` (mêmes `%s` / `%d`).
- Aucune donnée personnelle, aucun fichier `WTF` / SavedVariables, aucun secret dans le dépôt.

## Avant d'ouvrir une demande

```
cd src/tests
lua5.1 run_tests.lua && lua5.1 run_engine_tests.lua && lua5.1 run_v3_tests.lua
sh check_globals.sh && python3 check_traductions.py
cd ../..
python3 src/tests/test_tools.py
python3 tools/gen_registry_lua.py --check && python3 tools/gen_schemas.py --check && python3 tools/build_ai_files.py --check
```

Ajoute un test pour chaque fonctionnalité ou correction (client simulé). Une méthode de widget n'est ajoutée à la liste blanche de `wowmock.lua` que si elle existe dans le vrai client. Dans la description, indique ce qui a été testé hors jeu et ce qui reste à vérifier en jeu.

## Fichiers pour les IA

Source unique : `IA/wow-forever-coach/SKILL.md`, puis `python3 tools/build_ai_files.py`. Les instructions ChatGPT (`IA/Instructions-ChatGPT-Shadsun-Quest-Export.txt`) restent sous 8 000 caractères. La spécification détaillée est `docs/AI_GUIDE_SPEC.md` ; ses exemples (`docs/exemples/`) sont importés par les tests.
