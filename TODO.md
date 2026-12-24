# TODO

Finished items live in `TODO-Done.md` (moved there 2026-12-19 so agents reading this file only see open work).

## Work queue (2026-12-20) - start here

How to use: every task below has an ID (A1, B1, ...). Tell an agent "do task A1 from TODO.md". The agent finds that ID here, then reads the detail item named in "Detail" further down the file. Only tasks marked READY may start. Tasks in the same lane run one at a time, in ID order. Tasks in different lanes can run at the same time because they own different files.

Lane file ownership:
- Lane A, Sim: `Scripts/Track/Sim/*` (except `SimLineRules.gd`), `RaceSimulator.gd`, `Kart.gd`
- Lane B, Racing line: `SimLineRules.gd`, `Tests/diag_line_*`, `Tests/diag_export_slices`
- Lane C, Economy and upgrades: `Economy.gd`, `UpgradeDatabase.tres`, `UpgradesMenu.gd`, `UpgradeTreeLayout.gd`
- Lane D, Generator: `CircuitGenerator.gd`, `CircuitBuilder`
- Lane E, UI: `MainViewUi.gd`, `FollowInfoPanel`, pixel icons, `Design/TuningNotes.md`

### Ready now

- **B1 (READY, needs input from the user)**: Racing-line kinks. Ask the user for slice numbers or a screenshot first. Detail: "Racing line follow-up pass", under Next.
- **Y1 (READY, the user only)**: Play the game once and watch a pit stop, a spin and an overtake. Detail: item (a) of "RaceSimulator split follow-ups".
- **E1, E2 (READY, any time)**: E1 pixel-art part icons and UI follow-ups; E2 tidy `Design/TuningNotes.md`. Details: "UI follow-ups from the pixel pass" and item (b) of "RaceSimulator split follow-ups".

### Lane A, in order (each one waits for the one above)

1. **A2 (DONE 2026-12-20)**: deleted 36 unused forwarders from `RaceSimulator` (112 -> 76 functions); details in `TODO-Done.md`.
2. **A3 (DONE 2026-12-22)**: `corner_speed_factor` tuned against the Mugello solo lap-time ladder; Formula 4 1.10->0.95, Formula 2 1.12->1.30, GT3 1.00->1.05, MP4/4 1.15->1.17; all 12 classes within 2.4% of target. Details in `TODO-Done.md`.
3. **A4 (CODE DONE 2026-12-22; user playtest 2026-12-23: still bunches up)**: Overtaking follow-up pass, including the pass-stall re-check and the PASS_COMMIT follow cap. Detail: "Overtaking follow-up pass".
3b. **A4b (READY, after A4)**: Overtaking bunch-up follow-up — user confirmed 2026-12-23 that cars still bunch up / brake oddly behind each other in game. Detail: "Overtaking bunch-up follow-up".
5. **A5 (DONE 2026-12-20)**: pit-entry overtaking bug fixed with a pass lockout for karts that need to pit; details in `TODO-Done.md`.
6. **A6 (after A5)**: Multi-car avoidance while overtaking. Detail: "Multi-car avoidance while overtaking".
7. **A7 (after A6)**: Predict the slower car ahead. Detail: "Look into predicting the slower car ahead".
8. **A8 (after A7)**: Kerb effect and depth-based runoff. Detail: "Off-track details".

### After racing line (B1) is done

- **D1**: Generator variety redesign (not ovals, start/finish on the longest straight, pit building). Runs in parallel with C1. Detail: "Procedural generator variety redesign".
- **C1 (DONE 2026-12-23)**: Clean-pass pay, Stage 2. C0 decided (per-distance base pay). Detail: "Core loop stage 2: clean-pass pay" (the Stage 2 item under Core-loop follow-ups is the same task).

### Stage 3 (start only after A4, C1 and D1)

- **S1**: Decide the per-kart upgrade slot model (the data shape for fuel, tyre and pit-ops upgrades). Detail: "Per-kart/per-class upgrade scope + part naming".
- **S2**: Fuel gauge and tyre wear. Detail: "Stage 3 - automatic servicing".
- **S3**: Automatic pit visits. Detail: "Automatic pit visits".
- **S4**: Separate pit stations. Detail: "Separate pit stations".
- **S5**: Fuel/tyre upgrades and pit-ops upgrades. Details: "Fuel upgrades", "Pit-ops upgrades".
- **S6**: Pit tap prototype. Detail: "Early-click test" and `Design/PitTapDesign.md`.

