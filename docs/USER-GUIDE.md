# User guide — Shadsun Quest Export 2.0

Created by Tarak Ben Abda – December 2026 · [Français](GUIDE-UTILISATEUR.md)

Version 2.0 adds a **guide engine** to the add-on. It ships with no guide: your library is empty on install, and you import the packs you are allowed to use. Everything that already existed (export, `#SQE-ROUTE v1` routes, saved guides, targeting, TomTom) works as before.

## Install and update

1. Quit WoW. Replace the `ShadsunQuestExport` folder in `World of Warcraft\_forever_\Interface\AddOns\`.
2. Keep the `WTF` folder: your guides, progress and settings are there.
3. Start the game. Your old guides are migrated automatically (no count limit, no guide removed). A recovery copy of the old format is kept.

Going back to 1.7.8 (if needed):

1. Quit WoW and copy the `WTF` folder (at least `WTF\Account\<account>\SavedVariables\ShadsunQuestExport.lua`).
2. Put back the 1.7.8 `ShadsunQuestExport` folder.
3. Your personal guides stay readable, even beyond 30. **Warning**: 1.7.8 keeps only 30 guides as soon as you save a new one; do not create a guide with 1.7.8 if you have more than 30.
4. 1.7.8 does not know the pack library and does not write it back. Keep your pack files to re-import them, or restore the `WTF` copy when returning to 2.0. Pack progress, stored with the character, is kept.

## Guides tab

| Sub-tab | Use |
|---|---|
| **Library** | all your guides: personal, shared on the account, pack guides |
| **Preview** | every step of a pack guide, its state, the resume point |
| **Import** | paste a pack, fragments, a translation, a patch or a route |
| **AI export** | prepare a request for your AI (v2 export) |
| **Patches** | paste the AI answer, check, apply, undo |
| **Realignment** | diagnosis when you stray from the guide, and resume options |

### Library

- **Folders**: "New folder", breadcrumb, "Parent folder", "Move to…". Deleting a folder moves its content up one level.
- **Search**: title, zone, quest number or NPC name, ignoring accents and case.
- **Dropdowns**: view (folders, all, favourites, recent, archived), type, state, faction, language, sort; "Suited to my level" and "Internal guides" boxes.
- **Actions**: Resume, Show steps, Rename, Favourite, Archive, Duplicate, Copy guide, Share on the account, Stop tracking, Delete (always confirmed).
- A pack guide is **read-only**; "Duplicate" creates an editable **personal adaptation**, the original stays intact.
- The list shows a fixed number of rows, even with thousands of guides.

### Import a pack

1. Prepare the file outside the game: `python3 tools/prepare_pack.py my_pack.sqe.json --out output` (an add-on cannot read a file from disk). The tool writes the text to paste and, for a big pack, fragments.
2. In game: Guides > Import > Paste, then Ctrl+V, then "Analyse". Fragments can be pasted in any order; while one is missing nothing is imported.
3. Read the preview: name, author, rights, languages, number of guides and steps, unsupported actions, unverified coordinates, conflicts. **Valid data is not a route verified in game.**
4. Choose the folder (and, on conflict: new version, keep both or cancel), then "Confirm import".
5. An invalid pack is never imported; its readable data can be quarantined.

A translation (`#SQE-PACK-TEXTS v1`) is pasted at the same place: it is added to the pack without changing steps or progress.

### Follow a pack guide

- Library > Resume, or Preview > "Follow this guide". One guide is followed at a time.
- The **tracker** shows the step, its actions (`[x]` / `[ ]`), objective counters, the reason for a block ("Why blocked:") and parallel objectives.
- The add-on moves on by itself when it **observes** completion: quest accepted, objective done, quest turned in, item in bags, zone reached. Reaching a point does not complete a quest.
- **Done**: for what the game cannot observe. If the step is observable but not done yet, a second click confirms.
- **Skip…** (dropdown): already done another way, no time, unavailable in the game, other reason. A skipped step is not "done": what depends on it stays blocked.
- "to check": some data is missing (unreadable log, unknown aura…). The add-on never assumes.
- Preview > "Resume at this step" picks a resume point without marking anything; "Clear state" removes "done" or "skipped".
- New pack revision: Preview > "Carry over progress…" keeps the steps with the same IDs.

### AI export

1. Guides > AI export (or `/shadsun ai`).
2. Choose the **request** (Where am I?, Realign me on my guide, Optimise what comes next, Add professions, recipes, flights or gear, Choose a better-suited guide, Explain the steps, Create a guide) and the **level** (Quick, Extended, Full targeted). Type your question if you like.
3. "Generate export": instruction and export are selected, Ctrl+C, paste into your AI.

