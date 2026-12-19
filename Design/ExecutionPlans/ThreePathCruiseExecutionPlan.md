# Three-Path Cruise Line — Build & Execution Plan

Breaks down [ThreePathCruiseDesign.md](../ThreePathCruiseDesign.md) and
[GameVision.md](../GameVision.md) into **12 sessions** (each ~1–2 files).
Any future session can pick up the next unchecked item whose dependencies
are `[x]`, verify it, and check it off — only the orchestrator changes
checkboxes.

The design header says "Design only" plus a Decisions taken table dated
2026-12-07 — the same status pattern as `RacingLineGenerationDesign.md`,
from which the previous execution plan was derived. This plan treats that
table as decided. Four places where the design text and the current code
disagree are recorded as open questions below; they are verification gaps,
not new design scope, and the sessions they block must not start until
they are answered.

Plain-words reminders (full glossary in the design doc): a **slice** is
one ~10 px chunk of track (`TrackSlice`); a kart's **guide** is its 1D
"brain" position `(distance_along_track, lateral_offset)`; a **cruise
path** is one of 3 fixed sideways offsets per slice (`path_v`).

Verified against the real code while planning (2026-12-07, working tree;
`git status` at planning time showed only `Design/ThreePathCruiseDesign.md`
modified): every class, and every method/field this plan names, exists
today, but several design line numbers have moved. Actual locations used
below: `CircuitBuilder._compute_racing_line` lines 371–419,
`_compute_racing_line_rubber_band` line 422, helpers lines 540–581,
`_compute_racing_line_from_shape` line 584, `_compute_speed_profile`
line 647; `RaceSimulator` cruise/pit/rejoin reads at lines 462, 468, 587,
746; spawn/reset placement in `Scripts/Track.gd` line 309
(`_reset_karts_on_current_circuit`); debug drawer reads at lines 75 and
136; `TrackSlice.racing_line_v` line 13, `racing_line_curvature` line 14,
`authored_racing_line_v` line 15. The new APIs (`path_v`, `get_path_v()`,
`_compute_paths`, `_cruise_lane_index`, `_cruise_target_v`,
`Kart.preferred_lane`/`cruise_lane`) do not exist yet — creating them is
named explicitly in Sessions 1.2, 1.3, 2.1 and 3.1.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = completely disjoint
   files, safe to run together. No tag = one at a time, in order.
