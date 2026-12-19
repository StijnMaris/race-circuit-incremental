# Three-Path Cruise Look & Passing — Build & Execution Plan

Breaks down [ThreePathCruiseDesign.md](../ThreePathCruiseDesign.md) (decided 2026-12-07) and
the open "fix the racing line follower" + "overtaking just follows from a distance"
items in [TODO.md](../../TODO.md) into **6 sessions** (each ~1–2 files).
Any future session can pick up the next unchecked item whose dependencies are
`[x]`, verify it, and check it off — only the orchestrator changes checkboxes.

The three-path design and its original 12-session plan
([ThreePathCruiseExecutionPlan.md](ThreePathCruiseExecutionPlan.md)) are complete
(all `[x]`), but that plan left no recorded baselines and closed its visual gate
without measurements. This plan is the follow-up: make the shipped result look
right and make passing actually finish.

Plain-words reminders: a **slice** is one ~10 px chunk of track (`TrackSlice`); a
kart's **guide** is its 1D "brain" position `(distance_along_track, lateral_offset)`;
a **cruise path** is one of 3 fixed sideways offsets per slice (`path_v`); **FOLLOW**
is the normal "sit behind the leader" state, **PASS_SETUP** is the attempt to get
alongside, **PASS_COMMIT** is the actual pass.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to run
   together. No tag = one at a time, in order.
3. **Verification after every session** (from `AGENTS.md`):
   - Parse scan: `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
   - Runtime smoke run: `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn`
     (must print `SMOKE ALL DONE`; the harness has a 120 s watchdog — keep it, every
     headless harness must quit on a watchdog timer)
   - Tabs-only indentation in every `.gd` file touched. Check `git status` / file
     mtimes before editing — the user may be live-tuning files in the editor.
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user runs the
   game, looks at/presses the session's Visual check line, and confirms. Only then
   `[~]` → `[x]`.
5. Sessions gated on an open question must not start until the user has answered it.

### Status states

- `[ ]` — Not started, or verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation.
  Not finished; satisfies no `Depends on:`.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

## Dependency & Parallelism Map

```text
Phase 1 — Measure & overlay (baseline before any change)
  ├── [Session 1.1] Record current baselines + disable events for testing (diag_follow.gd, pass_pay_playtest.gd, RacingLineBaselines.md)
  └── [Session 1.2] Debug overlay: draw path 1 + lane + pass lane + gap (TrackDebugDrawer.gd) [PARALLEL GROUP A]
            │
            ▼
Phase 2 — Cruise look (CircuitBuilder / RaceSimulator constants)
  ├── [Session 2.1] Cruise path geometry: Mugello corridor + smoothing + pass/defence edge (CircuitBuilder.gd, Track.gd) [VISUAL CHECK]
  └── [Session 2.2] Lane-choice timing: apex crossing lead, exit severity, approach, hysteresis (RaceSimulator.gd) [VISUAL CHECK] — Depends on 2.1
            │
            ▼
Phase 3 — Passing actually finishes (RaceSimulator.gd)
  └── [Session 3.1] Overtake closing: cap retune + PASS_COMMIT surplus + abort/timeout (RaceSimulator.gd) [VISUAL CHECK]
            │
            ▼
Phase 4 — Body follower (RaceSimulator.gd)
  └── [Session 4.1] Validate + tune bounded-pursuit body follower (RaceSimulator.gd) [VISUAL CHECK]
            │
            ▼
Phase 5 — Final gate
  └── [Session 5.1] Visual gate + record baselines + update TODO (docs only) [VISUAL CHECK]
```

Sessions 1.1 and 1.2 are disjoint (1.1 = tests/baselines, 1.2 = drawer) and may
run together as `[PARALLEL GROUP A]`. Sessions 2.1 and 2.2 both touch
`RaceSimulator.gd`? No — 2.1 touches `CircuitBuilder.gd` + `Track.gd`, 2.2 touches
`RaceSimulator.gd`; they are file-disjoint, but 2.2's tuning depends on seeing the
new path geometry, so it is sequenced after 2.1 rather than parallelised.

## Phase 1 — Measure & overlay (baseline before any change)

### [x] Session 1.1 — Record current baselines + disable events for testing

- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Tests/diag_follow.gd` (add gap/state tracing to the existing guide measurement; reuse the existing F5 events toggle to disable events for testing)
  - `Tests/pass_pay_playtest.gd` (reuse the existing F5 events toggle; record both measurement windows A and C)
  - `Baselines/RacingLineBaselines.md` (add a "Three-path cruise (current, pre-fix)" section: guide gain, `mean_lat_err`, pass counts window A/C, smoke `path_violations`, and which events F5 covers)
