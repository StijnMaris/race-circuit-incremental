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

### Gameplay review (2026-12-31)

Suggested order, not order of importance: G1 and G5 matter most. Details: "Gameplay review follow-ups (2026-12-31)".

- **G1 (READY, Lane E)**: NEXT panel suggests filling the track, not only the next unlock.
- **G2 (READY, Lane C)**: Garage opens on a finished card after loading a save.
- **G3 (READY, Lane C)**: Passes pay too much around the Club Track.
- **G4 (READY, Lane C, after G3)**: Driver training and pit upgrades feel weak for their price (kits are done, now car parts).
- **G5 (needs a design decision from the user)**: The game runs out of things to buy.
- **G6 (READY to investigate, Lane A)**: One unexplained crash while loading a late game.

### Lane A, in order (each one waits for the one above)

1. **A4b (READY, after A4)**: Overtaking bunch-up follow-up — user confirmed 2026-12-23 that cars still bunch up / brake oddly behind each other in game. Detail: "Overtaking bunch-up follow-up".
2. **A6 (after A5)**: Multi-car avoidance while overtaking. Detail: "Multi-car avoidance while overtaking".
3. **A7 (after A6)**: Predict the slower car ahead. Detail: "Look into predicting the slower car ahead".
4. **A8 (after A7)**: Kerb effect and depth-based runoff. Detail: "Off-track details".

### After racing line (B1) is done

- **D1**: Generator variety redesign (not ovals, start/finish on the longest straight, pit building). Detail: "Procedural generator variety redesign".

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
- **S1** slot model (paper); **S2** fuel and tyre data model; **S3** automatic pit visits; **S4** pit stations (queue and dwell numbers); **S5** fuel/tyre/pit-ops upgrades.
- **L1** pace-part measurement, balance loop, catalogue baselines refresh.
- Deferred design items (show race, circuit-move rules, prestige, save/offline, drafting, lap accuracy, collision toggle, upgrade to AI difficulty mapping).

