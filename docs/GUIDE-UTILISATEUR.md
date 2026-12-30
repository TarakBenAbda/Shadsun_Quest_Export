# Guide d'utilisation — Shadsun Quest Export 2.0

Created by Tarak Ben Abda – décembre 2026 · [English](USER-GUIDE.md)

La version 2.0 ajoute un **moteur de guides** à l'add-on. Il ne contient aucun guide : ta bibliothèque est vide à l'installation, et tu importes toi-même les packs que tu es autorisé à utiliser. Tout ce qui existait (export, itinéraires `#SQE-ITINERAIRE v1`, guides enregistrés, ciblage, TomTom) fonctionne comme avant.

## Installation et mise à jour

1. Quitte WoW. Remplace le dossier `ShadsunQuestExport` dans `World of Warcraft\_forever_\Interface\AddOns\`.
2. Garde le dossier `WTF` : tes guides, ta progression et tes réglages y sont.
3. Relance le jeu. Tes anciens guides sont repris automatiquement (aucune limite de nombre, aucun guide supprimé). Une copie de récupération de l'ancien format est conservée.

Retour à 1.7.8 (si nécessaire) :

1. Quitte WoW et copie le dossier `WTF` (ou au moins `WTF\Account\<compte>\SavedVariables\ShadsunQuestExport.lua`).
2. Remets l'ancien dossier `ShadsunQuestExport` 1.7.8.
3. Tes guides personnels restent lisibles, même au-delà de 30. **Attention** : 1.7.8 ne garde que 30 guides dès que tu en enregistres un nouveau ; ne crée pas de guide avec 1.7.8 si tu en as plus de 30.
4. 1.7.8 ne connaît pas la bibliothèque des packs : elle ne la réécrit pas. Garde tes fichiers de packs pour les réimporter, ou remets la copie du dossier `WTF` en revenant à 2.0. La progression des packs, stockée avec le personnage, est conservée.

## Onglet Guides

Six sous-onglets :

| Sous-onglet | Usage |
|---|---|
| **Bibliothèque** | tous tes guides : personnels, partagés sur le compte, guides de packs |
| **Aperçu** | toutes les étapes d'un guide de pack, leur état, le point de reprise |
| **Importer** | coller un pack, des fragments, une traduction, un patch ou un itinéraire |
| **Export IA** | préparer une demande pour ton IA (export v2) |
| **Patchs** | coller la réponse de l'IA, vérifier, appliquer, annuler |
| **Réalignement** | diagnostic quand tu t'écartes du guide, et options de reprise |

### Bibliothèque

- **Dossiers** : « Nouveau dossier », fil d'Ariane, « Dossier parent », « Déplacer vers… ». Supprimer un dossier fait remonter son contenu d'un niveau.
- **Recherche** : titre, zone, numéro de quête ou nom de PNJ, sans tenir compte des accents ni des majuscules.
- **Listes déroulantes** : vue (dossiers, tout, favoris, récents, archivés), type, état, faction, langue, tri ; cases « Adaptés à mon niveau » et « Guides internes ».
- **Actions** : Reprendre, Voir les étapes, Renommer, Favori, Archiver, Dupliquer, Copier le guide, Partager sur le compte, Arrêter le suivi, Supprimer (toujours avec confirmation).
- Un guide de pack est en **lecture seule** ; « Dupliquer » crée une **adaptation personnelle** modifiable, l'original reste intact.
- La liste affiche un nombre fixe de lignes, même avec des milliers de guides.

### Importer un pack

1. Prépare le fichier hors jeu : `python3 tools/prepare_pack.py mon_pack.sqe.json --out sortie` (un add-on ne peut pas lire un fichier du disque). L'outil écrit le texte à coller et, pour un gros pack, des fragments.
2. En jeu : Guides > Importer > Coller, puis Ctrl+V, puis « Analyser ». Les fragments se collent dans n'importe quel ordre ; tant qu'il en manque, rien n'est importé.
3. Lis l'aperçu : nom, auteur, droits, langues, nombre de guides et d'étapes, actions non prises en charge, coordonnées non vérifiées, conflits. **Des données valides ne sont pas un parcours vérifié en jeu.**
4. Choisis le dossier (et, en cas de conflit : nouvelle version, conserver les deux ou annuler), puis « Valider l'import ».
5. Un pack invalide n'est jamais importé ; ses données lisibles peuvent être mises en quarantaine.

Une traduction (`#SQE-PACK-TEXTS v1`) se colle au même endroit : elle s'ajoute au pack sans changer les étapes ni ta progression.

