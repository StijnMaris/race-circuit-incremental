# TODO

Finished items live in `TODO-Done.md` (moved there 2026-12-19 so agents reading this file only see open work).

## Next (safe alongside racing-line work)

## After racing line (don't touch CircuitBuilder/CircuitGenerator/Economy yet)
- [ ] Procedural generator variety redesign: replace the ellipse base loop (heading-segment complex stitching or random star-shaped control polygon) so layouts aren't all ovals; place start/finish on the longest straight instead of fixed east θ=0; place the garage/pit building beside the start straight with randomized side/offset per layout and have it follow F3 layout switches (from HybridRubberLeashExecutionPlan future improvements). Status 2026-12-17: `CircuitGenerator.gd` now uses 4-7 corner complexes + low-order harmonic wobble on an ellipse base, and F3 switching exists; still open: layouts remain ellipse-based (no star-shaped/heading-segment base), start/finish not placed on the longest straight, no garage/pit building, and garage not following F3.
- [ ] Core loop stage 2: clean-pass pay — `OvertakeCompleted` is already emitted, but Economy only pays per lap today. Status 2026-12-16: confirmed still per-lap only (`Economy.gd` `OnTrackLapComplete`); no pass bonus, anti-farm rule, or popup-rate measurement yet.

## AI & Driving (needs a design decision first)
- [ ] Upgrade → AI difficulty mapping: map upgrades to driver traits/class mix, not just the equal global speed bonus (`Track.gd` _apply_global_speed_to + OnIncreaseCarBaseSpeed/OnIncreaseCarSpeedMultipier today). Status 2026-12-16: per-class pace multipliers now coexist with the global bonus (both applied in `Track.gd`); the traits/class-mix design mapping is still open.
- [ ] Per-class corner speeds: today every kart brakes to the same track `target_speed` per slice (scaled only by grip/corner_confidence/boost in `RaceSimulator._desired_speed`), so classes only differ on straights and side-by-side passes stall in corners. Give classes (and maybe upgrades) a real corner-speed difference. Context 2026-12-19: the artificial 1.12 pass pace bonus was removed; re-check pass stalls/timeouts with `Tests/diag_pass_stuck.tscn` after this. Also still open from the pass work: keep the follow speed cap in PASS_COMMIT while the passer's body is behind and not sideways clear (rear contacts at commit start).
- [ ] Overtaking follow-up pass (after per-class corner speeds and more features are in). Status 2026-12-19: passing works much better (body-based decisions, per-pair lane bounds + `ConfigData.pass_kerb_allowance`, no pace bonus, follow cap also in PASS_COMMIT until sideways clear), but something still feels off — cars brake/bunch up oddly behind each other (user, not pinned down). Known leads: (1) commits often fall back behind (20 fell_behind vs 15 passes per 150 s), (2) remaining rear hits where `_body_gap_ahead` says 13-18 px but collision boxes touch (GT behind Rental; car length used for the gap vs collision box, or yaw in corners — unmeasured), (3) GT can wait long in PASS_SETUP, (4) reviewer finding: `remove_kart` does not clear other karts' `pass_target`. Measure with `Tests/diag_pass_stuck.tscn` (mistakes off).
- [ ] Off-track details: the basic runoff slowdown is in (grip ×0.55, speed ×0.65); remaining: give KERB a real effect (currently visual only — confirmed 2026-12-16: painted by `ProceduralTrackRenderer.gd`, no gameplay effect in `RaceSimulator.gd`) and depth-based runoff intensity

## Later — review when the core loop is in a good state
- [ ] Pit-spawn feedback review: the delay itself is handled (karts spawn from the queue after the upgrades menu closes), but silently — confirmed 2026-12-16, still no "waiting in pits" indicator. Revisit once the buy-next-kart flow (core loop stage 1) is settled (from HybridRubberLeashExecutionPlan future improvements)
- [ ] Drafting behaviour (explicitly not in the first core-loop tests) — not implemented as of 2026-12-16
- [ ] Lap accuracy features (bonus — GameVision: not important)
- [ ] Collision physics toggle (separation vs physics; today: positional separation + bump impulse — confirmed 2026-12-16, no toggle yet)

## Tech / Polish (later)
- [ ] UI follow-ups from the pixel pass: replace the clashing smooth SVG part icons on tiles with pixel art; optional segmented boost bar and 9-slice pixel texture kit (plan Task 9 note). Dev-key text is debug-only under F1 since 2026-12-16 (plan Task 5)
- [ ] Split `RaceSimulator.gd` into helper scripts (pure refactor, saves agent tokens): plan in `Design/ExecutionPlans/RaceSimulatorSplitExecutionPlan.md`. Commit the current RaceSimulator work first.
- [ ] Agent setup — maybe add a `tester` role to `.opencode/models.json` (plus a `tester.md` template and orchestrator wiring). Not needed now: there's no test suite, and the orchestrator runs the headless check itself, one at a time. Revisit if a real automated test suite appears whose runs are slow or whose output needs summarising (a cheap model runs it and reports the failures).
- [ ] Catalogue playtest baselines: keep `Tests/catalogue_playtest` runs and `Baselines/UpgradeCatalogueBaselines.md` refreshed after catalogue/economy changes (harness and baselines file exist as of 2026-12-16). Status 2026-12-17: baselines were recorded 2026-12-10 for the 7-tile Rental/Sport slice; the catalogue has since grown to 13 tiles across 4 classes (Rental/Sport/GT/Formula) plus `BasePayStep`, so the existing baselines are stale and need a fresh run.

