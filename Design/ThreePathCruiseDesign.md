# Three-Path Cruise Line — Design

> **Partly superseded (2026-12-19).** The per-slice lane *choice*
> (Section 4, `_cruise_lane_index` and helpers) is archived in
> `Archive/Scripts/Track/ThreePathCruiseLanesArchived.gd`. Karts now drive
> a continuous minimum-curvature line built inside paths 0..2
> (`RaceSimulator._build_racing_line`, `TrackSlice.racing_line_n`), each
> kart its own version of it (`cruise_line_v`: class `line_commitment` /
> `line_apex_shift` / `line_variation` in `VehicleClassData`, plus
> per-driver rolls in `Kart`). The body steers at a pursuit point ahead of
> itself (`_body_steer_target`). The 3 paths (Section 3) stay as the
> line's corridor. Check with `Tests/diag_follow` and `Tests/diag_line_plot`.

Status: **Design only.** No code has been changed by this document. It
replaces the minimum-curvature plan in
`Design/RacingLineGenerationDesign.md` and
`Design/RacingLineGenerationExecutionPlan.md` (15 sessions, custom QP
solver).

**Archive, don't delete.** Nothing this design supersedes is deleted — not
the current design documents and not the current implementation. The build
session that lands this design archives them first (Section 6.0), following
the existing precedent (`Design/Archive/` for superseded designs,
`Archive/Scripts/...` for superseded code — e.g. the old car script,
`Archive/Scripts/Steering/Car.gd`, moved there when `Kart.gd` replaced it):
the two minimum-curvature documents move to `Design/Archive/` with a
"Superseded" banner pointing here, and the continuous-line implementation
moves to `Archive/` before it is removed from the live code. **Git history
is not the archive** — the archived files stay in the tree where a reader
can open them. Section 6.1 lists what leaves the live code; Section 6.0
says where it goes instead. (This document itself moves and deletes
nothing; the moves are build-session work, Sections 6.0 and 10.)

Decisions taken (2026-12-07):

| # | Decision | Choice |
|---|----------|--------|
| 1 | Where the 3 paths apply | **CRUISE only** (plus its close relatives REJOIN_LINE and the pit-exit merge target). FOLLOW, PASS_SETUP, PASS_COMMIT, RUNNING_WIDE, wreck swerves, and the pit lane itself keep their existing free `target_v` values — they need continuous offsets to sit beside another kart, and they already work. |
| 2 | Who takes the inside path in a corner | **Every kart, always** (phase 1). The seam for later per-kart variety is one helper function plus one field (Section 5), so phase 2 can personalise without touching any state logic. |
| 3 | Path-dependent speeds | **None.** `target_speed` still comes from centre-line curvature exactly as today. No lane is faster or slower. (Future knob noted in Section 5.) |
| 4 | How many paths | 3 per slice: left-of-centre, centre, right-of-centre (Section 3). |
| 5 | Solver / optimiser | **None.** No QP, no rubber band, no pattern search. The paths are arithmetic on values the builder already computes. |
| 6 | Mugello authored line | Kept, but demoted: it only derives the centre/edges (as today). It is no longer the driven line; the 3 paths are (Section 6.2). |

Plain-words glossary (first-use definitions):

- **Slice**: the track is cut into ~10 px chunks along its length
  (`TrackSlice`, one per slice). Each slice knows its centre point, its
  bendiness (`curvature`), and its corner zone.
- **Lateral offset (`v`)**: sideways distance from the slice centre, in
  pixels, along the slice normal (the sideways direction). Negative is one
  side, positive the other. A kart's guide (its 1D "brain" position) is
  `(distance_along_track, lateral_offset)`.
- **Cruise path**: one of 3 fixed lateral offsets per slice that a cruising
  kart may aim for. Called "paths" in this doc and `path_v` / `get_path_v()`
  in code, to avoid colliding with the existing unrelated uses of "lane"
  (pass lanes beside a leader, the pit lane).
- **Inside**: the side of the road toward the centre of the bend. Sign
  convention already pinned in code (`CircuitBuilder.gd:331-341`): inside
  side = `sign(curvature)` side.

