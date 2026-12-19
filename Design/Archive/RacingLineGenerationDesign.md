Superseded by the three-path cruise design (see `../ThreePathCruiseDesign.md`, decisions 2026-12-07): the continuous minimum-curvature line was replaced by 3 fixed cruise paths. Kept as the decision record for the road not taken; not live guidance.

# Racing Line Generation — Minimum-Curvature Design (TUM / CommonRoad)

Status: **Design only.** No code has been changed by this document. It is the
decision record and build blueprint for replacing the current racing-line
implementation; an execution plan can be derived from Section 9 afterwards.

Decisions taken (2026-12-06):

| # | Decision | Choice |
|---|----------|--------|
| 1 | Deliverable of this pass | This design doc first, implementation later |
| 2 | Scope | New line **and** speed profile computed from that line's curvature (the full TUM pipeline, not the line alone) |
| 3 | Solver | Custom bound-constrained QP solver written in GDScript (no external QP library exists in Godot) |
| 4 | Mugello | The hand-authored line is **not deleted**. It stays in `Scenes/track.tscn`, still derives the centre/edges, and becomes the comparison baseline. The centre derived from it is then re-optimised, and optimised-vs-authored numbers decide the switch (Section 6) |

References:

- Heilmeier, Wischnewski, Hermansdorfer, Betz, Lienkamp, Lohmann —
  *Minimum Curvature Trajectory Planning and Control for an Autonomous
  Racecar*, Vehicle System Dynamics 58(10), 2020. DOI:10.1080/00423114.2019.1631455
- TUM `global_racetrajectory_optimization` (the code behind the CommonRoad
  Raceline Planner `mincurv` / `mincurv_iqp` / `shortest_path` / `mintime`
  options) and `trajectory_planning_helpers` (`opt_min_curv.py`,
  `iqp_handler.py`, `calc_vel_profile.py`).
- Xue & Dolan, *Spline-Based Minimum-Curvature Trajectory Optimization*
  (arXiv:2309.09186) — alternative formulation considered and not chosen
  (Section 10).

Plain-words glossary (first-use definitions for terms that matter below):

- **Curvature (kappa)**: how sharply a path bends at a point, written as
  `1 / bend_radius`. A radius-100px bend has curvature 0.01; a straight has 0.
  Example in this project: the Mugello hairpin measures about a 14px radius
  (curvature about 0.07) before smoothing, an ellipse bend on a generated
  track is typically 0.002–0.01.
- **QP (quadratic program)**: "choose the values that make a sum of squared
  errors as small as possible, subject to limits." TUM solve theirs with the
  Python `quadprog` library; we must write our own small solver (Section 4.3).
- **alpha**: the sideways offset variable. Already exists here as
  `TrackSlice.racing_line_v` — "at slice i, drive this many px along the
  slice normal from the centre line."
- **IQP**: TUM's iterative variant — solve the QP, recompute the linearised
  curvature around the new path, solve again, until the linearised curvature
  matches the true curvature closely enough.

---

## 1. What exists today, and what it costs us

Pipeline order in `CircuitBuilder.build_from_curve`
(`Scripts/Track/CircuitBuilder.gd`): sample curve → smooth centres → frames
and edges → centre curvature → smooth curvature → corner zones →
inside-bend compression of usable bounds → racing line → speed profile.

### 1.1 Generated tracks: rubber band + bump search

`_compute_racing_line_rubber_band` (lines 386–501) runs two different
objectives back to back:

1. **Rubber band (200 relaxation sweeps):** pull each point toward its
   neighbours' average and clamp back into the corridor. This minimises
   path *length* (the shortest path in the corridor). By construction a
   shortest path hugs the inside of long bends.
2. **Window-bump pattern search:** repeatedly try raised-cosine bumps of
   ±6/±3/±1.5px and keep ones that lower bending energy
   `sum(turn_angle² / segment_length)`, minus an ad-hoc apex reward term
   (`MINCURV_APEX_WEIGHT = 0.002`, lines 79–91) that pays the search to
   clip apexes, capped by a max sideways step (`MINCURV_MAX_DELTA = 4.5px`).

