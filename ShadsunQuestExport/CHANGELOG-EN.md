# Changelog — Shadsun Quest Export

## 3.0.1 — December 2026
- Fix: entering a dungeon or raid made the game block the add-on. Cause: dungeon mode registered the combat log (COMBAT_LOG_EVENT_UNFILTERED), which is forbidden to add-ons on the Forever client. It is no longer used: boss kills are read from BOSS_KILL and ENCOUNTER_END (success only).
- Secret values (returned by some APIs in instances or in combat): turned into "unknown" in every add-on read, never compared.
- Tests: the simulated client now refuses combat log registration, like the game.

## 3.0.0 — December 2026
"Smart progression" overhaul. Name, folder, commands, SavedVariables, guides and progress are kept; the #SQE-ROUTE v1 format is still read as is.

**Communication and UI (2.4)**
- Group messages ("Messages" tracker button, `/shadsun messages`): recruitment, once grouped, whisper to the leader. Real quest and item links built in game from `{{quest:ID}}` / `{{item:ID}}` (plain name and a warning when no link is possible). Editable text, preview, copy, insertion into the chat box (party, raid, group leader, detected LookingForGroup channel). The player presses Enter: nothing is sent automatically. Messages of at most 255 characters, links never cut. English messages composed from the dungeon's active quests (turned-in ones excluded, optional ones apart) and wanted T0/T0.5 items, or supplied by the guide.
- Structured tracker: status, bulleted objectives, quests with their real state, NPCs and bosses, items with icon and real count, warnings, multi-line description (bullets, numbered lists, alerts). "Actions…" menu: skip with a reason, mark done, reset step, restore the TomTom arrow, jump to a step, dungeon objectives and summary, equipment goals.
- Per-character display: compact or detailed mode, font size, opacity, high contrast, visible sections (Options).
- Route tab: step search by number or word; status of each step (done, done ahead, skipped and reason, condition).

**Dungeon assistant (2.5)**
- Dungeon detection (or manual choice), guide objectives or, otherwise, log quests filed under the dungeon name (Questie not required).
- Live checklist: green done, yellow in progress, red mandatory missing, grey optional, unavailable or ignored. A killed boss never counts as an obtained item. Per objective: Target (prepares the secure button), Quest log, TomTom waypoint, Done (manual confirmation), Ignore; real counters in the tooltip.
- Discreet, optional alerts: boss killed but item missing, quest ready to turn in, mandatory objectives missed when leaving.
- Dungeon summary (done, missed, gear obtained, quests to turn in, follow-ups, reasons to go back): on demand and automatically when leaving; the last one is kept in the export.

**Smart progression (3.0)**
- #SQE-ROUTE v2 format (#SQE-ITINERAIRE v2): several quests per step, separate objectives and warnings, wanted items with counts, bosses, messages, conditions (`if:`), branches and variants, optional and to-verify steps, unconfirmed availability, source confidence, multi-line description (`>` lines), `@dungeon`, `@objective`, `@gear`, `@message` directives.
- Auto-validation: quests accepted, ready, turned in, items obtained, including steps done ahead. Nothing is validated without observation: unavailable data leaves the step "to check". A step with unconfirmed availability is never validated on its own.
- Equipment goals (`/shadsun gear`): guide or manual sets (T0, T0.5, BiS, Retribution, Protection…), with link, icon, slot, source, and "equipped", "in bags", "in the bank" (capture date) or "missing".
- Full, Quick and Delta exports. Full becomes the reference; Delta lists only the changes (quests accepted and turned in, equipment, items obtained, steps), with context for the AI. New categories: Guide state, Dungeon, Equipment goals, Changes (Delta).
- Checked import: IDs, coordinates, conditions, dungeon references, branches without conditions, unknown fields and directives. A failed import never touches saved guides; imported text is never executed.
- AI documentation: `docs/AI_GUIDE_SPEC.md` (just give this link to ChatGPT or Claude), importable examples in `docs/exemples/`, format specification, updated Claude and ChatGPT instructions.
- Offline tests: new `run_v3_tests.lua` suite (simulated client; to be confirmed in game).

**Updating from 2.x**: quit the game, replace the `ShadsunQuestExport` folder with the one from the zip (do not touch the `WTF` folder), restart the game. Guides, progress and settings are kept.

**Known limitations**: tested on a simulated client only, to be confirmed in game (quest links, chat insertion, dungeon and boss detection, item counters). A quest link is only possible when the game knows the quest (often: in the log). The bank is only readable while it is open. The "Target" button only changes out of combat (game rule).

## 2.3.2 — December 2026
- Bank: the reagent bag (and any carried bag) is no longer copied into the Bank section. Bank bags are counted after the reagent bag. An older capture that contained it is filtered on export.