### Suivre un guide de pack

- Bibliothèque > Reprendre, ou Aperçu > « Suivre ce guide ». Un seul guide est suivi à la fois.
- Le **cadre de suivi** montre l'étape, ses actions (`[x]` / `[ ]`), les compteurs d'objectifs, la raison d'un blocage (« Pourquoi bloquée : ») et les objectifs en parallèle.
- L'add-on avance seul quand il **observe** la fin : quête acceptée, objectif rempli, quête rendue, objet en sac, zone atteinte. Arriver sur un point ne valide pas une quête.
- **Fait** : pour ce que le jeu ne peut pas observer. Si l'étape est observable mais pas encore faite, un second clic confirme.
- **Passer…** (liste déroulante) : déjà faite autrement, pas le temps, indisponible dans le jeu, autre raison. Une étape passée n'est pas « faite » : ce qui en dépend reste bloqué.
- « à vérifier » : une donnée manque (journal illisible, effet inconnu…). L'add-on ne suppose jamais.
- Aperçu > « Reprendre à cette étape » choisit un point de reprise sans rien marquer ; « Annuler l'état » retire « fait » ou « passée ».
- Nouvelle révision d'un pack : Aperçu > « Reprendre une progression… » reprend les étapes aux mêmes identifiants.

### Export IA

1. Guides > Export IA (ou `/shadsun ia`).
2. Choisis la **demande** (Où en suis-je ?, Me réaligner sur mon guide, Optimiser la suite, Ajouter métiers, recettes, vols ou équipement, Choisir un guide mieux adapté, Expliquer les étapes, Créer un guide) et le **niveau** (Rapide, Étendu, Complet ciblé). Écris ta question si tu veux.
3. « Générer l'export » : la consigne et l'export sont sélectionnés, Ctrl+C, colle dans ton IA.

L'add-on n'envoie rien : c'est toi qui copies. L'export indique ce qui est inconnu au lieu de l'inventer. La fenêtre du niveau Rapide (20 étapes passées, 60 à venir par défaut) se règle dans Options ; les prérequis hors fenêtre sont toujours inclus. L'export texte v1 reste dans l'onglet Export (« Demander la suite à l'IA »).

### Patchs