The comments on those constants record the fight honestly: pure length
minimisation hugs the inside (mean inside offset 12.6px on curved slices),
pure bending minimisation "straightens across apexes and stops clipping
them (mean apex offset ~0px, line ~centreline)", so a third hand-tuned term
was bolted on. Three objectives, three sets of magic numbers, and the
result depends on sweep counts and bump widths — exactly what replacement
should remove.

### 1.2 Speeds come from the wrong path

`_compute_speed_profile` (lines 611–646) computes
`target_speed = sqrt(REFERENCE_GRIP / |centreline curvature|)` with
braking/acceleration passes. The kart guide therefore brakes for centre-line
bends even where the racing line has flattened them, and keeps speed where
the line cuts tighter. TUM's pipeline computes the velocity profile from
the *optimised path's* curvature (`calc_head_curv_an` → `calc_vel_profile`).
Fixing this coupling is decision 2 and is where most of the lap-time gain
is; a straighter line with centre-based braking (line-only scope) would
show no benefit at all.

### 1.3 Mugello: authored line, shape-estimate centre

`Track._build_mugello_circuit` passes `track.tscn`'s hand-authored `Path2D`
(curve itself is the ideal line, widths 22/22) with
`curve_is_racing_line = true`. `_compute_racing_line_from_shape`
(lines 548–608) estimates the offset from the curvature bump's second
derivative (`offset = -5200 * kappa''`, smoothed, clamped), and
`build_from_curve` then shifts each centre by `-racing_line_v` so the
authored points are reproduced exactly. The estimate only has to place the
derived centre/edges plausibly against the fixed background texture.
Frames/normals stay those of the authored line (approximation noted at
lines 253–260).

### 1.4 Who consumes what (the contract the replacement must keep)

| Consumer | Reads | Location |
|----------|-------|----------|
| Guide target (CRUISE / REJOIN / pit merge) | `slice.racing_line_v` via lookahead slice | `RaceSimulator.gd:390,396,509` |
| Desired speed | `slice.target_speed` (lookahead), scaled by grip/confidence | `RaceSimulator.gd:1096–1099` |
| Spawn placement | `starting_slice.racing_line_v` | `Track.gd:256` |
| Debug overlay | racing line points coloured by `target_speed`; centre dashed | `TrackDebugDrawer.gd:65,76` |
| Corner zones, mistake rolls, pass scoring, spin direction, running-wide side | `slice.curvature`, `corner_zone`, `corner_severity` (**centre** curvature) | `CircuitBuilder.gd:273–321`, `RaceSimulator.gd:347–358,420–423,706,875` |
| Renderer | `center_pos`, edges, widths only | `ProceduralTrackRenderer.gd` |

