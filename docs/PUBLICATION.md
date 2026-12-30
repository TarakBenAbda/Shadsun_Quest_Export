# Procédure de publication

Auteur : Tarak Ben Abda – décembre 2026

1. Travailler sur une branche `feature/…` ; les tests GitHub (`.github/workflows/tests.yml`) tournent à chaque envoi.
2. Augmenter `## Version:` dans `ShadsunQuestExport/ShadsunQuestExport.toc`, la bannière de `LISEZ-MOI.txt`, et ajouter la section `## X.Y.Z` en tête de `CHANGELOG.md` et de `CHANGELOG-EN.md` (fonctionnalités, mise à jour, limites connues).
3. Relancer tous les tests (voir `CONTRIBUTING.md`) et `python3 tools/build_ai_files.py` si la consigne a changé.
4. Avant de toucher `main` : étiquette de sauvegarde de la version publiée (`backup-vX.Y.Z`).
5. Fusionner dans `main`.
6. GitHub > Actions > « Publier une version » > Run workflow (branche `main`). Le flux refuse une version déjà publiée ou sans section de journal, relance les tests, construit le zip (`tools/check_zip.py` : moteur seul, aucun pack, aucune fixture, aucun secret), `sqe-version.json`, `SHA256SUMS.txt`, joint les fichiers pour les IA et `AI_GUIDE_SPEC.md`, et crée l'étiquette `vX.Y.Z` avec les notes tirées des journaux.
7. Vérifier la page de version, télécharger le zip et contrôler son contenu.

Mise à jour chez le joueur : quitter le jeu, remplacer le dossier `Interface\AddOns\ShadsunQuestExport` par celui du zip, sans toucher au dossier `WTF`, relancer le jeu.