1. Copie toute la réponse de l'IA. Guides > Patchs > Coller, Ctrl+V, « Analyser ». L'explication autour du bloc `#SQE-GUIDE-PATCH v1` est ignorée.
2. Lis la validation et l'aperçu (`+` ajout, `~` remplacement, `-` étape passée, `>` déplacement, `?` condition, `@` reprise).
3. « Appliquer le patch ». Si ta situation a changé depuis l'export, un second clic est demandé.
4. « Annuler le dernier patch » (la progression est gardée), « Rétablir », « Revenir à l'état d'avant » (progression d'avant le patch restaurée).

Le guide d'origine n'est jamais modifié. Un patch invalide est refusé en entier : référence obsolète, étape dont une autre dépend, faction incohérente, coordonnées invalides, tentative de code…

### Réalignement

Guides > Réalignement (ou `/shadsun realigner`) : « Analyser ma situation » affiche

- les **écarts constatés** et leur preuve : pas dans la zone de l'étape, foyer lié ailleurs, quête nécessaire absente, déjà fait, niveau décalé, point de vol non confirmé, objet manquant, bloqué par un prérequis ;
- ce qui est **inconnu** (non supposé) ;
- jusqu'à **trois options** avec le détail du score (trajet, objectifs laissés de côté, retour en arrière, niveau, incertitude) et les étapes écartées (prérequis obligatoire non fait).

Pour chaque option : « Reprendre ici », « Trajet de rattrapage » (étapes temporaires, uniquement par des liaisons vérifiées ou ta pierre de foyer ; sinon une étape à confirmer, sans trajet inventé) ou « Activer ce guide » (guide suivant). « Restaurer » revient à la situation d'avant. « Préparer la demande pour l'IA » ouvre l'export « Me réaligner » avec ce diagnostic.

Stratégie (Options > Guides) : **Suivre strictement** (aucune proposition), **Proposer un réalignement** (message quand tu changes de zone loin de l'étape), **Optimisé IA** (le message propose aussi l'export IA).

## Cadre de suivi, description, banque (2.2.0)

- **Toutes les étapes sur la carte** (2.3.0) : bouton carte en haut à droite du cadre de suivi. Un repère TomTom (sans flèche) pour chaque étape restante, sur la carte et la minicarte ; la flèche reste sur l’étape en cours. Rien n’est dessiné sur la carte du jeu : cela marche avec un add-on de carte, partout où TomTom affiche ses repères. TomTom requis. Second clic : retour à l’affichage normal.
- **Masquer le cadre sans arrêter le guide** : Maj ou Ctrl + clic (gauche ou droit) sur l'icône de la minicarte. La flèche et le passage automatique continuent. Même geste pour le réafficher.
- **Description des étapes** : l'étape reste courte ; quand l'itinéraire (`desc:`) ou le guide (`details`) fournit une description, elle s'affiche en dessous. Réglage : Options > « Afficher la description des étapes ».
- **Banque** : le jeu ne donne son contenu que banque ouverte. Ouvre-la une fois chez un banquier ; ensuite, coche « Banque » dans l'export. La date du relevé est indiquée.

## Version 3.0

- **Cadre de suivi structuré** : statut de l'étape, objectifs, quêtes avec leur état réel, PNJ et boss, objets (icône et compteur réel), avertissements, description sur plusieurs lignes. Menu **Actions…** : passer avec un motif, marquer faite, réinitialiser l'étape, remettre la flèche TomTom, aller à une étape, objectifs et résumé du donjon, objectifs d'équipement. Réglages par personnage dans **Options > Affichage du cadre** (compact ou détaillé, taille du texte, opacité, contraste, sections).
- **Messages de groupe** (bouton « Messages » ou `/shadsun messages`) : trois messages (recrutement, une fois groupé, au chef). Les quêtes deviennent de vrais liens fabriqués dans le jeu. Modifie le texte, choisis le canal, puis « Insérer dans le chat » : relis et appuie sur Entrée. Rien n'est envoyé tout seul.
- **Donjon** (`/shadsun donjon`) : détection du donjon ou choix manuel, objectifs du guide ou du journal, couleurs (vert fait, jaune en cours, rouge obligatoire manquant, gris facultatif). Boutons Cibler, Journal, Repère, Fait, Ignorer. Un boss tué ne vaut jamais un objet obtenu. Résumé (`/shadsun bilan`) à la demande et à la sortie. Réglages dans **Options > Donjons**.
- **Objectifs d'équipement** (`/shadsun equipement`) : ensembles du guide ou ajoutés à la main (ID ou lien), avec l'état porté, sacs, banque (date du relevé) ou manquant.
- **Exports** : Complet (devient la référence), Rapide, Delta (`/shadsun delta`, seulement les changements depuis le dernier Complet).
- **Itinéraires v2** : voir [format](FORMAT-ITINERAIRE-v2.md) et [exemples](exemples). L'onglet Itinéraire cherche une étape par numéro ou par mot. Le plus simple pour ton IA : lui donner le lien de la [spécification](AI_GUIDE_SPEC.md).

## Commandes

`/shadsun guides` · `bibliotheque` · `importer` · `fait` (`fait confirmer`) · `passer [motif]` · `realigner` · `ia` · `patch` · `suivant` · `precedent` · `pause` · `stop` · `diag` · `lang fr|en|auto`.

## Ce qui reste à vérifier en jeu

Les tests tournent sur un client simulé, pas dans WoW Forever. Voir la liste dans le [rapport de validation](RAPPORT-VALIDATION-2.0.md).