- **Tasks:**
  1. In `diag_follow.gd`, add a per-kart trace of `guide_distance`, `guide_v`, chosen cruise lane, `_cruise_target_v`, and `ahead_gap` to the leader, printed once per lap, so the follower and the passing chain can be measured instead of eyeballed.
  2. Make the two harnesses use the existing F5 events toggle (do not add a new flag) to disable events for testing: late-braking, off-track slowdown, corner overspeed risk and forced REJOIN. Record in the baseline file exactly which of those four F5 covers and which it does not; do not invent new toggles for uncovered items.
  3. Run `diag_follow` and `pass_pay_playtest` headless, capture the numbers, and append them to `Baselines/RacingLineBaselines.md` under a new "Three-path cruise (current, pre-fix)" heading. Also record the smoke `path_violations` count.
  4. Do not change any gameplay code in this session.
- **Done criteria:** `diag_follow` prints `FOLLOW ALL DONE` and `pass_pay_playtest` prints `PASSPAY ALL DONE`; both watchdogs quit; baseline file has the recorded numbers; headless scan clean.
- **Visual check (user, in the editor):** n/a — measurement session, no visual change.

### [x] Session 1.2 — Debug overlay: draw path 1 + lane + pass lane + gap `[PARALLEL GROUP A]` `[VISUAL CHECK]`

- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track/TrackDebugDrawer.gd` (draw path 1 with `get_path_v(1)` instead of hard-coded 0; add per-kart chosen-lane marker; for FOLLOW/PASS_SETUP/PASS_COMMIT karts draw the pass lane and the leader gap)
- **Tasks:**
  1. Replace the hard-coded `0` for path 1 (around lines 72–73) with `slice.get_path_v(1)`.
  2. Draw a small marker on each kart showing its chosen cruise lane (0/1/2) from `kart.cruise_lane`.
  3. For karts in FOLLOW/PASS_SETUP/PASS_COMMIT, draw the pass/defence lane they are using and a short line/label showing the gap to the leader in pixels.
  4. Keep all existing overlay features (centre, edges, aim ring) unchanged.
- **Done criteria:** Headless scan clean; smoke `SMOKE ALL DONE`; in the editor with F1 on the overlay shows three separated paths, per-kart lane markers, and a gap readout for passing karts.
- **Visual check (user, in the editor):** F1 on, confirm the overlay now shows path 1 as a real line (not the centre), lane markers move with karts, and the gap readout updates while a pass is attempted.

## Phase 2 — Cruise look (CircuitBuilder / RaceSimulator constants)

### [x] Session 2.1 - Cruise path geometry: Mugello corridor + smoothing + pass/defence edge `[VISUAL CHECK]`

- **Depends on:** Session 1.1
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track/CircuitBuilder.gd` (`_compute_paths` lines 332–365; `_apply_inside_bend_compression` lines 295–329; `PATH_FRACTION`/`PATH_EDGE_MARGIN` lines 48–49)
  - `Scripts/Track.gd` (only if per-track inputs change: painted edge line 281, largest car half width 368–372)
- **Tasks:**
  1. Rebalance the Mugello corridor so the three paths are visibly separated: the car inset, `PATH_EDGE_MARGIN` and `PATH_FRACTION` currently stack three margins and leave only ~8 px on Mugello. Tune these so the outer paths are at least about one kart width apart on Mugello (≈10–13 px half-offset), while keeping generated tracks (±26 usable) working.
  2. Make the inside path at least as far out as the outside path in tight corners (compression currently clamps inside to 8–26 then ×0.7, which can leave the inside shallower than the outside).
  3. Add an optional wrapped moving-average smoothing of `path_v` (one pass) if the overlay shows kinks where compression engages/disengages; gate it behind a flag/constant so it can be turned off.
  4. Decide and implement whether pass/defence lanes (`usable_*`, ±26) should also respect the painted edge on Mugello, so passing karts do not appear on the grass.
  5. Do not change `_apply_inside_bend_compression`'s radius threshold or corner-zone logic unless the overlay shows it is the cause.
