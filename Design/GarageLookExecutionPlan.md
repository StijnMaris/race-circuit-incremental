# Garage Look Build & Execution Plan

Breaks down [GarageLookDesign.md](GarageLookDesign.md) (vision: [GameVision.md](GameVision.md)) into 9 sessions. The intended look is [Mockups/play.html](Mockups/play.html). Any session can pick up the next unchecked item whose dependencies are `[x]`. Only the orchestrator changes checkboxes.

## Starting point (checked 2026-12-28)

- A **smooth** version of the pinned blueprints is already in the working tree, not committed: `GarageTheme.tres`, `UpgradeButton.tscn/.gd`, `UpgradesMenu.tscn/.gd`, `LevelPips.gd`, `wall.gdshader`, the `.svg` files in `Content/Art/Garage/` and the Nunito font. This plan changes that version into the pixel art one; it does not start over.
- **Before session 1.1: the user commits (or approves committing) that work**, so every step can be undone.
- `Tests/tree_layout_test.tscn` on the real tree today: 83 upgrades, `crossing_count=0`, `edge_tile_hit_count=0`, closest cards 260 px apart. Measured with the old card size and with ropes going from card centre to card centre.
- The project runs at 1920 x 1080.

**Decided 2026-12-28:** the reveal rules stay, so no card is ever Locked. Sessions 3.1 and 3.2 build four states (can buy, too expensive, maxed, unknown); skip the padlock, the "LOCKED" band and "Buy X first".

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = no shared files, safe to run together. No tag = one at a time, in order.
3. **Verification after every session:**
   - `& "C:\Godot\Godot_v4.8-stable_win64.exe" --headless --editor --quit --path . 2>&1 | Select-Object -Last 30`
   - then `& "C:\Godot\Godot_v4.8-stable_win64.exe" --headless --path . res://Tests/smoke_test.tscn 2>&1 | Select-Object -Last 50`
   - Clean means no script errors and the same smoke results as before the session. The "resources still in use at exit" message was there before this plan.
4. `[VISUAL CHECK]` sessions: a clean run earns `[~]`; only the user's confirmation makes it `[x]`.
5. Follow `AGENTS.md`: tabs, typed code, no comments that repeat the code. Reasons for numbers go in `Design/TuningNotes.md` (session 4.1).

### Status states

- `[ ]`: not started, or failed and needs fixing.
- `[~]`: built and clean, waiting for the user to look. Satisfies no `Depends on:`.
- `[x]`: finished and verified.

## Dependency & Parallelism Map

```text
Phase 1: Foundations
  ├── [1.1] Game-ready art                 [GROUP A]
  ├── [1.2] Screenshot and timing test     [GROUP A]
  └── [1.3] Do big cards and ropes fit?    [GROUP A]   <- stop here if it fails
            │
            ▼
Phase 2: Pieces
  ├── [2.1] Theme                          [GROUP B]  needs 1.1
  ├── [2.2] Rope node                      [GROUP B]  needs 1.1, 1.3
  └── [2.3] Upgrade icons                  [GROUP B]  needs 1.1
            │
            ▼
Phase 3: The screen
  ├── [3.1] The card                       needs 1.2, 2.1, 2.3
  └── [3.2] Ropes, wall, bar and clipboard needs 2.2, 3.1
            │
            ▼
Phase 4: Finish
  └── [4.1] Speed check and clean-up       needs 3.2
```

3.1 and 3.2 run in order because the menu places ropes using functions the card gains in 3.1.

## Phase 1: Foundations

### [x] Session 1.1: Game-ready art `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:**
  - `Content/Art/Garage/parts/rope_open.png`, `rope_locked.png`, `rope_path.png`, `rope_shadow.png`, `ring.png`
- **Files to modify:**
  - `Content/Art/Garage/cards/`, `icons/`, `parts/` (replace the first cut), and their `.import` files
  - `Content/Art/Garage/props/`, `extra/` (delete: unused, copies stay in `Design/Mockups/art_hd/`)
