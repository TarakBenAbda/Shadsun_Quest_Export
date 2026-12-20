# Contrat des données — Shadsun Quest Export 2.0

Created by Tarak Ben Abda – décembre 2026 · [English](CONTRACT-v1.md)

Ce document décrit les formats que le moteur de guides lit et écrit. Il s'adresse aux créateurs de packs, aux outils de préparation et aux IA. Les schémas JSON publiés sont dans [`schemas/`](../schemas) ; les tableaux des actions et conditions sont dans [`REGISTRE-v1.md`](REGISTRE-v1.md), générés depuis la source unique [`schemas/registry-v1.json`](../schemas/registry-v1.json).

Un pack, un patch ou un texte d'IA sont des **données non fiables** : ils ne sont jamais exécutés. Seul un document conforme au schéma est accepté ; en cas d'échec, rien n'est modifié.

## 1. Enveloppes

| En-tête | Contenu | Fin |
|---|---|---|
| `#SQE-GUIDE-PACK v1` | pack de guides natif | `#END` ou `#FIN` |
| `#SQE-PACK-PART v1` | fragment d'un texte plus long | `#END` |
| `#SQE-PACK-TEXTS v1` | traduction ajoutée à un pack importé | `#END` |
| `#SQE-GUIDE-PATCH v1` | patch réversible d'un guide | `#END` |
| `#SQE-EXPORT v2` | export contextualisé pour une IA (lecture seule) | `#END` |
| `#SQE-ITINERAIRE v1` / `#SQE-ROUTE v1` | itinéraire personnel (format 1.x, inchangé) | `#FIN` / `#END` |

- L'en-tête est seul sur sa ligne ; il est suivi d'un JSON UTF-8 strict, puis du marqueur de fin. Les marqueurs ne sont reconnus qu'en dehors des chaînes JSON.
- Plusieurs enveloppes peuvent se suivre dans un même collage (par exemple des fragments).
- Dans le jeu, une réponse d'IA peut commencer par une explication : l'add-on cherche la première ligne qui commence par `#SQE-` et ignore le texte autour du bloc.
- Un JSON sans en-tête est accepté s'il est reconnaissable (pack, fragment, patch).

## 2. JSON strict et forme canonique

Refusés : clé en double, UTF-8 invalide ou surlong, demi-paire de substitution isolée, caractère de contrôle non échappé, nombre invalide, texte en trop après le JSON, profondeur supérieure à `maxDepth`, chaîne plus longue que `maxStringBytes`.

Forme canonique (identique en Lua et en Python, testée) :

- clés triées par octets, sans espace ;
- UTF-8 brut ; échappements `\"`, `\\`, `\b`, `\f`, `\n`, `\r`, `\t`, et `\u00XX` pour les autres caractères de contrôle ;
- entiers écrits `%d` (valeur absolue inférieure à 2^53), autres nombres au format `%.{p}g` le plus court qui se relit à l'identique.

Empreintes (SHA-256, hexadécimal minuscule) :

- `topology` = SHA-256 de la forme canonique du pack **sans** `texts`, `integrity` et `localizationRevision` ;
- `texts` = SHA-256 de la forme canonique de `texts` ;
- `content` = SHA-256 de la concaténation `topology` + `texts` (64 + 64 caractères).

Une traduction ne change donc pas `topology` : identifiants, dépendances et progression restent valides. Le bloc facultatif `integrity` (`topologyHash`, `textsHash`, écrit par `tools/prepare_pack.py`) est vérifié à l'import. Une empreinte prouve l'intégrité, pas l'authenticité.

## 3. Pack natif

