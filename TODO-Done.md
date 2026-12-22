# Finished TODO items

Done items moved out of `TODO.md` on 2026-12-19, grouped by the section they were in. Add newly finished items at the bottom with their date.

## Next (safe alongside racing-line work)

- [x] Fix the racing line follower: the kart body does not reliably follow the cruise path target (`_cruise_target_v`) through corners — it can trail toward the centre line or spin/slide in tight corners even with events off (F5 toggle). Guide lateral lookahead trades off phase shift vs body anticipation (tested factors 0.0/0.18/0.35; see `Baselines/RacingLineBaselines.md` Session 3.6 addenda, `Tests/diag_follow.gd`, `Tests/diag_spin.gd`). Fix the follower/body steering, not by smoothing the line. Status 2026-12-18: Session 5.1 final gate recorded; three-path cruise follow-up plan Sessions 1.1–4.1 complete, baselines in `Baselines/RacingLineBaselines.md` "Final (post-pass)" section. Tight-corner REJOIN remains documented as never finishing (`Design/ThreePathCruiseDesign.md`) — left as a known limitation, not a follower regression.
- [x] UI pass, first slice: shared theme/fonts/StyleBoxes for the HUD money label and upgrades menu — done 2026-12-16 (`Resources/UI/RaceTheme.tres`, Silkscreen font, project-wide Nearest pixel filtering; see `Design/ExecutionPlans/UIPassExecutionPlan.md`)
- [x] Racing line rework (2026-12-19): 3 fixed lanes replaced by one smooth minimum-curvature line per track; each kart drives its own version (class base + per-driver variation); body steers at a pursuit point ahead of itself. Measured: body offset error 7 -> 1.8 px (Mugello), 15 -> 1.4 px (generated); line on the inside at 63/72 Mugello apex slices (was 0). Still to do: playtest feel, tune variation size (`Kart.LINE_*_SPREAD`, class `line_*` values).

## After racing line (don't touch CircuitBuilder/CircuitGenerator/Economy yet)

- [x] Core loop stage 1: let the player choose the next kart class (Rental vs Sport) instead of auto-cycling classes by kart count (`Track.gd` _spawn_kart). Done 2026-12-17: auto-cycling removed (default spawn class is now `RentalKart`; player choice via buy tiles is the only way to get other classes); `catalogue_playtest.gd` fixed to unpause the tree and now measures real income/passes (window C: 2 passes in 4 min when a Sport joins). Visual check confirmed (Sport merges from pit lane; pace tiles read).
- [x] Add more upgrades to the UpgradeDatabase — first slice built: `UpgradeDatabase.tres` now has 13 entries (Buy Rental/Sport/GT/Formula Kart, per-class Power+Corner kits for all 4 classes, Better Base Pay), replacing the old 10-entry chain (frozen per `Design/UpgradeCatalogueDesign.md`). Remaining catalogue growth is Stage-3-gated (see core-loop follow-ups: fuel/tyre/pit-ops).

## Core-loop follow-ups

- [x] Bug (reported 2026-12-19): karts stop for their pit service at the end of the pit entry instead of in the pit box. Already fixed; closed 2026-12-20 on the user's word.

## Tech / Polish (later)

- [x] A1, seed hunt (2026-12-20): `Tests/diag_pass_stuck` repeats exactly (OvertakeCompleted=24 baseline on Mugello) when run with `--fixed-fps 60`. Fixes: `seed()`, mistakes off from takeover, frame-count waits, fixed per-frame delta, particle code on its own RNG (`Kart._effect_rng`, `EffectPool._effect_rng`).
- [x] RaceSimulator split follow-up (c) (2026-12-20): no-comments rule applied to `Scripts/Track/Sim/*.gd` (about 40 contract/trap comment lines kept, reasoning moved to `Design/TuningNotes.md`).

- [x] Fix the boost Tween + one-shot Timer timing — replaced click+Timer boost with hold-to-boost: spool/release ramp in `Track.gd` (tuning in `ConfigData`: max multiplier/spool/release), boost scales top speed, acceleration and corner speed in `RaceSimulator.gd`, and holding boost over a corner's safe speed risks running wide/oversteer/spin (`_boost_risk_chance_per_sec`). Feel/tuning still to playtest.
- [x] UI pass for the whole game, beyond the first slice: rest of the HUD and menus on the shared theme — done 2026-12-16 (pixel-art re-skin: HUD, Garage menu/tiles/track controls, chequer/kerb motifs, kart-sprite tile icons; plan Tasks 1–10 in `Design/ExecutionPlans/UIPassExecutionPlan.md`, user-confirmed 2026-12-16)
- [x] Upgrade tree UI, first slice: computed radial layout with a shared income root, fog reveal driven by prerequisites, bounds-derived zoom/pan, cluster summary + lit path — done 2026-12-17 (plans `Design/ExecutionPlans/UpgradeTreeExecutionPlan.md` and `UpgradeTreeRadialPlan.md`, baselines `Baselines/UpgradeTreeRadialBaselines.md`)

