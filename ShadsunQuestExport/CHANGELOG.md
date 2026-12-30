# Journal des modifications — Shadsun Quest Export

## 3.0.1 — décembre 2026
- Correction : en entrant dans un donjon ou un raid, le jeu bloquait l'add-on. Cause : le mode donjon s'inscrivait au journal de combat (COMBAT_LOG_EVENT_UNFILTERED), interdit aux add-ons sur le client Forever. Il n'est plus utilisé : les morts de boss sont lues par BOSS_KILL et ENCOUNTER_END (réussite seulement).
- Valeurs secrètes (renvoyées par certaines API en instance ou en combat) : remplacées par « inconnu » dans toutes les lectures de l'add-on, jamais comparées.
- Tests : le client simulé refuse désormais l'inscription au journal de combat, comme le jeu.

## 3.0.0 — décembre 2026
Refonte « progression intelligente ». Le nom, le dossier, les commandes, les SavedVariables, les guides et la progression sont conservés ; le format #SQE-ITINERAIRE v1 reste lu tel quel.

**Communication et interface (2.4)**
- Messages de groupe (bouton « Messages » du cadre, `/shadsun messages`) : recrutement, une fois groupé, message au chef. Vrais liens de quêtes et d'objets fabriqués dans le jeu à partir de `{{quest:ID}}` / `{{item:ID}}` (nom en texte simple et avertissement si le lien est impossible). Texte modifiable, aperçu, copie, insertion dans la zone de saisie du chat (groupe, raid, chef du groupe, canal Recherche de groupe détecté). Le joueur appuie lui-même sur Entrée : aucun envoi automatique. Messages de 255 caractères au plus, sans jamais couper un lien. Messages composés en anglais à partir des quêtes actives du donjon (déjà rendues exclues, facultatives à part) et des objets T0/T0.5 visés, ou fournis par le guide.
- Cadre de suivi structuré : statut, objectifs à puces, quêtes avec leur état réel, PNJ et boss, objets avec icône et compteur réel, avertissements, description multiligne (puces, listes numérotées, alertes). Menu « Actions… » : passer avec un motif, marquer faite, réinitialiser l'étape, remettre la flèche TomTom, aller à une étape, objectifs et résumé du donjon, objectifs d'équipement.
- Personnalisation par personnage : mode compact ou détaillé, taille du texte, opacité, contraste élevé, sections visibles (Options).
- Onglet Itinéraire : recherche d'étape par numéro ou par mot ; statut de chaque étape (faite, faite en avance, passée et motif, condition).