3. **Verification after every session** (from `AGENTS.md`; scan alone is
   never enough — a parse-only pass has missed runtime API bugs here):
   - Parse scan:
     `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
   - Runtime smoke run:
     `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn`
     (must print `SMOKE ALL DONE`; the harness has a 120 s watchdog —
     keep it, every headless harness must quit on a watchdog timer)
   - Tabs-only indentation in every `.gd` file touched. Check
     `git status` / file mtimes before editing — the user may be
     live-tuning files in the editor.
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user
   runs the game, looks at/presses the session's Visual check line, and
   confirms. Only then `[~]` → `[x]`.
5. Sessions gated on an open question (Q1–Q4 below) must not start until
   the user has answered it. Proposed answers are spelled out so that,
   once approved, the session can run without re-reading the code.

### Status states

- `[ ]` — Not started, or verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation.
  Not finished; satisfies no `Depends on:`.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

### Out of scope (design Section 10 — no session may add these)

No QP/optimiser work of any kind; no per-lane speeds; no per-kart lane
variety (rolling `preferred_lane` from traits stays future work); no
pass-lane, pit-lane, body, mistake, or generator changes; no
`REJOIN_LINE` enum rename; no economy rebalance; no hand-editing
generated `.uid` files. Archive, don't delete (design Section 6.0):
everything superseded moves to `Design/Archive/`, `Archive/Scripts/`,
or `Archive/Tests/` first, in the same session that removes it live.

## Open questions (answer before the gated session runs)

### Q1 — Speed profile source (blocks Session 2.1) · DESIGN/CODE MISMATCH

The design (decision 3, Sections 2, 6.3, 9) says `target_speed` already
comes from centre-line curvature today and stays unchanged. The code
disagrees: `CircuitBuilder._compute_speed_profile` (lines 647–710) takes
pass 1 from a smoothed copy of `racing_line_curvature` (line 671) and
measures segment lengths `seg[i]` along the `racing_line_v` polyline
(lines 679–681). `racing_line_curvature` is written only by the optimiser
branch this design deletes (line 419). Left unchanged, the profile would
degenerate to "320 px/s everywhere" (zero line curvature → clamp max, and
the braking/acceleration passes never lower it) — karts would not slow
for corners at all.

**Proposed answer:** implement decision 3 literally, in Session 2.1:
pass 1 reads `slice.curvature` directly (it is already smoothed ±4 slices
in `build_from_curve`, so no second smoothing array), `seg[i]` is the
distance between neighbouring `slice.center_pos` values, and every
constant stays (`REFERENCE_GRIP 576`, clamp 80–320, braking/acceleration
140, 2 wrapped passes). Consequence to accept explicitly: corner target
speeds will be *lower* than today's optimised-line speeds (the centre
line bends sharper than the flat line), so laps get slower — the design's
Section 9 claim of "second-order drift" is wrong, and per the same
section there is **no rebalance** in this plan. The Phase 4 visual gate
must watch corner speed, not just paths.

### Q2 — Which slice `_cruise_target_v` samples (blocks Sessions 3.1, 3.4)

Design Section 4.2's pseudocode samples `_lookahead_slice(kart)`
(35–85 px, factor 0.35). Every actual call site today samples
`_lateral_target_slice(kart)` (18–43.7 px, factor 0.18 — the measured
compromise documented at `RaceSimulator.gd` lines 43–59, and the subject
of the open follower item in `TODO.md` line 4).

**Proposed answer:** preserve today's sampling slice. Signature:
`_cruise_target_v(kart: Kart, target_slice: TrackSlice) -> float` —
CRUISE/REJOIN, PIT_EXIT, the REJOIN finish check and `_reset_pass_to_line`
pass their existing `_lateral_target_slice(kart)` result; the debug
drawer passes the `aim_slice` it already computes (line 133). Only the
*lane choice* is new; the slice each site reads does not change. The
alternative (literal Section 4.2 pseudocode, `_lookahead_slice` inside
the helper) silently swaps the tuned 0.18 lateral lookahead for 0.35.

### Q3 — `Tests/diag_follow.gd` (blocks Session 3.3)

The design archives `diag_racing_line`, `diag_minicurv`, and
`diag_qp_visual` (Section 6.1) but misses `Tests/diag_follow.gd`, which
reads `slice.racing_line_v` three times (lines 84, 86, 90) and would
break when Session 3.5 removes the field. `TODO.md` line 4 still names
`diag_follow.gd` as the harness for the open body-following fix, and the
design leaves the body step untouched (Section 2), so that diagnostic
keeps its subject.

**Proposed answer:** update it (Session 3.3), keeping every printed
`FOLLOW`/`FOLLOWTRACE` field name and the 180 s watchdog. The alternative
is archiving `diag_follow.*` to `Archive/Tests/` with the other three.

### Q4 — Dead field and parameter name (blocks Sessions 2.1, 3.5)

Three leftovers the design does not name:

- `TrackSlice.racing_line_curvature` (line 14): only writer is the
  optimiser branch, only reader is the old speed profile. **Proposed:**
  remove it in Session 3.5 together with `racing_line_v` (both field
  lines quoted in the Session 1.1 archive copy).
- `TrackSlice.authored_racing_line_v` (line 15): **proposed keep** — the
  renamed Mugello shape estimate writes it directly (Session 2.1), and
  the drawer's grey authored-line comparison (lines 98–112) keeps
  working against the new inside path.
- `build_from_curve(..., compute_racing_line: bool = true)`: **proposed**
  rename to `compute_speed_profile`, keeping its position, so it now
  gates only the speed profile (Mugello derivation and `_compute_paths`
  always run — both are cheap arithmetic). Callers are unaffected:
  `Track.gd` lines 244 and 293 do not pass it, and
  `CircuitGenerator.gd` line 262 passes `false` positionally, which keeps
  its current "skip the speed profile" effect for validation builds.

Proposed names for the renamed Mugello helpers (Session 2.1):
`_estimate_authored_offset_from_shape` (was `_compute_racing_line_from_shape`)
and `_derive_centre_from_authored_line` (the new shift step).

## Dependency & Parallelism Map

```text
Phase 1: Archive copy + additive fields (no behaviour change)
  ├── [Session 1.1] Archive continuous-line CircuitBuilder block [PARALLEL GROUP A]
  ├── [Session 1.2] TrackSlice path_v + get_path_v()              [PARALLEL GROUP A]
  └── [Session 1.3] Kart preferred_lane / cruise_lane             [PARALLEL GROUP A]
            │
            ▼
Phase 2: Builder computes paths (field kept one step longer, per design §10)
  └── [Session 2.1] _compute_paths + Mugello demotion + centre speeds  (Q1, Q4)
            │
            ▼
  └── [Session 2.2] Smoke harness path checks
            │
            ▼