- **Tasks:**
  1. Copy `cards`, `icons` and `parts` from `Design/Mockups/art_hd/` over the same folders in `Content/Art/Garage/`. Leave the `.svg` files and the original `.jpeg` files alone.
  2. Draw the rope tiles with a one-off Godot script kept outside the project. Each is 12 px high and repeats sideways: 3 px dark edge, 6 px twisted core of 3 px blocks, 3 px dark edge. Colours (edge, light, dark): open `#2b0705 #f0503a #b3231a`; path `#2b1c00 #ffe65c #e8a100`; locked `#17120f #8b929b #6a7078`. `rope_locked` is 30 px wide with the second half empty, so it reads as dashes. `rope_shadow` is a solid 6 px core of `#0a0300` at 45%.
  3. `ring.png`: 18 x 18, dark `#17120f` ring with a brass `#ffcf4a` face and a dark hole.
  4. Import, then turn on mipmaps (smaller ready-made copies, so pictures do not flicker when zoomed out) for all PNGs in the three folders and import again.
- **Done criteria:** 4 cards, 41 icons and 17 parts load without errors; `panel.png` is 560 x 960 and cards are 224 x 224; no pink pixels (red and blue both more than 70 above green) in any PNG.

### [x] Session 1.2: Screenshot and timing test `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:**
  - `Tests/shot_garage.gd`, `Tests/shot_garage.tscn`