The add-on sends nothing: you copy it yourself. The export states what is unknown instead of inventing it. The Quick window (20 past, 60 upcoming steps by default) is set in Options; prerequisites outside it are always included. The v1 text export stays in the Export tab ("Ask the AI what's next").

### Patches

1. Copy the whole AI answer. Guides > Patches > Paste, Ctrl+V, "Analyse". The explanation around the `#SQE-GUIDE-PATCH v1` block is ignored.
2. Read the validation and the preview (`+` added, `~` replaced, `-` skipped, `>` moved, `?` condition, `@` resume).
3. "Apply patch". If your situation changed since the export, a second click is asked.
4. "Undo last patch" (progress kept), "Redo", "Back to previous state" (progress from before the patch restored).

The original guide is never modified. An invalid patch is rejected as a whole: stale reference, step another one depends on, faction mismatch, invalid coordinates, code attempt…

### Realignment

Guides > Realignment (or `/shadsun realign`): "Analyse my situation" shows

- **gaps found** and their evidence: not in the step's zone, hearthstone bound elsewhere, required quest missing, already done, level out of step, flight point not confirmed, item missing, blocked by a prerequisite;
- what is **unknown** (not assumed);
- up to **three options** with the score details (travel, objectives left aside, going back, level, uncertainty) and ruled-out steps (required prerequisite not done).

For each option: "Resume here", "Catch-up route" (temporary steps, through verified links or your hearthstone only; otherwise a step to confirm, no invented route) or "Activate this guide" (next guide). "Restore" goes back to the previous situation. "Prepare the request for the AI" opens the "Realign me" export with this diagnosis.

Strategy (Options > Guides): **Follow strictly** (no suggestion), **Suggest a realignment** (message when you change zone away from the step), **AI-optimised** (the message also suggests the AI export).

## Tracker, descriptions, bank (2.2.0)

- **All steps on the map** (2.3.0): map button at the top right of the tracker. One TomTom pin (no arrow) per remaining step, on the map and minimap; the arrow stays on the current step. Nothing is drawn on the game map, so it works with map add-ons wherever TomTom shows its pins. TomTom required. Second click: back to the normal view.
- **Hide the tracker without stopping the guide**: Shift or Ctrl + click (left or right) on the minimap icon. Arrow and auto-advance keep going. Same gesture to show it again.
- **Step descriptions**: the step stays short; when the route (`desc:`) or guide (`details`) provides a description, it is shown underneath. Setting: Options > "Show step descriptions".
- **Bank**: the game only provides its contents while the bank is open. Open it once at a banker, then tick "Bank" in the export. The capture date is shown.

## Version 3.0

- **Structured tracker**: step status, objectives, quests with their real state, NPCs and bosses, items (icon and real count), warnings, multi-line description. **Actions…** menu: skip with a reason, mark done, reset step, restore the TomTom arrow, jump to a step, dungeon objectives and summary, equipment goals. Per-character settings in **Options > Tracker display** (compact or detailed, font size, opacity, contrast, sections).
- **Group messages** ("Messages" button or `/shadsun messages`): three messages (recruitment, once grouped, to the leader). Quests become real in-game links. Edit the text, pick the channel, then "Insert in chat": check it and press Enter. Nothing is sent on its own.
- **Dungeon** (`/shadsun dungeon`): dungeon detection or manual choice, guide or quest-log objectives, colours (green done, yellow in progress, red mandatory missing, grey optional). Target, Quest log, Waypoint, Done, Ignore buttons. A killed boss never counts as an obtained item. Summary (`/shadsun recap`) on demand and when leaving. Settings in **Options > Dungeons**.
- **Equipment goals** (`/shadsun gear`): guide or manual sets (ID or link), with equipped, bags, bank (capture date) or missing status.
- **Exports**: Full (becomes the reference), Quick, Delta (`/shadsun delta`, only the changes since the last Full).
- **v2 routes**: see the [format](FORMAT-ITINERAIRE-v2.md) and [examples](exemples). The Route tab finds a step by number or word. Easiest for your AI: give it the [specification](AI_GUIDE_SPEC.md) link.

## Commands

`/shadsun guides` · `library` · `import` · `done` (`done confirm`) · `skip [reason]` · `realign` · `ai` · `patch` · `next` (`suivant`) · `prev` (`precedent`) · `pause` · `stop` · `diag` · `lang fr|en|auto`.

## Still to check in game

Tests run on a simulated client, not in WoW Forever. See the list in the [validation report](RAPPORT-VALIDATION-2.0.md) (French).