Phase 3: Simulator consumes paths, then the field leaves
  ├── [Session 3.1] _cruise_lane_index / _cruise_target_v + call sites [PARALLEL GROUP B] (Q2)
  └── [Session 3.2] Spawn/reset placement on preferred lane            [PARALLEL GROUP B]
            │
            ▼
  └── [Session 3.3] diag_follow measures the cruise target              (Q3)
  └── [Session 3.4] Debug overlay: 3 paths + aim ring     [VISUAL CHECK]
            │
            ▼
  └── [Session 3.5] Remove racing_line_v live; archive line diags
            │
            ▼
Phase 4: Documentation + visual gate
  └── [Session 4.1] Archive minimum-curvature docs + reference sweep
            │
            ▼
  └── [Session 4.2] Section 8 visual gate                 [VISUAL CHECK]
```

Sessions 2.1 and 2.2 are sequential on the same builder/smoke surface;
Sessions 3.3–3.5 are sequential because each needs the previous session's
API (helper → drawer → field removal). Parallel groups A and B are
file-disjoint (verified in each session's file list).

## Phase 1 — Archive copy + additive fields

### [x] Session 1.1 — Archive the continuous-line CircuitBuilder block `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:**
  - `Archive/Scripts/Track/CircuitBuilderRacingLineArchived.gd`
- **Files to modify:** None
- **Tasks:**
  1. Header comment on the new file: source
     `Scripts/Track/CircuitBuilder.gd`; archive date (the date this
     session runs); "Superseded by Design/ThreePathCruiseDesign.md — not
     called by live code"; quoted field lines
     `var racing_line_v: float = 0.0` (`TrackSlice.gd` line 13) and
     `var racing_line_curvature: float = 0.0` (line 14).
  2. Copy **verbatim, tabs preserved** (design Section 6.0): the
     constants block at `CircuitBuilder.gd` lines 40–91 (`RUBBER_BAND_*`,
     `RACING_LINE_EDGE_MARGIN`, `RACING_LINE_FINAL_SMOOTHING_RADIUS`,
     all `MINCURV_*`), the optimiser branch of the dispatcher (lines
     406–419), `_compute_racing_line_rubber_band` including the
     window-bump refinement (lines 422–538), and helpers `_turn_angle_at`,
     `_bend_energy_range`, `_window_max_delta` (lines 540–581). The
     Mugello shape-derivation code (lines 584–644) stays live and is
     **not** part of this copy.
  3. Scaffolding only (design Section 6.0 guardrail): `extends RefCounted`,
     **no** `class_name CircuitBuilder` (that name stays live) — no
     class name at all is fine for an inert record. Change nothing else;
     if the copy does not parse, fix only this scaffolding, never drop
     archived code.
  4. Do not edit the live `CircuitBuilder.gd` in this session.
- **Done criteria:** Headless editor scan exits cleanly with zero script
  errors; the archive file contains `_compute_racing_line_rubber_band`,
  `RUBBER_BAND_ITERATIONS`, and assignments to `racing_line_v`;
  `git status` shows only the new archive file from this session.

### [x] Session 1.2 — `TrackSlice`: `path_v` + `get_path_v()` `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track/TrackSlice.gd`
- **Tasks:**
  1. Add the design Section 3.1 field and accessor verbatim (comment
     included): `var path_v: Array[float] = [0.0, 0.0, 0.0]` and
     `get_path_v(path_index: int) -> float` returning
     `path_v[clampi(path_index, 0, 2)]`, placed beside `racing_line_v`.
  2. Keep `racing_line_v` (line 13) and `racing_line_curvature` (line 14)
     for now — staged removal is Session 3.5, per the design Section 10
     note. `usable_min_v` / `usable_max_v` unchanged.
- **Done criteria:** Headless scan clean and smoke run prints
  `SMOKE ALL DONE`; no behaviour change (all paths still `[0, 0, 0]`
  until Session 2.1).

### [x] Session 1.3 — `Kart`: `preferred_lane` / `cruise_lane` fields `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Kart/Kart.gd` (fields beside `target_v`, line 42)
- **Tasks:**
  1. Add design Section 5 verbatim:
     `var preferred_lane: int = 1` (cruise path used when no corner is
     near) and `var cruise_lane: int = 1` (lane chosen this tick).
  2. Do **not** roll `preferred_lane` in `roll_driver_traits()`
     (lines 162–167 stay untouched) and do not consult `aggression` for
     path choice anywhere in this session — phase 1 is deliberately inert.
- **Done criteria:** Headless scan clean and smoke run prints
  `SMOKE ALL DONE`.

## Phase 2 — Builder computes the 3 paths

