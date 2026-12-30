# HUD Look Build & Execution Plan

Breaks down [HudLookDesign.md](HudLookDesign.md) into 7 sessions. Any future
session can pick up the next unchecked item whose dependencies are `[x]`,
verify it, and check it off. Only the orchestrator changes checkboxes.

Layout source: [Mockups/ui/hud.html](Mockups/ui/hud.html). It is drawn at
1920 x 1080, the same size as the game viewport, so its pixel numbers can be
used as they are. Open it with `#card`, `#menu`, `#saves`, `#settings` or
`#credits` at the end of the address to see each screen.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to
   run together. No tag = one at a time, in order.
3. **Verification after every session** (Godot =
   `& "C:\Godot\Godot_v4.8-stable_win64.exe"`):
   - `--headless --editor --quit --path .`
   - `--headless --path . res://Tests/smoke_test.tscn 2>&1 | Select-Object -Last 50`
4. `[VISUAL CHECK]` sessions: a clean headless run earns `[~]`; the user looks
   and confirms; only then `[~]` becomes `[x]`.

### Status states

- `[ ]` Not started, or verification failed.
- `[~]` Implemented and headless-clean, waiting for the user to look.
- `[x]` Finished and verified.

### Rules for every session

- Tabs for indentation; no new code comments (see `AGENTS.md`).
- Do not change the track, the background, the garage screen, prices, income,
  boost or race behaviour.
- Font stays Silkscreen.

## Dependency & Parallelism Map

```text
1.1 Art pieces
  -> 1.2 Theme and shared window
       -> 2.1 Race screen
            -> [group A] 2.2 Kart panel
                         3.1 Main menu and credits
                         3.2 Save slots
                         3.3 Settings
                  -> 4.1 Screenshots and final check
```

## Phase 1: Shared kit

### [x] Session 1.1: Art pieces
- **Depends on:** None
- **Files to create:**
  - `Content/Art/UI/bar.png`, `tall.png`, `window.png`, `big.png`,
    `gauge_empty.png`, `gauge_full.png` (and their `.import` files)
- **Files to modify:** None
- **Tasks:**
  1. Start from the pieces in `Design/Mockups/ui/kit4/`.
  2. Remove magenta fringe: no visible pixel may be pink, and pixels outside the
     piece are fully transparent.
  3. Save `big.png` scaled from 285x93 to 190x62 (nearest neighbour), so its
     nine-slice border (fixed edges around a stretchable middle) is 16 px, as in
     the mockup.
  4. Import as lossless with no mipmaps.
  5. Keep any helper script in the temp folder, not in the project.
- **Done criteria:** 6 files exist; a pixel count of visible magenta-like pixels
  (red and blue above 180, green below 90, alpha above 0) is 0 for each; editor
  scan is clean.

### [x] Session 1.2: Theme and shared window
- **Depends on:** 1.1
- **Files to create:**
  - `Scenes/UiWindow.tscn`
- **Files to modify:**
  - `Resources/UI/RaceTheme.tres`
- **Tasks:**
  1. `PrimaryButton`: `StyleBoxTexture` using `big.png`, 16 px margins, bold,
     white text. Hover is brighter; pressed moves down 3 px.
  2. Default `Button`: dark box, fill `#2a303a`, 4 px border `#aab2bd`, 4 px
     outer edge `#0d0f12`, same hover and pressed behaviour.
  3. Add type variations `DarkField` (same dark box, for a `PanelContainer`) and
     `DimLabel` (font colour `#9aa4b2`).
  4. `UiWindow.tscn`: full-screen shade (black, 50% alpha) that blocks clicks,
     `window.png` at x 580, y 132, size 760 x 816, and a `TitleLabel` at
     (6, 6) size 340 x 76 inside it, bold 32 px (24 px for titles over 10
     letters). Content is added by each menu as children of a node named
     `Body`.
  5. Do not remove theme types that scenes still use; later sessions stop using
     them.
- **Done criteria:** Verification is clean. Run `Tests/shot_garage.tscn` before
  and after: the garage screenshot is unchanged (the garage can fall back to
  this theme; if it changed, set the old style in `GarageTheme.tres` and report
  it).