## Core-loop follow-ups (2026-12-06, from Design/CoreLoopDesign.md)

Stage order (each test measured before the next is tuned):

- [ ] Stage 2 — clean-pass pay test: modest base + bonus on finished passes; measure income split (base vs pass bonus), passes/min by class pair, popup rate at 1×/4×, and anti-farm behaviour (incl. the max-paid-passes rule). Status 2026-12-16: not built — `OvertakeCompleted` fires but Economy pays per lap only.
- [ ] Decide/test final base pay: per lap vs per racing minute (laps as payout moments) before pricing classes/circuits
- [ ] Stage 3 — automatic servicing, separate tracks: fuel gauge (by speed/class) and tyre wear (by slip/cornering/off-track/aggression) with visible grip degradation (earlier braking, wide lines, smoke, mistakes). Status 2026-12-16: not started — no fuel gauge or tyre wear in code.
- [ ] Automatic pit visits: fuel only / tyres only / both, opportunistic top-up rule for the healthier system, empty-fuel behaviour, rejoin via pit exit; count visits by type
- [ ] Bug (reported 2026-12-19): karts stop for their pit service at the end of the pit entry instead of in the pit box. Check the PIT_ENTRY -> PIT_STOP switch in `RaceSimulator._step_guide` (stops once `lane_d >= pit_box_distance`, guide-based) against where the body actually is, and the per-track `pit_box_distance` / `pit_box_offset` values.
- [ ] Separate pit stations: start small (1 fuel rig + 1 tyre station, 3–4 karts); measure queue/retry laps per station, dwell/laps missed, share of field in pits, fresh-vs-worn lap-time drift; settle station layout/capacity without lane gridlock
- [ ] Per-kart/per-class upgrade scope + part naming: status 2026-12-17 — per-class scope is built (`targetClassId` + per-class pace multipliers in `Track.gd`; Power/Corner kits now exist for all 4 classes: Rental/Sport/GT/Formula in `UpgradeDatabase.tres`); computed tree grouping by type now built (2026-12-17, `UpgradeTreeLayout.gd`); still open: per-kart templates/slots (pace/fuel/tyres) with fun/realistic names, global scope reserved for shared pit-ops/track/income, simple per-kart UI later (not in first tests)
- [ ] Pace-part upgrades (speed/acceleration/braking/grip/turn rate): status 2026-12-17 — Power/Corner kits now exist for all 4 classes (Rental/Sport/GT/Formula) with per-class effects wired in `Track.gd`; still open: visible-effect measurement (lap delta, catching traffic) and downsides (fuel burn, tyre wear, mistakes — Stage 3)
- [ ] Fuel upgrades (tank/efficiency) and tyre upgrades (durability, worn grip): measurable uptime payoff vs cost — not in `UpgradeDatabase.tres` yet (Stage 3, behind measured pit-time trigger per catalogue design)
- [ ] Pit-ops upgrades (fuel rigs/tyre crews count, fueling/tyre-swap speed, service boxes): bought for the observed bottleneck station; verify that station's queue/dwell actually falls
- [ ] Balance loop over all axes: payback comparisons, first-buy dominance checks, adjust cost/effect/downside iteratively (expected to be a lot of tuning)
- [ ] Menu grouping for the two motivations: fix-it upgrades surfaced against visible bottlenecks (tyre queue, fuel stops, processions) vs plain power upgrades always available ungated — not implemented as of 2026-12-16 (tiles are spatially split only; no motivation grouping in `UpgradesMenu.gd`)
- [ ] Early-click test: tow-spun/send-out vs battle-aimed click; retire it if it becomes cooldown-only or unused after first purchases. Status 2026-12-16: current click is the hold-to-boost placeholder; the variants above are untested
- [ ] Feel additions, one at a time only: spotlight pulse first (pass/spin moment + pit merge and waiting bought kart — extends the pit-spawn feedback item under Racing Features); then separately slide trails/busy-corner scars, one-line marshal board, marshals/crowd reactions; cut any that read as clutter. Status 2026-12-16: `MistakeOccurred`/`OvertakeCompleted`/`VehicleMergedFromPit` are emitted but have no UI consumers yet

Deferred (triggers in CoreLoopDesign — not current priority):

- [ ] Show race (later candidate): only if continuous running + auto pits leave a proven need for a finish; then test grid-reset presentation, finite laps, optional early pit override (auto backstop), small shared results bonus
- [ ] Circuit-move rules once generator triggers are met (builds on Content & Tracks items above): what carries over (hypothesis: karts/unlocks carry, old track upgrades reset), field capacity per circuit; do not balance on the ellipse
- [ ] Prestige rules once circuit stage works: what resets/keeps/is granted and the trigger (hypothesis recorded in CoreLoopDesign, not decided)
- [ ] Session/offline/save/presentation/endgame decisions after an active continuous session is proven engaging (offline average-rate is a hypothesis only). Status 2026-12-16: settings-only save exists (`user://settings.cfg`); no race/session save system