### [x] Session 2.1 — CircuitBuilder: `_compute_paths`, Mugello demotion, centre-based speeds
- **Depends on:** Session 1.1, Session 1.2, and Open Questions Q1 + Q4 answered
- **Files to create:**
  - `Archive/Scripts/Track/RacingLineOptimizer.gd` (+ `.gd.uid`) — moved
    destination, contents unchanged
- **Files to modify:**
  - `Scripts/Track/CircuitBuilder.gd`
  - `Scripts/Track/RacingLineOptimizer.gd` (+ `.uid`) — moved out
    (no longer under `Scripts/`)
  - `Archive/Scripts/Track/CircuitBuilderRacingLineArchived.gd` —
    conditional: scaffolding fix only, and only if the headless scan
    fails on it
- **Tasks:**
  1. Archive first (design Section 6.0): move
     `Scripts/Track/RacingLineOptimizer.gd` and its `.uid` to
     `Archive/Scripts/Track/` unchanged (it keeps its `class_name`, as
     archived `Car.gd` does). Use `git mv` in the shell where tracked;
     never hand-edit the `.uid`.
  2. Rename the `build_from_curve` parameter `compute_racing_line` →
     `compute_speed_profile` (Q4 proposed), keeping its position and
     default `true`, and rewrite its header comment (lines 110–126):
     the flag now gates only `_compute_speed_profile`. Positional
     callers need no edits (verified: `Track.gd` lines 244, 293 do not
     pass it; `CircuitGenerator.gd` line 262 passes `false`).
  3. In `build_from_curve`, replace the `_compute_racing_line(...)` call
     (line 266) with, in order: `if curve_is_racing_line:` →
     `_derive_centre_from_authored_line(slices)`; then
     `_compute_paths(slices)`; then the speed profile under the renamed
     flag. Update the pipeline comment (lines 252–262) to match.
  4. `_derive_centre_from_authored_line(slices)` (new): call
     `_estimate_authored_offset_from_shape(slices)`, then the existing
     shift loop verbatim (old lines 402–405: centre
     `-= normal * authored_racing_line_v`, rebuild both edges from
     `width_left`/`width_right`). The old copy-to-authored/reset loop
     (lines 399–401) is deleted — it only existed to rescue the estimate
     from the `racing_line_v` scratch field.
  5. `_estimate_authored_offset_from_shape` is the old
     `_compute_racing_line_from_shape` (lines 584–644) renamed, body
     unchanged except it writes and re-reads `slice.authored_racing_line_v`
     where it previously wrote/read `slice.racing_line_v` (assignment
     old line 629, smoothing reads old line 641, clamp old line 644).
     `SHAPE_*` constants unchanged. Rewrite the stale `curve_is_racing_line`
     comment (lines 111–119): the curve is the authored desired line used
     only to derive centre/edges (design Section 6.2); the flag name stays.
  6. New `_compute_paths(slices)` after `_apply_inside_bend_compression`,
     plus top constants `PATH_FRACTION = 0.7` and
     `PATH_EDGE_MARGIN = 6.0`. Per slice, design Section 3.2 verbatim:
     `bound_min = maxf(usable_min_v, -(width_left - PATH_EDGE_MARGIN))`,
     `bound_max = minf(usable_max_v, width_right - PATH_EDGE_MARGIN)`,
     degenerate fallback to the usable bounds when
     `bound_min >= 0.0 or bound_max <= 0.0` (same logic as old lines
     435–437); `path_v[0] = bound_min * PATH_FRACTION`,
     `path_v[1] = clampf(0.0, bound_min, bound_max)`,
     `path_v[2] = bound_max * PATH_FRACTION`. No smoothing pass (design
     Section 3.2).
  7. `_compute_speed_profile` centre version (Q1 proposed): pass 1
     `target_speed = clampf(sqrt(REFERENCE_GRIP / maxf(absf(slice.curvature), CURVATURE_EPSILON)), MIN_REFERENCE_SPEED, MAX_REFERENCE_SPEED)`
     reading `slice.curvature` directly (already smoothed ±4 slices —
     delete the `racing_line_curvature` smoothing array, old lines
     665–672); `seg[i]` = wrapped distance between `center_pos` values
     (old lines 675–681 with the centre polyline); braking/acceleration
     passes unchanged (old lines 691–710).
  8. Delete the live code archived in Session 1.1: constants block
     (old lines 40–91), the dispatcher `_compute_racing_line` including
     its optimiser branch (old lines 371–419), `_compute_racing_line_rubber_band`
     and helpers (old lines 422–581). Fix the stale frames-pass comment
     mentioning `racing_line_v` defaults (old lines 209–214).
