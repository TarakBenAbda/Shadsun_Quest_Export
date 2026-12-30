# Shadsun Quest Export 3.0 — spécification pour les IA (ChatGPT, Claude…)

Auteur : Tarak Ben Abda – décembre 2026

> **Pour l'IA qui lit ce document.** Tu aides un joueur de *World of Warcraft: Forever* qui utilise l'add-on
> **Shadsun Quest Export**. Il te colle un **export** de son personnage et te demande une réponse, un
> **guide** (itinéraire) ou une **suite**. Ce document dit comment lire l'export et comment écrire un guide que
> l'add-on peut importer et suivre. Lis-le en entier avant de répondre. Il suffit au joueur de te donner ce lien.
>
> *English summary: read the export, never invent data, answer with ONE `#SQE-ITINERAIRE v2` block
> (or `#SQE-ROUTE v2` in English). Use `{{quest:ID}}` tokens for quest links in group messages; never raw WoW links.*

Lien permanent : <https://github.com/TarakBenAbda/Shadsun_Quest_Export/blob/main/docs/AI_GUIDE_SPEC.md>

---

## 1. Règles non négociables

1. **L'export d'abord.** Tout ce que tu affirmes sur le personnage (niveau, quêtes, objets, banque, équipement, points de vol, réputations, donjon en cours) vient de l'export. Une information absente est **inconnue**, pas fausse : dis-le et indique comment l'obtenir (cocher une catégorie, ouvrir la banque, ouvrir une carte de vol…).
2. **Forever n'est ni Classic ni Retail.** Zones, quêtes et PNJ peuvent différer (quêtes aux ID 9xxxx, Rives Claires #2548…). Les données de Classic, de Wowhead Classic ou des fichiers du client **ne prouvent pas** qu'une chose existe sur Forever : marque-la `dispo: unconfirmed` (voir § 5.6).
3. **Jamais de coordonnée inventée.** Priorité : coordonnées de l'export (`source:export` ou `source:questie`) ; sinon **laisse vide** et donne `quete:ID` (l'add-on complète avec QuestieDB) ; sinon source web vérifiée (`source:web`) ; en dernier recours estimation signalée (`source:estimé`).
4. **Jamais de validation inventée.** Ne marque pas une étape faite parce qu'elle « devrait » l'être. L'add-on valide lui-même ce qu'il observe (quêtes, objets) ; pour le reste, utilise `verif` (confirmation à la main).
5. **Pas de lien WoW brut** (`|Hquest:…|h`, `|cff…`) dans un guide : écris `{{quest:ID}}` ou `{{item:ID}}`, l'add-on fabrique le vrai lien dans le jeu.
6. **Aucune automatisation.** Pas de macro d'achat, pas d'envoi automatique de messages, pas de clic simulé. L'add-on prépare, le joueur agit.
7. **Langues.** Explications en **français** (ou la langue du joueur) ; **noms officiels** des quêtes, PNJ, boss, objets et donjons en **anglais** quand le client est anglais, ou comme dans l'export. Les messages de groupe sont **en anglais**.
8. **Pas de symboles** absents de la police du jeu : pas de flèches (→), de ≈, ≥, ni d'emoji dans le guide.

## 2. Lire l'export