```json
{"schemaVersion":1,"packId":"auteur.pack","revision":"1","game":"FOREVER","sourceLocale":"frFR",
 "metadata":{"title":"…","author":"…","rights":"…","license":"…","provenance":"…","allowExport":true},
 "texts":{"frFR":{"g.title":"…"},"enUS":{"g.title":"…"}},
 "guides":[{"guideId":"g","titleKey":"g.title","level":{"min":10,"max":20},"factions":["Alliance"],
   "steps":[{"id":"s1","order":1,"actions":[{"id":"a1","type":"acceptQuest","questId":123,"textKey":"t1"}]}]}],
 "transport":[{"id":"boat-1","fromMapId":1429,"toMapId":2548,"mode":"boat","verification":"verified","bidirectional":true}]}
```

- **Identifiants** (`packId`, `guideId`, `id` des étapes et des actions) : `^[A-Za-z0-9][A-Za-z0-9._-]*$`, 128 caractères au plus, stables d'une révision à l'autre. Le titre n'est jamais une clé.
- **revision** : version structurelle (texte). `localizationRevision` : version des textes, indépendante.
- **texts** : locale → clé → texte. Tout texte affiché passe par une clé (`titleKey`, `textKey`, `nameKey`, `landmarkKey`). Repli : enGB ↔ enUS, puis langue source. Les liens et codes d'interface du jeu (`|H…|h`, `|K…|k`, `|A…|a`) sont retirés à l'affichage.
- **metadata** : auteur, droits, licence et provenance sont conservés et affichés tels quels. `allowExport: false` interdit l'export du pack depuis l'add-on. `testOnly: true` le signale comme pack de test.
- **Guide** : `guideId`, `titleKey`, `steps` obligatoires ; `descriptionKey`, `categories`, `tags`, `folder` (chemin de dossiers proposé), `factions`, `classes`, `races`, `level`, `eligibility`, `internal` (guide appelé par d'autres, masqué par défaut), `transitions` (`{to: {packId?, guideId, stepId?}, when?, labelKey?}`).
- **Étape** : `id`, `order` (entier ≥ 1, unique dans le guide), `actions` (au moins une) ; `eligibility`, `prerequisites`, `labels`, `parallel`, `optional`, `completion`, `loop`, `textKey`, `detailsKey` ou `details` (description détaillée affichée sous l'étape courte, 2.2.0), `zoneMapId`, `level`.
- **Action** : `id`, `type` et les paramètres du registre ; communs : `textKey`, `text`, `completion`, `optional`, `eligibility`, `verification`, `source`.
- **Extensions** : un champ `extensions` (objet) ou tout champ commençant par `x-` est conservé et ignoré. Un autre champ inconnu est conservé avec un avertissement.
- **Pas de progression dans un pack** : les états de chaque personnage sont stockés à part, par `packId/guideId@révision`.

### Références et dépendances

`prerequisites` contient des références : `"s3"` (étape du même guide), `"label:nom"` (toutes les étapes portant ce label), ou `{packId?, guideId, stepId? | label?}` (autre guide, éventuellement d'un autre pack). Une référence vers un pack absent est signalée et évaluée « inconnue » en jeu. Un cycle de dépendances est refusé.

### Conditions (logique ternaire)

Une condition est `{op, …}` (liste dans le registre). Résultat : vrai, faux ou **inconnu**. Inconnu n'est jamais « terminé » ni « non applicable » : l'étape reste à vérifier. Un opérateur inconnu est conservé et évalué inconnu (il bloque).

### Fin d'une étape et des actions

- Chaque type d'action a un mode de fin par défaut (`observed`, `manual`, `arrival`, `arrival_zone`, `observed_or_manual`), remplaçable par `completion` (un mode ou une condition).
- L'arrivée à un point ne valide que le déplacement, jamais l'acceptation ou la remise d'une quête. Une quête aux objectifs remplis n'est pas « rendue ».
- `step.completion` : `{op: "all"}` (défaut : actions non facultatives), `{op: "any"}`, `{op: "all"|"any", actionIds: […]}`, ou `{op: "condition", condition}`.
- États : `pending`, `active`, `complete_observed`, `complete_manual`, `skipped_inapplicable`, `skipped_manual`, `blocked`, `unknown`, `optional_pending`, `failed`, chacun avec une raison et une preuve. Un état observé est figé quand le guide dépasse l'étape.

### Parallèle, facultatif, boucles

- `parallel: {kind: "persistent", until?}` : objectif suivi pendant les étapes suivantes ; `{kind: "group", group}` : groupe d'étapes menées ensemble. Ils n'empêchent pas d'avancer mais la fin du guide tant qu'ils sont requis.
- `optional: true` : étape visible, jamais bloquante.
- `loop: {backTo, while?, maxIterations}` : boucle explicite vers une étape antérieure, bornée (1 à `maxLoopIterations`). Une boucle non bornée est refusée ; un cycle de dépendances n'est pas une boucle.

### Coordonnées

`{kind, mapId, x, y, radius?, radiusUnit?, verification?, source?, landmarkKey?}`. `map_percent` : 0–100 ; `map_normalized` : 0–1 ; `world` et `instance` : système déclaré ; `unknown`. Aucune conversion devinée. `verification` : `verified`, `unverified`, `estimated`, `unknown`. Un point non vérifié est affiché comme tel et ne valide jamais seul une étape.

### Liaisons de transport

`transport` liste des liaisons `{id, fromMapId, toMapId, mode, verification, faction?, durationSeconds?, bidirectional?}`. Seules les liaisons `verified` (et compatibles avec la faction) servent au réalignement local. Une durée absente reste inconnue.

## 4. Fragments

`{"tx","part","total","sha256","partSha256","encoding":"text","data"}` : `sha256` est l'empreinte du texte complet, `partSha256` celle du morceau. Ordre quelconque ; doublon identique toléré ; doublon divergent, empreinte fausse, total incohérent : refus. Tant qu'il manque un fragment, la bibliothèque ne change pas. Fragments en attente : abandonnables dans Guides > Importer.

## 5. Traductions ajoutées

`#SQE-PACK-TEXTS v1` : `{schemaVersion:1, packId, revision, topologyHash, locale, localizationRevision?, texts}`. Refusée si `topologyHash` ne correspond pas à la révision importée. Ni la révision, ni les identifiants, ni la progression ne changent. Outil : `tools/localize_pack.py` (extraction, application, contrôle des jetons `%s`, `%d`, `{x}`, `|c…|r`, `|T…|t`, `\n`).

## 6. Patch d'IA (`#SQE-GUIDE-PATCH v1`)

Plan déclaratif appliqué en surcouche : le guide de référence n'est jamais modifié.

```json
{"schemaVersion":1,"patchId":"p-1","base":{"packId":"…","guideId":"…","revision":"1","contentHash":"…","snapshotId":"…","stepId":"s36"},
 "title":"…","reason":"…","operations":[{"op":"CHECKPOINT","stepId":"s36"},
 {"op":"INSERT_BEFORE","anchorStepId":"s36","steps":[{"id":"p001","actions":[{"id":"p001a","type":"note","text":"…","completion":"manual"}]}]},
 {"op":"RESUME","guideId":"…","stepId":"s36"}],"warnings":[]}
```

| Opération | Champs (facultatifs avec ?) | Effet |
|---|---|---|
| `CHECKPOINT` | stepId? | point de reprise enregistré avant application |
| `INSERT_BEFORE` / `INSERT_AFTER` | anchorStepId, steps | étapes temporaires aux identifiants nouveaux |
| `REPLACE` | stepId + step, ou actionId + action | remplacement local, l'original reste intact |
| `SKIP` | stepId, reason, condition? | saut motivé, jamais « fait » ; refusé si une autre étape en dépend |
| `MOVE` | stepId, beforeStepId ou afterStepId | refusé s'il casse l'ordre des dépendances |
| `OPTIONAL` | anchorStepId, step, until, position? | objectif parallèle facultatif avec condition de fin |
| `WAYPOINT` | id, anchorStepId, coords, label, source?, position? | repère ; non vérifié = confirmation manuelle |
| `REQUIRE` | condition, onUnknown?, stepId? | condition ajoutée ; si inconnue : `block` (défaut), `warn`, `manual` |
| `NOTE` | id, anchorStepId, text, position? | instruction informative (facultative) |
| `RESUME` | guideId, stepId, revision? | reprise exacte, revalidée au moment de reprendre |

Validation locale (elle fait autorité) : champ ou opération inconnus, identifiant absent ou en double, référence obsolète (`contentHash` différent), condition impossible, carte ou coordonnées invalides, faction ou classe incohérentes, dépendance non respectée, tentative de code (Lua, macro, commande, lien), patch trop volumineux : **refus complet**, aucune application partielle. Avertissements : instantané différent du dernier export ou position changée (confirmation demandée), point non vérifié, étapes temporaires sans `RESUME`. Application après aperçu et clic ; annuler, rétablir, revenir à l'état d'avant ; journal ; même `patchId` et même contenu : sans effet.

## 7. Export pour une IA (`#SQE-EXPORT v2`)

Champs : `schemaVersion` (2), `snapshotId`, `capturedAt`, `addonVersion`, `game`, `gameBuild`, `clientLocale`, `displayLocale`, `request` (`type`, `mode`, `question`), `character`, `world` (position typée, foyer, vols vus, liaisons), `quests` (actives avec objectifs et source, rendues), `inventory` (objets cités par les étapes), `guide` (pack : identifiants, révision, empreintes, étape en cours, états ; ou guide personnel ; ou `null`), `context` (étapes passées et à venir, objectifs parallèles, fermeture des prérequis, transitions, guides liés), `diagnostics`, `preferences`, `coverage` (`unknownFields`, `excludedSections`, notes), `outputContract`.

`null` = inconnu, `[]` = liste vide observée, `false` = observé faux. Niveaux : `quick` (fenêtre réglable, 20 passées / 60 à venir par défaut, plus tous les prérequis hors fenêtre), `extended` (guide complet), `full` (guide et guides liés). Aucune clé, aucun identifiant de connexion.

## 8. Limites par transaction

`maxTransactionBytes` 32 Mio, `maxDepth` 64, `maxStringBytes` 64 Kio, `maxLoopIterations` 100, `maxPrerequisites` 64, `maxTargets` 8 (le cadre de suivi affiche 4 boutons « Cibler » au plus), `maxFragmentBytes` 256 Kio ; patch : 200 opérations, 500 étapes ajoutées. Ce sont des limites par opération, pas un plafond de la bibliothèque : il n'y a **aucun nombre maximal de guides** et aucune purge automatique.

## 9. Versions

`schemaVersion` change seulement si un pack v1 valide cesserait d'être lu. Les nouvelles actions et conditions s'ajoutent au registre (`registryVersion`) ; un add-on plus ancien conserve les inconnues et les fait confirmer à la main. Les formats `#SQE-ITINERAIRE v1` / `#SQE-ROUTE v1` et l'export texte v1 restent pris en charge.

## 10. Outils hors jeu

| Outil | Rôle |
|---|---|
| `tools/validate_pack.py` | valide un pack (mêmes règles que l'add-on) |
| `tools/prepare_pack.py` | écrit le pack canonique, le texte à coller, les fragments et un rapport |
| `tools/build_pack.py` | convertit des itinéraires v1 en pack |
| `tools/localize_pack.py` | fiches de traduction, application, contrôle de parité |
| `tools/import_pack.py` | registre d'adaptateurs (pack natif, itinéraire v1, profil protégé fictif) ; voir [IMPORT-FICHIERS-PROTEGES.md](IMPORT-FICHIERS-PROTEGES.md) |
| `tools/gen_schemas.py`, `tools/gen_registry_lua.py` | schémas, tableaux et registre Lua générés |