## Core-loop follow-ups (2026-12-06, from Design/CoreLoopDesign.md)

- [x] Stage 1 — mixed-field test: Rental-vs-Sport next-kart choice with visible pit merge; compare passes/min all-Rental vs mixed, and note whether purchases are chosen to create passes. Done 2026-12-17: auto-cycling removed; playtest harness unpause-fixed and measures (window C: 2 passes/4 min when Sport joins); pit-merge visual check confirmed.
- [x] Upgrade catalogue pass: prioritise/cut the axes map in CoreLoopDesign (pace parts, fuel endurance, tyre durability, pit-ops count/speed, driver/staff, track, field/class, income/spectacle, meta) and record rejected axes with reasons in CoreLoopDesign — decided 2026-12-10 in Design/UpgradeCatalogueDesign.md (narrow phased core ~15 types, 5-tile first slice, cuts recorded there)

## Tech / Polish

- [x] Split `RaceSimulator.gd` into helper scripts (pure refactor, 2026-12-19/20): 2,358 -> 705 lines; logic now in `Scripts/Track/Sim/` (SimGeometry, SimPitstop, SimMistakes, SimOvertaking, SimGuide, SimBody), every old function name kept as a one-line forwarder. Comments in the constants/fields section and function comments moved to `Design/TuningNotes.md`. Plan: `Design/ExecutionPlans/RaceSimulatorSplitExecutionPlan.md`, numbers in `Baselines/RaceSimulatorSplitBaselines.md`.

- [x] A2: deleted 36 unused forwarders from RaceSimulator.gd (2026-12-20; 112 -> 76 functions). Kept every forwarder reached by sim./simulator./_simulator. calls or by string lookups (.call(). Checked with the editor scan, smoke_test, and diag_pass_stuck (OvertakeCompleted=24, same as the baseline), diag_pitqueue, diag_pit_tap.

- [x] Multi-car avoidance while overtaking (2026-12-20): SimOvertaking now checks third karts when choosing and holding a pass lane (_is_lane_blocked, _lane_clear_of_others), retargets a kart that moves between passer and target (_kart_between), and chains straight into the next slower kart after a completed pass (_chain_target; constants CHAIN_PASS_DISTANCE, CHAIN_PASS_CLOSING_SECONDS). Third-kart overlap onsets in Tests/diag_slowdowns.tscn fell from 15-35 to 4-12 per run; user playtest: clearly better. Harness: Tests/diag_multicar_pass.tscn.

- [x] Bug: a kart overtaking just before the pit entry hit the kart going straight on (A5, 2026-12-20). Cause: `_enter_pit_lane` drops the pass target, so a kart mid-pass swerved across the kart beside it. Fix: a kart that needs fuel or tyres cannot start a pass (FOLLOW -> PASS_SETUP, PASS_SETUP -> PASS_COMMIT) within `PIT_PASS_LOCKOUT_DISTANCE` (400 px) of its entry ramp (`SimOvertaking._pit_blocks_pass`, `SimPitstop._will_pit_soon`); only the passer is blocked, a committed pass is not cancelled. Harness `Tests/diag_pit_pass.tscn` (pit forced every 12 s, mistakes off, Mugello, one seed): pass contacts near the entry 8 -> 0; smoke test passes. Not checked on Spa/Silverstone or more seeds. Tuning note in `Design/TuningNotes.md`.

- [x] A3: tuned `corner_speed_factor` against the Mugello solo lap-time ladder (2026-12-22). Targets agreed with the user: Formula 1 1.00, MP4/4 1.11, Formula 2 1.29, GT3 1.47, Super Kart 1.59, Formula 4 1.68, GT4 1.86, S2000 2.03, MX5 2.25, Sport Kart 3.14, Rental Kart 4.80, Junk Kart 5.99. Changes: Formula 4 1.10->0.95, Formula 2 1.12->1.30, GT3 1.00->1.05, MP4/4 1.15->1.17. `Tests/diag_corner_speed.gd` now covers all 12 classes, probes factor x1.25 instead of 1.0 (gives a slope even at factor 1.0), and prints measured ratio vs target plus the suggested factor. Final run: order Formula1, MP4_4, Formula2, GT3, SuperKart, Formula4, GT4, S2000, MX5, SportKart, RentalKart, JunkKart; all within 2.4% of target. Junk, Rental and Sport Kart are top-speed-bound (factor does not move them); compressing those steps needs a `top_speed` change, recorded as deferred. Numbers in `Design/TuningNotes.md`.