## Next (safe alongside racing-line work)
- [ ] Racing line follow-up pass. Status 2026-12-20: corner pins are in (`Scripts/Track/Sim/SimLineRules.gd`, switch `RaceSimulator.RACING_LINE_CORNER_PINS`; values and before/after numbers in `Design/TuningNotes.md`). The user finds the line pretty good now, but there are still a few odd kinks; where exactly is not pinned down yet, so start by getting the slice numbers or a screenshot. Leads: (1) a pin landing on a short gap between linked corners, see `LINK_GAP` / `SPLIT_EXIT_MIN`; (2) turn-in/exit distances (`TURN_IN_LEAD*`, `EXIT_LAG*`) are first guesses; (3) karts still drive a scaled copy of the line (`line_commitment`: Junk 0.55, Rental 0.65), and the line's edges are inset by half the biggest car's width, so slow classes look timid in-game. Check with `Tests/diag_line_time.tscn` (corr_vs_real against `Resources/ReferenceLines/Mugello.json`, the real-world line, used only for comparison, never as input), `Tests/diag_export_slices.tscn` (exports Mugello/Spa/Silverstone slices) and `Tests/diag_follow.tscn`. The Python prototype and comparison-picture scripts are in `C:\Users\stijn\AppData\Local\Temp\opencode\mugello_tools\` (`rule_line.py`, `render_pinned.py`, `render_full.py`; temp folder, may be gone). Do not use generated tracks for this: they are all ovals for now.

## Gameplay review follow-ups (2026-12-31)

Numbers come from bots playing the real `main.tscn` with mistakes on. Whole-game times are estimates and probably a bit short, because the estimate runs higher than measured income.

- [ ] G1, NEXT panel (`Scripts/GoalPanel.gd`, `_current_goal` / `_next_step`): it only names the next unlock, which is a slow way to play. A bot following it had 4 karts on the kart track, then waited 9 min for Club Track and 7 more for Formula 4. Estimated time to the first Formula 1: 63 min following the panel, 35 min buying what pays back fastest. Idea: suggest a cheap kart or pay upgrade while the track has room. Done when a bot that follows the panel fills the kart track before Club Track and reaches Formula 1 clearly sooner.
- [ ] G2, garage card after loading (`Scripts/UpgradesMenu.gd`, `OnVisibilityChanged`): the clipboard shows Better Base Pay "MAX" while other upgrades can be bought. A new card is only picked when the old one is hidden. Fix: on the first open after loading a save, also pick a new card when the selected one is at max level. Keep the current card after a normal purchase.
- [ ] G3, pass pay (`EcoOvertakeBonus` in `Resources/UpgradeDatabase.tres`): two levels cost $240 and triple pass pay. Passes were 41-45% of income just after Club Track (target 10-25%, `Design/CoreLoopDesign.md`), about 25% at GP Track and about 10% at Title Sponsor. Options: raise the price or unlock it later. Done when the Club Track share is back near the target.
- [ ] G4, weak upgrades (kits part done 2026-12-31: replaced by 5 parts per car, `Design/CarPartsDesign.md`; driver training and pit upgrades still open): on a 12-kart kart track (two runs of 5-6 min each, so rough) all 6 kart kits ($220) gave about +5% income, all driver training ($5650) about +8%, all pit upgrades ($1090) about +6%. Sponsor Stickers level 1 ($30) gives +10% lap pay. First measure with longer runs, more seeds and the club and GP tracks, then change prices or effects. Part of "Balance loop over all axes".
- [ ] G5, the game runs out: everything is bought after an estimated 65-125 min, depending on what the player buys first, and the NEXT panel disappears once its last goal (Title Sponsor) is bought. Decide what comes next: prestige, another track, endless upgrades or a clear ending. See "Prestige rules" and "Session/offline/save" under Deferred.
- [ ] G6, crash while loading: Godot crashed once (segmentation fault, no error message) within 8 s of loading a GP-stage game in a test scene, and not in 27 more late-game loads. Cause unknown; it may be the test scene. First suspect to check, not proven: each track running on its own thread (`RaceSimulator.run_on_own_thread`) while karts spawn. If it happens in the real game, note what was on screen.

## After racing line (don't touch CircuitBuilder/CircuitGenerator/Economy yet)
- [ ] Procedural generator variety redesign: replace the ellipse base loop (heading-segment complex stitching or random star-shaped control polygon) so layouts aren't all ovals; place start/finish on the longest straight instead of fixed east Î¸=0; place the garage/pit building beside the start straight with randomized side/offset per layout and have it follow F3 layout switches (from HybridRubberLeashExecutionPlan future improvements). Status 2026-12-17: `CircuitGenerator.gd` now uses 4-7 corner complexes + low-order harmonic wobble on an ellipse base, and F3 switching exists; still open: layouts remain ellipse-based (no star-shaped/heading-segment base), start/finish not placed on the longest straight, no garage/pit building, and garage not following F3.

## AI & Driving (needs a design decision first)
- [ ] Upgrade â†’ AI difficulty mapping: map upgrades to driver traits/class mix, not just the equal global speed bonus (`Track.gd` _apply_global_speed_to + OnIncreaseCarBaseSpeed/OnIncreaseCarSpeedMultipier today). Status 2026-12-16: per-class pace multipliers now coexist with the global bonus (both applied in `Track.gd`); the traits/class-mix design mapping is still open.

- [ ] Simulation speed: a full save (59 cars on three tracks) now runs at 1x in about 13 ms a frame because each track has its own thread; 4x with full fields is not measured (numbers in `Design/TuningNotes.md`, "Simulation speed"). Still to decide: a lower catch-up limit (`MAX_STEPS_PER_FRAME`).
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
- [ ] Engine and boost sounds: test whether they stay pleasant with 20 cars before building them in. Options to compare: (a) one shared engine hum that follows the field's average speed, (b) only the followed or nearest car has an engine, (c) no engines, only a rising sound while boost is held. Hook-up point: `Scripts/AudioManager.gd`; notes in `Design/TuningNotes.md`.
- [ ] UI follow-ups from the pixel pass: car parts reuse old icons (tyre care, steering wheel, brake), so they could get their own; replace the clashing smooth SVG part icons on tiles with pixel art; optional segmented boost bar and 9-slice pixel texture kit (plan Task 9 note). Dev-key text is debug-only under F1 since 2026-12-16 (plan Task 5)
- [ ] RaceSimulator split follow-ups: (a) play the game in the editor and watch a pit stop, a spin and an overtake (only headless tests were run, with mistakes off); (b) tidy `Design/TuningNotes.md` (it is a raw dump of old comments, with session history and some stale text). Baseline for later runs: `diag_pass_stuck` gives OvertakeCompleted=24 on Mugello with `--fixed-fps 60`.
- [ ] Agent setup â€” maybe add a `tester` role to `.opencode/models.json` (plus a `tester.md` template and orchestrator wiring). Not needed now: there's no test suite, and the orchestrator runs the headless check itself, one at a time. Revisit if a real automated test suite appears whose runs are slow or whose output needs summarising (a cheap model runs it and reports the failures).
- [ ] Catalogue playtest baselines: keep `Tests/catalogue_playtest` runs and `Baselines/UpgradeCatalogueBaselines.md` refreshed after catalogue/economy changes (harness and baselines file exist as of 2026-12-16). Status 2026-12-17: baselines were recorded 2026-12-10 for the 7-tile Rental/Sport slice; the catalogue has since grown to 13 tiles across 4 classes (Rental/Sport/GT/Formula) plus `BasePayStep`, so the existing baselines are stale and need a fresh run.

## Core-loop follow-ups (2026-12-06, from Design/CoreLoopDesign.md)

Stage order (each test measured before the next is tuned):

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
- [ ] Prestige rules once circuit stage works: what resets/keeps/is granted and the trigger (hypothesis recorded in CoreLoopDesign, not decided). Status 2026-12-31: more pressing now, the upgrades run out after about 1-2 hours (G5)
- [ ] Session/offline/save/presentation/endgame decisions after an active continuous session is proven engaging (offline average-rate is a hypothesis only). Status 2026-12-25: settings and 3 save slots exist (`Design/SaveGameDesign.md`); offline earnings still undecided (see G5)