So the replacement keeps the `racing_line_v` interface untouched —
`RaceSimulator.gd` and `Kart.gd` need **no changes** — and adds one new
per-slice value (the line's own curvature) used only by the speed profile.

### 1.5 Existing measurement harnesses (reuse, don't reinvent)

- `Tests/diag_racing_line.gd` — per-circuit: centre-sticking share,
  apex-relative inside offsets at −30…+30 slices, pinned-to-edge share,
  max sideways step (`dv_max`), worst turn angle, bending energy of line
  vs centre. 10 generated seeds + Mugello. Has a 600s watchdog (keep).
- `Tests/diag_minicurv.gd` — a working prototype of a different solver
  (global lane dynamic programming over 4px lanes, doubled-loop trick).
  Not production, but valuable as a cross-check: the QP result's bending
  energy should be comparable to the DP candidate's on the same circuits
  (stadium, roadcourse, generated seeds 0–1) before this harness is retired.
- `Tests/slip_baseline.gd` — 25s slip-angle statistics with 4 karts on
  Mugello; the before/after feel guard.

---

## 2. The TUM method, mapped onto this project

TUM's `opt_min_curv` in one paragraph: given a reference line sampled at
regular spacing with left/right track widths and a normal vector per point,
choose one lateral offset `alpha_i` per point minimising the summed
(polynomial-spline) curvature of the offset path, subject to
`-width_left + veh_width/2 <= alpha_i <= width_right - veh_width/2` and
`|kappa_i| <= kappa_bound` (linearised). Curvature is linearised around the
reference spline so the objective is a convex QP:
`min 1/2 alphaᵀ H alpha + fᵀ alpha`. `mincurv_iqp` repeats this with the
linearisation moved to the solution path. A velocity profile is then
computed from the optimised path's curvature with a g-g-g vehicle model
(forward/backward passes — the same shape as Section 1.2 here).

| TUM concept | This project | Notes |
|-------------|--------------|-------|
| Reference track `[x, y, w_right, w_left]` | `TrackSlice.center_pos`, `width_right`, `width_left` | Already regular-sampled at ~10px by `build_from_curve` |
| Normal vectors | `slice.normal` | Sign matches: heading east, our normal points screen-down = right side of travel, positive `alpha` = toward `width_right` |
| `alpha_i` | `slice.racing_line_v` | Identical role; guide already consumes it |
| `w_veh` (allowed-deviation shrink) | Existing edge margin + usable bounds | Phase 1 keeps today's corridor formula byte-for-byte (Section 4.1) so the comparison isolates the generator change |
| Spline second derivatives (matrix A) | Discrete central differences on slices | Slices are already sampled from a smooth `Curve2D`; a discrete form is the Heilmeier original formulation and avoids a resampling layer (Section 10) |
| `kappa_bound` constraints | **Deferred** | Coupled linear constraints break the pure box-QP solver; see Section 4.5 |
| Velocity profile from path curvature | `_compute_speed_profile` on line curvature | Decision 2; existing 3-pass structure and constants stay |
| `shortest_path` objective | Today's rubber band | Available as a blend term later (Section 4.4), not phase 1 |

---

## 3. Design overview

```
build_from_curve(curve, ...)
  ... sampling, centre smoothing, frames, centre curvature,
      corner zones, inside-bend compression   (unchanged)
  -> RacingLineOptimizer.compute_racing_line(slices, spacing)
       returns alpha[] (or authored alpha for Mugello baseline, Sec. 6)
  -> slice.racing_line_v = alpha[i]
  -> slice.racing_line_curvature = curvature of points centre+normal*alpha
  -> _compute_speed_profile(slices)   (rewritten: line curvature + line spacing)
```

One new file, `Scripts/Track/RacingLineOptimizer.gd`
(`class_name RacingLineOptimizer extends RefCounted`, static functions),
following the existing one-responsibility split
(`CircuitGenerator`, `CircuitBuilder`, `RaceSimulator`). `CircuitBuilder`
keeps orchestration; the optimiser file owns the QP, the line-curvature
computation, and the corridor computation.

---

## 4. The optimiser

### 4.1 Corridor (box limits), unchanged semantics

Per slice, exactly today's effective corridor (lines 395–403):

```
lo = max(usable_min_v, -(width_left  - EDGE_MARGIN))   # EDGE_MARGIN = 6.0 today
hi = min(usable_max_v,  (width_right - EDGE_MARGIN))
if lo >= 0 or hi <= 0:  lo, hi = usable_min_v, usable_max_v   # existing fallback
```

Keeping this formula (including the inside-bend compression that already
tightened `usable_*_v`, which also protects against Frenet-frame distortion
in tight bends — see Section 8) means the *only* variables changing in
phase 1 are the objective and the speed profile. Re-deriving the corridor
from kart half-width (TUM's `width_opt`) is a later tuning session, called
out in Section 9, S4.

### 4.2 Linearised curvature (discrete Heilmeier)

Variables: `a[i] = racing_line_v[i]`, points `p[i] = c[i] + n[i]*a[i]`
(`c` = centre, `n` = normal), wrapped indices modulo N, uniform spacing
`ds` = actual slice step.

Parametric curvature at slice *i*:
`kappa = (x'y'' − y'x'') / (x'² + y'²)^1.5`, which is the vector
`r · p''` with `r = (−y', x') / (x'² + y'²)^1.5`.

Freeze `r` at a linearisation path `q[i] = c[i] + n[i]*a0[i]`
(`a0` = current iterate; 0 on the first round):

```
q'[i]  = (q[i+1] − q[i−1]) / (2 ds)
c''[i] = (c[i−1] − 2c[i] + c[i+1]) / ds²            (centre part, constant)
kappa_lin[i](a) = b[i]
                + coeff[i-1]·a[i−1] + coeff[i]·a[i] + coeff[i+1]·a[i+1]
where  r[i] from q',  b[i] = r[i]·c''[i],
       coeff[k] = r[i] · (n[k] · w[k]) / ds²,  w = (+1, −2, +1) for k = i−1, i, i+1
```

So each linearised curvature is an affine function of three consecutive
`a` values — the Hessian is banded (bandwidth 2), which the solver exploits
(never build a dense N×N matrix).

### 4.3 Objective and solver

Phase-1 objective:

```
J(a) = sum_i  ds * kappa_lin[i](a)²
     + LAMBDACENTRE * sum_i a[i]²
     + LAMBDAPEX    * sum_i (−inside[i] * |kappa_centre[i]| * ds)   (linear term)
```

- `LAMBDACENTRE` (small ridge): on a straight, any constant offset has the
  same curvature, so without a tie-breaker the line can wander to an edge
  for no gain. A tiny ridge picks "centre on straights" and improves
  conditioning. Default: small (tune in S4; start `1e-4`-scaled relative
  to the curvature term — exact value from the harness, see Section 7).
- `LAMBDAPEX` (the current apex reward, expressed as the linear term it
  already is): **default 0 in phase 1.** The current code's measurements
  say pure bending minimisation under-clips apexes on the generated ovals;
  whether to keep a non-zero weight is decided by the lap-time gate in
  Section 7, not by eyeballing the overlay. If kept, it lives here as one
  named constant (replacing `MINCURV_APEX_WEIGHT` and the bump search that
  needed it).
- No length term in phase 1 (it is nonlinear; TUM's `shortest_path` is a
  separate objective). Revisit only if the gate data demands it.

Solver: **accelerated projected gradient (FISTA)** on the banded QP:

- Gradient from the per-slice residuals: `grad = Σ 2·ds·kappa_lin[i]·coeffs`
  plus ridge/apex terms — O(N) per iteration, no matrix.
- Step size `1/L` with Lipschitz constant `L` bounded by the Gershgorin row
  sum of the banded Hessian (computable in O(N)), or power iteration on the
  banded matvec (50 iterations). Gershgorin is simpler and safe; FISTA
  tolerates the conservative step.
- Update `a = clamp(y − grad/L, lo, hi)` with the standard FISTA momentum
  and adaptive restart (reset momentum if the objective rises) — restart
  keeps the simple implementation robust without line searches.
- Caps: inner iterations ~2000, stop when max step `< 1e-4 px`. N≈200 means
  ~400k elementary ops worst case; benchmark gate in Section 7 (target:
  measure, don't guess — budget placeholder <200ms per circuit build).
- **IQP outer rounds:** after each solve, set `a0 = a`, recompute `r[i]`
  (hence coefficients) around the new path, warm-start, resolve.
  Default 3 rounds; stop early when max `|kappa_true − kappa_lin|` (true
  curvature computed from the actual offset points) falls below tolerance.
  This mirrors `iqp_handler`'s curvature-error check.

API sketch:

```gdscript
# Scripts/Track/RacingLineOptimizer.gd
static func compute_racing_line(slices: Array[TrackSlice], slice_spacing: float) -> Dictionary
# -> {"alpha": Array[float], "ok": bool, "objective": float,
#     "max_curvature_error": float, "iterations": int}
static func compute_line_curvature(slices: Array[TrackSlice], alpha: Array[float], spacing: float) -> Array[float]
# signed curvature of the offset polyline, same sign convention as
# centre curvature (positive = right bend on screen, inside = +normal side)
```

Guards: N < 7 → centre line; any non-finite coefficient/objective → abort
with `ok=false`; final true bending energy worse than the centre path's →
fall back to centre. The caller keeps `racing_line_v = 0` on any failure —
the circuit still builds and races (safety valve, Section 8).

### 4.4 What gets deleted

From `CircuitBuilder.gd`: `RUBBER_BAND_*`, `MINCURV_*`,
`RACING_LINE_EDGE_MARGIN`, `RACING_LINE_FINAL_SMOOTHING_RADIUS`,
`_compute_racing_line_rubber_band`, `_bend_energy_range`,
`_window_max_delta`, `_turn_angle_at` (its job moves into the optimiser as
`signed` line curvature). `_compute_racing_line_from_shape` **stays for
now** — it is the Mugello centre-derivation + authored baseline
(Section 6) — and is deleted only if the Mugello gate retires it.

### 4.5 Deferred: `kappa_bound` constraints

TUM constrain `|kappa_lin[i]| ≤ kappa_bound` inside the QP. Those couple
three neighbouring variables each and need a general QP solver
(active-set), which is a materially bigger lift than box-only FISTA.
Phase 1 instead *reports* max line curvature in the harness; if the data
(or feel) demands it, a follow-up can add the constraints via penalty
terms or an active-set method. Note the generator already rejects
centreline curvature above 0.035 (`CircuitGenerator.MAX_ABS_CURVATURE`),
and inside compression bounds the inside offset, so phase-1 exposure is
limited — but it is a real difference from TUM, recorded here on purpose.

---

## 5. Speed profile from the racing line

New slice fields in `TrackSlice.gd`:

```gdscript
var racing_line_curvature: float = 0.0   # signed kappa of the driven path
var authored_racing_line_v: float = 0.0  # Mugello baseline only (Sec. 6); 0 elsewhere
```

- `racing_line_curvature[i]`: signed turn angle between segments
  `p[i]−p[i−1]` and `p[i+1]−p[i]` divided by their average length — the
  same formula/sign as centre curvature today (line 221), applied to the
  offset points. Stored raw (unsmoothed) so diagnostics measure the true
  driven path.
- `_compute_speed_profile` rewrite, keeping the existing constants
  (`REFERENCE_GRIP 576`, min/max speed 80/320, braking/accel 140) and the
  2× wrapped forward/backward structure:
  1. Raw speed from **smoothed** line curvature (wrapped moving average
     ±4 slices, matching today's curvature smoothing radius — a copy used
     internally, raw value stays in the slice):
     `v = clamp(sqrt(576 / max(|kappa_line_smooth|, eps)), 80, 320)`.
  2. Backward/forward passes with **per-slice line spacing**
     `seg[i] = |p[i+1] − p[i]|` instead of the constant step:
     allowed speed into slice *i* from the next slice is
     `sqrt(v_next² + 2·braking·seg[i])` (and symmetrically forward).

Explicit non-changes in phase 1: corner zones, `corner_severity`,
inside compression, and every `RaceSimulator` use of centre curvature
stay exactly as they are. Whether zones/mistake rolls should later move
to line curvature (ENTRY triggers would move) is a follow-up playtest
question (Section 9, S4), not bundled into this change.

Consequence to flag for playtest/balance: apex speeds will generally rise
where the line flattens the bend, so laps get faster and income-per-minute
rises with no other change. That is the intended effect of decision 2;
economy rebalancing is out of scope here but should be checked by eye
after S3.

---

## 6. Mugello: re-optimise, with the authored line kept as baseline

Decision 4, concretely. Nothing in `Scenes/track.tscn` changes; the
authored `Path2D` remains the input and the reference.

```
_build_mugello_circuit()  ->  build_from_curve(curve, 10, 22, 22, tf, curve_is_racing_line=true)
  1. sample authored points, frames from authored line        (unchanged)
  2. alpha_authored = _compute_racing_line_from_shape(...)    (unchanged, now explicitly "baseline")
     authored_racing_line_v[i] = alpha_authored[i]
  3. centre[i] = authored_point[i] − normal[i]*alpha_authored[i];  edges from centre (unchanged)
  4. alpha_opt  = RacingLineOptimizer.compute_racing_line(slices, spacing)
  5. racing_line_v[i] = alpha_opt[i]        (gate below may revert to alpha_authored)
```

Comparison gate (measured in the S2 harness, decided before the S3 switch):
for Mugello report, optimised vs authored — estimated lap time (Section 7),
bending energy, mean/max `|alpha_opt − alpha_authored|` (world deviation is
the same number here, since both share centres/normals), max line
curvature. Intended end state: optimised line ships for Mugello too.
Safety valve: if the gate fails (worse lap time, or deviation large enough
to visibly leave the painted asphalt), Mugello keeps `alpha_authored` —
the shape-estimate code path stays as the fallback, and the authored line
was never deleted or altered either way.

Known input-quality risk (recorded, not phase-1 work): the derived centre
is only as good as the shape estimate. If it wobbles, edges wobble against
the texture exactly as they do today, and the optimiser's corridor shifts
with it. The gate metrics above are how we see that; fixing centre
derivation (e.g. smoothing the authored points) is a separate future task.

Debug overlay (optional, S3): when F1 overlay is on and a slice has a
non-zero `authored_racing_line_v`, draw the authored line as a thin grey
polyline next to the optimised line, so the comparison is visible in the
editor, not just in logs.

---

## 7. Verification plan

Order matters: **record baselines before changing anything** (the lesson
from the 2026-12-06 post-mortem: measure first, label eyeball readings as
hypotheses).

1. **Baselines (S1):** run `diag_racing_line` (10 seeds + Mugello),
   `diag_minicurv`, and `slip_baseline` on the current tree; save the
   numbers. Add estimated lap time to `diag_racing_line`: for a candidate
   alpha array, compute line curvature + the Section-5 three-pass profile,
   then `t = Σ seg[i] / avg(v[i], v[i+1])`. (Harness-only duplication of
   the constants is acceptable; production truth stays in the builder.)
2. **Optimiser cross-check (S2):** QP candidate vs DP candidate
   (`diag_minicurv`) vs legacy vs centre, on generated seeds 0–9 +
   stadium + roadcourse + Mugello-authored. Gates (relative, not guessed
   absolutes):
   - bending energy and estimated lap time: QP ≤ legacy on median seed,
     and < centre everywhere;
   - `dv_max` (sideways step per slice) reported against today's 4.5px
     cap — the guide slides laterally at 140px/s
     (`RaceSimulator.LATERAL_SPEED`), i.e. ~4.7px per 10px slice at
     300px/s, so steps far above that mean the guide physically cannot
     follow the line; report, then decide if a step regulariser is needed;
   - solve time printed per circuit; budget to confirm in S2
     (placeholder: <200ms median on the dev machine, build-time only).
3. **Runtime (S3):** headless editor parse scan, then runtime scene run
   via `Tests/smoke_test.tscn` (per AGENTS.md: parse-only passes have
   missed nonexistent-API bugs before). Every harness keeps/uses its
   watchdog timer.
4. **Feel (S3/S4):** `slip_baseline` before/after (median/p95 slip should
   not materially worsen — body model unchanged, only its guide path and
   speeds move); F1 overlay visual on Mugello and a generated circuit;
   F3 spam ×10 (regeneration hitch/fallback check); watch lap pace for the
   economy side-effect noted in Section 5.
5. **Mugello gate (S3):** Section 6 metrics reviewed before the switch;
   authored-vs-optimised overlay screenshot read with measured deviations,
   not by eye alone.

`CircuitGenerator._validate` calls `build_from_curve` up to 8 times per
generation attempt sequence — it must pass a new
`compute_racing_line: bool = true` parameter as `false` (it validates
centre geometry only; speeds/line are irrelevant there). Without this,
every F3 press pays up to 8 QP solves.

---

## 8. Risks and fallbacks

| Risk | Mitigation in this design |
|------|---------------------------|
| Pure min-curvature near-centre-sticking on oval generated tracks (today's measured behaviour of the bump search) | Lap-time gate decides; `LAMBDAPEX` exists as the single tuning knob if the numbers demand it; speed profile now rewards the flatter line directly |
| Frenet distortion: offset points loop when bend radius < offset | Corridor keeps today's inside compression (`radius·0.45`, min 8px) for phase 1; generator already rejects centre curvature > 0.035 |
| Solver bugs produce worse/NaN line | Guards in 4.3: non-finite abort, worse-than-centre fallback, centre-line default; smoke test asserts worst `|racing_line_v|` |
| Build-time hitch on F3 / startup | Optimiser runs only in `build_from_curve`; validation builds skip it; solve-time printed and budgeted in S2 |
| Mugello derived centre is wrong | Authored baseline retained; gate metric; fallback to authored alpha (Section 6) |
| Faster laps break economy pacing | Flagged in Section 5; playtest check in S3; rebalance explicitly out of scope |
| User live-editing files mid-work (recurring hazard) | Check `git status`/mtime before every edit session (AGENTS.md workflow rule) |

---

## 9. Implementation sessions (outline for a future execution plan)

- **S1 — Baselines + lap-time metric.** Extend `Tests/diag_racing_line.gd`
  with the estimator; record legacy numbers (generated median lap time,
  bend energy, apex-relative offsets, slip baseline). No production code.
  Done when baselines are written down and reproducible.
- **S2 — Optimiser + candidate shoot-out (harness only).** New
  `RacingLineOptimizer.gd`; harness compares centre / legacy / DP / QP
  (Sections 4, 7.2) including Mugello authored-vs-optimised numbers.
  Builder untouched. Done when gates pass or `LAMBDAPEX`/ridge tuning from
  the data is recorded.
- **S3 — Wire in.** `CircuitBuilder`: replace the rubber-band/bump section
  with the optimiser call; add `TrackSlice` fields; rewrite
  `_compute_speed_profile` (Section 5); `_validate` passes
  `compute_racing_line=false`; Mugello switch per Section 6 gate; optional
  debug overlay authored line. Headless parse + smoke + slip + F1/F3
  visual checks.
- **S4 — Cleanup + tune.** Delete legacy constants/helpers (4.4) and
  retire `Tests/diag_minicurv.gd` (or keep as regression cross-check —
  decide then); tune ridge/apex weights and corridor semantics (kart
  half-width) from harness data; playtest notes on pace/economy and on
  whether zones should move to line curvature.

---

## 10. Alternatives considered

- **Spline control-point QP (Xue & Dolan).** Fewer variables (control
  points instead of per-slice offsets), C²-smooth by construction, and
  milliseconds-fast in their benchmarks. Rejected for phase 1: our slices
  are already regular samples of a smooth `Curve2D`, the guide/simulator
  spine is the slice array (resampling a spline path back onto slices adds
  a mismatch layer), and the discrete form is Heilmeier's original method —
  the one CommonRoad ships. Revisit only if discrete-alpha smoothness
  proves inadequate in the harness.
- **DP lane search promoted to production** (the `diag_minicurv.gd`
  prototype). Genuinely global over its discrete lanes and simple, but
  quantised to 4px lanes, needs post-smoothing that breaks its own
  optimality claim, and has no natural place for ridge/apex terms. Kept as
  the S2 cross-check instead.
- **Minimum-time iteration (TUM `mintime`, Christ et al.).** The
  lap-time-optimal objective needs a g-g-g vehicle model and friction
  data we do not have (our `Kart.grip` is a single scalar feeding
  `sqrt` scaling). Inventing those parameters would be guessing; the
  min-curvature + velocity-profile pipeline is TUM's own recommended
  "quite near minimum time in corners" starting point.
- **Line-only scope.** Rejected (decision 2): with centre-based braking,
  a flatter line earns nothing, and pure min-curvature's near-centre
  tendency on ovals would look like a regression with no upside.

## 11. Non-goals

No per-frame or online optimisation; no per-vehicle-class lines (one
reference line, class differences stay in simulator speed scaling); no
changes to overtaking lanes, mistakes, or the body model; no generator changes; no economy rebalance; no hand-editing of generated `.uid` files.
