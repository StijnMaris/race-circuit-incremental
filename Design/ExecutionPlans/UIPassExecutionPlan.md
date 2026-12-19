# UI Concept-Alignment Pass — Execution Plan

Goal: one shared look + owner (not driver) language across all player UI.
Source brief: planner audit 2026-12-12 (inventory in chat). Vision: `Design/GameVision.md`
(track owner, watch passes not the counter). Loop: `Design/CoreLoopDesign.md`.

## Decisions (user, 2026-12-12)

- Visual direction **A: pit-lane / timing board** — graphite `#1a1d22`, off-white
  `#e8e6df`, Rental amber `#e0a33c`, Sport teal `#3cc8c0`, marshal yellow `#f2c94c`.
- Font: Godot default font for now (no font assets exist); swap later if desired.
- Dev clutter: clean both — player hint loses F-key/cheat text (shown only in debug),
  "Track: Mugello >" switcher button becomes dev-only (F3 already switches).
- Boost: de-emphasise only (smaller/quieter HUD, owner wording). Mechanic untouched.

## Explicitly NOT changed (UI-only pass)

Economy values/income model, boost mechanic, upgrade costs/prerequisites, kart
spawn/class logic, race simulation, gameplay signals. Pass/pit popups and marshal
board are a later, separate game-feel task (TODO.md:45).

## Working-tree caution

Tree is dirty in all UI files (in-progress work). Every task: re-read files before
editing, never revert/stash/rewrite unrelated changes, minimal `.tscn` diffs,
never hand-edit `.uid` files.

## Tasks

- [x] **Task 1 — Shared theme foundation.** Create `Resources/UI/RaceTheme.tres`
  (palette A: Panel/Button/Label/ProgressBar colours + StyleBoxes, flat 4–6px radius,
  1px borders) and assign it to the root Control in `Scenes/main.tscn` so all UI
  inherits. No font files. Done: `--headless --editor --quit` clean, theme loads at
  runtime (smoke run), no behaviour change. No visual check needed beyond smoke.
- [x] **Task 2 — HUD first slice** [VISUAL CHECK]. `Scenes/main_view_ui.tscn`,
  `Scripts/MainViewUi.gd`. Replace code-built StyleBoxes with theme; "Cars"→"Karts";
  money no longer the dominant element; boost meter smaller/quieter + owner wording
  ("Hold to boost the field"); player hint only (remove F-key/cheat text). Remove the
  script's reach-in styling of `SwitchTrackButton` (Task 4 hides it). Done: headless
  scan + smoke clean, HUD fits 360×160 at 1080p. Depends on Task 1.
- [x] **Task 3 — Upgrades menu + tiles** [VISUAL CHECK]. `Scenes/UpgradesMenu.tscn`,
  `Scripts/UpgradesMenu.gd`, `Scenes/UpgradeButton.tscn`, `Scripts/UpgradeButton.gd`.
  Theme-driven chrome (stop hard-coding the palette in the three scripts); pit/garage
  wording: title "Garage", "Money"→"Earnings", buy button "Fit part" (kart buys keep
  their data names). Keep node-graph pan/drag and buy flow identical. Done: scan +
  smoke clean, menu opens/closes, purchase still works. Depends on Task 1.
- [x] **Task 4 — Track controls** [VISUAL CHECK]. `Scenes/track.tscn`, `Scripts/Track.gd`
  (UI parts only). Hide `SwitchTrackButton` by default (dev-only via F3; keep node +
  text-setting code harmless). Subtle hold-to-boost affordance on the track surface.
  No spawn/boost logic changes. Done: scan + smoke clean. Depends on Task 1.
- [x] **Task 5 — Debug-only dev text** [VISUAL CHECK]. `Scripts/MainViewUi.gd`,
  `Scenes/main_view_ui.tscn`. Dev key list (F1–F5, F4 cheat) in a separate label,
  hidden by default, toggled with F1 alongside the debug drawer. Done: default screen
  shows no dev text; F1 reveals it. Depends on Task 2.

## Pixel-art re-skin (user direction, 2026-12-16 — supersedes the look, keeps Tasks 1–4 wiring/wording)