- **Done criteria:** Headless scan clean (zero script errors); smoke run
  prints `SMOKE ALL DONE` with interim `worst_racing_v=0.0` recorded
  (the simulator still reads the now-dead field until Phase 3 — karts
  drive the centre line in this interim state, which is expected and is
  **not** the Phase 4 visual gate). No remaining live references to
  `RacingLineOptimizer`, `_compute_racing_line`, or `RUBBER_BAND_*` in
  `Scripts/`. Path spot-values are verified numerically in Session 2.2.

### [x] Session 2.2 — Smoke harness: path checks
- **Depends on:** Session 2.1
- **Files to create:** None
- **Files to modify:**
  - `Tests/smoke_test.gd`
- **Tasks:**
  1. Replace the generated-circuit loop (lines 35, 41, 44):
     `worst_racing_v` → `worst_path_v` over all 3 `get_path_v(i)` values
     per slice; count `path_violations` where any path sits outside
     `[usable_min_v, usable_max_v]`, or outside the edge-margin bounds
     `[maxf(usable_min_v, -(width_left - 6.0)), minf(usable_max_v, width_right - 6.0)]`
     on non-degenerate slices only (`bound_min < 0.0 < bound_max`, the
     same condition as the `_compute_paths` fallback). Print
     `worst_path_v=` and `path_violations=`.
  2. Replace the Mugello loop (lines 57–60) the same way:
     `mugello_max_path_v` over all 3 paths of the booted circuit.
  3. Keep the 120 s watchdog (lines 24–28) and every other print untouched.
- **Done criteria:** Headless scan clean; smoke run prints
  `SMOKE ALL DONE` with `path_violations=0`; recorded numbers match the
  design's worked examples within slice variation (≈16.8 px for
  uncompressed 30/30 generated slices, ≈11.2 × `TRACK_WORLD_SCALE` for
  Mugello — record the actual printed values, label deviations as
  hypotheses, not causes).

## Phase 3 — Simulator consumes paths; field removal

### [x] Session 3.1 — RaceSimulator: cruise helpers + call-site swaps `[PARALLEL GROUP B]`
- **Depends on:** Session 1.3, Session 2.1, and Open Question Q2 answered
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd`
- **Tasks:**
  1. Add `const CRUISE_CORNER_LOOKAHEAD_DISTANCE: float = 150.0` beside
     `CORNER_SCORE_SLICE_OFFSET_DISTANCE` (line 152; same 150 px
     precedent).
  2. Add `_cruise_lane_index(kart: Kart) -> int` (design Section 4.1):
     guard `kart == null or slices.is_empty()` → return 1; step count
     `int(CRUISE_CORNER_LOOKAHEAD_DISTANCE / slice_spacing)` (guard
     `slice_spacing <= 0.0` → treat as 10.0); from step 0 upward take
     `get_slice_at_distance(kart.distance_along_track + float(step) * slice_spacing)`
     (lookup wraps around the lap, so the start/finish seam is safe) and
     return on the **first** slice with
     `corner_zone != int(GameEnums.CornerZone.STRAIGHT)`:
     `curvature > 0.0` → 2, `curvature < 0.0` → 0, `curvature == 0.0` →
     fall through to `kart.preferred_lane`. No corner in reach →
     `kart.preferred_lane` (phase 1: always 1).
  3. Add `_cruise_target_v(kart: Kart, target_slice: TrackSlice) -> float`
     (Q2 proposed signature): `kart == null` → 0.0; otherwise
     `var lane := _cruise_lane_index(kart)`, `kart.cruise_lane = lane`,
     then `kart.target_v` if `target_slice == null` else
     `target_slice.get_path_v(lane)`.
  4. Swap the four readers, preserving each site's existing slice and
     null guard; update only the touched blocks' comments
     ("racing line" → "cruise path"):
     - PIT_EXIT past merge distance (lines 461–462):
       `kart.target_v = _cruise_target_v(kart, lateral_slice)`
     - CRUISE / REJOIN_LINE (lines 467–468): same assignment; the leader
       defense offset add + clamp to `lateral_slice.usable_min/max_v`
       (lines 469–475) unchanged.
     - REJOIN_LINE finish check in `_update_overtaking` (lines 586–588):
       compare `absf(kart.lateral_offset - _cruise_target_v(kart, line_slice)) < REJOIN_TOLERANCE`.
     - `_reset_pass_to_line` (lines 745–747): same comparison with `>=`.
  5. Explicitly untouched: FOLLOW tuck-in (lines 613–617), PASS_SETUP /
     PASS_COMMIT lanes (lines 640–683), wreck swerve (lines 564–572),
     running-wide override (lines 490–495), the `move_toward(...,
     LATERAL_SPEED)` slide (line 508), and `_desired_speed`.
- **Done criteria:** Headless scan clean; smoke run prints
  `SMOKE ALL DONE`. Grep: no `racing_line_v` remains in
  `RaceSimulator.gd`. (The debug drawer still reads the field until
  Session 3.4 — it compiles, and its aim ring is interim-wrong but not
  yet visual-gated.)

### [x] Session 3.2 — Spawn/reset placement on the preferred lane `[PARALLEL GROUP B]`
- **Depends on:** Session 1.2, Session 1.3
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track.gd` (one line in `_reset_karts_on_current_circuit`)
- **Tasks:**
  1. Line 309: `kart.lateral_offset = starting_slice.get_path_v(kart.preferred_lane) if starting_slice != null else 0.0`
     (design Section 4.3). Phase 1 `preferred_lane` is always 1, so this
     is wiring only — same numbers as today's centre fallback.
  2. Verify this was the only live `racing_line_v` read in `Track.gd`
     (grep after the edit: zero hits).
