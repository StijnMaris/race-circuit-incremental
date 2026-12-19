# Finished TODO items

Done items moved out of `TODO.md` on 2026-12-19, grouped by the section they were in. Add newly finished items at the bottom with their date.

## Next (safe alongside racing-line work)

- [x] Fix the racing line follower: the kart body does not reliably follow the cruise path target (`_cruise_target_v`) through corners — it can trail toward the centre line or spin/slide in tight corners even with events off (F5 toggle). Guide lateral lookahead trades off phase shift vs body anticipation (tested factors 0.0/0.18/0.35; see `Baselines/RacingLineBaselines.md` Session 3.6 addenda, `Tests/diag_follow.gd`, `Tests/diag_spin.gd`). Fix the follower/body steering, not by smoothing the line. Status 2026-12-18: Session 5.1 final gate recorded; three-path cruise follow-up plan Sessions 1.1–4.1 complete, baselines in `Baselines/RacingLineBaselines.md` "Final (post-pass)" section. Tight-corner REJOIN remains documented as never finishing (`Design/ThreePathCruiseDesign.md`) — left as a known limitation, not a follower regression.
- [x] UI pass, first slice: shared theme/fonts/StyleBoxes for the HUD money label and upgrades menu — done 2026-12-16 (`Resources/UI/RaceTheme.tres`, Silkscreen font, project-wide Nearest pixel filtering; see `Design/ExecutionPlans/UIPassExecutionPlan.md`)
- [x] Racing line rework (2026-12-19): 3 fixed lanes replaced by one smooth minimum-curvature line per track; each kart drives its own version (class base + per-driver variation); body steers at a pursuit point ahead of itself. Measured: body offset error 7 -> 1.8 px (Mugello), 15 -> 1.4 px (generated); line on the inside at 63/72 Mugello apex slices (was 0). Still to do: playtest feel, tune variation size (`Kart.LINE_*_SPREAD`, class `line_*` values).

## After racing line (don't touch CircuitBuilder/CircuitGenerator/Economy yet)

- [x] Core loop stage 1: let the player choose the next kart class (Rental vs Sport) instead of auto-cycling classes by kart count (`Track.gd` _spawn_kart). Done 2026-12-17: auto-cycling removed (default spawn class is now `RentalKart`; player choice via buy tiles is the only way to get other classes); `catalogue_playtest.gd` fixed to unpause the tree and now measures real income/passes (window C: 2 passes in 4 min when a Sport joins). Visual check confirmed (Sport merges from pit lane; pace tiles read).
- [x] Add more upgrades to the UpgradeDatabase — first slice built: `UpgradeDatabase.tres` now has 13 entries (Buy Rental/Sport/GT/Formula Kart, per-class Power+Corner kits for all 4 classes, Better Base Pay), replacing the old 10-entry chain (frozen per `Design/UpgradeCatalogueDesign.md`). Remaining catalogue growth is Stage-3-gated (see core-loop follow-ups: fuel/tyre/pit-ops).

## Tech / Polish (later)

- [x] Fix the boost Tween + one-shot Timer timing — replaced click+Timer boost with hold-to-boost: spool/release ramp in `Track.gd` (tuning in `ConfigData`: max multiplier/spool/release), boost scales top speed, acceleration and corner speed in `RaceSimulator.gd`, and holding boost over a corner's safe speed risks running wide/oversteer/spin (`_boost_risk_chance_per_sec`). Feel/tuning still to playtest.
- [x] UI pass for the whole game, beyond the first slice: rest of the HUD and menus on the shared theme — done 2026-12-16 (pixel-art re-skin: HUD, Garage menu/tiles/track controls, chequer/kerb motifs, kart-sprite tile icons; plan Tasks 1–10 in `Design/ExecutionPlans/UIPassExecutionPlan.md`, user-confirmed 2026-12-16)
- [x] Upgrade tree UI, first slice: computed radial layout with a shared income root, fog reveal driven by prerequisites, bounds-derived zoom/pan, cluster summary + lit path — done 2026-12-17 (plans `Design/ExecutionPlans/UpgradeTreeExecutionPlan.md` and `UpgradeTreeRadialPlan.md`, baselines `Baselines/UpgradeTreeRadialBaselines.md`)

## Core-loop follow-ups (2026-12-06, from Design/CoreLoopDesign.md)

- [x] Stage 1 — mixed-field test: Rental-vs-Sport next-kart choice with visible pit merge; compare passes/min all-Rental vs mixed, and note whether purchases are chosen to create passes. Done 2026-12-17: auto-cycling removed; playtest harness unpause-fixed and measures (window C: 2 passes/4 min when Sport joins); pit-merge visual check confirmed.
- [x] Upgrade catalogue pass: prioritise/cut the axes map in CoreLoopDesign (pace parts, fuel endurance, tyre durability, pit-ops count/speed, driver/staff, track, field/class, income/spectacle, meta) and record rejected axes with reasons in CoreLoopDesign — decided 2026-12-10 in Design/UpgradeCatalogueDesign.md (narrow phased core ~15 types, 5-tile first slice, cuts recorded there)