---

## 1. Why change

`Design/GameVision.md` already decided the priorities:

- "The goal is a racing/karting feel. Realism is deprioritised — it usually
  overcomplicates things."
- "Lap accuracy is a bonus, not important."
- "Faked-without-physics behaviour is acceptable" and "not all karts follow
  the same line" matters more than the line being optimal.

The minimum-curvature plan spends 15 sessions building a QP solver in
GDScript to shave estimated lap time by moving a continuous line a few
pixels — a lap-time accuracy project, which the vision doc says is not the
game. The current production line (rubber band + window-bump pattern
search, `CircuitBuilder.gd:386-546`) is the accumulated result of three
hand-tuned objectives fighting each other (see the old design doc
Section 1.1). This design replaces all of it with something a reader can
verify by eye in the F1 debug overlay: 3 visible paths, karts dive to the
inside path before a bend and drift back afterwards. The gradual sideways
slide the guide already does (`move_toward(..., LATERAL_SPEED)`,
`RaceSimulator.gd:436`) turns a lane change into a diagonal entry/exit —
which is what a racing line looks like from top-down.

## 2. What exists today (the contract to keep)

Pipeline order in `CircuitBuilder.build_from_curve` today:
sample curve → centre smoothing → frames/edges → curvature (smoothed) →
corner zones → inside-bend compression of usable bounds → **racing line**
→ speed profile → (Mugello only) shift centres by `-racing_line_v`.

Every consumer of the continuous line:

| Consumer | Reads | Location |
|----------|-------|----------|
| CRUISE / REJOIN_LINE lateral target | `lookahead_slice.racing_line_v` | `RaceSimulator.gd:396` |
| PIT_EXIT merge target (past merge distance) | `lookahead_slice.racing_line_v` | `RaceSimulator.gd:390` |
| REJOIN_LINE → CRUISE finish check | `abs(lateral_offset - slice.racing_line_v) < REJOIN_TOLERANCE` (4 px) | `RaceSimulator.gd:510` |
| `_reset_pass_to_line` (pass abort/complete → REJOIN or CRUISE) | same comparison | `RaceSimulator.gd:667` |
| Spawn / reset placement on a circuit | `starting_slice.racing_line_v` | `Track.gd:256` |
| Debug overlay (speed-coloured line + aim ring) | `slice.racing_line_v` | `TrackDebugDrawer.gd:65,110` |
| Smoke harness (worst-offset print/assert) | `abs(slice.racing_line_v)` | `Tests/smoke_test.gd:37,55` |
| Diag harnesses | various | `Tests/diag_racing_line.gd`, `Tests/diag_minicurv.gd` |

Things that do **not** read the racing line and stay untouched:
`target_speed` (centre curvature, `CircuitBuilder._compute_speed_profile`),
corner zones/severity, mistakes and their rolls, pass-lane scoring,
FOLLOW tuck-in, leader defense offsets (`RaceSimulator.gd:655`), running-wide
override (`:418-423`), wreck swerve (`:497`), the renderer (edges/widths
only), and the whole 2D body step (the visible kart steers toward the guide
point, so the body's actual path differs from the guide's path already —
visual variety survives even where guides share a path).

Note the existing defence behaviour in CRUISE: a defending leader's stored
offset is **added to the fresh line target every tick**
(`RaceSimulator.gd:397-403`). Under this design it is added to the cruise
path target instead. Same mechanics, same clamping to usable bounds.

## 3. The 3 paths per slice

### 3.1 Fields (`TrackSlice.gd`)

Replace `racing_line_v` (line 13) with (the field leaves live
`TrackSlice` only after its definition is preserved in the archive copy,
Section 6.0):

```gdscript
# Cruise paths: index 0 = -normal side, 1 = centre, 2 = +normal side.
var path_v: Array[float] = [0.0, 0.0, 0.0]

func get_path_v(path_index: int) -> float:
	return path_v[clampi(path_index, 0, 2)]
```

`usable_min_v` / `usable_max_v` stay exactly as they are — they are still
the clamp bounds for passes, defense, and swerves.

