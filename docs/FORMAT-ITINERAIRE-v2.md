# Format d'itinéraire #SQE-ITINERAIRE v2 (#SQE-ROUTE v2)

Auteur : Tarak Ben Abda – décembre 2026

Spécification de référence du format lu par Shadsun Quest Export 3.0. Le sens de chaque champ, les règles pour les IA et des exemples commentés sont dans [`AI_GUIDE_SPEC.md`](AI_GUIDE_SPEC.md). Exemples importables : [`exemples/`](exemples).

## Compatibilité

- `#SQE-ITINERAIRE v1` et `#SQE-ROUTE v1` sont toujours lus, sans changement de sens. Les champs v2 y sont acceptés aussi ; seul l'en-tête v2 active l'avertissement « champ inconnu ».
- L'add-on réécrit un itinéraire en v1 tant qu'il n'utilise aucun champ v2, et en v2 sinon.
- Mots-clés en français ou en anglais, avec ou sans accents, sans distinction de casse.

## Grammaire

```
bloc        = en-tête , { ligne } , fin
en-tête     = "#SQE-ITINERAIRE v2" | "#SQE-ROUTE v2"          (v1 accepté)
fin         = "#FIN" | "#END"
ligne       = titre | perso | directive | étape | suite | vide
titre       = ("titre" | "title") ":" texte
perso       = ("perso" | "personnage" | "character") ":" texte
suite       = ">" texte                                          (description de l'étape précédente)
étape       = [ numéro "|" ] action "|" zone "|" coordonnées { "|" champ }
zone        = [ nom ] [ "#" numéro-de-carte ]
coordonnées = vide | x " " y                                    (0 à 100, point ou virgule décimale)
champ       = clé ":" valeur | drapeau | texte-libre
drapeau     = "opt" | "facultatif" | "optional" | "verif" | "manuel" | "verify"
directive   = "@donjon" clé { "|" clé ":" valeur }
            | "@objectif" clé-donjon "|" libellé { "|" champ-objectif }
            | "@equipement" ensemble "|" "objet:" ID { "|" clé ":" valeur }
            | "@message" ("recruit" | "grouped" | "whisper") "|" texte
```

Le texte libre de l'étape (plusieurs champs libres sont joints par « — ») est l'étape courte. Le caractère `|` sépare les champs : il ne peut pas apparaître dans un texte (l'add-on le remplace par `/` à l'écriture).

## Champs d'étape

| Clé (synonymes) | Valeur | Contrôle à l'import |
|---|---|---|
| `niv` (`niveau`, `lvl`, `level`) | `39` ou `38-40` | — |
| `quete` (`quest`, `q`) | ID | — |
| `quetes` (`quests`) | ID séparés par `,`, `;` ou espaces | ID entier positif, sinon erreur |
| `cible` (`target`, `pnj`, `npc`, `mob`) | noms séparés par `,` | — |
| `boss` (`bosses`) | noms séparés par `,` | — |
| `objets` (`objet`, `items`, `item`) | `ID`, `IDx2`, `ID:2`, séparés par `,` | ID entier, sinon erreur |
| `obj` (`objectif`, `objective`) | texte (répétable) | — |
| `attention` (`avertissement`, `warn`, `warning`) | texte (répétable) | — |
| `desc` (`description`, `details`) | texte (répétable, joint) | — |
| `recrutement` (`recruit`, `lfg`), `groupe` (`grouped`), `mp` (`chuchoter`, `whisper`) | texte avec `{{quest:ID}}`, `{{item:ID}}` | — |
| `si` (`if`, `condition`) | termes reliés par `&` | terme illisible : erreur |
| `branche` (`branch`) | `groupe/variante` | branche sans aucune condition : avertissement |
| `dispo` (`availability`, `avail`) | `unconfirmed` / `non confirmée`, `confirmed` | autre valeur : avertissement |
| `confiance` (`conf`, `confidence`) | `high`, `medium`, `low` (`haute`, `moyenne`, `basse`) | autre valeur : avertissement |
| `donjon` (`dungeon`) | clé d'un `@donjon` | clé non déclarée : avertissement |
| `source` (`src`) | `questie`, `export`, `web`, `estimé` | `web` et `estimé` : signalés « à vérifier » |
| `etat` (`state`) | `fait`, `en cours`, `a faire` | écrit par l'add-on à l'export |

Conditions (`si:`) : `quest:ID`, `active:ID`, `ready:ID`, `done:ID`, `noquest:ID`, `niv>=N` / `niv<=N` / `niv>N` / `niv<N` (ou `level`), `class:<CLASSE>`, `race:<Race>`, `faction:<Faction>`, `item:ID[:N]`, `noitem:ID`, `zone:#ID` ; `!` devant un terme le nie.

## Directives

| Directive | Champs |
|---|---|
| `@donjon <clé>` | `nom` (`name`), `instance` (ID), `aile` (`wing`) |
| `@objectif <clé> \| <libellé>` | `quete`, `objet` (`ID[:N]`), `boss`, `pnj` (`npc`), `lieu` (`where`, `salle`, `room`), `coords` (`x y #carte`), `tier`, `note`, drapeaux `opt`, `verif` |
| `@equipement <ensemble>` | `objet` (obligatoire), `emplacement` (`slot`), `source`, `boss`, `donjon` (`dungeon`), `tier`, `note` |
| `@message recruit\|grouped\|whisper` | le reste de la ligne est le texte |

Erreurs : `@objectif` d'un donjon non déclaré, directive incomplète, ID ou coordonnées incorrects. Avertissement : directive inconnue.

## Description multiligne

Lignes `>` après une étape : `- ` ou `* ` = puce, `1. ` = liste numérotée, `! ` = alerte. Elles s'ajoutent aux `desc:`.

## Sécurité

Le texte importé n'est jamais exécuté (aucun `loadstring`, aucune macro) ; les jetons `{{quest:ID}}` et `{{item:ID}}` sont les seules transformations, faites par le client au moment d'afficher ou d'insérer un message. Un import en erreur ne remplace jamais un guide enregistré : l'itinéraire n'est enregistré qu'au clic sur « Démarrer l'itinéraire » ou « Enregistrer comme guide ».
