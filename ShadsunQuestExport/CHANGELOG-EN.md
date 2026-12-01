# Changelog — Shadsun Quest Export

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