### 3.2 Formula (`CircuitBuilder._compute_paths`, new)

Runs where `_compute_racing_line` runs today: after
`_apply_inside_bend_compression`, before `_compute_speed_profile`. Per
slice:

```text
bound_min = max(usable_min_v, -(width_left  - PATH_EDGE_MARGIN))
bound_max = min(usable_max_v,    width_right - PATH_EDGE_MARGIN)
path[0]   = bound_min * PATH_FRACTION
path[1]   = clamp(0.0, bound_min, bound_max)
path[2]   = bound_max * PATH_FRACTION
```

with `PATH_FRACTION = 0.7` and `PATH_EDGE_MARGIN = 6.0` (reusing the value
and the degenerate-bounds fallback of the old rubber-band corridor,
`CircuitBuilder.gd:397-402`: if `bound_min >= 0` or `bound_max <= 0`, fall
back to the usable bounds). The edge-margin clamp matters because usable
bounds are ±26 px regardless of road width — on Mugello (width 22/22) an
unclamped 70% path would sit at ±18.2 px with a ~16 px-wide kart reaching
past the 22 px edge; clamped to the width it sits at ±11.2 px.

Worked examples:

| Case | Bounds | Paths (left / centre / right) |
|------|--------|-------------------------------|
| Generated default widths 30/30, no bend compression | ±26 usable, ±24 edge-clamped → ±24 | −16.8 / 0 / +16.8 |
| Tight bend, inside compressed (usable_max 26 → 12) | −24 / +12 | −16.8 / 0 / +8.4 |
| Mugello widths 22/22 | ±16 edge-clamped | −11.2 / 0 / +11.2 |

No smoothing pass: the bounds derive from curvature that is already
smoothed (±4 slices) before zones/compression, and the guide's
`move_toward` slide smooths what the kart actually does. If the overlay
shows path kinks, a wrapped moving average is a phase-2 tune-up, not
phase 1.

## 4. Choosing a path (CRUISE family only)

Two new helpers in `RaceSimulator.gd` — the single seam for all cruise
targeting, and the extension point for decision 2's later personalisation:

```gdscript
func _cruise_lane_index(kart: Kart) -> int   # 0, 1, or 2
func _cruise_target_v(kart: Kart) -> float   # path offset on the lookahead slice
```

### 4.1 `_cruise_lane_index(kart)` — outside-inside-outside by zone phase

Revised after the phase-1 "always inside" behaviour read as karts
hugging the inside lane well before the corner. The lane now
depends on where the kart is in the corner (zones come from
`CircuitBuilder._classify_corner_zones`):

1. **In the corner now** (current slice zone != STRAIGHT; the sign
   is meaningful since non-straight slices have
   `corner_severity >= 0.0012`): ENTRY → the outside path (wide
   turn-in, continuous with the approach — the crossing to the
   inside happens at the apex, not at turn-in); APEX → the inside
   path (`curvature > 0` → path 2, `< 0` → path 0); EXIT → holds
   the inside path while the slice's severity is still at least
   `CRUISE_EXIT_SWITCH_SEVERITY_FRACTION` (0.5) of the local
   (±10 slice) peak, then the outside path. The EXIT zone starts
   as soon as severity dips below 90% of peak — still halfway
   round a constant-radius bend — so switching wide at zone
   start threw karts out mid-corner; the severity-fraction gate
   delays the unwind until the corner has genuinely opened.
2. **On the approach** (current slice STRAIGHT): scan ahead,
   stepping by `slice_spacing` up to
   `CRUISE_CORNER_LOOKAHEAD_DISTANCE = 150.0` px, for the first
   non-straight slice; if found, return that corner's *outside*
   path, so the kart is already wide before the turn-in —
   **except** in a corner complex (see the esses bullet below),
   where the previous corner's outside side is held instead.
   The same hold applies in the next bend's ENTRY zone.
3. If no corner within reach: return `kart.preferred_lane` (phase 1:
   always 1, the centre path — see Section 5).

