# Data contract — Shadsun Quest Export 2.0

Created by Tarak Ben Abda – December 2026 · [Français](CONTRAT-v1.md)

This document describes the formats the guide engine reads and writes. It is meant for pack authors, preparation tools and AIs. Published JSON schemas are in [`schemas/`](../schemas); action and condition tables are in [`REGISTRY-v1.md`](REGISTRY-v1.md), generated from the single source [`schemas/registry-v1.json`](../schemas/registry-v1.json).

A pack, a patch or an AI answer is **untrusted data**: it is never executed. Only a document that matches the schema is accepted; on failure nothing changes.

## 1. Envelopes

| Header | Content | End |
|---|---|---|
| `#SQE-GUIDE-PACK v1` | native guide pack | `#END` or `#FIN` |
| `#SQE-PACK-PART v1` | fragment of a longer text | `#END` |
| `#SQE-PACK-TEXTS v1` | translation added to an imported pack | `#END` |
| `#SQE-GUIDE-PATCH v1` | reversible guide patch | `#END` |
| `#SQE-EXPORT v2` | contextual export for an AI (read only) | `#END` |
| `#SQE-ITINERAIRE v1` / `#SQE-ROUTE v1` | personal route (1.x format, unchanged) | `#FIN` / `#END` |

- The header is alone on its line, followed by strict UTF-8 JSON, then the end marker. Markers are only recognised outside JSON strings.
- Several envelopes may follow each other in one paste (fragments, for instance).
- In game, an AI answer may start with an explanation: the add-on looks for the first line starting with `#SQE-` and ignores the text around the block.
- Header-less JSON is accepted when recognisable (pack, fragment, patch).

## 2. Strict JSON and canonical form

Rejected: duplicate key, invalid or overlong UTF-8, lone surrogate, unescaped control character, invalid number, trailing text after the JSON, depth above `maxDepth`, string longer than `maxStringBytes`.

Canonical form (identical in Lua and Python, tested): keys sorted by bytes, no whitespace; raw UTF-8; escapes `\"`, `\\`, `\b`, `\f`, `\n`, `\r`, `\t`, and `\u00XX` for other control characters; integers written `%d` (absolute value below 2^53), other numbers with the shortest `%.{p}g` that reads back identically.

Hashes (SHA-256, lowercase hex): `topology` = canonical pack **without** `texts`, `integrity` and `localizationRevision`; `texts` = canonical `texts`; `content` = SHA-256 of `topology` + `texts`. A translation therefore never changes `topology`: IDs, dependencies and progress stay valid. The optional `integrity` block (`topologyHash`, `textsHash`, written by `tools/prepare_pack.py`) is checked on import. A hash proves integrity, not authenticity.

## 3. Native pack

```json
{"schemaVersion":1,"packId":"author.pack","revision":"1","game":"FOREVER","sourceLocale":"enUS",
 "metadata":{"title":"…","author":"…","rights":"…","license":"…","provenance":"…","allowExport":true},
 "texts":{"enUS":{"g.title":"…"},"frFR":{"g.title":"…"}},
 "guides":[{"guideId":"g","titleKey":"g.title","level":{"min":10,"max":20},"factions":["Alliance"],
   "steps":[{"id":"s1","order":1,"actions":[{"id":"a1","type":"acceptQuest","questId":123,"textKey":"t1"}]}]}],
 "transport":[{"id":"boat-1","fromMapId":1429,"toMapId":2548,"mode":"boat","verification":"verified","bidirectional":true}]}
```

- **IDs** (`packId`, `guideId`, step and action `id`): `^[A-Za-z0-9][A-Za-z0-9._-]*$`, at most 128 characters, stable across revisions. A title is never a key.
- **revision**: structural version (text). `localizationRevision`: text version, independent.
- **texts**: locale → key → text. Every displayed text goes through a key (`titleKey`, `textKey`, `nameKey`, `landmarkKey`). Fallback: enGB ↔ enUS, then the source locale. Game links and UI codes (`|H…|h`, `|K…|k`, `|A…|a`) are stripped on display.
- **metadata**: author, rights, license and provenance are kept and shown as declared. `allowExport: false` forbids exporting the pack from the add-on; `testOnly: true` marks a test pack.
- **Guide**: `guideId`, `titleKey`, `steps` required; `descriptionKey`, `categories`, `tags`, `folder` (suggested folder path), `factions`, `classes`, `races`, `level`, `eligibility`, `internal` (called by other guides, hidden by default), `transitions` (`{to: {packId?, guideId, stepId?}, when?, labelKey?}`).
- **Step**: `id`, `order` (integer ≥ 1, unique in the guide), `actions` (at least one); `eligibility`, `prerequisites`, `labels`, `parallel`, `optional`, `completion`, `loop`, `textKey`, `detailsKey` or `details` (detailed description shown under the short step, 2.2.0), `zoneMapId`, `level`.
- **Action**: `id`, `type` and the registry parameters; common: `textKey`, `text`, `completion`, `optional`, `eligibility`, `verification`, `source`.
- **Extensions**: an `extensions` object or any `x-` field is kept and ignored. Any other unknown field is kept with a warning.
- **No progress in a pack**: each character's states are stored separately, per `packId/guideId@revision`.

**References**: `"s3"` (same guide), `"label:name"` (all steps with this label), or `{packId?, guideId, stepId? | label?}`. A reference to a missing pack is reported and evaluated "unknown" in game. Dependency cycles are rejected.

**Conditions** are ternary: true, false or **unknown**. Unknown is never "done" nor "not applicable": the step stays to be checked. An unknown operator is kept and evaluates to unknown (it blocks).

