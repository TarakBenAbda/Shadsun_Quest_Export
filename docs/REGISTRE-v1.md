<!-- Généré par tools/gen_schemas.py depuis schemas/registry-v1.json : ne pas modifier à la main. -->
# Registre v1 (version 1)

## Actions

| Type | Paramètres (obligatoires en gras) | Fin par défaut | Équivalent v1 |
|---|---|---|---|
| `acceptQuest` | **questId** (questId), npc (npc), coords (coords) | observed | accept |
| `bankHint` | itemId (itemId), coords (coords) | manual | shop |
| `bindHearthstone` | **destination** (string), npc (npc), coords (coords) | observed | talk |
| `collectItem` | **itemId** (itemId), count (int), questId (questId), sources (npcList), coords (coords) | observed | loot |
| `discoverFlight` | **node** (string), nodeId (int), mapId (mapId), coords (coords), npc (npc) | observed | fly |
| `dungeonHint` | instance (string), mapId (mapId) | manual | note |
| `enterZone` | **mapId** (mapId), coords (coords) | observed | go |
| `equipmentHint` | itemId (itemId), slot (string) | manual | note |
| `fly` | to (string), **toMapId** (mapId), from (string), coords (coords) | arrival_zone | fly |
| `interact` | npc (npc), object (string), coords (coords) | manual | talk |
| `inventoryCheck` | **itemId** (itemId), count (int) | observed | note |
| `manual` | sensitive (bool) | manual | note |
| `navigate` | coords (coords), alternatives (coordsList), waypoints (coordsList), landmarkKey (textKey) | arrival | go |
| `note` | — | manual | note |
| `questObjective` | **questId** (questId), objectiveIndex (int), count (int), targets (npcList), itemId (itemId), coords (coords) | observed | kill |
| `reputation` | **factionId** (int), **standing** (int) | observed | note |
| `spellHint` | spellId (int), spell (string) | manual | note |
| `target` | **targets** (npcList), coords (coords) | manual | kill |
| `timer` | **seconds** (int) | manual | note |
| `trainSkill` | skill (string), spellId (int), level (int), npc (npc), coords (coords) | observed_or_manual | train |
| `transport` | **mode** (transportMode), to (string), **toMapId** (mapId), coords (coords), connectionId (string) | arrival_zone | boat |
| `turnInQuest` | **questId** (questId), npc (npc), rewardChoice (int), coords (coords) | observed | turnin |
| `useHearthstone` | destination (string), toMapId (mapId) | arrival_zone | hearth |
| `useItem` | **itemId** (itemId), questId (questId), coords (coords) | manual | use |
| `vendorHint` | npc (npc), itemId (itemId), coords (coords) | manual | shop |
| `waypoint` | **coords** (coords), landmarkKey (textKey) | arrival | go |
| `xp` | **level** (int) | observed | note |

## Conditions

| Opérateur | Paramètres (obligatoires en gras) |
|---|---|
| `all` | **args** (conditionList) |
| `any` | **args** (conditionList) |
| `classIs` | class (string), classes (stringList) |
| `cooldownReady` | itemId (itemId), spellId (int) |
| `dependencyComplete` | **ref** (ref) |
| `factionIs` | **faction** (faction) |
| `false` | — |
| `flightKnown` | **node** (string) |
| `hasAura` | **spellId** (int) |
| `hearthDestinationIs` | **destination** (string) |
| `hearthDestinationKnown` | — |
| `inZone` | **mapId** (mapId) |
| `itemCountAtLeast` | **itemId** (itemId), count (int) |
| `levelAtLeast` | **level** (int) |
| `levelAtMost` | **level** (int) |
| `modeIs` | **mode** (string) |
| `not` | **arg** (condition) |
| `questAvailable` | **questId** (questId) |
| `questComplete` | **questId** (questId) |
| `questInLog` | **questId** (questId) |
| `questObjectiveComplete` | **questId** (questId), **objectiveIndex** (int) |
| `questTurnedIn` | **questId** (questId) |
| `raceIs` | race (string), races (stringList) |
| `skillAtLeast` | **skill** (string), **level** (int) |
| `true` | — |

## Coordonnées

- `map_percent` : mapId, x, y ; intervalle 0 à 100
- `map_normalized` : mapId, x, y ; intervalle 0 à 1
- `world` : system, unit, x, y ; intervalle —
- `instance` : system, unit, instanceId, x, y ; intervalle —
- `unknown` : — ; intervalle —

Unités de rayon : yards, map_percent, world_units
Vérification : verified, unverified, estimated, unknown
États d'étape : pending, active, complete_observed, complete_manual, skipped_inapplicable, skipped_manual, blocked, unknown, optional_pending, failed
Opérations de patch : CHECKPOINT, INSERT_BEFORE, INSERT_AFTER, REPLACE, SKIP, MOVE, OPTIONAL, WAYPOINT, REQUIRE, NOTE, RESUME

## Limites

- `maxTransactionBytes` : 33554432
- `maxDepth` : 64
- `maxStringBytes` : 65536
- `maxLoopIterations` : 100
- `maxPrerequisites` : 64
- `maxTargets` : 8
- `maxFragmentBytes` : 262144