**Assistant de donjon (2.5)**
- Détection du donjon (ou choix manuel), objectifs du guide ou, à défaut, quêtes du journal rangées sous le nom du donjon (Questie non requis).
- Liste vivante : vert fait, jaune en cours, rouge obligatoire manquant, gris facultatif, indisponible ou ignoré. Un boss tué ne compte jamais comme un objet obtenu. Par objectif : Cibler (prépare le bouton sécurisé), Journal, Repère TomTom, Fait (confirmation à la main), Ignorer ; compteurs réels dans l'infobulle.
- Alertes discrètes et désactivables : boss tué mais objet absent, quête prête à rendre, objectifs obligatoires manqués en sortant.
- Résumé du donjon (fait, manqué, équipement obtenu, quêtes à rendre, suites, raisons d'y retourner) : à la demande et automatiquement à la sortie ; le dernier est gardé dans l'export.

**Progression intelligente (3.0)**
- Format #SQE-ITINERAIRE v2 (#SQE-ROUTE v2) : plusieurs quêtes par étape, objectifs et avertissements séparés, objets voulus avec quantités, boss, messages, conditions (`si:`), branches et variantes, étapes facultatives et à vérifier, disponibilité non confirmée, confiance de la source, description multiligne (lignes `>`), directives `@donjon`, `@objectif`, `@equipement`, `@message`.
- Validation automatique : quêtes acceptées, prêtes, rendues, objets obtenus, y compris les étapes faites en avance. Rien n'est validé sans observation : une information indisponible laisse l'étape « à vérifier ». Une étape à disponibilité non confirmée n'est jamais validée seule.
- Objectifs d'équipement (`/shadsun equipement`) : ensembles du guide ou manuels (T0, T0.5, BiS, Vindicte, Protection…), avec lien, icône, emplacement, source, et « porté », « dans les sacs », « à la banque » (date du relevé) ou « manquant ».
- Exports Complet, Rapide et Delta. Le Complet devient la référence ; le Delta ne liste que les changements (quêtes acceptées et rendues, équipement, objets obtenus, étapes), avec le contexte pour l'IA. Nouvelles catégories : État du guide, Donjon, Objectifs d'équipement, Changements (Delta).
- Import vérifié : identifiants, coordonnées, conditions, références de donjon, branches sans condition, champs et directives inconnus. Un import en erreur ne touche pas aux guides enregistrés ; le texte importé n'est jamais exécuté.
- Documentation pour les IA : `docs/AI_GUIDE_SPEC.md` (il suffit de donner ce lien à ChatGPT ou Claude), exemples importables dans `docs/exemples/`, spécification du format, consignes Claude et ChatGPT mises à jour.
- Tests hors jeu : nouvelle suite `run_v3_tests.lua` (client simulé ; à confirmer en jeu).

**Mise à jour depuis 2.x** : quitte le jeu, remplace le dossier `ShadsunQuestExport` par celui du zip (sans toucher au dossier `WTF`), relance le jeu. Guides, progression et réglages sont gardés.

**Limites connues** : tests sur client simulé seulement, à confirmer en jeu (liens de quêtes, insertion dans le chat, détection des donjons et des boss, compteurs d'objets). Un lien de quête n'est possible que si le jeu connaît la quête (souvent : dans le journal). La banque n'est lisible que quand elle est ouverte. Le bouton « Cibler » ne change qu'hors combat (règle du jeu).

## 2.3.2 — décembre 2026
- Banque : le sac de composants (et tout sac porté) n'est plus recopié dans la section Banque. Les sacs de banque sont comptés après le sac de composants. Un ancien relevé qui le contenait est filtré à l'export.

## 2.3.1 — décembre 2026
- Flèche TomTom : elle revient toujours sur l'étape en cours. Les repères « toutes les étapes » sont retirés avant de poser la flèche et ne sont plus pris pour la cible d'un autre add-on ; si TomTom supprime notre repère (arrivée) ou détourne la flèche, l'add-on la rétablit (vérification toutes les 2 secondes) ; Pause puis Reprendre la remettent en place.
- Bouton carte du cadre de suivi : il n'ouvre plus la carte et ne dessine plus rien sur la carte du jeu (incompatible avec les add-ons de carte). Il pose seulement un repère TomTom par étape restante, sur la carte et la minicarte ; second clic : affichage normal. Sans TomTom, un message l'indique.

## 2.3.0 — décembre 2026
- Cadre de suivi : nouveau bouton carte (en haut à droite). Il affiche toutes les étapes restantes : sur la carte du monde, points numérotés reliés par un trait (étape en cours en vert ; une étape dans une autre zone coupe le trait), et repères TomTom sur la carte et la minicarte. La carte s'ouvre sur la zone de l'étape. Second clic : retour à l'affichage normal (une seule flèche).

## 2.2.0 — décembre 2026
- Export : nouvelle catégorie « Banque ». Le contenu de la banque et de ses sacs est relevé à chaque visite chez un banquier (le jeu ne le donne que banque ouverte) et exporté avec la date du relevé, case par case, puis en total par objet. Aussi dans l'export IA v2 (`inventory.bank`).
- Icône de la minicarte : Maj ou Ctrl + clic (gauche ou droit) masque le cadre de suivi sans arrêter ni mettre en pause le guide ; la flèche et le passage automatique continuent. Même geste pour l'afficher.
- Cadre de suivi : description détaillée sous l'étape courte (champ `desc:` des itinéraires, `details` / `detailsKey` des packs et des patchs). Réglage « Afficher la description des étapes » dans Options.
- Consignes pour Claude, ChatGPT et les autres IA : étapes courtes, détails dans `desc:`, prise en compte de la banque.

## 2.1.0 — décembre 2026
- Import : un gros collage (plusieurs centaines de Ko) ne gèle plus le jeu ; le texte est conservé en mémoire et la zone n'en affiche qu'un aperçu. Les en-têtes collés sans retour à la ligne sont acceptés.
- Fin de guide avec objectifs persistants ouverts : l'étape affichée est la dernière applicable au personnage, jamais une étape d'une autre faction ou classe.
- Option « Point non vérifié » (Options > Guides importés) : valider l'étape en arrivant sur un point dont les coordonnées ne sont pas encore vérifiées (par défaut) ou attendre un clic sur « Fait ».

## 2.0.3 — décembre 2026
- Bibliothèque : le texte d'aide du champ de recherche est raccourci (« Titre, zone, quête, PNJ… ») et ne déborde plus sur la liste voisine ; tous les textes d'aide des champs restent désormais dans leur case.

## 2.0.2 — décembre 2026
- Médaillon de la fenêtre principale agrandi (92 px), à la même taille que dans Shadsun Gold Lens et Shadsun Photo Mode.
- Installation et mise à jour possibles depuis l'application Shadsun Gold Lens (page Quest Export), avec les fichiers pour l'IA.

## 2.0.1 — décembre 2026
- Nouveau logo (boussole-émeraude, Aurelia en aventurière) : icône du bouton de minicarte, icône dans la liste des add-ons (écran de sélection du personnage), grand médaillon en haut à gauche de la fenêtre principale, petite icône sur les fenêtres secondaires. Le portrait d'Aurelia est retiré.

## 2.0.0 — décembre 2026
Moteur de guides autonome. Aucun guide n'est inclus : la bibliothèque est vide à l'installation et chacun importe ses propres packs.
- Bibliothèque sans plafond : plus de limite de 30 guides ni de suppression automatique ; dossiers et sous-dossiers, fil d'Ariane, recherche (titre, zone, numéro de quête, PNJ), filtres et tris en listes déroulantes, favoris, récents, archives, liste virtualisée (des milliers de guides sans ralentir), suppression toujours confirmée.
- Migration sans perte des guides existants (identifiants stables, copie de récupération, guide actif et pause conservés).
- Import de packs natifs #SQE-GUIDE-PACK v1 par collage : JSON strict, aperçu complet (auteur, droits, langues, guides, étapes, actions non prises en charge, coordonnées non vérifiées), conflits avec choix explicite (nouvelle version, conserver les deux, annuler), fragments dans n'importe quel ordre, quarantaine, import atomique, analyse découpée pour garder le jeu fluide.
- Moteur d'exécution : étapes à plusieurs actions, objectifs de quête précis, conditions à trois états (vrai, faux, inconnu : jamais supposé), prérequis et dépendances entre guides, objectifs persistants et groupes, étapes facultatives, boucles bornées, transitions vers le guide suivant ; l'arrivée à un point ne valide jamais une quête. Cadre de suivi : actions cochées, compteurs, raison d'un blocage, boutons « Fait » et « Passer… ».
- Langues : packs FR, EN ou bilingues, repli sur la langue source, noms de PNJ selon la langue du client, traductions ajoutées plus tard sans toucher à la progression (#SQE-PACK-TEXTS v1, outil localize_pack.py).
- Export IA v2 (#SQE-EXPORT v2) : rapide, étendu ou complet ciblé, sept types de demande, inconnues explicites, fermeture des prérequis, diagnostic de réalignement. L'export texte v1 reste disponible.
- Patchs d'IA réversibles (#SQE-GUIDE-PATCH v1) : validation locale stricte, aperçu, application après clic, annuler, rétablir, revenir à l'état d'avant, journal ; le guide d'origine n'est jamais modifié.
- Réalignement : écarts constatés avec preuves (zone, foyer, quête manquante, déjà fait, niveau, vol non confirmé…), trois options classées par un score expliqué, trajet de rattrapage par liaisons vérifiées seulement, reprise revalidée, restauration ; stratégie au choix (strict, réalignement, optimisé IA).
- Outils hors jeu (Python) : validation, préparation et fragmentation de packs, conversion d'itinéraires, traductions, registre d'adaptateurs pour fichiers protégés avec profil fictif de test (aucune compatibilité avec un fichier réel revendiquée avant recette). Schémas JSON publiés.
- Options en listes déroulantes ; nouvelle section « Guides (moteur 2.0) ». Diagnostic : état du moteur.
- Correctif trouvé par les tests de charge : l'analyse découpée d'un gros pack ne s'interrompt plus (Lua 5.1).

## 1.7.8 — novembre 2026
- Plusieurs cibles : un bouton « Cibler » par nom, les uns sous les autres sous le cadre de suivi (4 au plus), au lieu d'un seul bouton qui passait d'un nom à l'autre. Chaque bouton cible son propre PNJ ou monstre et pose son propre marqueur (le marqueur choisi, puis les suivants : étoile, cercle, losange, triangle) ; l'icône du marqueur est affichée sur le bouton.
- Raccourcis clavier pour les cibles 2, 3 et 4 (Échap > Options > Raccourcis > Shadsun Quest Export), en plus de la première.

## 1.7.7 — novembre 2026
- Même style que Gold Lens et Photo Mode : onglets plats de même largeur sur toute la fenêtre, onglet actif doré avec texte blanc et repère doré, trait doré sous la barre d'onglets ; les icônes des onglets sont gardées. Boutons « Taille » (-, +, 100 %) en boutons rouges du jeu, aux mêmes dimensions.
- Plusieurs cibles sur une étape (« cible: A, B, C », ou monstres de l'objectif via QuestieDB) : chaque clic sur « Cibler » vise le nom suivant, avec un marqueur différent (le marqueur choisi, puis les suivants : étoile, cercle, losange, triangle…). Le bouton affiche « Cibler (2/3) : nom » et l'icône du marqueur. En combat, il garde son nom ; il passe au suivant après le combat.
- Consigne pour l'IA : citer tous les monstres différents d'une étape dans cible:, du plus important au moins important.

## 1.7.6 — novembre 2026
- Marqueur de cible : le passage par /click (1.7.5) n'avait aucun effet en jeu. La macro du bouton « Cibler » utilise maintenant la commande du jeu /tm : « /tm 0 » puis « /tm n », seulement si une cible a été trouvée. Le marqueur reste posé si on clique deux fois. Toujours aucune action protégée appelée par le code de l'add-on.
- L'infobulle de « Cibler » s'affiche sous le bouton : elle ne cache plus le cadre de suivi.

## 1.7.5 — novembre 2026
- Correction : « Cibler » provoquait le message « ShadsunQuestExport a été bloqué à cause d'une action qui n'est utilisable que par l'IU de Blizzard ». Sur WoW Forever, poser un marqueur (SetRaidTarget) est une action protégée ; l'add-on l'appelait depuis son propre code après le clic. Le marqueur est maintenant posé par le clic du joueur lui-même, comme le ciblage (macro sécurisée : /cleartarget, /targetexact, puis /click d'un bouton de marqueur sécurisé seulement si une cible a été trouvée).
- Avec un marqueur actif, l'ancienne cible est effacée avant de chercher le PNJ : elle n'est jamais marquée par erreur. Avec « Aucun », le bouton cible seulement, comme avant.
- Test ajouté : aucun appel direct à une fonction protégée dans le code de l'add-on.

## 1.7.4 — novembre 2026
- Onglet Export : tous les boutons du bas sur une seule rangée (Actualiser, Demander la suite à l'IA, Consigne pour l'IA, Diagnostic, puis Sélectionner pour copier à droite). « Retour à l'export » prend la place d'« Actualiser » quand une consigne ou un diagnostic est affiché. La zone de texte gagne une ligne.
- La largeur minimale de la fenêtre s'adapte à la longueur réelle des boutons : la rangée ne se coupe jamais.

## 1.7.3 — novembre 2026
- Titre du guide : la consigne pour l'IA rend la ligne titre: obligatoire, sous la forme « Zone - but (niv. min-max) ». Ce titre devient automatiquement le nom proposé dans « Enregistrer comme guide » et dans l'onglet Guides.
- Si l'IA oublie le titre, l'add-on en crée un à partir de la zone principale et des niveaux de l'itinéraire (au lieu de la date).

## 1.7.2 — novembre 2026
- Boutons « Taille » en haut de la fenêtre, comme Gold Lens : « - » et « + » (pas de 10 %, de 60 à 150 %), « 100 % » remet la taille normale, les dimensions d'origine et recentre la fenêtre. Réglage mémorisé pour le compte.
- La fenêtre ne peut plus dépasser l'écran : une taille enregistrée trop grande est ramenée dans l'écran à l'ouverture, et le redimensionnement est borné à l'écran.
- Commande de secours /shadsun reset : fenêtre et cadre de suivi remis à leur taille et à leur place d'origine.
- Onglet Itinéraire : « Enregistrer comme guide » ajoute l'itinéraire collé à l'onglet Guides, sous le nom choisi, sans le démarrer ; le guide en cours reste suivi. À lancer plus tard avec « Reprendre ».

## 1.7.1 — novembre 2026
- Cadre de suivi redimensionnable dans les deux sens : agrandi vers le bas, il affiche davantage d'étapes suivantes (10 au plus) ; il ne descend jamais sous la hauteur de son texte.
- Bouton « Pause » (et /shadsun pause) : la flèche de TomTom revient à ce qu'elle suivait avant (Questie ou ton repère) ; l'itinéraire garde sa position ; « Reprendre » remet la flèche sur l'étape. « Arrêter » rend aussi la flèche à son repère précédent.
- « Cibler » pose un marqueur sur la cible (étoile par défaut, au choix dans Options, ou aucun), seulement si c'est bien le PNJ ou le monstre de l'étape, sans retirer un marqueur déjà posé.

## 1.7.0 — novembre 2026

### Interface
- Une seule fenêtre à onglets : Export, Itinéraire, Guides, Options (redimensionnable, position et taille enregistrées). La consigne, le diagnostic et les textes à copier s'affichent dans l'onglet Export avec « Retour à l'export ».
- Icônes d'action livrées avec l'add-on (dossier Media) : elles s'affichent sur tous les clients, y compris le bateau.

### Guides
- Onglet Guides : bibliothèque de 30 guides par personnage, avec avancement et date ; Reprendre, Voir les étapes, Renommer, Dupliquer, Copier le guide (texte v1), Arrêter le suivi, Supprimer.

### Itinéraire
- Les étapes déjà faites (quête rendue, déjà acceptée ou objectifs terminés) sont sautées au démarrage et en cours de route (option).
- Cadre de suivi : aperçu des étapes suivantes (0 à 3).
- « Demander la suite à l'IA » : consigne + export + état de l'itinéraire, sélectionnés et prêts à copier.
- « Modifier » : la ligne de l'étape au format v1, modifiable puis relue ; « Ajouter ici » : étape « aller » à ta position.
- Son discret et message à chaque étape (option).
- Masquer le cadre de suivi en combat ou en donjon (options).
- Toutes les étapes du guide sur la carte du monde, sans flèche (option, TomTom).

### Ciblage
- Bouton « Cibler » sous le cadre de suivi et raccourci clavier : bouton sécurisé que tu cliques (macro /targetexact). Noms : nouveau champ `cible:` du format, sinon QuestieDB (donneur, destinataire, créatures de l'objectif). Mis à jour hors combat seulement (règle du jeu).

## 1.6.0 — novembre 2026

### Corrections (retours en jeu)
- Itinéraire collé : WoW double le caractère « | » dans une zone de saisie (« || ») ; les lignes étaient mal découpées (action vide, zone = action, un avertissement par étape). Le texte est maintenant rétabli avant la lecture.
- Symboles que la police du jeu n'affiche pas (→, ≈, ≥, ✓, emoji…) remplacés (», ~, >=, [x]) ou retirés ; plus de carrés.

### Flèche et navigation
- La flèche TomTom suit l'itinéraire en priorité : si Questie ou un autre add-on la redirige, elle revient sur l'étape actuelle (option dans Options).
- Vol sans coordonnées : la flèche pointe le maître de vol amical le plus proche (QuestieDB) et se met à jour au changement de zone.
- Vol, bateau, pierre de foyer : passage automatique en arrivant dans la zone de destination.
- Le cadre de suivi explique quoi faire quand l'étape n'a pas de point précis.

### Interface (style Shadsun Gold Lens)
- Fenêtres sombres à bord doré, portrait d'Aurelia, titre et filets dorés, boutons plats avec icônes.
- Fenêtre Itinéraire et fenêtre d'export redimensionnables (poignée en bas à droite, taille enregistrée).
- Étapes affichées en entier, sur plusieurs lignes, avec l'icône de l'action ; bouton « Aller à l'étape ».
- Cadre de suivi : icône, barre de progression, texte complet (la hauteur suit le texte), largeur réglable.
- Collage : toute la zone est cliquable, bouton « Coller » qui la prépare, analyse automatique dès que l'itinéraire est collé (un add-on ne peut pas lire le presse-papiers : il faut toujours appuyer sur Ctrl+V).
- Menu de la minicarte avec icônes.

### Consigne pour l'IA
- Vol, bateau et foyer : zone de destination, sans coordonnées ; pas de flèches ni d'emoji.

## 1.5.0 — novembre 2026

### Itinéraire (nouveau)
- Fenêtre Itinéraire : coller la réponse d'une IA (bloc `#SQE-ITINERAIRE v1` … `#FIN`, ou `#SQE-ROUTE v1` … `#END` en anglais), analyser, vérifier chaque étape (erreurs, avertissements, détail au survol), réordonner, supprimer, démarrer.
- Repli pour les simples listes de commandes `/way`.
- Suivi d'une seule étape à la fois : repère TomTom (la flèche vise l'étape actuelle, pas le point le plus proche) ou repère natif de la carte.
- Passage automatique à l'étape suivante : à l'arrivée (10, 15, 25 ou 40 m) ou selon la quête liée (acceptée, objectifs terminés, rendue).
- Cadre de suivi à l'écran, déplaçable : étape, zone, coordonnées, distance, source « à vérifier ».
- Raccourcis clavier : étape suivante, étape précédente, fenêtre Itinéraire.
- Jusqu'à 10 itinéraires enregistrés par personnage, repris après `/reload`.
- Nouvelle catégorie d'export « Itinéraire en cours », au format v1 avec l'état de chaque étape.
- Bouton et commande « Consigne pour l'IA » : texte à coller avant une question (ChatGPT, Claude…).

### QuestieDB
- Si QuestieDB est installé : niveau de chaque quête active, destinataire et objectifs avec carte et coordonnées Forever.
- Une étape d'itinéraire sans coordonnées qui cite une quête est complétée par QuestieDB ; un écart important avec QuestieDB est signalé.

### Langues
- Interface et export en français et en anglais : détection automatique (client français → français, sinon anglais), choix manuel dans Options ou `/shadsun lang fr|en|auto`, bouton « Appliquer (recharger) ».
- Noms de zones reconnus dans les deux langues (le numéro de carte reste la clé).
- En fin d'export, référentiel des cartes citées : numéro → nom français / anglais.

### Corrections (export réel)
- Trousseau : le conteneur -1 de Forever (« Trousseau de clés ») est de nouveau exporté ; la banque reste exclue.
- Objectifs : les codes de grammaire `|4singulier:pluriel;` sont résolus.
- Royaume vide : repli sur `GetNormalizedRealmName`.
- Pourcentages arrondis à 2 décimales.
- Dégâts de l'arme lus malgré les espaces insécables de l'infobulle.

### Divers
- En-tête de contexte pour l'IA (Forever ≠ Classic / Retail, coordonnées, numéros de carte).
- Fenêtre Options (langue, repère, passage automatique, cadre de suivi).
- Diagnostic : langue, QuestieDB, TomTom, repère actuel, itinéraire actif.

## 1.4.0 — novembre 2026

### Corrections
- Sacs portés : la banque (conteneur -1) n'apparaît plus dans l'inventaire porté ; le trousseau est reconnu (-2).
- Démarrage : repli sur `GetAddOnMetadata` si `C_AddOns` est absent (la commande et la minicarte ne peuvent plus disparaître).
- Métiers : tous les métiers appris sont relevés (alchimie, couture, dépeçage…), plus seulement cuisine, pêche, minage, herboristerie et secourisme.
- Points de vol : un relevé corrompu ne fait plus échouer la section.
- `/shadsun RÉSUMÉ` (majuscules accentuées) est reconnu.

### Ajouts
- `/shadsun diag` et bouton Diagnostic : version du client, langue, API présentes ou absentes, erreurs interceptées, durée du dernier export.
- Replis sur les API classiques : talents par onglets, recettes de cuisine (`GetTradeSkill*`), réputations (`GetFactionInfo`), liste des add-ons.
- Raccourcis : libellé localisé de la commande en plus du nom interne.
- SavedVariables : schéma 2, validation et réparation au chargement.

### Interface
- Fenêtre déplaçable, position enregistrée par personnage.
- Boutons dont la largeur suit le texte : aucun libellé ne dépasse.
- Libellés des catégories cliquables, tronqués proprement, avec une infobulle qui décrit le contenu.
- Ligne d'état : catégories, lignes, caractères et estimation du nombre de jetons.
- Minicarte : clic gauche ouvre ou ferme la fenêtre, clic droit ouvre le menu (largeur ajustée).

### Performances
- Sections mises en cache 20 s : cocher une case ne recalcule que la nouvelle section ; Actualiser recalcule tout.
- Relevé de cuisine regroupé (une fois par demi-seconde au plus).

## 1.3.3
- Version auditée.
