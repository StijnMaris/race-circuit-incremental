# Three-Path Cruise Line — Design

Status: **Design only.** No code has been changed by this document. It
replaces the minimum-curvature plan in
`Design/RacingLineGenerationDesign.md` and
`Design/RacingLineGenerationExecutionPlan.md` (15 sessions, custom QP
solver). Those two documents are **superseded, not deleted** — they stay as
the decision record for the road not taken; the build session that lands
this design adds a "Superseded" banner to their headers.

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

Replace `racing_line_v` (line 13) with:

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

### 4.1 `_cruise_lane_index(kart)` — phase-1 behaviour: always inside

1. Scan ahead from the kart's current slice, stepping by `slice_spacing`
   up to `CRUISE_CORNER_LOOKAHEAD_DISTANCE = 150.0` px, for the **first
   slice whose `corner_zone != STRAIGHT`** (the zones already exist —
   ENTRY/APEX/EXIT boundaries are computed in
   `CircuitBuilder._classify_corner_zones`).
2. If found: return the inside path for that slice's bend —
   `curvature > 0` → path 2 (+normal side), `curvature < 0` → path 0.
   (Non-straight slices have `corner_severity >= 0.0012`
   `STRAIGHT_SEVERITY_THRESHOLD`, so the sign is meaningful; a zero
   curvature falls through to step 3.)
3. If no corner within reach: return `kart.preferred_lane` (phase 1:
   always 1, the centre path — see Section 5).

Why 150 px: crossing from centre to inside path is ~17 px; at
`LATERAL_SPEED = 140` px/s that takes ~0.12 s, i.e. ~36 px of travel at
300 px/s top speed. A full-width crossing (path 0 → path 2) needs ~72 px.
150 px of warning gives roughly 2× margin and matches the existing
`CORNER_SCORE_SLICE_OFFSET_DISTANCE = 150.0` precedent in the pass-scoring
code. It is a tune constant (Section 8), to be confirmed visually.

Consequences that fall out naturally, no extra rules:

- **EXIT**: once the apex is behind, the next corner is (usually) far
  away, so the target returns to the centre path and the kart drifts out
  during the exit — the unwind of a real line.
- **Esses (linked opposite bends)**: the first bend in reach wins; after
  its apex the next bend's inside takes over and the kart crosses
  gradually. This is what a real line does through an esse.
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

### 6.1 Delete

- `_compute_racing_line_rubber_band` and the window-bump refinement
  (`CircuitBuilder.gd:386-546` approx.) — 200-sweep relaxation, bump
  pattern search, apex term, and their constants (`RUBBER_BAND_*`,
  `MINCURV_*`, `RACING_LINE_FINAL_SMOOTHING_RADIUS`).
- The `_compute_racing_line` dispatcher (`:367-383`).
- `racing_line_v` field and every read of it (Section 2 table).
- `Tests/diag_racing_line.gd` and `Tests/diag_minicurv.gd` — both measure
  the continuous line this design deletes. (`smoke_test.gd` is updated,
  not deleted: see Section 7.)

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
procedural ribbon renderer, this derivation can be deleted then and the
authored curve treated as a plain centre line.)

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
- Diag harnesses deleted per Section 6.1 (their `.uid` sidecars are
  editor-generated; do not hand-edit — Godot reconciles on next scan).
- Verification per session (from `AGENTS.md`): headless editor scan
  `--headless --editor --quit`, then runtime smoke scene — scan alone is
  not sufficient — then the visual checks in Section 8. Tabs-only
  indentation in every `.gd` file touched.

## 8. Visual checks and tune constants

Done looks like (user, in the editor, F1 overlay on):

1. **Mugello lap**: every kart dives to the inside path before each bend,
   apexes clip inside without driving on the painted grass, and karts
   drift back toward centre on exits and straights.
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
`CRUISE_CORNER_LOOKAHEAD_DISTANCE` [150.0] px — when the dive starts
(too early = kart parks on the inside path down the straight; too late =
late dive, wide apex); `LATERAL_SPEED` [140.0, unchanged initially].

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
   `_compute_paths` in `CircuitBuilder`; delete rubber-band/bump
   refinement; Mugello shape derivation kept and renamed; smoke harness
   path checks; delete the two diag harnesses. (Simulator still reads
   `racing_line_v` during this step only if the field is kept one step
   longer — land it together with step 2 before any visual check.)
2. **Simulator consumes paths**: `_cruise_lane_index` /
   `_cruise_target_v`, Kart `preferred_lane`/`cruise_lane` fields,
   call-site swaps per Section 4.3, spawn placement in `Track.gd`.
   Headless scan + smoke run.
3. **Debug overlay + visual gate**: draw the 3 paths in
   `TrackDebugDrawer` (fixed colours; keep the dashed centre convention
   for path 1, aim ring via `_cruise_target_v`); user runs Section 8
   checks; tune the two constants if needed; add "Superseded" banners to
   the two minimum-curvature docs.

Out of scope for all steps: QP/optimiser work of any kind, per-lane
speeds, per-kart lane variety, pass-lane/pit/body/mistake changes,
generator changes, enum renames, economy rebalance, hand-editing `.uid`
files.