- **Done criteria:** Headless scan clean; smoke `SMOKE ALL DONE` with `path_violations=0`; on Mugello the outer paths are at least ~1 kart width apart in the overlay; no kart on painted grass at an apex.
- **Visual check (user, in the editor):** F1 on, Mugello and one F3 procedural circuit: three clearly separated paths; karts visibly move outside → inside → outside; no kart on painted grass at apexes; no obvious zig-zag on straights or esses.

### [x] Session 2.2 - Lane-choice timing: apex crossing lead, exit severity, approach, hysteresis `[VISUAL CHECK]`

- **Depends on:** Session 2.1
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd` (constants lines 154–171; `_cruise_lane_index` lines 1280–1333; scan helpers lines 1344–1411)
- **Tasks:**
  1. Make the inside crossing complete at the apex, not after it: either start the crossing before APEX (lead) or raise the lateral speed used for the crossing, so the ~0.11–0.26 s slide finishes inside the apex zone (check APEX zone lengths first with the overlay/print).
  2. Tune the EXIT severity fraction (currently 0.35) and the 150 px approach distance so medium straights do not weave outside → centre → outside.
  3. Tune the 40 px complex-corner gap hold so esses do not ping-pong between lanes; add hysteresis only if the overlay shows ping-pong.
  4. Record before/after lane-switch counts and any weave observation in the baseline file.
- **Done criteria:** Headless scan clean; smoke passes; overlay shows karts reaching the inside at the apex and exiting cleanly; no ping-pong in esses.
- **Visual check (user, in the editor):** F1 on, Mugello and one F3 circuit: clean out-in-out with no late swoop, no weave on straights/esses, no lane ping-pong.

## Phase 3 — Passing actually finishes

### [x] Session 3.1 - Overtake closing: cap retune + PASS_COMMIT surplus + abort/timeout `[VISUAL CHECK]`

- **Depends on:** Session 2.2
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd` (`_desired_speed` follow cap lines 1455–1463; `_overlap`/state machine lines 539–751; `_reset_pass_to_line` lines 746–751)
- **Tasks:**
  0. Add separate event toggles (prerequisite for testing): split the single `events_enabled` flag into at least two independent flags — one for mistakes/off-track/corner-risk (late braking, runoff slowdown, overspeed risk, REJOIN) and one for the overtaking brain (`_update_overtaking`). Keep F5 as the master "all off" shortcut. Record which items each flag covers in the baseline file.
  1. Shorten the FOLLOW cap approach: lower the 10 px equilibrium gap and/or raise the 0.35 rate so a 55 → 12 px gap closes in a few seconds instead of ~9 s, without causing rear-end bumps.
  2. Give PASS_COMMIT a real speed surplus (small explicit pace bonus or momentum carry) so the passer can actually get ahead; the current removal of the cap alone leaves both karts on the same speed profile.
  3. Add a PASS_COMMIT abort/timeout (and a "fell behind" branch) so no pair stays locked side by side for a lap; return cleanly to FOLLOW/REJOIN.
  4. Review the completion gate (`ahead_gap > 3 × kart width` plus lateral separation) against the Session 1.1 gap trace. Keep the strict gate as the default; only relax it to "sustained alongside + lateral separation" if the measurement shows passes still stall after the surplus (task 2) is added. Record the decision in the baseline file.
  5. Review the overlap gate (1.2 kart widths) against cruise lane switches; if lane transitions break overlap and stall passes, widen or time-gate it.
  6. Run `pass_pay_playtest` before and after; record pass counts for both windows in the baseline file.
- **Done criteria:** Headless scan clean; smoke passes; `pass_pay_playtest` prints `PASSPAY ALL DONE` with pass counts recorded before/after; no watchdog timeouts.
- **Visual check (user, in the editor):** A following kart actually ends up ahead of the kart it was following within a reasonable time; no pair stays locked side by side for a lap; no obvious new spins or runoff during passing.

## Phase 4 — Body follower

### [x] Session 4.1 - Validate + tune bounded-pursuit body follower `[VISUAL CHECK]`