- **Done criteria:** Headless scan clean; smoke run prints
  `SMOKE ALL DONE` (its F3 switch exercises this reset path).

### [x] Session 3.3 — `diag_follow` measures the cruise target afterwards
- **Depends on:** Session 3.1
- **Files to create:** None
- **Files to modify:**
  - `Tests/diag_follow.gd`
- **Tasks:**
  1. Header comment (lines 2–8): `slice.racing_line_v` → the cruise path
     target; replace "a QP-success circuit" (line 8) with plain wording
     (generated seed index 2, unchanged seed).
  2. Line 84: `alpha` becomes
     `float(simulator.call("_cruise_target_v", kart, simulator.call("_lateral_target_slice", kart)))`.
  3. Line 86: `look_alpha` becomes
     `float(simulator.call("_cruise_target_v", kart, look_slice))`.
  4. Line 90: `body_alpha` becomes
     `body_slice.get_path_v(int(kart.get("cruise_lane")))` when
     `body_slice != null`, else 0.0 (the path the body slice is on).
  5. Keep every accumulator, print label (`mean_abs_alpha`, gains,
     `FOLLOWTRACE` fields), sample timing, and the 180 s watchdog
     unchanged — only what `alpha`/`look_alpha`/`body_alpha` mean changes.
- **Done criteria:** Headless scan clean; runtime run
  `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_follow.tscn`
  prints `FOLLOW ALL DONE`; record the `mean_abs_alpha` /
  `gain_lat_vs_alpha` lines for Mugello and generated-seed2 (these are
  now measured against the cruise target).