### Last (every task above changes the numbers, so these wait)

- **L1**: Pace-part measurement, balance loop, menu grouping, catalogue baselines refresh, feel additions, pit-spawn feedback. Details: the items of those names under Core-loop follow-ups, Tech / Polish and Later.
- **Deferred, not scheduled**: show race, circuit-move rules, prestige, save/offline, drafting, lap accuracy, collision toggle, upgrade to AI difficulty mapping (needs a design decision first), compressing the class ladder below MX5 (Junk/Rental/Sport steps are set by `top_speed`, not `corner_speed_factor`).

### Verification split

Needs your eyes (the agent builds and measures headless first, then you confirm in the game):
- **B1** racing-line kinks: you give slices or a screenshot, then confirm the fix.
- **Y1** play-through of a pit stop, a spin and an overtake.
- **A4** overtaking follow-up ("cars bunch up oddly" is a feel judgement); **A5** pit-entry pass bug; **A6** multi-car avoidance; **A8** kerb effect and runoff.
- **D1** generator variety and pit building (how the layouts look).
- **E1** pixel icons and UI follow-ups; **S6** pit tap prototype.
- **S2** the visible part of tyre wear (grip loss, smoke, wide lines); **L1** menu grouping, feel additions, pit-spawn indicator.

Agent can finish and verify alone (headless numbers or paper):
- **E2** `TuningNotes.md` tidy.
- **A7** predicting the leader (`diag_pass_stuck`, `diag_slowdowns`).
- **C1** clean-pass pay (done 2026-12-23).
- **S1** slot model (paper); **S2** fuel and tyre data model; **S3** automatic pit visits; **S4** pit stations (queue and dwell numbers); **S5** fuel/tyre/pit-ops upgrades.
- **L1** pace-part measurement, balance loop, catalogue baselines refresh.
- Deferred design items (show race, circuit-move rules, prestige, save/offline, drafting, lap accuracy, collision toggle, upgrade to AI difficulty mapping).