## Phase 2: Race screen

### [~] Session 2.1: Race screen `[VISUAL CHECK]`
- **Depends on:** 1.2
- **Files to modify:**
  - `Scenes/main_view_ui.tscn`
  - `Scripts/MainViewUi.gd`
  - `Scripts/GameEvents.gd`
  - `Scripts/MainMenu.gd`
  - `Tests/audio_check.gd`, `Tests/cinematic_check.gd` (only if they depend on
    what the HUD button used to open)
- **Tasks:**
  1. Money bar: `bar.png` at (24, 24), 920 x 139. `$` 64 px `#ffd04a`, money
     42 px, income per minute 28 px with small `/MIN`, kart count 28 px with
     small `KARTS`. Positions from `hud()` in the mockup.
  2. Remove the laps total: its nodes, `lapsLabel`, `laps`, `OnLapCompleted`
     and `_update_laps_label`.
  3. Money text is now white; the pay flash must tween back to white.
  4. Boost gauge: `gauge_empty.png` at (701, 890), 517 x 163, with
     `gauge_full.png` on top, clipped from the left so the shown width matches
     the mockup's `fill()` (6.5% empty, 93.5% full). Tab text
     `BOOST X1.40`, number in `#ffd04a`. Replace `boostBar` with this.
  5. Menu button: keep the node name `SettingsButton`; dark, at (1794, 24),
     102 x 102, three-line symbol. It emits a new
     `GameEvents.MainMenuButtonPressed`; `MainMenu` connects it to `OpenMenu`.
  6. Track view button: dark, under the menu button, right edges aligned.
  7. Hint line: small `DarkField` box bottom left; keep its texts.
  8. Pit buildings: hover sign reads `GARAGE`, plus a 4 px white outline on
     hover around the building (the mockup box is 242 x 112 at (705, 378) for
     the GP building). Hide the outline wherever the sign is hidden.
  9. Opening the garage hides every new HUD part, as today.
- **Done criteria:** Verification, `Tests/nested_tracks_test.tscn` and
  `Tests/cinematic_check.tscn` pass.
- **Visual check:** Hold to boost: the segments fill and drain. Hover the pit
  building: outline and GARAGE sign; click opens the garage. The three-line
  button opens the main menu. Passing still flashes the money.

### [ ] Session 2.2: Kart panel `[PARALLEL GROUP A]` `[VISUAL CHECK]`
- **Depends on:** 1.2, 2.1
- **Files to modify:**
  - `Scenes/FollowInfoPanel.tscn`
  - `Scripts/FollowInfoPanel.gd`
- **Tasks:**
  1. `tall.png` at (1527, 160), 369 x 648. Positions from the `card` block of
     the mockup (its `y()` multiplies by 1.35).
  2. Tab: class name. Top field: `LAP n`. Large box: speed with `SPEED` under
     it. Three fields: fuel %, tyres %, weight in kg. Fuel and tyre text turn
     `#ff5a5a` at 25 or lower.
  3. Seven rows: corners, throttle, late braking (label `BRAKING`),
     slipstream, consistency, aggression, form.
  4. Drop the top and corner speed records, tyre care and both progress bars.
     Keep `set_target` and `set_suppressed` unchanged.
- **Done criteria:** Verification and `Tests/diag_follow.tscn` pass with no
  script errors.
- **Visual check:** Click a kart: all fields are filled, nothing is cut off;
  Esc closes it.

## Phase 3: Menus

### [ ] Session 3.1: Main menu and credits `[PARALLEL GROUP A]` `[VISUAL CHECK]`
- **Depends on:** 1.2, 2.1
- **Files to modify:**
  - `Scenes/MainMenu.tscn`, `Scripts/MainMenu.gd`
  - `Scenes/CreditsMenu.tscn`, `Scripts/CreditsMenu.gd`
  - `Tests/credits_smoke.gd` (only if node paths changed)