**Completion**: each action type has a default mode (`observed`, `manual`, `arrival`, `arrival_zone`, `observed_or_manual`), overridable with `completion` (a mode or a condition). Reaching a point only validates the movement, never accepting or turning in a quest; a quest with all objectives done is not "turned in". `step.completion`: `{op: "all"}` (default: non-optional actions), `{op: "any"}`, `actionIds`, or `{op: "condition", condition}`. States: `pending`, `active`, `complete_observed`, `complete_manual`, `skipped_inapplicable`, `skipped_manual`, `blocked`, `unknown`, `optional_pending`, `failed`, each with a reason and evidence. An observed state is latched once the guide moves past the step.

**Parallel, optional, loops**: `parallel: {kind: "persistent", until?}` or `{kind: "group", group}` keep being tracked without blocking progress, but block the end of the guide while required; `optional: true` never blocks; `loop: {backTo, while?, maxIterations}` is an explicit, bounded loop to an earlier step.

**Coordinates**: `{kind, mapId, x, y, radius?, radiusUnit?, verification?, source?, landmarkKey?}`; `map_percent` 0–100, `map_normalized` 0–1, `world`, `instance`, `unknown`. No guessed conversion. An unverified point is shown as such and never completes a step by itself.

**Transport links**: `{id, fromMapId, toMapId, mode, verification, faction?, durationSeconds?, bidirectional?}`. Only `verified` links (faction compatible) are used by local realignment. A missing duration stays unknown.

## 4. Fragments

`{"tx","part","total","sha256","partSha256","encoding":"text","data"}`: `sha256` is the full text hash, `partSha256` the piece hash. Any order; identical duplicates tolerated; divergent duplicate, wrong hash or inconsistent total: rejected. While a fragment is missing the library does not change.

## 5. Added translations

`#SQE-PACK-TEXTS v1`: `{schemaVersion:1, packId, revision, topologyHash, locale, localizationRevision?, texts}`. Rejected when `topologyHash` does not match the imported revision. Revision, IDs and progress never change. Tool: `tools/localize_pack.py` (extract, apply, token check for `%s`, `%d`, `{x}`, `|c…|r`, `|T…|t`, `\n`).

## 6. AI patch (`#SQE-GUIDE-PATCH v1`)

A declarative plan applied as an overlay: the reference guide is never modified. Operations: `CHECKPOINT {stepId?}`, `INSERT_BEFORE` / `INSERT_AFTER {anchorStepId, steps}`, `REPLACE {stepId, step}` or `{actionId, action}`, `SKIP {stepId, reason, condition?}` (never "done"; rejected if another step depends on it), `MOVE {stepId, beforeStepId|afterStepId}` (rejected if it breaks dependency order), `OPTIONAL {anchorStepId, step, until, position?}`, `WAYPOINT {id, anchorStepId, coords, label, source?, position?}` (unverified: manual confirmation), `REQUIRE {condition, onUnknown?: block|warn|manual, stepId?}`, `NOTE {id, anchorStepId, text, position?}`, `RESUME {guideId, stepId, revision?}` (revalidated when resuming).

Local validation is the authority: unknown field or operation, missing or duplicate ID, stale reference (`contentHash` differs), impossible condition, invalid map or coordinates, faction or class mismatch, broken dependency, code attempt (Lua, macro, command, link), oversized patch: **complete rejection**, never partial. Warnings: snapshot different from the last export or position changed (confirmation asked), unverified point, temporary steps without `RESUME`. Applied after preview and a click; undo, redo, back to the previous state; journal; same `patchId` and same content: no effect.

## 7. AI export (`#SQE-EXPORT v2`)

Fields: `schemaVersion` (2), `snapshotId`, `capturedAt`, `addonVersion`, `game`, `gameBuild`, `clientLocale`, `displayLocale`, `request` (`type`, `mode`, `question`), `character`, `world` (typed position, hearthstone, flights seen, links), `quests` (active with objectives and source, turned in), `inventory` (items cited by the steps), `guide` (pack IDs, revision, hashes, current step, states; personal guide; or `null`), `context` (previous and upcoming steps, parallel objectives, prerequisite closure, transitions, linked guides), `diagnostics`, `preferences`, `coverage` (`unknownFields`, `excludedSections`, notes), `outputContract`. `null` = unknown, `[]` = observed empty list, `false` = observed false. Levels: `quick` (adjustable window, 20 past / 60 upcoming by default, plus every prerequisite outside it), `extended` (full guide), `full` (guide and linked guides). No key, no login data.

## 8. Per-transaction limits

`maxTransactionBytes` 32 MiB, `maxDepth` 64, `maxStringBytes` 64 KiB, `maxLoopIterations` 100, `maxPrerequisites` 64, `maxTargets` 8 (the tracker shows at most 4 Target buttons), `maxFragmentBytes` 256 KiB; patch: 200 operations, 500 added steps. These are per-operation limits, not a library cap: there is **no maximum number of guides** and no automatic purge.

## 9. Versions

`schemaVersion` only changes if a valid v1 pack would stop being readable. New actions and conditions are added to the registry (`registryVersion`); an older add-on keeps unknown ones and asks for manual confirmation. `#SQE-ITINERAIRE v1` / `#SQE-ROUTE v1` and the v1 text export remain supported.

## 10. Offline tools

`tools/validate_pack.py` (same rules as the add-on), `tools/prepare_pack.py` (canonical pack, paste text, fragments, report), `tools/build_pack.py` (v1 routes to pack), `tools/localize_pack.py` (translation sheets), `tools/import_pack.py` (adapter registry, see [PROTECTED-FILE-IMPORT.md](PROTECTED-FILE-IMPORT.md)), `tools/gen_schemas.py` and `tools/gen_registry_lua.py` (generated schemas, tables and Lua registry).