### [x] Session 3.4 — Debug overlay: draw the 3 paths + aim ring `[VISUAL CHECK]`
- **Depends on:** Session 3.1
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track/TrackDebugDrawer.gd`
- **Tasks:**
  1. Replace the speed-coloured continuous-line block (lines 50–75,
     including the now-unused min/max-speed locals) with two fixed-colour
     path polylines drawn as wrapped per-slice segments (same wrap
     pattern as the existing loop): path 0 in
     `Color(0.3, 0.8, 1.0, 0.9)`, path 2 in `Color(1.0, 0.6, 0.2, 0.9)`,
     width 2.0, via `slice.get_world_pos(slice.get_path_v(0or2))`.
  2. Keep the dashed magenta centre loop (lines 77–96) as path 1 — it
     already draws offset 0.0; update its comment to say dashed magenta
     = centre cruise path.
  3. Authored grey line (lines 98–112) unchanged — `authored_racing_line_v`
     was kept (Q4), so Mugello still shows the hand-authored line next
     to the inside cruise path.
  4. Aim ring (lines 133–137): `aim_slice.get_world_pos(simulator._cruise_target_v(kart, aim_slice))`
     (direct call, matching the existing `simulator._lookahead_slice`
     call at line 133). Update the block comment (lines 121–126).
- **Done criteria:** Headless scan clean; smoke run prints
  `SMOKE ALL DONE`. Tagged `[VISUAL CHECK]` — orchestrator marks `[~]`,
  not `[x]`.
- **Visual check (user, in the editor):** F5 to run, F1 for the overlay.
  Three paths are drawn (cyan −normal, dashed magenta centre, orange
  +normal); the outer paths pinch narrower on the inside of tight bends
  (usable-bounds compression); on Mugello the grey authored line tracks
  near the inside cruise path at apexes. The white aim ring sits on the
  kart's chosen path ahead of it and steps to the inside path before
  bends. Full lap behaviour is gated in Session 4.2.

### [x] Session 3.5 — Remove `racing_line_v` live; archive the line-measuring diags
- **Depends on:** Session 2.2, Session 3.1, Session 3.2, Session 3.3, Session 3.4
- **Files to create:**
  - `Archive/Tests/diag_racing_line.gd` (+ `.uid`, `.tscn`) — moved destinations
  - `Archive/Tests/diag_minicurv.gd` (+ `.uid`, `.tscn`) — moved destinations
  - `Archive/Tests/diag_qp_visual.gd` (+ `.uid`, `.tscn`) — moved destinations
- **Files to modify:**
  - `Scripts/Track/TrackSlice.gd` (delete field line 13; delete line 14
    `racing_line_curvature` if Q4 was answered "remove")
  - `Tests/diag_racing_line.*`, `Tests/diag_minicurv.*`,
    `Tests/diag_qp_visual.*` — moved out of `Tests/`
  - Conditional, only if the scan fails on archived files:
    `Archive/Scripts/Track/CircuitBuilderRacingLineArchived.gd`,
    `Archive/Scripts/Track/RacingLineOptimizer.gd`, the archived
    `Archive/Tests/diag_*` copies — scaffolding fixes only (see task 4)
- **Tasks:**
  1. Pre-check: grep the live (non-`Archive/`) tree for `racing_line_v`.
     Expected hits after Sessions 3.1–3.4: only `TrackSlice.gd` line 13
     (the field) — if any code reader remains, stop and report; do not
     expand this session's file list to chase it.
  2. Archive first: `git mv` each diag trio (`.gd` + `.gd.uid` + `.tscn`)
     to `Archive/Tests/` with the same filenames, contents unchanged.
     `.uid` files move with their `.gd`; never hand-edit them.
  3. Delete `racing_line_v` from `TrackSlice.gd` (and
     `racing_line_curvature` per Q4).
  4. Run the headless scan. The archived copies still mention
     `racing_line_v` / `RacingLineOptimizer` with typed slices and may
     now fail to parse. If so, fix **only the archive copies'**
     scaffolding — e.g. untype the slice parameters/locals so property
     access is dynamic — never delete archived code, and never re-add
     the field to live code to make an archive parse (design Section 6.0
     guardrail, applied to all archived copies).
  5. Re-grep: live-tree `racing_line_v` hits only in `Archive/`, design
     docs, `Baselines/` history, and `TODO.md` line 4 (cleaned up in
     Session 4.1).
- **Done criteria:** Headless scan clean (zero script errors, archived
  files parsing); smoke run prints `SMOKE ALL DONE`;
  `diag_follow.tscn` run still prints `FOLLOW ALL DONE`;
  `git status` shows the diag moves as renames.

## Phase 4 — Documentation + visual gate

### [x] Session 4.1 — Archive the minimum-curvature docs; sweep live references
- **Depends on:** Session 3.5
- **Files to create:**
  - `Design/Archive/RacingLineGenerationDesign.md` — moved destination
  - `Design/Archive/RacingLineGenerationExecutionPlan.md` — moved destination
- **Files to modify:**
  - `Design/Archive/RacingLineGenerationDesign.md` (banner only, after the move)
  - `Design/Archive/RacingLineGenerationExecutionPlan.md` (banner + one link fix, after the move)
  - `Baselines/RacingLineBaselines.md` (line 4 path; reproduction commands lines 15–17)
  - `TODO.md` (line 4 wording only)
  - `Design/RacingLineGenerationDesign.md` / `Design/RacingLineGenerationExecutionPlan.md` — moved out of `Design/`
- **Tasks:**
  1. `git mv` both documents to `Design/Archive/`, same filenames.
  2. Add a banner at the top of each:
     "Superseded by the three-path cruise design (see
     `../ThreePathCruiseDesign.md`, decisions 2026-12-07): the continuous
     minimum-curvature line was replaced by 3 fixed cruise paths. Kept
     as the decision record for the road not taken; not live guidance."
     Content otherwise unchanged.
  3. Fix the one link the move breaks: in the archived execution plan,
     `[GameVision.md](GameVision.md)` → `[GameVision.md](../GameVision.md)`
     (lines 3–4). The same-folder design link stays valid. (Verified:
     `RacingLineGenerationDesign.md` contains no `.md` links.)
  4. `Baselines/RacingLineBaselines.md`: line 4 →
     `Design/Archive/RacingLineGenerationExecutionPlan.md`; reproduction
     commands (lines 15–17) `res://Tests/diag_racing_line.tscn` /
     `diag_minicurv.tscn` → `res://Archive/Tests/...` so the historical
     numbers stay reproducible. Recorded numbers and prose otherwise
     unchanged.
  5. `TODO.md` line 4 only: `slice.racing_line_v` → the cruise path
     target (`_cruise_target_v`), keeping the `diag_follow.gd` /
     `diag_spin.gd` / baselines references — the body-following problem
     itself is **not** closed by this plan.
  6. Final grep: `Design/RacingLineGeneration` and `racing_line_v` across
     `Design/*.md`, `Baselines/`, `TODO.md` — only deliberate historical
     pointers (the archived docs, this plan, the three-path design) may
     remain. Do not edit `ThreePathCruiseDesign.md` or this plan in this
     session.