- **Tasks:**
  1. Both use `UiWindow.tscn`. Titles `RACE CIRCUIT` and `CREDITS`.
  2. Main menu: red Play 500 x 110 at (130, 170), then dark Change save,
     Settings, Credits, Quit, 500 x 80, from y 316 in steps of 104 (window
     positions). Keep the Play/Resume text and when Change save is shown.
  3. Remove the kerb strips, subtitle and `_apply_kerb_strips`. Leave
     `MenuArt.gd` alone.
  4. Credits: names and engine as in the mockup, built from the existing
     `CREDITS` and `FOOTER_LINES`; red Done.
- **Done criteria:** Verification and `Tests/credits_smoke.tscn` pass.
- **Visual check:** Open and leave both screens with the mouse and with Esc.

### [~] Session 3.2: Save slots `[PARALLEL GROUP A]` `[VISUAL CHECK]`
- **Depends on:** 1.2
- **Files to modify:**
  - `Scenes/SaveSlotsMenu.tscn`, `Scripts/SaveSlotsMenu.gd`
  - `Tests/save_test.gd` (only if node paths changed)
- **Tasks:**
  1. Use `UiWindow.tscn`, title `CHOOSE A SAVE`. Three dark rows 610 x 144 from
     (75, 140) in steps of 170: money 40 px, `n KARTS - date` in `DimLabel`
     (`TODAY` for today, else like `26 DEC`), small Copy and Delete, red Play
     160 x 80. Drop the circuit name.
  2. Empty slot: `EMPTY` with red New Game. Damaged and too-new slots keep
     their messages. Copy mode keeps its "which slot?" line and Copy Here.
  3. Keep the node names `Slot%d`, `Play`, `Copy`, `Delete`, `CopyHere`.
  4. Delete and overwrite questions: small dark window with a red Yes.
- **Done criteria:** Verification and `Tests/save_test.tscn` pass.
- **Visual check:** Copy, delete (cancel and confirm), New Game, Back, Esc.

### [~] Session 3.3: Settings `[PARALLEL GROUP A]` `[VISUAL CHECK]`
- **Depends on:** 1.2
- **Files to create:**
  - `Scripts/CycleButton.gd`, `Scripts/BlockSlider.gd`
- **Files to modify:**
  - `Scenes/SettingsMenu.tscn`, `Scripts/SettingsMenu.gd`
- **Tasks:**
  1. `CycleButton` (new name: a button showing `< value >`; a click on the left
     half goes back, on the right half forward, wrapping). It offers
     `add_item`, `select`, `selected`, `item_count` and `item_selected(index)`.
  2. `BlockSlider` (new name: an `HSlider` drawn as 10 blocks, filled
     `#e8244c`, empty `#2a303a`), `step` 10, click and drag as usual.
  3. Use `CycleButton` for Display, Window size and VSync (OFF, ON), replacing
     the dropdowns and the checkbox. Window size stays disabled in fullscreen.
  4. Use `BlockSlider` for the three volumes; remove the percent labels. A
     saved value such as 55 shows as the nearest block.
  5. `UiWindow.tscn`, title `SETTINGS`, dark Reset, red Done, positions from
     `settings` in the mockup. Saved keys in `settings.cfg` do not change.
- **Done criteria:** Verification passes; `Tests/audio_check.tscn` passes.
- **Visual check:** Change each row, close, restart: values are kept. Reset
  works. Esc closes.

## Phase 4: Check

### [ ] Session 4.1: Screenshots and final check `[VISUAL CHECK]`
- **Depends on:** 2.2, 3.1, 3.2, 3.3
- **Files to modify:**
  - `Tests/shot_ui.gd`
  - `Design/HudLookDesign.md` (status line only)
- **Tasks:**
  1. Run `Tests/shot_ui.tscn` (not headless) with an output folder; fix the
     script if node paths moved.
  2. Take the race screen at 1280 x 720 too.
  3. Compare each screen with the mockup; report differences instead of fixing
     them here.
- **Done criteria:** Screenshots for menu, race, follow, saves, settings and
  credits exist; money, income and boost are readable at 1280 x 720; no panel
  covers the pit building or start line; all verification commands pass.
- **Visual check:** Play for a few minutes and compare with the mockup.

## Future improvements (not sessions)

- Scenery and in-world signs: parked in the design.
- Speed records and tyre care in the kart panel: no room in the mockup.