Decisions: **A pixel-flavoured flat** (square StyleBoxes, thick stepped borders, hard
offset shadows, chequer/kerb racing motifs — no new texture art yet), **Silkscreen
font** (OFL, bundled + license file), **project-wide Nearest** texture filtering
(today: no setting, so pixel art is Linear-blurred), **2px chunky** pixel unit.
Palette gains track-sampled accents only (kerb red `#D93333`, pit yellow `#F2CC33`,
grass `#334229`). Full 9-slice texture kit = optional Task 9, only if the
user likes this direction. Tasks 2–4 `[~]` visual checks are re-done after Task 7/8.

- [x] **Task 6 — Pixel foundation** [VISUAL CHECK]. `project.godot` (default canvas
  texture filter = Nearest), `Resources/UI/fonts/` (Silkscreen Regular+Bold + OFL
  licence), `Resources/UI/RaceTheme.tres` (default_font = Silkscreen, square corners
  everywhere, 2px borders, hard 2px offset shadow, legible sizes). Done: scan + smoke
  clean, key HUD/menu strings measured to fit their panels at chosen sizes. No other
  behaviour change (Nearest affects kart/track sampling — intended, visual-checked).
- [x] **Task 7 — HUD pixel chrome/motifs** [VISUAL CHECK]. `Scenes/main_view_ui.tscn`
  (+ `Scripts/MainViewUi.gd` only if boost segmentation needs it). Chequered strip on
  HUD panel, kerb/pit-yellow boost styling; wording/wiring from Task 2 unchanged.
  Depends on Task 6.
- [x] **Task 8 — Garage menu + tiles pixel chrome** [VISUAL CHECK].
  `Scenes/UpgradesMenu.tscn`, `Scripts/UpgradeButton.gd` (style section only).
  Chequered top bar, square pixel tile borders (tier colours kept), timing-sheet
  detail panel; buy flow/pan/drag unchanged. Depends on Task 6.

Task 5 (debug-only dev text) still follows after the user confirms the HUD look.

## Garage menu bold pass — "Pit-lane overlay" (user direction, 2026-12-16)

User verdict on Tasks 6–8 look: menu still bland (font + chequer strip too tame).
Diagnosis (planner): opaque full-screen background hides the game (~95% flat
colour), sparse tiles in a huge field, thin low-alpha connection lines, 4 repeated
SVG icons (green wing ×4, car ×5), no garage/pit identity despite owning a pit-
building sprite and kart sprite. Chosen treatment reuses existing art only:
slightly transparent background (track/karts faintly visible), pit-building emblem +
yellow "Garage" sign plate, kerb stripes, kart sprite on kart-buy tiles, chunky
dashed-kerb connection lines, hazard-striped buy button. Behaviour/wording/input
unchanged; alpha is a one-property fallback if the track behind is too busy.

- [x] **Task 9 — Pit-lane chrome + background** [VISUAL CHECK]. New
  `Resources/UI/MenuArt.gd` (`class_name`, runtime-generated pixel textures in the
  `Kart.gd` puff-texture pattern: kerb dash, hazard tile, sign-plate style, pit
  crop region); `Scenes/UpgradesMenu.tscn` (ColorRect alpha 0.88, pit emblem
  TextureRect from `mugello pit pixel.png` crop, kerb strips topbar-bottom/screen
  edges/detail-panel bottom, hint plate); `Scripts/UpgradesMenu.gd` (apply art,
  yellow sign plate for title/detail name, hazard-striped solid-yellow buy button).
  Done: scan + smoke clean, buy/pan unchanged. Depends on Tasks 1–8.
- [x] **Task 10 — Tile + connection art** [VISUAL CHECK]. `Scenes/UpgradeButton.tscn`
  (icon plate behind icon, icon 108→84); `Scripts/UpgradeButton.gd` (6px tier band
  on top border, kart sprite `f1_pixel.png` for CAR_AMOUNT purchases via exported
  `kartIcon`, SVG kept for parts, cost 18px); `Scripts/UpgradesMenu.gd`
  (`GenerateConnections` only: 10px kerb-textured Line2D, TILE mode, tier colours,
  locked desaturated). Done: tier states still distinguishable, kart tiles show a
  kart, pan/drag/buy unchanged. Depends on Task 9.

## Verify (every task, centrally)

`& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit` then runtime smoke
(`Tests/smoke_test.tscn` headless with watchdog timeout). `[VISUAL CHECK]` tasks:
`[~]` after clean automated check, `[x]` only after user confirms the look.