The guide's `move_toward` lateral slide turns each lane switch
into a diagonal, so switching at zone boundaries produces the
entry/exit diagonals of a real line without a continuous target:
centre → outside on the approach, outside → inside across the
apex, inside → outside across the exit, outside → centre on the
following straight.

Why 150 px: crossing centre → outside is ~17 px (generated
widths); at `LATERAL_SPEED = 140` px/s that takes ~0.12 s, i.e.
~36 px of travel at 300 px/s top speed. A full-width crossing
(outside → inside) across the APEX needs ~72 px of zone travel
at top speed (~35 px at hairpin speeds), which the APEX zone
provides at corner speeds. 150 px of
approach warning gives roughly 2× margin and matches the
existing `CORNER_SCORE_SLICE_OFFSET_DISTANCE = 150.0` precedent.
It is a tune constant (Section 8), to be confirmed visually.

Consequences that fall out naturally, no extra rules:

- **EXIT**: the inside lane is held while severity is still at
  least half the local peak; the switch to the outside lane
  late in EXIT unwinds the kart wide — the out half of
  outside-inside-outside, without leaving mid-corner.
- **Esses / corner complexes (short straight, opposite bends)**:
  when the gap between bends (previous corner end to next corner
  start) is at most `CRUISE_COMPLEX_GAP_DISTANCE` (150 px), the
  approach and ENTRY hold the previous corner's outside side
  instead of flipping to the next corner's outside. That side
  is the next bend's inside, so the kart flows through the
  complex on one side and only crosses on the exits — no
  outside→outside dart on the straight and back at the apex.
  The gap test is constant along the straight, so the decision
  cannot flip mid-straight. Longer straights keep the normal
  wide approach (via the centre path in between).
- **Straights**: all karts target the centre path — identical to today,
  where `racing_line_v ≈ 0` on straights, so interaction/FOLLOW detection
  behaviour is unchanged.

### 4.2 `_cruise_target_v(kart)`

```text
lane = _cruise_lane_index(kart)
kart.cruise_lane = lane                      # stored for debug/future use
slice = _lookahead_slice(kart)               # existing 35–85 px lookahead
return slice.get_path_v(lane) if slice else kart.target_v
```