## 2.3.1 — December 2026
- TomTom arrow: it always returns to the current step. "All steps" pins are removed before the arrow is set and are no longer taken for another add-on's target; if TomTom removes our waypoint (arrival) or redirects the arrow, the add-on restores it (checked every 2 seconds); Pause then Resume put it back.
- Tracker map button: it no longer opens the map or draws on the game map (incompatible with map add-ons). It only places one TomTom pin per remaining step, on the map and minimap; second click: normal view. Without TomTom, a message says so.

## 2.3.0 — December 2026
- Tracker: new map button (top right). It shows every remaining step: on the world map, numbered dots joined by a line (current step in green; a step in another zone breaks the line), and TomTom pins on the map and minimap. The map opens on the step's zone. Second click: back to the normal view (a single arrow).

## 2.2.0 — December 2026
- Export: new "Bank" category. Bank and bank bag contents are captured at each visit to a banker (the game only provides them while the bank is open) and exported with the capture date, slot by slot, then as a total per item. Also in the v2 AI export (`inventory.bank`).
- Minimap icon: Shift or Ctrl + click (left or right) hides the tracker without stopping or pausing the guide; the arrow and auto-advance keep going. Same gesture to show it.
- Tracker: detailed description under the short step (`desc:` field in routes, `details` / `detailsKey` in packs and patches). "Show step descriptions" setting in Options.
- Instructions for Claude, ChatGPT and other AIs: short steps, details in `desc:`, bank taken into account.

## 2.1.0 — December 2026
- Import: a large paste (several hundred KB) no longer freezes the game; the text is kept in memory and the box shows only a preview. Headers pasted without a line break are accepted.
- End of guide with open persistent objectives: the displayed step is the last one applicable to the character, never a step for another faction or class.
- "Unverified point" option (Options > Imported guides): validate the step on arrival at a point whose coordinates are not yet verified (default) or wait for a click on "Done".

## 2.0.3 — December 2026
- Library: the search box hint is shorter and no longer overflows onto the next dropdown; every field hint now stays inside its box.

## 2.0.2 — December 2026
- Main window medallion enlarged (92 px), same size as in Shadsun Gold Lens and Shadsun Photo Mode.
- Can be installed and updated from the Shadsun Gold Lens app (Quest Export page), with the AI files.

## 2.0.1 — December 2026
- New logo (emerald compass, Aurelia as an adventurer): minimap button icon, icon in the add-on list (character selection screen), large medallion on the top-left corner of the main window, small icon on secondary windows. The Aurelia portrait is removed.