- **Files to modify:** None
- **Tasks:**
  1. Follow `Tests/shot_economy.gd`: load `main.tscn`, open the garage, 40-second watchdog that quits, output folder from the command line.
  2. Set situations through `menu.upgradeManagerNode.levels` and `menu.OnMoneyChanged(amount)`, then `menu.RefreshAll()`; do not buy anything.
  3. Save four pictures: `start` (nothing owned), `states` (one view holding can-buy, can't-afford, maxed, locked and unknown cards), `path` (a deep upgrade selected with `SelectData`), `full` (everything maxed, zoomed out fully).
  4. Print the average time of 100 `RefreshAll()` calls, and the average frame time over 120 frames while moving `pan_offset` on the full tree.
- **Done criteria:** run with a window, all four pictures are saved and both numbers print. Record them here as the "before" numbers: RefreshAll `18.9` ms, frame `4.16` ms (looks like a 240 fps cap, so only a slowdown past it will show).

### [x] Session 1.3: Do big cards and ropes fit? `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Tests/tree_layout_test.gd`
- **Tasks:**
  1. Add `CARD_SIZE := Vector2(216, 244)` and check card overlap with real rectangles, including 8 px of space around each.
  2. Measure ropes as they will be drawn: from the needed card's top middle to the middle of the unlocked card's edge that faces it (its bottom edge when it sits higher, as nearly all do).
  3. Count ropes that touch a card they do not belong to, ropes that cross each other, and ropes that run over either of their own two cards. Print the names of any that do.
- **Done criteria:** the test prints `card_overlap`, `rope_card_hits`, `rope_crossings` and `rope_own_card_hits`. Target: all 0. **If any is above 0, stop and show the user the list before Phase 2**; the fix (spacing or card size) is their choice.

## Phase 2: Pieces

### [x] Session 2.1: Theme `[PARALLEL GROUP B]`
- **Depends on:** Session 1.1
- **Files to create:** None
- **Files to modify:**
  - `Resources/UI/GarageTheme.tres`
- **Tasks:**
  1. Replace Nunito with `Silkscreen-Regular.ttf` (body) and `Silkscreen-Bold.ttf` (bold). Sizes: heading 32, money 36, card name 22, card band 25, body 21, small 20, buy button 29.
  2. Card styles from pictures: `CardNormal`, `CardBuy`, `CardMax`, `CardLocked` (type `Panel`).
  3. Band styles (type `Panel`): `BandBuy` `#38c94a`, `BandPoor` `#260d12`, `BandMax` `#ffc81f`, `BandLocked` `#23282f`. Matching text colours under `Garage`: `band_buy` `#04230a`, `band_poor` `#ffb0a6`, `band_max` `#3a2600`, `band_locked` `#c3c8ce`; also `band_fill` `#8b2a33`.
  4. `HudBar` uses `plank.png` (ends 60 px, not stretched); `Button` uses `button_cream.png`; `PrimaryButton` uses `button_orange.png`, and `button_grey.png` when disabled; `PanelContainer` uses `panel.png` unstretched with inner margins left 84, top 142, right 78, bottom 78.
  5. Status line styles `StatusBuy`, `StatusPoor`, `StatusMax`, `StatusLocked` (type `Label`) with the mockup's colours.
  6. Keep every style name the scenes use today, so nothing breaks before 3.1 and 3.2.
- **Done criteria:** verification is clean and the garage opens without missing-style errors. It will look half-finished until 3.2.

### [x] Session 2.2: Rope node `[PARALLEL GROUP B]`
- **Depends on:** Sessions 1.1, 1.3
- **Files to create:**
  - `Scripts/GarageRopes.gd`
- **Files to modify:** None
- **Tasks:**
  1. `class_name GarageRopes extends Node2D` with `enum RopeState { HIDDEN, LOCKED, OPEN, PATH }`.
  2. `add_rope(from: UpgradeData, to: UpgradeData, start: Vector2, end: Vector2) -> void` builds one rope: a shadow line moved 3 px right and 8 px down, the rope line (12 px wide, tiled picture, as `_make_string` does today), and a ring at `end`.
  3. `set_state(from: UpgradeData, to: UpgradeData, state: RopeState) -> void` swaps the picture and does nothing when the state is unchanged. Yellow ropes draw over red, red over grey.
  4. `set_zoom(zoom: float) -> void` keeps ropes at least 1.5 px wide on screen.
  5. `clear() -> void` and `has_ropes() -> bool`.
- **Done criteria:** the editor scan registers `GarageRopes`; a temporary scene outside `Tests/` with one rope per state runs without errors and is removed afterwards.

### [x] Session 2.3: Upgrade icons `[PARALLEL GROUP B]`
- **Depends on:** Session 1.1
- **Files to create:** None
- **Files to modify:**
  - `Resources/UpgradeDatabase.tres` (only icon paths and the 12 icon lines below)
- **Tasks:**
  1. Point every `res://Content/Art/Icons/<name>.svg` line at `res://Content/Art/Garage/icons/<name>.png`. The names match one to one.
  2. Give the 12 money upgrades their own pictures: `EcoSponsorStickers` sponsorship, `EcoTracksideBanners` venue, `EcoMerchandise` lap_pay, `EcoTvDeal` and `EcoWorldBroadcast` awareness, `EcoTitleSponsor` sponsor, `EcoOvertakeBonus` overtaking, `EcoHighlightReel` pass_pay, `EcoPitShop` pit_pay, `EcoTyreSupplier` tyre_crew, `EcoFuelSupplier` fuel_rig, `EcoPerfectStop` tyre_fast.
  3. Leave car purchases alone; they show the car's own picture.
- **Done criteria:** all 83 upgrades load with an icon; `git diff` shows only icon lines; `Tests/economy_upgrades_test.tscn` gives the same result as before.

## Phase 3: The screen

### [x] Session 3.1: The card `[VISUAL CHECK]`
- **Depends on:** Sessions 1.2, 2.1, 2.3
- **Files to create:**
  - `Scripts/CornerBrackets.gd` (`class_name CornerBrackets extends Control`, draws four white corners, 36 px long and 6 px thick)
- **Files to modify:**
  - `Scenes/UpgradeButton.tscn`, `Scripts/UpgradeButton.gd`
- **Tasks:**
  1. Resize the card to 216 x 244, centred on its position. From top to bottom: name (22 px, two lines), class stripe, 88 x 88 icon, `LevelPips`, and a 42 px band 13 px from the bottom and sides.
  2. Show states as in the design table:
     - `AVAILABLE`, affordable: `CardBuy`, "BUY $90", red pin.
     - `AVAILABLE`, too expensive: `CardNormal`, duller icon, "$130" over a red fill as wide as money divided by cost, red pin.
     - Maxed: `CardMax`, "MAXED", gold pin, rosette.
     - Locked: `CardLocked`, padlock instead of the icon, "LOCKED", grey pin.
     - `MARKED`: `CardLocked`, `???`, question mark, "UNKNOWN", grey pin.
  3. Add `set_progress(ratio: float) -> void` for the red fill.
  4. Add `const CARD_SIZE := Vector2(216, 244)`, `card_rect() -> Rect2` and `ring_offset(toward: Vector2) -> Vector2` (middle of the edge facing `toward`). Keep `pin_offset()`, now returning the needle's tip.
  5. Pins get `z_index = 2`, so ropes at `z_index = 1` pass under them.
  6. Selected: corner brackets. Hovered: slightly brighter. The whole card is clickable, not just the icon.
  7. Move the track tag ("KART 4/8") to a paper label on the card's left edge, clear of the pin, bottom ring and band.
- **Done criteria:** verification is clean, the smoke run still prints `SMOKE zoom click_ok=1`, and `Tests/shot_garage.tscn` shows all five states. No name of the 83 is cut off: the session prints any that need more than two lines or do not fit.
- **Visual check (user):** press F5 and open the garage. Say which cards you can buy, cannot afford, have maxed and have locked, without clicking.

### [x] Session 3.2: Ropes, wall, bar and clipboard `[VISUAL CHECK]`
- **Depends on:** Sessions 2.2, 3.1
- **Files to create:** None
- **Files to modify:**
  - `Scenes/UpgradesMenu.tscn`, `Scripts/UpgradesMenu.gd`, `Content/Art/Garage/wall.gdshader`
- **Tasks:**
  1. Attach `GarageRopes` to `Connections`, set `z_index = 1`, and give the top bar, its labels and buttons, the hint and the detail panel `z_index = 3`.
  2. Replace `GenerateConnections`, `_make_string` and `_string_width`: build ropes once, then only call `set_state`. Keep today's rule that upgrades without a requirement hang from `BasePayStep`.
  3. Rope states: `HIDDEN` when the card is hidden, `LOCKED` for locked and unknown cards, `OPEN` for available and owned ones, `PATH` for every rope from the selected card back to `BasePayStep`, through all requirements.
  4. Use `UpgradeNode.CARD_SIZE` and `card_rect()` in place of `NODE_BLOCK_RADIUS` and the `192.0` values. Set `PANEL_WIDTH` 568 and `TOP_BAR_HEIGHT` 100; use them in `_ensure_layout_positions` instead of 896 and 720.
  5. Pass `set_progress(money / cost)` to each card in `RefreshAll`.
  6. Wall: `wall.png` as the tile, `tile_size` 512 x 512; add `darken` (0.5) and a warm light in the middle of the visible wall to the shader.
  7. Clipboard: `panel.png` at 560 x 960, 8 px from the right edge and 12 px below the bar. Order: name, icon (136 px), level marks, description, effect, income, track, status line, buy button.
  8. Status line: "You can buy this", "$N more needed", "Fully upgraded", or "Buy X first" naming only the requirements still missing. It replaces the old requirement label. The button shows the price when too expensive, and keeps "Hire kart", "Open track" and "Fit part".
- **Done criteria:** verification is clean; the four pictures are saved; no text leaves the clipboard for any of the 83 upgrades (the session checks each one's height); dragging, zooming, Zoom to Next, Reset View, Close and Esc all still work.
- **Visual check (user):** press F5 and open the garage. Select a card high in the tree and follow the yellow rope to the start. Zoom fully out and drag around: nothing should flicker. Compare with `Design/Mockups/play.html`.

## Phase 4: Finish

### [x] Session 4.1: Speed check and clean-up

Done 2026-12-28: RefreshAll `5.1` ms, frame `3.39` ms. `save_test`, `economy_upgrades_test` and `tree_layout_test` pass; `nested_tracks_test` has 2 zoom failures that also happen at `1ab05de`, before this plan.
- **Depends on:** Session 3.2
- **Files to create:** None
- **Files to modify:**
  - `Design/TuningNotes.md`, `Design/GarageLookDesign.md`
  - Delete, only if a search finds no use left: the `.svg` files in `Content/Art/Garage/`, the 41 replaced `.svg` files in `Content/Art/Icons/`, the Nunito font files, and all their `.import` files
- **Tasks:**
  1. Run `Tests/shot_garage.tscn` again and compare with the "before" numbers from 1.2.
  2. Run `save_test`, `economy_upgrades_test`, `nested_tracks_test` and `tree_layout_test`.
  3. Search for each file before deleting it, then import and run the smoke test again.
  4. Write the reasons for card size, rope width, wall darkening and mipmaps in `TuningNotes.md`; mark the design as shipped.
- **Done criteria:** `RefreshAll` and frame time are no slower than before (more than 10% slower means stop and report); all four tests pass; no missing-file errors.

## Open questions (they do not block the build)

- Do the car pictures look right on blueprint paper? Judge at 3.1.
- Is an eye good enough for TV Deal and World Feed? A new picture can be dropped in later.

## Future improvements (not sessions)

- Move the original `.jpeg` sheets out of `Content/`, so they do not end up in the exported game.
- "Ready in N seconds" on the status line: needs a reliable income-per-second number in the garage.
- HUD and menus in the same style, once the garage has been judged in play.