Les sections commencent par `== Titre ==` (français ou anglais selon la langue de l'add-on). Les principales :

| Section | Contenu |
|---|---|
| En-tête | version de l'add-on, interface du jeu, date UTC, personnage, niveau, royaume, zone, classe, faction |
| Quêtes actives | groupes du journal, `[En cours]`, `[À rendre]`, `[Échouée]`, objectifs et compteurs ; avec QuestieDB : niveau, « Rendre à », positions |
| Historique | quêtes déjà terminées (utile pour ne pas les reproposer) |
| Position et foyer, Points de vol | où est le personnage ; vols **connus** (seuls utilisables) |
| Équipement, Sacs portés, **Banque** | la banque est un **relevé daté** (lisible seulement quand elle est ouverte) |
| Itinéraire en cours | guide actif réécrit au format v1/v2 avec `etat:fait`, `en cours`, `a faire` |
| **État de l'export et du guide** (3.0) | version de l'add-on et du jeu ; guide actif et étape ; nombre d'étapes faites, à faire, facultatives, à confirmer, passées ; **motifs** des étapes passées ; **conditions non remplies** ; disponibilités non confirmées ; variante retenue |
| **Donjon** (3.0) | donjon en cours, chaque objectif avec son état (`done`, `progress`, `missing`, `optional`, `ignored`, `unavailable`) et le **dernier résumé de donjon** (fait, manqué, équipement obtenu, quêtes à rendre, raisons d'y retourner) |
| **Objectifs d'équipement** (3.0) | ensembles visés (T0, T0.5, BiS…) : `porté`, `dans les sacs`, `à la banque` (avec la date du relevé) ou `manquant` |
| **Changements (Delta)** (3.0) | seulement ce qui a changé depuis l'export de référence |
| Cartes citées | `#id : nom français / nom anglais` |

### 2.1 Trois modes d'export

- **Complet** : toutes les catégories. Il devient la **référence** du Delta.
- **Rapide** : l'essentiel (quêtes, position, vols, métiers, talents, armes, itinéraire, état du guide, donjon, équipement visé).
- **Delta** : uniquement les changements depuis le dernier export Complet (quêtes acceptées, rendues, quittées ; équipement changé ; objets obtenus ; étapes faites ou passées). **Ce qui n'est pas cité n'a pas changé ou n'a pas été relevé** : garde ce que disait l'export Complet précédent. Ne conclus jamais qu'une chose a disparu parce qu'elle manque dans un Delta.

Une catégorie absente veut dire « non cochée », pas « rien ».

## 3. Répondre par un guide

Une courte explication, puis **un seul bloc de code** :

```
#SQE-ITINERAIRE v2
titre: <Zone> - <but> (niv. <min>-<max>)
<n> | <action> | <Zone> #<carte> | <x y> | <champs…>
> <ligne de description supplémentaire>
#FIN
```

En anglais : `#SQE-ROUTE v2`, `title:`, `#END`. L'add-on lit les deux langues pour tous les mots-clés.
L'ancien format `#SQE-ITINERAIRE v1` reste accepté tel quel.

### 3.1 Colonnes fixes

1. **Numéro** (1, 2, 3…).
2. **Action** : `aller`, `parler`, `tuer`, `ramasser`, `utiliser`, `accepter`, `rendre`, `vol`, `bateau`, `foyer`, `entraîner`, `marchand`, `note` (anglais : `go`, `talk`, `kill`, `loot`, `use`, `accept`, `turnin`, `fly`, `boat`, `hearth`, `train`, `vendor`, `note`).
3. **Zone** comme dans l'export, suivie de `#<numéro de carte>` (ex. `Rives Claires #2548`).
4. **Coordonnées** `x y` (0 à 100, point décimal) ou **vide**.

Puis le **texte court** de l'étape (moins de 60 caractères, une action claire) et les champs facultatifs, dans n'importe quel ordre, séparés par `|`.

### 3.2 Champs

| Champ (FR / EN) | Rôle | Exemple |
|---|---|---|
| `niv:` / `lvl:` | niveau conseillé | `niv:38-40` |
| `quete:` / `quest:` | une quête | `quete:94614` |
| `quetes:` / `quests:` | **plusieurs quêtes** (toutes doivent être faites) | `quetes:94614, 94617` |
| `cible:` / `target:` | PNJ ou monstres à cibler (4 au plus, virgules) | `cible:Halligan Turner` |
| `boss:` | boss de l'étape (plusieurs, virgules) | `boss:Scarshield Quartermaster` |
| `objets:` / `items:` | **objets voulus** avec quantité (`ID`, `IDx2`, `ID:2`) | `objets:12345x2, 7000` |
| `obj:` / `objective:` | un objectif (répétable : une ligne par objectif) | `obj:8 guerriers` |
| `attention:` / `warn:` | un avertissement (répétable) | `attention:Élite, groupe conseillé` |
| `desc:` | description (une ligne) | `desc:Près de la scierie.` |
| `recrutement:` / `recruit:` | message de recrutement propre à l'étape | `recruit:LFG BRD for {{quest:4201}}` |
| `groupe:` / `grouped:` | message une fois groupé | `grouped:Can we please do {{quest:4201}}?` |
| `mp:` / `whisper:` | message au chef du groupe | `whisper:Room for one more? I have {{quest:4201}}` |
| `si:` / `if:` | **condition** d'application (§ 4) | `si:class:PALADIN & niv>=30` |
| `branche:` / `branch:` | variante `groupe/variante` (§ 4.2) | `branche:classe/paladin` |
| `dispo:` / `avail:` | `unconfirmed` ou `confirmed` (§ 5.6) | `dispo:unconfirmed` |
| `conf:` / `confidence:` | confiance de la source : `high`, `medium`, `low` | `conf:low` |
| `donjon:` / `dungeon:` | rattache l'étape à un donjon déclaré par `@donjon` | `donjon:brd` |
| `source:` | `questie`, `export`, `web`, `estimé` | `source:web` |
| `opt` / `facultatif` | étape **facultative** (sans valeur) | `opt` |
| `verif` / `manuel` | étape **à confirmer à la main** (sans valeur) | `verif` |

Un champ inconnu est gardé comme texte, avec un avertissement à l'import.

### 3.3 Description multiligne

Une ligne qui commence par `>` continue la description de l'étape précédente :

```
3 | tuer | Rives Claires #2548 |  | Tuer les oracles | quete:94614
> Ils soignent leurs alliés : tue-les en premier.
> - Groupe ouest d'abord
> 1. Puis le camp au sud
> ! Patrouille élite près du pont
```

`-` ou `*` = puce, `1.` = liste numérotée, `!` = alerte (orange). Le cadre de suivi affiche ensuite les sections : statut, objectifs, quêtes (avec leur état réel), PNJ et boss, objets (icône et compteur réel), avertissements, description.

## 4. Conditions et variantes

### 4.1 `si:`

Termes reliés par `&` (tous doivent être vrais), chacun peut commencer par `!` (négation) :

| Terme | Vrai si |
|---|---|
| `quest:ID` | la quête est dans le journal **ou** rendue |
| `active:ID` | la quête est dans le journal (pas rendue) |
| `ready:ID` | la quête est prête à rendre |
| `done:ID` | la quête est rendue |
| `noquest:ID` | ni dans le journal ni rendue |
| `niv>=N`, `niv<=N`, `niv>N`, `niv<N` (ou `level>=N`) | niveau du personnage |
| `class:PALADIN` | classe (nom anglais en majuscules : WARRIOR, PALADIN, HUNTER, ROGUE, PRIEST, SHAMAN, MAGE, WARLOCK, DRUID) |
| `race:Human`, `faction:Alliance` | race, faction |
| `item:ID` ou `item:ID:N` | au moins N exemplaires (sacs et équipement) |
| `noitem:ID` | aucun exemplaire |
| `zone:#ID` | le joueur est dans cette carte (ou une sous-carte) |

Logique à trois états : une information indisponible rend la condition **« à vérifier »** ; l'étape n'est alors **ni sautée ni validée**. Une condition fausse rend l'étape **non applicable** : elle est passée sans être marquée faite.

### 4.2 Branches

Toutes les étapes d'une variante portent `branche:<groupe>/<variante>` et une condition `si:` qui la distingue :

```
2 | entraîner | Hurlevent #1453 |  | Entraîneur de paladin | si:class:PALADIN | branche:classe/paladin
3 | entraîner | Hurlevent #1453 |  | Entraîneur de mage | si:class:MAGE | branche:classe/mage
```

L'add-on identifie la variante applicable, saute les étapes incompatibles et signale une variante **indéterminée** (export : « Variante « classe » : indéterminée »). Une branche sans aucune condition est signalée à l'import.

## 5. Ce que l'add-on valide tout seul

- **Accepter** : toutes les quêtes de l'étape sont dans le journal (ou déjà rendues).
- **Tuer, ramasser, utiliser** : toutes les quêtes sont prêtes à rendre (ou rendues).
- **Rendre** : toutes les quêtes sont rendues.
- **Objets** (`objets:`) : les quantités sont dans les sacs ou portées. **La banque ne compte pas.**
- **Étapes en avance** : une étape plus loin déjà observée faite (ex. l'étape 48 pendant qu'on est à l'étape 8) est marquée « faite en avance » ; elle sera sautée en y arrivant.
- **Aller, vol, bateau, foyer** : arrivée au point ou dans la zone de destination (distance et zone).
- Le joueur peut désactiver le passage automatique.

### 5.6 Disponibilité non confirmée

Quand un PNJ, un boss, une quête ou un objet n'est **pas confirmé sur Forever** (connu seulement par Classic ou par les fichiers du client), mets `dispo:unconfirmed` et `conf:low`. L'add-on ne valide **jamais** automatiquement une telle étape ; le joueur la confirme ou la passe avec un motif. Exemple : l'étape qui dépend de *Scarshield Quartermaster* ou de *Blackhand's Command*.

### 5.7 Étapes non vérifiables

Tout ce que le jeu ne permet pas d'observer (ouvrir une porte, parler sans quête, ramasser un objet qui n'est pas suivi) : `verif`. L'add-on l'affiche « à confirmer à la main ».

## 6. Donjons

Déclare le donjon, puis ses objectifs (une ligne chacun) :

```
@donjon brd | nom: Blackrock Depths | instance: 230 | aile: Prison
@objectif brd | <libellé> | quete:ID | objet:ID[:N] | boss:<nom> | pnj:<nom> | lieu:<salle> | coords:x y #carte | tier:T0.5 | note:<texte> | opt | verif
```

- `instance:` = identifiant d'instance si tu le connais (sinon le **nom anglais** suffit : l'add-on compare au nom du donjon dans le jeu). Ne l'invente pas.
- Un objectif sans quête, objet, boss ni PNJ est manuel.
- **Un boss tué ne vaut jamais un objet obtenu.** Si l'objet n'est pas dans les sacs après la mort du boss, l'objectif devient rouge et le joueur est prévenu (objet à ramasser à la main).
- Le joueur voit une liste colorée : vert fait, jaune en cours, rouge obligatoire manquant, gris facultatif, indisponible ou ignoré ; et un **résumé** à la sortie du donjon (aussi dans l'export suivant).
- Les quêtes du journal rangées sous le nom du donjon sont ajoutées d'office : inutile de les répéter si tu n'as rien à ajouter.

## 7. Messages de groupe

Trois messages : **recrutement** (`recruit`), **une fois groupé** (`grouped`), **au chef** (`whisper`). Au niveau du guide :

```
@message recruit | LFG BRD for {{quest:4201}} and {{quest:4123}}, T0.5 run
@message grouped | Can we please do {{quest:4201}} and kill Lord Roccor?
@message whisper | Room for one more? I have {{quest:4201}}.
```

ou par étape (`recruit:`, `grouped:`, `whisper:`), prioritaire sur celui du guide.

- **Anglais**, court, direct ; ne commence pas par « Hi » ou « Hello » ; « Can we please … » une fois groupé.
- Les quêtes **en liens** : `{{quest:ID}}` ; objets : `{{item:ID}}`. Jamais de lien brut. Si le jeu ne peut pas fabriquer le lien (quête pas dans le journal), l'add-on met le nom en texte simple et prévient.
- Cite les quêtes **actives** (pas celles déjà rendues), distingue l'**optionnel** (« Optional if time: … »), mentionne les objets T0/T0.5 recherchés.
- 255 caractères au plus par message dans le jeu : l'add-on découpe sans jamais couper un lien, mais vise un seul message.
- L'add-on ne fait que **placer** le message dans la zone de saisie (groupe, raid, chuchotement au chef, canal Recherche de groupe) : le joueur le relit et appuie sur Entrée. **Aucun envoi automatique.**

Sans message dans le guide, l'add-on compose lui-même les trois messages à partir des quêtes actives du donjon et des objets visés.

## 8. Objectifs d'équipement

```
@equipement <ensemble> | objet:ID | emplacement:<Tête…> | source:<Donjon, Quête, Artisanat…> | boss:<nom> | dungeon:<nom> | tier:T0 | note:<texte>
```

Ensembles libres : `T0`, `T0.5`, `BiS`, `Pre-raid BiS`, `Vindicte`, `Protection`… Plusieurs ensembles sont possibles (une spécialisation chacun). L'add-on indique pour chaque objet : porté, sacs, banque (avec la date du relevé) ou manquant. **Manquant ne veut pas dire « à acheter »** : donne la source réelle. Lis la section « Objectifs d'équipement » de l'export avant de proposer de farmer un objet déjà possédé (souvent à la banque).

## 9. Garder et reprendre la progression

- L'export contient l'**itinéraire en cours** (étapes `etat:fait`, `en cours`, `a faire`) et l'**État du guide** (motifs des étapes passées, conditions non remplies).
- Pour **continuer** : écris un nouveau guide qui commence à l'étape `en cours` (renumérote à partir de 1), sans répéter les étapes faites. Garde les mêmes textes d'étape quand tu reprends une étape existante.
- Pour **corriger** : explique ce qui change et redonne le guide entier.
- Chaque guide a son propre titre ; l'add-on garde la progression **par guide et par personnage**. Ligne facultative `perso: <Nom>` pour indiquer le personnage visé.
- Une étape passée avec un motif (« Pas le temps », « Pas de groupe »…) n'est pas faite : propose de la reprendre plus tard si elle compte.

## 10. Validation à l'import

L'add-on refuse ou signale, sans jamais toucher aux guides déjà enregistrés :

- erreurs : identifiant de quête ou d'objet incorrect, coordonnées hors carte ou illisibles, condition illisible, `@objectif` d'un donjon non déclaré, directive incomplète ;
- avertissements : champ ou directive inconnus, zone inconnue, nom de zone et numéro de carte en désaccord, branche sans condition, donjon d'étape non déclaré.

Le texte importé est **uniquement des données** : il n'est jamais exécuté.

## 11. Vérifications avant d'envoyer

- [ ] Un seul bloc `#SQE-ITINERAIRE v2` … `#FIN` (ou `#SQE-ROUTE v2` … `#END`), avec `titre:`.
- [ ] Aucune coordonnée inventée ; vol, bateau, foyer : zone de destination, coordonnées vides.
- [ ] Chaque étape de quête a `quete:` ou `quetes:` avec des ID présents dans l'export.
- [ ] Étapes courtes (moins de 60 caractères) ; détails en `desc:` ou lignes `>`.
- [ ] Ce qui n'est pas observable : `verif` ; ce qui n'est pas confirmé sur Forever : `dispo:unconfirmed`.
- [ ] Messages en anglais avec `{{quest:ID}}`, sans lien brut, sans « Hi ».
- [ ] Ce qui manque à l'export est signalé, avec la façon de l'obtenir.

## 12. Exemples complets (importables tels quels)

Les identifiants de quêtes et d'objets ci-dessous servent d'exemple : vérifie-les toujours avec l'export du joueur.

### 12.1 Montée de niveau, plusieurs quêtes par étape

```
#SQE-ITINERAIRE v2
titre: Rives Claires - fin des quêtes en cours (niv. 39-40)
1 | tuer | Rives Claires #2548 |  | niv:38-40 | Tuer guerriers et oracles aileron-fangeux | quete:94614 | cible:Guerrier aileron-fangeux, Oracle aileron-fangeux | obj: 8 guerriers | obj: 8 oracles | attention: Les oracles soignent : tue-les en premier
> Ils patrouillent le long de la rive sud.
> - Commence par le groupe le plus à l'ouest
> - Reviens vers le camp en suivant la rive
2 | ramasser | Rives Claires #2548 |  | niv:39 | Fourrures de Fourre-Suie | quete:94617
3 | rendre | Rives Claires #2548 |  | Rendre les deux quêtes | quêtes:94614, 94617 | desc:Au camp de bûcherons de Turner, près de la scierie.
4 | note | Rives Claires #2548 |  | Réparer et vendre | opt | desc:Facultatif si tes sacs ne sont pas pleins.
#FIN
```

### 12.2 Donjon, disponibilité non confirmée, messages et équipement

```
#SQE-ITINERAIRE v2
titre: Pic Blackrock - commande de Main-Noire (niv. 55-60)
@donjon lbrs | nom: Lower Blackrock Spire | aile: Entrée
@objectif lbrs | Ramasser l'ordre de Main-Noire | boss: Scarshield Quartermaster | verif | note: Objet à ramasser à la main sur le corps
@objectif lbrs | Blackhand's Command | quete:7761 | opt
@equipement T0 | objet:16727 | emplacement: Tête | source: Donjon | dungeon: Upper Blackrock Spire | tier: T0 | note: ID d'exemple à vérifier
@message recruit | LFG LBRS, have {{quest:7761}}, can tank or heal
@message grouped | Can we please kill Scarshield Quartermaster first for {{quest:7761}}?
1 | aller | Steppes ardentes #1428 |  | Entrer dans le mont Blackrock | desc:Le mont Blackrock, entre la gorge des Vents brûlants et les Steppes ardentes.
2 | tuer | Steppes ardentes #1428 |  | Tuer Scarshield Quartermaster | boss: Scarshield Quartermaster | dispo: unconfirmed | conf: low | donjon: lbrs | desc:Présence sur Forever non confirmée : vérifie en jeu.
3 | ramasser | Steppes ardentes #1428 |  | Ramasser l'ordre de Main-Noire | verif | recruit: LFG LBRS, have {{quest:7761}}
#FIN
```

### 12.3 Variantes selon la classe et conditions

```
#SQE-ITINERAIRE v2
titre: Hurlevent - entraînement selon la classe (niv. 40)
1 | aller | Hurlevent #1453 |  | Aller à Hurlevent
2 | entraîner | Hurlevent #1453 |  | Entraîneur de paladin | si: class:PALADIN | branche: classe/paladin | desc:Cathédrale de la Lumière.
3 | entraîner | Hurlevent #1453 |  | Entraîneur de mage | si: class:MAGE | branche: classe/mage | desc:Quartier des mages.
4 | note | Hurlevent #1453 |  | Monture si niveau 40 | si: niv>=40 | opt
5 | note | Hurlevent #1453 |  | Quête déjà rendue ? | si: !done:94614 | desc:Étape affichée seulement si la quête 94614 n'est pas rendue.
#FIN
```

Ces trois exemples sont aussi dans [`docs/exemples/`](exemples/) et sont importés par les tests automatiques à chaque modification.

## 13. Guides de packs (moteur 2.0)

Les exports qui commencent par `#SQE-EXPORT v2` (JSON) concernent les guides de packs. Les réponses y sont des patchs `#SQE-GUIDE-PATCH v1` : voir la consigne de l'IA (`IA/Consigne-IA-Shadsun-Quest-Export.md`) et le contrat [`docs/CONTRAT-v1.md`](CONTRAT-v1.md). Pour un guide personnel, réponds toujours par un `#SQE-ITINERAIRE v2`.