## 2.0.0 — December 2026
Standalone guide engine. No guide is included: the library is empty on install and everyone imports their own packs.
- Uncapped library: no more 30-guide limit or automatic removal; folders and sub-folders, breadcrumb, search (title, zone, quest number, NPC), dropdown filters and sorting, favourites, recent, archive, virtualised list, deletion always confirmed.
- Lossless migration of existing guides (stable IDs, recovery copy, active guide and pause kept).
- Native #SQE-GUIDE-PACK v1 pack import by paste: strict JSON, full preview, explicit conflict choice, fragments in any order, quarantine, atomic import, chunked analysis.
- Execution engine: multi-action steps, precise quest objectives, ternary conditions (unknown is never assumed), prerequisites and cross-guide dependencies, persistent objectives and groups, optional steps, bounded loops, transitions; reaching a point never completes a quest. Tracker: checked actions, counters, block reason, "Done" and "Skip…".
- Languages: FR, EN or bilingual packs, source-language fallback, NPC names in the client language, translations added later without touching progress (#SQE-PACK-TEXTS v1, localize_pack.py).
- AI export v2 (#SQE-EXPORT v2): quick, extended or full targeted, seven request types, explicit unknowns, prerequisite closure, realignment diagnosis. The v1 text export remains.
- Reversible AI patches (#SQE-GUIDE-PATCH v1): strict local validation, preview, apply on click, undo, redo, back to previous state, journal; the original guide is never modified.
- Realignment: gaps with evidence, three options ranked by an explained score, catch-up route through verified links only, revalidated resume, restore; strategy choice (strict, realign, AI-optimised).
- Offline tools (Python): pack validation, preparation and fragments, route conversion, translations, adapter registry for protected files with a fictional test profile (no compatibility with a real file claimed before acceptance). Published JSON schemas.
- Options use dropdowns; new "Guides (2.0 engine)" section. Diagnostic: engine status.
- Fix found by load tests: chunked analysis of a big pack no longer stops (Lua 5.1).

## 1.7.8 — November 2026
- Several targets: one Target button per name, stacked under the tracker (up to 4), each with its own raid marker shown on the button.
- Key bindings for targets 2, 3 and 4.

## 1.7.7 — November 2026
- Same style as Gold Lens and Photo Mode: full-width flat tabs (icons kept), gold active tab; size buttons as game red buttons.
- Several targets on one step: each click on “Target” moves to the next name with a different raid marker; the button shows “Target (2/3): name”.
- AI prompt: list all the different creatures of a step in target:, most important first.

## 1.7.6 — November 2026
- Raid marker: the /click route (1.7.5) did nothing in game. The Target macro now uses the game's /tm command (“/tm 0” then “/tm n”, only when a target was found); clicking twice keeps the marker.
- The Target tooltip now opens below the button so it no longer hides the tracker.

## 1.7.5 — November 2026
- Fix: “Target” triggered the “blocked from an action only available to the Blizzard UI” popup. SetRaidTarget is protected on Forever; the marker is now set through the player's own click (secure macro ending with /click on a secure raidtarget button, only when a target was found).
- New test: no direct call to a protected function in the add-on code.

## 1.7.4 — November 2026
- Export tab: all bottom buttons on a single row; “Back to export” replaces “Refresh” while a text is shown.
- The window's minimum width follows the real button widths, so the row never wraps.

## 1.7.3 — November 2026
- Guide title: the AI prompt now requires a title: line (“Zone - goal (lvl min-max)”), used automatically as the guide name.
- If the AI omits it, the add-on builds one from the main zone and level range.

## 1.7.2 — November 2026
- “Size” buttons at the top of the window, like Gold Lens: “-” / “+” (10 % steps, 60–150 %), “100 %” restores normal scale, default size and recentres the window. Saved account-wide.
- The window can no longer exceed the screen (saved size clamped on open, resizing bounded).
- Rescue command /shadsun reset: window and tracker back to default size and place.
- Route tab: “Save as guide” adds the pasted route to the Guides tab under a chosen name without starting it.

## 1.7.1 — November 2026
- Tracker resizable both ways; extra height shows more upcoming steps.
- “Pause” button (/shadsun pause): TomTom's arrow returns to its previous target; “Resume” points it back to the step. Stop also restores it.
- “Target” places a raid marker (star by default, configurable) on the step's NPC or creature.

## 1.7.0 — November 2026
- Single tabbed window (Export, Route, Guides, Options); bundled action icons (Media folder).
- Guides tab: library of 30 guides per character with progress; resume, view, rename, duplicate, copy, stop, delete.
- Steps already done are skipped; next-steps preview; “Ask the AI what's next”; edit a step / add a step here; sound and message; hide tracker in combat or instances; all steps on the world map (TomTom).
- “Target” secure button and key binding (/targetexact), from the new `target:` field or QuestieDB; updated out of combat only.

## 1.6.0 — November 2026
- Fixed pasted routes: WoW edit boxes turn « | » into « || »; lines were split wrongly. Unsupported glyphs (→, ≈, emoji…) replaced or removed.
- The TomTom arrow follows the route first (re-applied when another add-on retargets it; option).
- Flights without coordinates point to the nearest friendly flight master (QuestieDB); flight, boat and hearth steps advance on reaching the destination zone.
- New Gold Lens-style interface: dark gold-bordered windows, flat icon buttons; resizable route and export windows; full wrapped step text; tracker with icon, progress bar and adjustable width; easier pasting with auto-analysis.

## 1.5.0 — November 2026

### Route (new)
- Route window: paste an AI answer (`#SQE-ROUTE v1` … `#END` block, or the French `#SQE-ITINERAIRE v1` … `#FIN`), analyse, check, reorder, delete, start. Fallback for plain `/way` lists.
- One step tracked at a time: TomTom waypoint (arrow on the current step) or native map pin.
- Auto-advance on arrival (10–40 yd) or from the linked quest (accepted, objectives complete, turned in).
- Movable on-screen tracker; key bindings for next / previous / window.
- Up to 10 saved routes per character, restored after `/reload`; new export category “Current route”.
- “AI instruction” button and command.

### QuestieDB
- When installed: quest level, turn-in and objective positions (map + Forever coordinates); fills route steps without coordinates.

### Languages
- French and English interface and export, automatic or manual (`/shadsun lang`), zone names in both languages, cited-maps reference table.

### Fixes
- Forever keyring (container -1) exported again; grammar codes resolved; realm fallback; percentages rounded; weapon damage parsed.

## 1.4.0 — November 2026

### Fixes
- Carried bags: the bank (container -1) no longer appears; keyring recognized (-2).
- Startup: falls back to `GetAddOnMetadata` when `C_AddOns` is missing.
- Professions: every learned profession is listed, not only five.
- Flight points: a corrupted record no longer breaks the section.
- `/shadsun RÉSUMÉ` (accented capitals) recognized.

### Added
- `/shadsun diag` and Diagnostic button: client, locale, available APIs, captured errors, last export timing.
- Classic API fallbacks: talents, cooking recipes, reputations, add-on list.
- Bindings show the localized command label.
- SavedVariables schema 2 with validation and repair on load.

### Interface
- Movable window, position saved per character.
- Buttons sized to their label; no overflowing text.
- Clickable category labels with descriptive tooltips.
- Status line with categories, lines, characters and estimated tokens.
- Minimap: left-click toggles the window, right-click opens the menu.

### Performance
- Sections cached for 20 s; Refresh rebuilds everything.
- Cooking capture throttled.