The offset value comes from the existing lookahead slice (same convention
as today's `racing_line_v` read) — only the *choice* of lane comes from
the 150 px corner scan.

### 4.3 Call-site changes (the whole list)

| Site | Today | Becomes |
|------|-------|---------|
| CRUISE / REJOIN_LINE branch (`RaceSimulator.gd:394-396`) | `target_v = lookahead_slice.racing_line_v` | `target_v = _cruise_target_v(kart)`; defense offset still added after, clamped as today |
| PIT_EXIT merge past merge distance (`:390`) | same | same helper; `PIT_MERGE_TOLERANCE` finish check unchanged |
| REJOIN finish check in brain (`:510`) | compare vs `racing_line_v` | compare vs `_cruise_target_v(kart)` |
| `_reset_pass_to_line` (`:667`) | compare vs `racing_line_v` | compare vs `_cruise_target_v(kart)` |
| Spawn/reset placement (`Track.gd:256`) | `starting_slice.racing_line_v` | `starting_slice.get_path_v(kart.preferred_lane)` |
| Debug aim ring (`TrackDebugDrawer.gd:110`) | `aim_slice.racing_line_v` | `simulator._cruise_target_v(kart)` on the aim slice |

Nothing else in `RaceSimulator.gd` changes. FOLLOW keeps tucking to the
leader's actual `lateral_offset` (`:538`), PASS_SETUP/PASS_COMMIT keep
their scored side lanes (`:568,606`), RUNNING_WIDE keeps overriding past
the outside edge (`:423`), the wreck swerve keeps its free offset (`:497`).
`GuideState.REJOIN_LINE` keeps its name (it now means "blend back to the
cruise path"); renaming the enum is out of scope churn.

## 5. Per-kart extension seams (phase 1: intentionally inert)

Two new fields on `Kart` (`Scripts/Kart/Kart.gd`, beside `target_v`):

```gdscript
var preferred_lane: int = 1   # cruise path used when no corner is near
var cruise_lane: int = 1      # lane chosen this tick (debug/future)
```

Phase-1 semantics: `preferred_lane` is **always 1** — it is not rolled in
`roll_driver_traits()` yet. `cruise_lane` is written by
`_cruise_target_v()` and read by nothing except the debug overlay (nice to
see). The existing `aggression` trait (already rolled, already used in
pass scoring at `RaceSimulator.gd:694`) is **not** consulted for path
choice in phase 1.

Deliberately left for later, each a one-function change when wanted:

- Roll `preferred_lane` in `roll_driver_traits()` (some karts cruise left
  or right on straights).
- Gate the inside dive in `_cruise_lane_index()` on `aggression` (e.g.
  dive only if `aggression > 0.4`, or scale the scan distance by it).
- Per-lane speed factors in `_desired_speed()` keyed on `kart.cruise_lane`
  (decision 3 says none now; `cruise_lane` being stored makes it trivial
  later).

## 6. Builder changes

### 6.0 Archive, don't delete

No file, function, constant, or field named in Section 6.1 is deleted.
Each one is archived first, then removed from the live code, in the same
build session. Destinations mirror the existing archive layout
(`Design/Archive/` for designs; `Archive/Scripts/Steering/Car.gd` is the
precedent for code):

| Superseded thing | Archived to | Notes |
|---|---|---|
| `Design/RacingLineGenerationDesign.md`, `Design/RacingLineGenerationExecutionPlan.md` | `Design/Archive/` (same filenames) | Add a "Superseded by ThreePathCruiseDesign.md" banner to each header; fix relative links that pointed out of `Design/` (e.g. `../GameVision.md`); update live references to the old paths (e.g. `Baselines/RacingLineBaselines.md`). Content otherwise unchanged — they stay the decision record for the road not taken. |
| `Scripts/Track/RacingLineOptimizer.gd` (+ `.uid`) | `Archive/Scripts/Track/RacingLineOptimizer.gd` (+ `.uid`) | Whole-file move, contents unchanged (it keeps its `class_name`, as the archived `Car.gd` does). |
| Removed `CircuitBuilder` block: `_compute_racing_line_rubber_band` + window-bump refinement + helpers (`_turn_angle_at`, `_bend_energy_range`, `_window_max_delta`), their constants (`RUBBER_BAND_*`, `MINCURV_*`, `RACING_LINE_FINAL_SMOOTHING_RADIUS`, `RACING_LINE_EDGE_MARGIN`), the optimiser branch of the `_compute_racing_line` dispatcher, and the removed `racing_line_v` field definition | `Archive/Scripts/Track/CircuitBuilderRacingLineArchived.gd` | Copy **verbatim, before removal**, under a header comment: source file and lines, archive date, "superseded by ThreePathCruiseDesign.md, not called by live code", and the quoted `racing_line_v` field line. No `class_name CircuitBuilder` in the copy (that name stays live) — a distinct archived name or none, so it cannot collide. The shape-derivation code that stays live (Section 6.2) is **not** part of the archived copy. |
| `Tests/diag_racing_line.*`, `Tests/diag_minicurv.*`, `Tests/diag_qp_visual.*` (`.gd` + `.uid` + `.tscn` each) | `Archive/Tests/` (same filenames) | Whole-file moves, contents unchanged. `diag_qp_visual` is included because its only subject is the archived optimiser. Run-from paths in archived headers may stay as history. |

Guardrails for the build session:

- Order is archive first, remove second — never a bare deletion, and
  never "it's in git history" as a substitute.
- After the moves, search the live (non-`Archive/`) tree: no code or doc
  references the old locations except deliberate pointers to the archive.
  `.uid` files move with their `.gd` and are not hand-edited (Section 7).
- If the archived `CircuitBuilder` copy does not parse as extracted (a
  missing class header is the likely cause), fix only the archive copy's
  scaffolding — never drop archived code to make it parse. Verify with
  the headless editor scan (Section 7).

### 6.1 Remove from live code (after archiving per Section 6.0)

- `_compute_racing_line_rubber_band` and the window-bump refinement
  (`CircuitBuilder.gd:386-546` approx.) — 200-sweep relaxation, bump
  pattern search, apex term, and their constants (`RUBBER_BAND_*`,
  `MINCURV_*`, `RACING_LINE_FINAL_SMOOTHING_RADIUS`) — archived per
  Section 6.0, then removed from `CircuitBuilder`.
- The `_compute_racing_line` dispatcher's optimiser branch (`:367-383`
  approx., i.e. the `RacingLineOptimizer` call path) — archived per
  Section 6.0. The dispatcher's Mugello shape-derivation part stays,
  renamed per Section 6.2.
- `Scripts/Track/RacingLineOptimizer.gd` — archived (whole-file move,
  Section 6.0), then no longer under `Scripts/`.
- `racing_line_v` field and every read of it (Section 2 table) — the
  field definition is preserved in the archived copy (Section 6.0);
  live reads are swapped per Section 4.3.
- `Tests/diag_racing_line.gd`, `Tests/diag_minicurv.gd`, and
  `Tests/diag_qp_visual.gd` — archived (whole-file moves, Section 6.0)
  because they measure the continuous line / optimiser this design
  removes from live code. (`smoke_test.gd` is updated, not archived:
  see Section 7.)

### 6.2 Keep: Mugello centre derivation (demoted, not deleted)

Mugello's `track.tscn` curve is the hand-authored *ideal line* drawn over
a painted background texture. If that curve were treated as the centre
line, the derived road would shift by up to ~±16 px in corners relative to
the painted road, and the inside cruise path (+11.2 px from that shifted
centre) would put karts on the grass texture at apexes. So the existing
shape-estimate centre derivation (`_compute_racing_line_from_shape`,
`CircuitBuilder.gd:549-608`) **stays**, renamed to say what it now does —
estimate the authored line's offset from the true centre — shift centres,
rebuild edges, exactly as the block at `CircuitBuilder.gd:253-264` does
today. After the shift, `_compute_paths` runs on the derived centre for
Mugello just as on generated tracks; in corners the inside path lands
near where the authored line was, preserving the hand-authored apex
clipping for free. `curve_is_racing_line` keeps its name (renaming =
churn across callers) but its comment is rewritten: the curve is the
authored desired line used only to derive centre/edges.

(The shape code is ~60 lines of arithmetic with no iteration — it is not
the complexity this design exists to remove. If Mugello ever moves to the
procedural ribbon renderer, this derivation can be archived then
(Section 6.0 rule) and the authored curve treated as a plain centre line.)

### 6.3 Unchanged

`_classify_corner_zones`, `_apply_inside_bend_compression`,
`_compute_speed_profile`, pit-merge configuration, the generator
(`CircuitGenerator.gd` never read the racing line — verified), and the
renderer.

## 7. Tests

- `Tests/smoke_test.gd`: replace the two `worst_racing_v` reads with a
  path check — for every built slice, all 3 paths within
  `[usable_min_v, usable_max_v]` and within the edge-margin bounds; print
  `worst_path_v` instead. Keep the harness's watchdog/quit behaviour.
- Diag harnesses archived per Sections 6.0 and 6.1: move each `.gd` with
  its `.uid` and `.tscn` to `Archive/Tests/`; do not hand-edit `.uid`
  files — Godot reconciles them on next scan. (`smoke_test.gd`/`.tscn`
  stay live in `Tests/`.)
- Verification per session (from `AGENTS.md`): headless editor scan
  `--headless --editor --quit`, then runtime smoke scene — scan alone is
  not sufficient — then the visual checks in Section 8. Tabs-only
  indentation in every `.gd` file touched.

## 8. Visual checks and tune constants

Done looks like (user, in the editor, F1 overlay on):

1. **Mugello lap**: every kart runs outside-inside-outside through
   each bend — wide on the approach and through the entry, crossing
   to the inside path at the apex without driving on the
   painted grass, and karts unwind wide on exits before drifting
   back toward centre on straights.
2. **Procedural circuit (F3)**: same behaviour on an unseen layout;
   ~18 px path offsets are visible (normal generated widths 30/30).
3. **Racing still happens**: overtakes, FOLLOW tuck-ins, mistakes and
   running-wide still occur (they don't read paths) — the field does not
   become a single-file train.
4. **No weaving**: karts don't ping-pong between paths on straights or
   through esses; transitions are single gradual slides.
5. **Pit spawn**: a newly bought kart merges from the pit lane onto the
   cruise path and joins CRUISE.

Tune constants if a check fails (starting values in brackets):
`PATH_FRACTION` [0.7] — how far out the outer paths sit;
`CRUISE_CORNER_LOOKAHEAD_DISTANCE` [150.0] px — when the wide
approach positioning starts (too early = kart parks on the outside
path down the straight; too late = late positioning, rushed
entry crossing);
`CRUISE_EXIT_SWITCH_SEVERITY_FRACTION` [0.5] — how much of the
bend must have opened before the exit lane switch (too high =
kart stays on the inside lane to the corner end; too low = wide
again mid-corner);
`CRUISE_COMPLEX_GAP_DISTANCE` [150.0] px — longest straight that
counts as a corner complex for the approach/entry hold (too
high = wide entries skipped on medium straights; too low =
outside→outside darts return on short straights);
`LATERAL_SPEED` [140.0, unchanged initially].

## 9. Risks and accepted trade-offs

| Risk | Handling |
|------|----------|
| Slot-car look: all karts share the inside groove in corners | Accepted for phase 1 (decision 2). Mitigations already in the game: body slip varies the visible path off the guide path; defense offsets, passes, mistakes, and running-wide all move karts off-path. Per-kart variety is the Section 5 seam, one function away. |
| All karts on centre path down straights → nose-to-tail bunching | Same as today (`racing_line_v ≈ 0` on straights). No change. |
| Lane-switch ping-pong in esses | First-corner-in-window rule + gradual slide; check 4 in Section 8 gates it. Hysteresis can be added inside `_cruise_lane_index()` later if needed. |
| REJOIN never finishes because the target lane keeps changing | The finish check compares against the *current* `_cruise_target_v()` each tick; worst case REJOIN persists through one corner and finishes after — same failure shape as today's moving line. |
| Path kinks where compression engages/disengages | Bounds come from smoothed curvature; the slide smooths guide motion. Overlay check 1/2 catches visible kinks; a smoothing pass is a known phase-2 tune-up. |
| Economy drift (lap times change slightly because guide lateral position changes) | Speed profile is unchanged, so any drift is second-order (body steering only). No rebalance in this design. |

## 10. Suggested build outline (for the execution plan, not binding)

1. **Paths in data + builder**: `path_v`/`get_path_v()` on `TrackSlice`;
   `_compute_paths` in `CircuitBuilder`; archive per Section 6.0, then
   remove the rubber-band/bump refinement, the dispatcher's optimiser
   branch, and `RacingLineOptimizer.gd` from live code; Mugello shape
   derivation kept and renamed; smoke harness path checks; archive the
   diag harnesses per Section 6.0. (Simulator still reads
   `racing_line_v` during this step only if the field is kept one step
   longer — land it together with step 2 before any visual check.)
2. **Simulator consumes paths**: `_cruise_lane_index` /
   `_cruise_target_v`, Kart `preferred_lane`/`cruise_lane` fields,
   call-site swaps per Section 4.3, spawn placement in `Track.gd`.
   Headless scan + smoke run.
3. **Debug overlay + visual gate**: draw the 3 paths in
   `TrackDebugDrawer` (fixed colours; keep the dashed centre convention
   for path 1, aim ring via `_cruise_target_v`); user runs Section 8
   checks; tune the two constants if needed; move the two
   minimum-curvature docs to `Design/Archive/` with "Superseded"
   banners (Section 6.0).

Out of scope for all steps: QP/optimiser work of any kind, per-lane
speeds, per-kart lane variety, pass-lane/pit/body/mistake changes,
generator changes, enum renames, economy rebalance, hand-editing `.uid`
files.