- **Done criteria:** Both docs exist under `Design/Archive/` with
  banners; `git status` shows renames; the two fixed links resolve by
  eye; no code files touched (scan/smoke not required for a docs-only
  session, but run the scan if in doubt).

### [x] Session 4.2 — Section 8 visual gate `[VISUAL CHECK]`
- **Depends on:** Session 3.4, Session 3.5, Session 4.1
- **Files to create:** None
- **Files to modify:** None initially. Tune-only, one file per iteration
  if (and only if) a check below fails:
  - `Scripts/Track/CircuitBuilder.gd` (`PATH_FRACTION` only), or
  - `Scripts/Track/RaceSimulator.gd` (`CRUISE_CORNER_LOOKAHEAD_DISTANCE` only)
- **Tasks:**
  1. Headless scan + smoke run clean first (this earns `[~]`, not `[x]`).
  2. Mugello lap (design check 1): F5, F1 overlay on. Every kart dives
     to the inside path before each bend, apexes clip inside **without**
     driving on the painted grass (inside path ≈ +11.2 ×
     `TRACK_WORLD_SCALE` px from the derived centre), karts drift back
     toward centre on exits and straights. Also watch corner speeds
     (Q1 consequence): karts should still slow visibly for bends.
  3. Procedural circuit (check 2): F3 to an unseen layout; same dive
     behaviour, outer paths visibly ≈16.8 px out at 30/30 widths.
  4. Racing still happens (check 3): over a few laps (F2 cycles speed)
     confirm overtakes, FOLLOW tuck-ins, mistakes and running-wide
     still occur — the field must not become a single-file train.
  5. No weaving (check 4): karts don't ping-pong between paths on
     straights or through esses; each transition is one gradual slide.
     If ping-pong appears, record where (corner / track position) and
     label the cause a hypothesis until measured.
  6. Pit spawn (check 5): buy a kart (upgrades menu) or spawn one; it
     merges from the pit lane onto the cruise path and joins CRUISE.
  7. If a check fails, tune **one** constant per iteration, then re-run
     the failed check: `PATH_FRACTION` [0.7] if paths sit too wide/narrow
     against the edges; `CRUISE_CORNER_LOOKAHEAD_DISTANCE` [150.0] if the
     dive starts too early (parks inside down the straight) or too late
     (wide apex); `LATERAL_SPEED` [140.0] stays unchanged initially.
     Record before/after values and what changed on screen.
- **Done criteria:** Clean scan + smoke, then user confirms all five
  checks above (any tune iteration recorded with its before/after
  constant). Orchestrator marks `[~]` after the clean headless run and
  `[x]` only after the user's confirmation.
- **Visual check (user, in the editor):** Play Mugello and one F3
  procedural circuit with F1 on for at least a lap each; confirm the
  five behaviours in tasks 2–6. "Right" = inside dives before bends,
  centre on straights/exits, no grass at Mugello apexes, racing still
  happens around the cruise line, no ping-pong, pit merges join CRUISE.

## Future improvements (not sessions)

From design Sections 3.2, 5, and 9 — deliberately left for later, each a
small change at the `_cruise_lane_index` seam:

- Roll `preferred_lane` per kart in `roll_driver_traits()` so some karts
  cruise left/right on straights (phase-1 variety seam).
- Gate or scale the inside dive by the existing `aggression` trait
  (e.g. dive only if `aggression > 0.4`, or scale the 150 px scan).
- Per-lane speed factors in `_desired_speed()` keyed on `kart.cruise_lane`
  — explicitly excluded by design decision 3 for now.
- Wrapped moving-average smoothing of `path_v` if the overlay shows
  kinks where bend compression engages/disengages.
- Hysteresis inside `_cruise_lane_index()` if esse ping-pong appears
  (Session 4.2 check 4 gates whether this is ever needed).
- Retire the Mugello shape derivation when/if Mugello moves to the
  procedural ribbon renderer — archive it then under the Section 6.0
  rule instead of deleting.
- The open body-following fix in `TODO.md` line 4 (kart body drifting
  off the guide line in tight corners) is **not** closed by this plan;
  Session 3.3 only re-points its diagnostic at the cruise target.