## Next (safe alongside racing-line work)
- [ ] Racing line follow-up pass. Status 2026-12-20: corner pins are in (`Scripts/Track/Sim/SimLineRules.gd`, switch `RaceSimulator.RACING_LINE_CORNER_PINS`; values and before/after numbers in `Design/TuningNotes.md`). The user finds the line pretty good now, but there are still a few odd kinks; where exactly is not pinned down yet, so start by getting the slice numbers or a screenshot. Leads: (1) a pin landing on a short gap between linked corners, see `LINK_GAP` / `SPLIT_EXIT_MIN`; (2) turn-in/exit distances (`TURN_IN_LEAD*`, `EXIT_LAG*`) are first guesses; (3) karts still drive a scaled copy of the line (`line_commitment`: Junk 0.55, Rental 0.65), and the line's edges are inset by half the biggest car's width, so slow classes look timid in-game. Check with `Tests/diag_line_time.tscn` (corr_vs_real against `Resources/ReferenceLines/Mugello.json`, the real-world line, used only for comparison, never as input), `Tests/diag_export_slices.tscn` (exports Mugello/Spa/Silverstone slices) and `Tests/diag_follow.tscn`. The Python prototype and comparison-picture scripts are in `C:\Users\stijn\AppData\Local\Temp\opencode\mugello_tools\` (`rule_line.py`, `render_pinned.py`, `render_full.py`; temp folder, may be gone). Do not use generated tracks for this: they are all ovals for now.

## After racing line (don't touch CircuitBuilder/CircuitGenerator/Economy yet)
- [ ] Procedural generator variety redesign: replace the ellipse base loop (heading-segment complex stitching or random star-shaped control polygon) so layouts aren't all ovals; place start/finish on the longest straight instead of fixed east Î¸=0; place the garage/pit building beside the start straight with randomized side/offset per layout and have it follow F3 layout switches (from HybridRubberLeashExecutionPlan future improvements). Status 2026-12-17: `CircuitGenerator.gd` now uses 4-7 corner complexes + low-order harmonic wobble on an ellipse base, and F3 switching exists; still open: layouts remain ellipse-based (no star-shaped/heading-segment base), start/finish not placed on the longest straight, no garage/pit building, and garage not following F3.
- [x] (done 2026-12-23, every on-track overtake pays) Core loop stage 2: clean-pass pay â€” `OvertakeCompleted` is already emitted, but Economy only pays per lap today. Status 2026-12-16: confirmed still per-lap only (`Economy.gd` `OnTrackLapComplete`); no pass bonus, anti-farm rule, or popup-rate measurement yet.

## AI & Driving (needs a design decision first)
- [ ] Upgrade â†’ AI difficulty mapping: map upgrades to driver traits/class mix, not just the equal global speed bonus (`Track.gd` _apply_global_speed_to + OnIncreaseCarBaseSpeed/OnIncreaseCarSpeedMultipier today). Status 2026-12-16: per-class pace multipliers now coexist with the global bonus (both applied in `Track.gd`); the traits/class-mix design mapping is still open.
- [x] Overtaking follow-up pass (agent part done 2026-12-22; user in-game feel check still open). Also folded in here from the corner-speed item: (5) re-check pass stalls with `diag_pass_stuck`; the 2026-12-20 run showed Rental/Sport commits still falling behind; (6) keep the follow speed cap in PASS_COMMIT while the passer's body is behind and not sideways clear (rear contacts at commit start). Status 2026-12-19: passing works much better (body-based decisions, per-pair lane bounds + `ConfigData.pass_kerb_allowance`, no pace bonus, follow cap also in PASS_COMMIT until sideways clear), but something still feels off â€” cars brake/bunch up oddly behind each other (user, not pinned down). Known leads: (1) commits often fall back behind (20 fell_behind vs 15 passes per 150 s), (2) remaining rear hits where `_body_gap_ahead` says 13-18 px but collision boxes touch (GT behind Rental; car length used for the gap vs collision box, or yaw in corners â€” unmeasured), (3) GT can wait long in PASS_SETUP, (4) reviewer finding: `remove_kart` does not clear other karts' `pass_target`. Measure with `Tests/diag_pass_stuck.tscn` (mistakes off). A4 result 2026-12-22 (Mugello, 150 s, mistakes off): OvertakeCompleted 19 -> 24, fell_behind 20 -> 3, commit->SETUP lane_blocked churn 22 -> 0, contact starts 11 (all side) -> 6 (5 side in PASS_COMMIT, 1 rear in PASS_SETUP), max PASS_SETUP wait GT4 9.4 -> 3.3 s. Changes: `_body_gap_ahead` curvature scaling, `_is_lane_blocked` / `_lane_clear_of_others` only block/widen for third karts the passer is closing on, PASS_COMMIT lane_blocked demote only when no planned lane, fell_behind threshold COMMIT_DISTANCE, FOLLOW_CAP_MIN_GAP 4 -> 8, `remove_kart` clears pass references. Lead 2 cause measured: `_body_gap_ahead` used centerline arc distance (on a bend Euclidean lane distance is about centre_delta * (1 + curvature * body_lateral)); the 4 px follow-cap gap plus box corners/yaw clipped on bends. Feel check in game still needed (verification split).

- [ ] Simulation speed at 4x with 16+ cars: still about 35 ms a frame (numbers in `Design/TuningNotes.md`, "Simulation speed"). Decide on a lower catch-up limit (`MAX_STEPS_PER_FRAME`), then cut the step cost further.
- [ ] Overtaking bunch-up follow-up (user playtest 2026-12-23: cars still bunch up / brake oddly behind each other; A4 numbers improved but the feel issue remains). First pin down what triggers it in game (which classes/pairs, straight or corner entry, boost held, lapping slower cars, or watching from the pit straight), ideally with a screenshot or a few lines of context. Leads to measure with `Tests/diag_pass_stuck.tscn` (mistakes off) and `Tests/diag_slowdowns.tscn`: (1) the follow cap now starts braking only inside FOLLOW_CAP_DISTANCE 70 px and caps desired speed to leader body speed + gap error; a fast car closing at 120+ px/s needs 130+ px to brake from 238 to 115 (Formula 4 vs Sport Kart rear contact in PASS_SETUP at t=1.08 on the A4 run), so followers may brake late/hard; consider starting the cap earlier or predicting closing speed; (2) PASS_SETUP / PASS_COMMIT side switches and fell_behind aborts (A4 run: 3 side switches in PASS_COMMIT, 2 fell_behind in PASS_SETUP, 1 SETUP->FOLLOW `other`) may read as sudden braking; (3) the guide runs about 54 px ahead of the body along track, so lane / clearance targets jump at corner entry and the body follows late (A4 contacts still show 5 side starts in PASS_COMMIT); (4) PIT_ENTRY queue contacts (diag_pit_pass: 33 PIT_ENTRY/PIT_ENTRY frames) may also look like bunching near the pits. A4 baseline numbers are in `TODO-Done.md` (OvertakeCompleted 24, 6 contact starts, 3 fell_behind). Update 2026-12-23 (branch racing-logic): root cause found and fixed, track distance was in units of about 1.7 px (see "Distance units" in `Design/TuningNotes.md`); the px numbers above are in old units. Next: (a) user feel check, (b) keep a passing kart on its racing line until it is close enough to need the lane (it now weaves from 150-250 px back), (c) use the lane planner `brake_cap`, which nothing reads yet.
- [ ] Look into predicting the slower car ahead so a faster kart does not spend time closing a gap it cannot use: slower leader about to brake for a corner, slow for the pit entry, or already faster out of a bend. Use predicted leader speed (corner speed profile of the slices ahead, pit-entry plan, class pace) in the FOLLOW/SETUP decisions and in the follow cap (`SimGuide._desired_speed`) instead of the current leader speed, and skip or delay setup when the gap will open or close by itself. Context 2026-12-20: setup now starts from time-to-contact using current guide-speed difference (`SETUP_TTC_SECONDS`); the prediction would improve that estimate.
- [ ] Off-track details: the basic runoff slowdown is in (grip Ã—0.55, speed Ã—0.65); remaining: give KERB a real effect (currently visual only â€” confirmed 2026-12-16: painted by `ProceduralTrackRenderer.gd`, no gameplay effect in `RaceSimulator.gd`) and depth-based runoff intensity

## Later â€” review when the core loop is in a good state
- [ ] Pit-spawn feedback review: the delay itself is handled (karts spawn from the queue after the upgrades menu closes), but silently â€” confirmed 2026-12-16, still no "waiting in pits" indicator. Revisit once the buy-next-kart flow (core loop stage 1) is settled (from HybridRubberLeashExecutionPlan future improvements)
- [ ] Drafting behaviour (explicitly not in the first core-loop tests) â€” not implemented as of 2026-12-16
- [ ] Lap accuracy features (bonus â€” GameVision: not important)
- [ ] Collision physics toggle (separation vs physics; today: positional separation + bump impulse â€” confirmed 2026-12-16, no toggle yet)
- [ ] Attendance / gate receipts income: look into fans x ticket price as a base-income layer, with fans growing with field size, classes and clean passes. Status 2026-12-22: candidate from the C0 income exploration (`Design/TrackIncomeDesign.md`); needs crowd visuals and an attendance curve, risks snowball; not scheduled

## Tech / Polish (later)
- [ ] UI follow-ups from the pixel pass: replace the clashing smooth SVG part icons on tiles with pixel art; optional segmented boost bar and 9-slice pixel texture kit (plan Task 9 note). Dev-key text is debug-only under F1 since 2026-12-16 (plan Task 5)
- [ ] RaceSimulator split follow-ups: (a) play the game in the editor and watch a pit stop, a spin and an overtake (only headless tests were run, with mistakes off); (b) tidy `Design/TuningNotes.md` (it is a raw dump of old comments, with session history and some stale text). Baseline for later runs: `diag_pass_stuck` gives OvertakeCompleted=24 on Mugello with `--fixed-fps 60`.
- [ ] Agent setup â€” maybe add a `tester` role to `.opencode/models.json` (plus a `tester.md` template and orchestrator wiring). Not needed now: there's no test suite, and the orchestrator runs the headless check itself, one at a time. Revisit if a real automated test suite appears whose runs are slow or whose output needs summarising (a cheap model runs it and reports the failures).
- [ ] Catalogue playtest baselines: keep `Tests/catalogue_playtest` runs and `Baselines/UpgradeCatalogueBaselines.md` refreshed after catalogue/economy changes (harness and baselines file exist as of 2026-12-16). Status 2026-12-17: baselines were recorded 2026-12-10 for the 7-tile Rental/Sport slice; the catalogue has since grown to 13 tiles across 4 classes (Rental/Sport/GT/Formula) plus `BasePayStep`, so the existing baselines are stale and need a fresh run.

## Core-loop follow-ups (2026-12-06, from Design/CoreLoopDesign.md)

Stage order (each test measured before the next is tuned):

- [x] (done 2026-12-23) Stage 2 â€” clean-pass pay test: modest base + bonus on finished passes; measure income split (base vs pass bonus), passes/min by class pair, popup rate at 1Ã—/4Ã—, and anti-farm behaviour (incl. the max-paid-passes rule). Status 2026-12-16: not built â€” `OvertakeCompleted` fires but Economy pays per lap only.
- [ ] Stage 3 â€” automatic servicing, separate tracks: fuel gauge (by speed/class) and tyre wear (by slip/cornering/off-track/aggression) with visible grip degradation (earlier braking, wide lines, smoke, mistakes). Status 2026-12-16: not started â€” no fuel gauge or tyre wear in code.
- [ ] Automatic pit visits: fuel only / tyres only / both, opportunistic top-up rule for the healthier system, empty-fuel behaviour, rejoin via pit exit; count visits by type
- [ ] Separate pit stations: start small (1 fuel rig + 1 tyre station, 3â€“4 karts); measure queue/retry laps per station, dwell/laps missed, share of field in pits, fresh-vs-worn lap-time drift; settle station layout/capacity without lane gridlock
- [ ] Per-kart/per-class upgrade scope + part naming: status 2026-12-17 â€” per-class scope is built (`targetClassId` + per-class pace multipliers in `Track.gd`; Power/Corner kits now exist for all 4 classes: Rental/Sport/GT/Formula in `UpgradeDatabase.tres`); computed tree grouping by type now built (2026-12-17, `UpgradeTreeLayout.gd`); still open: per-kart templates/slots (pace/fuel/tyres) with fun/realistic names, global scope reserved for shared pit-ops/track/income, simple per-kart UI later (not in first tests)
- [ ] Pace-part upgrades (speed/acceleration/braking/grip/turn rate): status 2026-12-17 â€” Power/Corner kits now exist for all 4 classes (Rental/Sport/GT/Formula) with per-class effects wired in `Track.gd`; still open: visible-effect measurement (lap delta, catching traffic) and downsides (fuel burn, tyre wear, mistakes â€” Stage 3)
- [ ] Fuel upgrades (tank/efficiency) and tyre upgrades (durability, worn grip): measurable uptime payoff vs cost â€” not in `UpgradeDatabase.tres` yet (Stage 3, behind measured pit-time trigger per catalogue design)
- [ ] Pit-ops upgrades (fuel rigs/tyre crews count, fueling/tyre-swap speed, service boxes): bought for the observed bottleneck station; verify that station's queue/dwell actually falls
- [ ] Balance loop over all axes: payback comparisons, first-buy dominance checks, adjust cost/effect/downside iteratively (expected to be a lot of tuning)
- [ ] Menu grouping for the two motivations: fix-it upgrades surfaced against visible bottlenecks (tyre queue, fuel stops, processions) vs plain power upgrades always available ungated â€” not implemented as of 2026-12-16 (tiles are spatially split only; no motivation grouping in `UpgradesMenu.gd`)
- [ ] Early-click test: pit tap prototype (closing ring on a station, perfect tap instantly releases the kart with work finished), see `Design/PitTapDesign.md` (draft, execution plan not yet written); retire it if unused after first purchases. Tow-spun-kart parked. Status 2026-12-20: current click is still the hold-to-boost placeholder
- [ ] Feel additions, one at a time only: spotlight pulse first (pass/spin moment + pit merge and waiting bought kart â€” extends the pit-spawn feedback item under Racing Features); then separately slide trails/busy-corner scars, one-line marshal board, marshals/crowd reactions; cut any that read as clutter. Status 2026-12-16: `MistakeOccurred`/`OvertakeCompleted`/`VehicleMergedFromPit` are emitted but have no UI consumers yet

Deferred (triggers in CoreLoopDesign â€” not current priority):

- [ ] Show race (later candidate): only if continuous running + auto pits leave a proven need for a finish; then test grid-reset presentation, finite laps, optional early pit override (auto backstop), small shared results bonus
- [ ] Circuit-move rules once generator triggers are met (builds on Content & Tracks items above): what carries over (hypothesis: karts/unlocks carry, old track upgrades reset), field capacity per circuit; do not balance on the ellipse
- [ ] Prestige rules once circuit stage works: what resets/keeps/is granted and the trigger (hypothesis recorded in CoreLoopDesign, not decided)
- [ ] Session/offline/save/presentation/endgame decisions after an active continuous session is proven engaging (offline average-rate is a hypothesis only). Status 2026-12-16: settings-only save exists (`user://settings.cfg`); no race/session save system