- **Depends on:** Session 3.1
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd` (`_step_body` lines 1007–1155)
- **Tasks:**
  1. Run `diag_follow` and `diag_spin` with events disabled (Session 1.1 flag) to measure the current body gain and hairpin overshoot; record in the baseline file.
  2. Validate the uncommitted bounded-pursuit fix in `_step_body` (lines 1045–1079) against those measurements; tune gains/limits only if the numbers are off.
  3. Keep the body steering change separate from the guide changes (Sessions 2–3) so a regression is attributable.
  4. Do not widen scope to collision physics or drafting (deferred in TODO).
- **Done criteria:** Headless scan clean; `diag_follow` prints `FOLLOW ALL DONE` with body gain closer to 1 and lower `mean_lat_err` than the recorded baseline; `diag_spin` shows no new spin regressions.
- **Visual check (user, in the editor):** Karts visibly track their guide through corners without trailing toward the centre line or spinning in tight corners (F5 events off).

## Phase 5 — Final gate

### [x] Session 5.1 - Visual gate + record baselines + update TODO `[VISUAL CHECK]`

- **Depends on:** Session 4.1
- **Files to create:** None
- **Files to modify:**
  - `Baselines/RacingLineBaselines.md` (final three-path numbers: guide gain, `mean_lat_err`, pass counts, smoke `path_violations`)
  - `TODO.md` (tick the "Fix the racing line follower" item and any AI & Driving items actually completed; leave uncompleted ones unchecked)
- **Tasks:**
  1. Run the full visual checklist on Mugello and one F3 procedural circuit with F1 on and events off (F5).
  2. Re-run `diag_follow`, `diag_spin`, `pass_pay_playtest`, `smoke_test`; record final numbers in the baseline file.
  3. Update `TODO.md` to reflect what was actually completed; do not tick items that were only partially addressed.
  4. Add a short design addendum to `ThreePathCruiseDesign.md` only if a decision changed (e.g. pass/defence lanes now respect the painted edge); otherwise leave the design doc untouched.
- **Done criteria:** Headless scan clean; all four harnesses print their `ALL DONE` lines; baseline file updated; no watchdog timeouts.
- **Visual check (user, in the editor):** On Mugello and one F3 circuit, with F1 on: outer paths clearly separated (≥ ~1 kart width); karts visibly move outside → inside → outside without ping-pong or zig-zag; no kart on painted grass at apexes; a following kart ends up ahead within a reasonable time; no pair locked side by side for a lap; no obvious new spins or runoff.

## Open questions (answer before the gated session runs)

- **Q1 — How to disable events cleanly (blocks Session 1.1).** RESOLVED 2026-12-17: reuse the existing F5 events toggle; do not add a new flag. Session 1.1 records which of the four items (late-braking, off-track slowdown, corner overspeed risk, REJOIN) F5 actually covers.
- **Q2 — Pass/defence lanes on Mugello (blocks Session 2.1).** RESOLVED 2026-12-17: respect the painted edge on Mugello so passing karts do not appear on grass; keep usable corridor on generated tracks.
- **Q3 — Completion gate for passing (blocks Session 3.1).** RESOLVED 2026-12-17: keep the strict `ahead_gap > 3 × kart width` gate as default; only relax to "sustained alongside + lateral separation" if the Session 1.1 gap trace shows passes still stall after the surplus is added. Record the decision in the baseline file.

## Future improvements (not sessions)

- Per-kart lane variety (rolling `preferred_lane` from traits) — design seam exists; phase 2 of the three-path design.
- Path-dependent speeds (a knob noted in the design, currently none).
- Drafting behaviour (not implemented).
- Collision physics toggle (positional separation + bump impulse today).
- Pass/pit popups and marshal board (separate game-feel task).
- Economy rebalance after pass-frequency changes (only if measurements show income drift).

## Notes for the orchestrator

- `RaceSimulator.gd`, `CircuitBuilder.gd`, `TrackSlice.gd`, `TrackDebugDrawer.gd`, `Kart.gd`, `diag_follow.gd`, `Scenes/track.tscn`, `ConfigData.gd`/`.tres` and several other files are **modified and uncommitted** (three-path + hold-to-boost + UI work plus possible live tuning). Check `git status` and file mtimes before every edit; never revert unrelated hunks.
- Sessions 2.2, 3.1 and 4.1 all touch `RaceSimulator.gd` and are sequenced, not parallelised, for that reason.
- No test framework exists; verification is headless scan + smoke + harnesses + human eyes. Scan alone has missed runtime API bugs here before.