Superseded by the three-path cruise design (see `../ThreePathCruiseDesign.md`, decisions 2026-12-07): the continuous minimum-curvature line was replaced by 3 fixed cruise paths. Kept as the decision record for the road not taken; not live guidance.

# Racing Line Generation (Minimum Curvature) Build & Execution Plan

Breaks down [RacingLineGenerationDesign.md](RacingLineGenerationDesign.md) and
[GameVision.md](../GameVision.md) into **15 sessions** (each ~1–2 files), following
the S1–S4 outline in design Section 9. Any future session can pick up the next
unchecked item whose dependencies are `[x]`, verify it, and check it off —
only the orchestrator changes checkboxes.

Design decisions this plan implements (design header, 2026-12-06): full TUM
pipeline (new line **and** speed profile from that line's curvature), custom
bound-constrained QP solver in GDScript, Mugello authored line kept in
`Scenes/track.tscn` as comparison baseline only (user decision, Open
Question 5): the generated (optimised) line ships for Mugello too —
optimised-vs-authored numbers are recorded for comparison, they do not
decide a switch.

Verified against the real code while planning (2026-12-06): every class,
method, and constant named below exists today (`CircuitBuilder.build_from_curve`
line 110, `_compute_racing_line_rubber_band` line 386,
`_compute_racing_line_from_shape` line 548, `_compute_speed_profile` line 611,
`CircuitGenerator._validate` line 251, `TrackSlice` fields, the three `Tests/`
harnesses). `RacingLineOptimizer`, `racing_line_curvature`, and
`authored_racing_line_v` do **not** exist yet — creating them is Sessions 2.1
and 3.1. Consumers keep their current contract: `RaceSimulator.gd` and
`Kart.gd` read `slice.racing_line_v` / `slice.target_speed` and need **no
changes** (design Section 1.4); no session below touches them.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to
   run together. No tag = one at a time, in order.
3. **Verification after every session:**
   - Parse scan: `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
   - Runtime scene run (mandatory after adding/renaming a `class_name`, and
     for harness sessions the harness scene itself, e.g.
     `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn`).
     Scan-then-runtime, never scan alone (AGENTS.md).
   - Tabs-only indentation in every `.gd` file. Check `git status` / mtime
     before editing — the user may be live-tuning files in the editor; the
     tree is currently dirty with much untracked work-in-progress.
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user runs the
   game, looks at/presses the session's Visual check line, and confirms.
   Only then `[~]` → `[x]`.

### Status states

- `[ ]` — Not started, or verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation.
  Not finished; satisfies no `Depends on:`.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

### Out of scope (design Section 11 non-goals — no session may add these)

No per-frame/online optimisation; no per-vehicle-class lines; no changes to
overtaking lanes, mistakes, or the body model; no generator changes; no
economy rebalance; no hand-editing generated `.uid` files.

## Dependency & Parallelism Map

```text
Phase 1: Baselines (measure first, no production code)
  ├── [Session 1.1] Lap-time estimator + legacy baselines   [PARALLEL GROUP A]
  └── [Session 1.2] Watchdog quits for slip/smoke harnesses [PARALLEL GROUP A]
            │
            ▼
Phase 2: Optimiser + candidate shoot-out (builder untouched)
  └── [Session 2.1] RacingLineOptimizer.gd (FISTA box-QP + IQP)
            │
            ├── [Session 2.2] Shoot-out: diag_minicurv curves [PARALLEL GROUP B]
            └── [Session 2.3] Shoot-out: seeds 0–9 + Mugello [PARALLEL GROUP B]
            │
            ▼
  └── [Session 2.4] Record gate decision + fix constants (GO / NO-GO, Mugello)
            │
            ▼
Phase 3: Wire in
  └── [Session 3.1] TrackSlice fields
  └── [Session 3.2] CircuitBuilder: optimiser call + Mugello restructure
            │
            ├── [Session 3.3] Speed profile from line curvature [PARALLEL GROUP C]
            ├── [Session 3.4] _validate passes compute_racing_line=false [PARALLEL GROUP C]
            └── [Session 3.5] Optional: F1 overlay authored line [VISUAL CHECK] [PARALLEL GROUP C]
            │
            ▼
  └── [Session 3.6] Wire-in verification (runtime + feel) [VISUAL CHECK]
            │
            ▼
Phase 4: Cleanup + tune
  └── [Session 4.1] Delete legacy rubber-band/bump code
  └── [Session 4.2] Tune ridge/apex/corridor constants from harness data
  └── [Session 4.3] Keep-or-retire Tests/diag_minicurv.gd
```

## Phase 1 — Baselines (measure first)

### [x] Session 1.1 — Lap-time estimator + legacy baselines `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:**
  - `Baselines/RacingLineBaselines.md` (baseline record in a new top-level
    `Baselines/` folder, so it is not mistaken for a design doc in `Design/`;
    see Open Question 1)
- **Files to modify:**
  - `Tests/diag_racing_line.gd` (add estimated lap time; keep the 600s watchdog, lines 18–21)
- **Tasks:**
  1. In `Tests/diag_racing_line.gd`, add an estimated-lap-time helper per design
     Section 7.1: for a candidate alpha array, compute the offset polyline
     (`slice.get_world_pos(alpha[i])`), its signed line curvature, a wrapped
     moving-average smoothing of ±4 slices, then the Section 5 three-pass
     profile (`REFERENCE_GRIP 576`, clamp 80–320, braking/acceleration 140,
     2× wrapped passes, per-slice line segment lengths `seg[i]`), then
     `t = Σ seg[i] / avg(v[i], v[i+1])`. Harness-only duplication of the
     constants is explicitly acceptable (design Section 7.1); production truth
     stays in `CircuitBuilder`.
  2. Print `lap_est` per circuit plus the generated-median and Mugello values
     alongside the existing DIAG totals (centre-sticking share, apex-relative
     offsets −30…+30, pinned share, `dv_max`, bending energy line vs centre).
     Also compute the centre-line (`alpha = 0`) lap estimate per circuit for
     later comparison.
  3. Run all three harnesses on the current tree and record every number in
     `Baselines/RacingLineBaselines.md`: `diag_racing_line` (10 generated seeds
     4242+seed·104729 + Mugello), `diag_minicurv`, and `slip_baseline`
     (median/p95/max slip, % over 14°/18°/25°). No production code changes.
- **Done criteria:** Headless editor scan clean; `diag_racing_line.tscn` run
  prints `lap_est` lines and `DIAG ALL DONE`; `RacingLineBaselines.md` holds
  the legacy median lap time, bending energies, apex-relative offsets, and
  slip baseline numbers, reproducible by re-running the harnesses.

### [x] Session 1.2 — Watchdog quits for slip/smoke harnesses `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to modify:**
  - `Tests/slip_baseline.gd` (add watchdog timer only)
  - `Tests/smoke_test.gd` (add watchdog timer only)
- **Tasks:**
  1. Both harnesses currently quit only at the end of their happy path
     (`slip_baseline.gd` line 53, `smoke_test.gd` line 102) — design Section
     7.3 assumes a watchdog they do not have, and AGENTS.md requires one in
     every headless harness. Copy the pattern from `diag_racing_line.gd`
     lines 18–21 (`get_tree().create_timer(...).timeout.connect(...)` →
     print `... WATCHDOG TIMEOUT` → `get_tree().quit()`) into each `_ready()`,
     with a 120.0s timeout in both (slip samples ~25s of game time; smoke
     takes ~10s).
  2. Change nothing else in either file.
- **Done criteria:** Headless editor scan clean; `slip_baseline.tscn` run
  still prints `SLIPBASE ALL DONE` and `smoke_test.tscn` still prints
  `SMOKE ALL DONE` (numbers unchanged from Session 1.1's baseline run — this
  session only adds the safety quit).

## Phase 2 — Optimiser + candidate shoot-out (harness only, builder untouched)

### [x] Session 2.1 — `RacingLineOptimizer.gd` core solver
- **Depends on:** Session 1.1, Session 1.2
- **Files to create:**
  - `Scripts/Track/RacingLineOptimizer.gd`
- **Files to modify:** None
- **Tasks:**
  1. Create `class_name RacingLineOptimizer extends RefCounted` with static
     functions and the exact API from design Section 4.3:
     `compute_racing_line(slices: Array[TrackSlice], slice_spacing: float) -> Dictionary`
     returning `{"alpha": Array[float], "ok": bool, "objective": float,
     "max_curvature_error": float, "iterations": int}`, and
     `compute_line_curvature(slices, alpha, spacing) -> Array[float]`
     (signed curvature of the offset polyline, same sign convention as centre
     curvature: positive = right bend on screen).
     `compute_racing_line` must **not** mutate the slices it is given.
  2. Corridor (box limits) exactly as design Section 4.1, byte-for-byte
     today's semantics: `lo = max(usable_min_v, -(width_left - EDGE_MARGIN))`,
     `hi = min(usable_max_v, width_right - EDGE_MARGIN)`, with the existing
     fallback `if lo >= 0 or hi <= 0: lo, hi = usable_min_v, usable_max_v`.
     Name the margin `EDGE_MARGIN = 6.0` here (today's
     `RACING_LINE_EDGE_MARGIN` in `CircuitBuilder`); Session 4.1 deletes the
     old constant once this one exists.
  3. Linearised curvature per design Section 4.2: freeze
     `r[i] = (−y′, x′) / (x′² + y′²)^1.5` at `q[i] = centre[i] + normal[i]·a0[i]`
     (a0 = 0 first round), discrete central differences, wrapped indices,
     uniform `ds = slice_spacing`; each `kappa_lin[i]` is affine in
     `a[i−1], a[i], a[i+1]` with `coeff[k] = r[i] · (n[k] · w[k]) / ds²`,
     `w = (+1, −2, +1)`, constant term `b[i] = r[i] · c″[i]`. Banded only —
     never build a dense N×N matrix.
  4. Objective per design Section 4.3:
     `J(a) = Σ ds·kappa_lin[i]² + LAMBDACENTRE·Σ a[i]² + LAMBDAPEX·Σ(−inside[i]·|kappa_centre[i]|·ds)`.
     Define named constants `LAMBDACENTRE` and `LAMBDAPEX` (default 0 in
     phase 1); `inside[i]` is +1 on the inside-of-bend side
     (`sign(kappa_centre[i])`). The exact `LAMBDACENTRE` starting value is not
     numerically fixed by the design ("1e-4-scaled relative to the curvature
     term") — see Open Question 2; Session 2.4 fixes it from harness data.
     No sideways-step (`dv`) penalty in the phase-1 objective: TUM/CommonRoad
     have none either (checked in `opt_min_curv.py` — only box limits plus
     curvature-bound constraints; their smoothness comes from the curvature
     objective and the spline path), and ours is deferred/absent in the same
     places (design Section 4.5). See Open Question 4 for the conditional
     remedy if measured `dv_max` ever demands it.
  5. Solver: accelerated projected gradient (FISTA) on the box limits.
     Gradient from per-slice residuals, O(N) per iteration, no matrix; step
     `1/L` with `L` from the Gershgorin row-sum bound of the banded Hessian
     (O(N), design's preferred simple option); update
     `a = clamp(y − grad/L, lo, hi)` with standard FISTA momentum plus
     adaptive restart (reset momentum if the objective rises). Caps: inner
     iterations ~2000, stop when max step < 1e-4 px.
  6. IQP outer rounds (design Section 4.3): after each solve set `a0 = a`,
     recompute `r[i]` around the new path, warm-start, resolve. Default
     3 rounds; stop early when max `|kappa_true − kappa_lin|` falls below a
     named tolerance constant (true curvature from the actual offset points;
     the tolerance value itself is Open Question 2, fixed in Session 2.4).
  7. Guards (design Section 4.3): N < 7 → centre line; any non-finite
     coefficient or objective → abort with `ok=false`; final true bending
     energy worse than the centre path's → fall back to centre (`alpha` all
     zeros, `ok=false`). `compute_line_curvature`: signed turn angle between
     segments `p[i]−p[i−1]` and `p[i+1]−p[i]` divided by their average
     length, raw/unsmoothed (design Section 5).
- **Done criteria:** Headless editor scan registers the new `class_name`
  cleanly (scan first, per AGENTS.md), then `smoke_test.tscn` runtime run
  still prints `SMOKE ALL DONE` (builder untouched, optimiser not yet called
  by production code). Tabs-only indentation.

### [x] Session 2.2 — Shoot-out on `diag_minicurv` curves `[PARALLEL GROUP B]`
- **Depends on:** Session 2.1
- **Files to modify:**
  - `Tests/diag_minicurv.gd` (add QP candidate profile; keep 600s watchdog)
- **Tasks:**
  1. Thread `slice_spacing` into `_compare` (today `_build_synthetic` returns
     slices only) so the QP can be called with the real spacing; or derive it
     from `slices[i].distance_along_track` steps. Either way, same file only.
  2. Add a QP profile line per curve alongside the existing centre / current /
     minicurv-lanesearch lines: `alpha = RacingLineOptimizer.compute_racing_line(slices, spacing)`,
     printing `ok`, `objective`, `max_curvature_error`, `iterations`, and
     solve time in ms (`Time.get_ticks_msec()` around the call), plus the
     existing `_profile` metrics (bending energy, `dv_max`, mean inside offset
     on curved slices) and an estimated lap time using the same estimator
     formula as Session 1.1 (harness-local copy is acceptable).
  3. Curves: the harness's existing set — generated seeds 0–1, stadium,
     roadcourse (lines 29–34). Do **not** edit `RacingLineOptimizer.gd`
     constants in this session; report sensitivity if the numbers demand it
     (Session 2.4 decides values). Do not touch `Baselines/RacingLineBaselines.md`.
- **Done criteria:** Headless scan clean; `diag_minicurv.tscn` run prints
  `DIAG2 ...:qp` lines with solve times per curve and ends `DIAG2 ALL DONE`;
  QP bending energy and lap estimate can be read against centre and current
  (legacy) values on the same lines.

### [x] Session 2.3 — Shoot-out on generated seeds 0–9 + Mugello `[PARALLEL GROUP B]`
- **Depends on:** Session 2.1
- **Files to modify:**
  - `Tests/diag_racing_line.gd` (add QP candidate + Mugello comparison; keep watchdog)
- **Tasks:**
  1. For each generated seed 0–9 (existing loop, seeds 4242+seed·104729),
     compute the QP alpha from the built slices and measure it with the same
     metrics as the legacy line (centre-sticking share, apex-relative
     offsets, pinned share, `dv_max` vs today's 4.5px cap, bending energy,
     estimated lap time from Session 1.1). Print QP vs legacy vs centre
     aggregates. The optimiser does not mutate slices (Session 2.1), so the
     legacy `racing_line_v` on the built slices remains the comparison base.
  2. Mugello: boot the main scene as today (lines 32–41), snapshot the
     authored alpha from the slices' current `racing_line_v` **before**
     calling the optimiser, then compute the QP alpha and report the design
     Section 6 comparison numbers: estimated lap time (optimised vs authored),
     bending energy, mean/max `|alpha_opt − alpha_authored|`, max line
     curvature, and solve time in ms.
  3. Print solve time per circuit. Do **not** edit `RacingLineOptimizer.gd`
     constants or `Baselines/RacingLineBaselines.md` in this session.
- **Done criteria:** Headless scan clean; `diag_racing_line.tscn` run prints
  QP aggregate lines for the 10 seeds and the Mugello optimised-vs-authored
  numbers, ends `DIAG ALL DONE`. Gates readable per design Section 7.2:
  bending energy and lap time QP ≤ legacy on the median seed and < centre
  everywhere; `dv_max` reported against the 4.5px cap (guide slides laterally
  at 140px/s ≈ 4.7px per 10px slice at 300px/s); solve-time budget checked
  against the <200ms-median placeholder.

### [x] Session 2.4 — Record gate decision + fix constants
- **Depends on:** Session 2.2, Session 2.3
- **Files to modify:**
  - `Baselines/RacingLineBaselines.md` (append shoot-out results + decisions)
  - `Scripts/Track/RacingLineOptimizer.gd` (constant values; plus the
    step-penalty term **only** in Case B below, after explicit user
    confirmation)
- **Tasks:**
  1. Append to `Baselines/RacingLineBaselines.md`: the gate table from Sessions
     2.2–2.3 (median-seed QP vs legacy vs centre bending energy and lap time;
     worst `dv_max` vs 4.5px; median solve ms vs budget; Mugello comparison
     numbers from design Section 6), then the decisions:
     - GO / NO-GO for Phase 3, per design Section 7.2 gates.
     - Mugello: per user decision (Open Question 5) the authored line is
       comparison-only and the generated line ships — record the comparison
       numbers (lap time, bending energy, mean/max deviation in px, max line
       curvature) for information; deviation does **not** revert Mugello to
       the authored line. A large deviation is recorded as centre-derivation
       quality data (Future improvements), nothing more.
     - Final `LAMBDACENTRE` / `LAMBDAPEX` values and the IQP
       curvature-error tolerance (Open Question 2) — write them into
       `RacingLineOptimizer.gd` as the named constants.
     - Solve-time budget: confirm or revise the <200ms placeholder from the
       measured per-circuit times.
     - `dv_max` — exactly what this session does (see Open Question 4).
       Following TUM/CommonRoad, Session 2.1 added **no** sideways-step
       penalty. Here, and only here, the measured numbers are judged:
       - **Case A — every shoot-out circuit's `dv_max` ≤ 4.7px/slice**
         (the most the guide can follow: 140px/s sideways ÷ 300px/s forward
         ≈ 4.7px per 10px slice; today's legacy cap is 4.5px): **do
         nothing.** Record "dv_max OK — no step penalty" in
         `Baselines/RacingLineBaselines.md`. No penalty constant is created,
         the optimiser objective stays curvature + centre ridge + apex term
         only, and the session proceeds to the GO/NO-GO confirmation below.
       - **Case B — any shoot-out circuit's `dv_max` > 4.7px/slice:** this
         session **stops**. It does not add a penalty, does not tick `[x]`,
         and Phase 3 does not start. It writes the per-circuit `dv_max`
         numbers into `Baselines/RacingLineBaselines.md`, shows them to the
         user, and asks for **explicit confirmation** before any remedy.
         Nothing is added automatically.
       - **Case B continued — only if the user explicitly confirms** a
         remedy is needed: add one named first-difference step-penalty
         constant (`LAMBDADV`) to the optimiser objective (penalty =
         `LAMBDADV · Σ (a[i+1] − a[i])²`, wrapped; still a box QP, so the
         existing FISTA solver gains one gradient term), re-run the
         Sessions 2.2/2.3 harness measurements, and record the tuned value
         plus the new `dv_max`, bending-energy and lap-time numbers. If
         `dv_max` is still > 4.7px/slice, or the Section 7.2 gates now fail,
         STOP again and record a design gap — do not guess a second remedy.
       - **Case B, user declines the remedy:** record the decline and the
         numbers; proceeding anyway (accepting guide lag where the line
         jumps) then counts as part of the GO/NO-GO confirmation below.
  2. Present the numbers and decisions to the user and stop: the user
     confirms GO/NO-GO before this session is ticked `[x]`. If NO-GO,
     Phase 3 does not start. (No Mugello switch decision exists — the
     generated line ships for Mugello either way, Open Question 5.)
- **Done criteria:** Headless scan + `smoke_test.tscn` clean with the chosen
  constants in place; `Baselines/RacingLineBaselines.md` contains the full gate
  table and the recorded decisions, confirmed by the user.

## Phase 3 — Wire in

### [x] Session 3.1 — `TrackSlice` fields
- **Depends on:** Session 2.4
- **Files to modify:**
  - `Scripts/Track/TrackSlice.gd` (add two fields)
- **Tasks:**
  1. Add exactly the design Section 5 fields after `racing_line_v` (line 13):
     `var racing_line_curvature: float = 0.0` (signed kappa of the driven
     path, raw/unsmoothed) and `var authored_racing_line_v: float = 0.0`
     (Mugello baseline only; 0 elsewhere).
- **Done criteria:** Headless scan clean; `smoke_test.tscn` runtime run
  prints `SMOKE ALL DONE` (defaults keep every existing consumer unchanged).

### [x] Session 3.2 — `CircuitBuilder`: optimiser call + Mugello restructure
- **Depends on:** Session 3.1
- **Files to modify:**
  - `Scripts/Track/CircuitBuilder.gd` (signature, `_compute_racing_line`, build order)
- **Tasks:**
  1. Add a trailing parameter to `build_from_curve` (after
     `curve_is_racing_line`, so all existing positional callers are
     unaffected): `compute_racing_line: bool = true` (design Section 7).
     When `false`: skip the optimiser call and the speed-profile call;
     Mugello centre derivation (step 2) still runs so centres/edges stay
     correct; generated slices keep `racing_line_v = 0`, Mugello slices
     keep 0 offset from the derived centre (the authored alpha stays only
     in `authored_racing_line_v`).
  2. Restructure the Session 2.2 passes in `build_from_curve` (today lines
     248–264) to the design Section 6 order. Corner zones and inside-bend
     compression run first, unchanged. Then:
     - Generated (centre-line) curves: `result = RacingLineOptimizer.compute_racing_line(slices, actual_step)`;
       on `ok` assign `slice.racing_line_v = result.alpha[i]`, on failure
       leave 0 (centre-line fallback — the circuit still builds and races).
     - Mugello (`curve_is_racing_line`): run `_compute_racing_line_from_shape`
       as today, store its result as `slice.authored_racing_line_v`, shift
       each centre by `−normal · authored_racing_line_v` and rebuild edges
       from the shifted centre (move today's lines 261–264 block **here**,
       shifting by the authored alpha — never by the optimised alpha), then
       run the optimiser on the derived-centre slices. On `ok`, assign
       `racing_line_v = alpha_opt` — the generated line ships for Mugello
       too (user decision, Open Question 5: the authored line is used only
       to derive the centre and for comparison, never as the shipped racing
       line). On failure set `racing_line_v = 0` (derived-centre fallback,
       same guard as generated curves) and keep the authored alpha only in
       `authored_racing_line_v`. The authored `Path2D` in
       `Scenes/track.tscn` is not touched.
  3. After assigning `racing_line_v`, set
     `slice.racing_line_curvature` from
     `RacingLineOptimizer.compute_line_curvature(slices, alpha, actual_step)`
     for every slice (generated and Mugello alike, using the shipped/generated
     alpha). Keep `_compute_racing_line_from_shape` and the `SHAPE_*`
     constants — they still derive the Mugello centre (Open Question 3).
     `_compute_speed_profile` internals are **not** changed in this session
     (Session 3.3); the call order change above is the only behavioural
     delta besides the line source.
- **Done criteria:** Headless scan clean, then `smoke_test.tscn` runtime run
  prints `SMOKE ALL DONE` with sane printed values (`worst_racing_v` and
  `mugello_max_v` within the usable corridor, ≈±26px);
  `diag_racing_line.tscn` runs to `DIAG ALL DONE` and its generated/Mugello
  line metrics now reflect the optimiser's alpha.

### [x] Session 3.3 — Speed profile from line curvature `[PARALLEL GROUP C]`
- **Depends on:** Session 3.2
- **Files to modify:**
  - `Scripts/Track/CircuitBuilder.gd` (`_compute_speed_profile` only)
- **Tasks:**
  1. Rewrite `_compute_speed_profile` per design Section 5, keeping the
     existing constants untouched (`REFERENCE_GRIP 576`, min/max speed
     80/320, braking/acceleration 140) and the 2× wrapped forward/backward
     structure:
     - Pass 1: raw speed from **smoothed line curvature** — an internal copy
       of `racing_line_curvature` with a wrapped moving average of ±4 slices
       (today's `CURVATURE_SMOOTHING_RADIUS`); the raw per-slice value in the
       slice stays unsmoothed. `v = clamp(sqrt(576 / max(|kappa_line_smooth|, eps)), 80, 320)`,
       `eps = CURVATURE_EPSILON`.
     - Passes 2–3: use per-slice line spacing
       `seg[i] = |p[i+1] − p[i]|` on the offset polyline instead of the
       constant step: allowed speed into slice i from the next slice is
       `sqrt(v_next² + 2·braking·seg[i])`, symmetrically forward.
  2. Explicit non-changes (design Section 5): corner zones, `corner_severity`,
     inside compression, centre `slice.curvature`, and every `RaceSimulator`
     use of centre curvature stay exactly as they are. If the now-unused
     `slice_spacing` parameter is dropped, update the single call site (same
     file).
- **Done criteria:** Headless scan clean; `smoke_test.tscn` prints
  `SMOKE ALL DONE`; `diag_racing_line.tscn` lap estimates for the built
  circuits move consistently with the Session 2.3 harness numbers (speeds now
  come from the line, so apex target speeds rise where the line flattens the
  bend — expected, design Section 5). This session edits the same file as
  Session 3.2, so it runs **after** it, never in parallel with it.

### [x] Session 3.4 — `_validate` skips the optimiser `[PARALLEL GROUP C]`
- **Depends on:** Session 3.2
- **Files to modify:**
  - `Scripts/Track/CircuitGenerator.gd` (one call argument, line 262)
- **Tasks:**
  1. In `_validate`, pass `compute_racing_line = false` explicitly:
     `build_from_curve(circuit_curve, VALIDATION_SLICE_SPACING, width_left, width_right, Transform2D.IDENTITY, false, false)`
     (6th arg `curve_is_racing_line`, 7th `compute_racing_line`). Validation
     checks centre geometry only (design Section 7); without this, every F3
     generation pays up to 8 QP solves.
- **Done criteria:** Headless scan clean; `smoke_test.tscn` prints
  `SMOKE generator valid=5/5` and `SMOKE ALL DONE` (validation behaviour
  unchanged, validation builds no longer run the optimiser).

### [~] Session 3.5 — Optional: F1 overlay draws authored Mugello line `[VISUAL CHECK]` `[PARALLEL GROUP C]`
- **Depends on:** Session 3.2
- **Files to modify:**
  - `Scripts/Track/TrackDebugDrawer.gd` (`_draw` only)
- **Files to create:** None
- **Tasks:**
  1. Optional (design Section 6). In `_draw`, after the centre-line dashes:
     if any slice has `authored_racing_line_v != 0.0`, draw a thin grey
     polyline through `slice.get_world_pos(slice.authored_racing_line_v)`
     alongside the coloured optimised line, so the comparison is visible in
     the editor. Generated circuits (all-zero authored values) draw nothing
     extra. No other drawer changes.
- **Done criteria:** Headless scan clean and `smoke_test.tscn` prints
  `SMOKE ALL DONE` (and F1 toggling still works). Tagged `[VISUAL CHECK]` —
  orchestrator marks `[~]`, not `[x]`. Skipping this session entirely is
  acceptable; Session 3.6 then runs without it.
- **Visual check (user, in the editor):** Boot the game on Mugello, press F1:
  a thin grey line runs next to the coloured racing line through the corners
  (the hand-authored baseline vs the optimised line), and the two separate
  most in the bends. On a generated circuit (F3) no grey line appears.

### [~] Session 3.6 — Wire-in verification (runtime + feel) `[VISUAL CHECK]`
- **Depends on:** Session 3.3, Session 3.4 (and Session 3.5 if it was run)
- **Files to modify:**
  - `Baselines/RacingLineBaselines.md` (append after-numbers)
- **Tasks:**
  1. Headless: editor scan, then `smoke_test.tscn` — require `SMOKE ALL DONE`,
     generator `valid=5/5`, and printed `worst_racing_v` / `mugello_max_v`
     within corridor bounds. Re-run `diag_racing_line.tscn` and compare
     against `Baselines/RacingLineBaselines.md` (chosen line now built-in).
  2. Feel guard: run `slip_baseline.tscn` and record median/p95/max slip and
     % over 14°/18°/25° next to the Session 1.1 baseline in
     `Baselines/RacingLineBaselines.md`. Body model is unchanged (design
     Section 7.4); flag any material worsening of median/p95 in the report.
     Note the expected side-effect by eye: apex speeds up where the line
     flattens bends → faster laps → income-per-minute up (design Section 5;
     economy rebalance is out of scope).
- **Done criteria:** All runs above complete headless-clean with numbers
  recorded. Tagged `[VISUAL CHECK]` — orchestrator marks `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Press F1 on Mugello and on a
  generated circuit (F3) — the coloured line brakes into bends where the line
  itself bends and clips apexes sensibly. Press F3 ten times in a row — no
  hang, crash, or centre-line fallback. Watch a lap: karts track the line
  through apexes without the guide visibly lagging far behind the line, and
  note overall pace for the economy side-effect.

## Phase 4 — Cleanup + tune

### [ ] Session 4.1 — Delete legacy rubber-band/bump code
- **Depends on:** Session 3.6
- **Files to modify:**
  - `Scripts/Track/CircuitBuilder.gd` (delete legacy block + constants)
- **Tasks:**
  1. Delete per design Section 4.4: constants `RUBBER_BAND_*`, `MINCURV_*`,
     `RACING_LINE_EDGE_MARGIN`, `RACING_LINE_FINAL_SMOOTHING_RADIUS` and
     helpers `_compute_racing_line_rubber_band`, `_bend_energy_range`,
     `_window_max_delta`, `_turn_angle_at` (its job now lives in the
     optimiser as signed line curvature). The corridor margin already lives
     in `RacingLineOptimizer.EDGE_MARGIN` (Session 2.1), so no behaviour
     change. Grep the file afterwards: no remaining references to any deleted
     name.
  2. Nothing is deleted before the new version is confirmed working: this
     session already depends on Session 3.6's visual confirmation, and that
     rule also covers `_compute_racing_line_from_shape` (user decision,
     Open Question 3). One extra catch for that one function: it is still
     the only code that derives the Mugello centre/edges from the authored
     line, even when the optimised line ships, so confirmation alone is not
     enough to delete it — it stays (with the `SHAPE_*` constants) until a
     replacement centre derivation is designed and confirmed (design
     Section 6 known-risk item, listed under Future improvements).
- **Done criteria:** Headless scan clean; `smoke_test.tscn` prints
  `SMOKE ALL DONE`; `diag_racing_line.tscn` still completes (its "legacy"
  numbers are now simply the built optimiser line — compare against the
  recorded baselines, not a live legacy).

### [ ] Session 4.2 — Tune ridge/apex/corridor constants from harness data
- **Depends on:** Session 4.1
- **Files to modify:**
  - `Scripts/Track/RacingLineOptimizer.gd` (constant values only)
  - `Baselines/RacingLineBaselines.md` (append tuning + playtest notes)
- **Tasks:**
  1. Using the shoot-out harnesses and the Session 3.6 playtest, tune
     `LAMBDACENTRE` (straight-line wandering vs centre-pulling) and
     `LAMBDAPEX` (0 unless lap-time data demands apex clipping; design
     Section 4.3). Re-run `diag_minicurv.tscn` and `diag_racing_line.tscn`
     after each change and compare bending energy / lap estimate / `dv_max`
     against the recorded baselines (the live legacy line no longer exists
     after Session 4.1).
  2. Corridor semantics: only if Session 2.4/3.6 data demands it, adjust the
     optimiser corridor toward TUM's kart-half-width shrink (design Sections
     4.1/9 S4); otherwise record why today's formula stays.
  3. Record playtest notes in `Baselines/RacingLineBaselines.md`: lap pace /
     income-per-minute effect, and whether corner zones/mistake rolls should
     later move to line curvature (design Section 5 follow-up question — a
     playtest decision, **not** implemented here without a new design).
- **Done criteria:** Headless scan + `smoke_test.tscn` clean; harness numbers
  after tuning are recorded in `Baselines/RacingLineBaselines.md` and still meet
  the Session 2.4 gates against the centre line and the Session 1.1 baselines.

### [ ] Session 4.3 — Keep-or-retire `Tests/diag_minicurv.gd`
- **Depends on:** Session 4.2
- **Files to modify:**
  - `Baselines/RacingLineBaselines.md` (append the decision)
- **Files to delete (only if the decision is "retire"):**
  - `Tests/diag_minicurv.gd`
  - `Tests/diag_minicurv.tscn`
- **Tasks:**
  1. Design Section 9 S4 leaves this open: retire the DP prototype harness
     now that the QP ships, or keep it as a regression cross-check. Decide
     from Sessions 2.2/4.2 experience and record the decision + reason in
     `Baselines/RacingLineBaselines.md`. If "retire": delete both files and grep
     the project (`Tests/`, `Design/`, `TODO.md`) for remaining references.
     If "keep": change nothing.
- **Done criteria:** Decision recorded; if retired — headless scan clean and
  no dangling references to `diag_minicurv` outside the design/baseline
  history; if kept — scan clean, files untouched.

## Open questions — all decided 2026-12-06 (kept here as the decision record)

1. **Baseline record location — DECIDED (yes, new folder).** Numbers go in
   `Baselines/RacingLineBaselines.md`, in a new top-level `Baselines/`
   folder (Session 1.1 creates it; Sessions 2.4/3.6/4.2/4.3 append),
   deliberately outside `Design/` so the file is not mistaken for a design
   doc.
2. **Two numbers the design does not fix — DECIDED (follow the plan's
   recommendation).** `LAMBDACENTRE`'s exact scale ("1e-4-scaled relative to
   the curvature term", design Section 4.3) and the IQP stop tolerance for
   `|kappa_true − kappa_lin|` have no numeric values in the design. Plan:
   implement both as named constants in Session 2.1, fix the values from
   shoot-out data in Session 2.4 — no number is invented by this plan.
3. **Deleting old code — DECIDED (only once the new version is confirmed
   working).** No legacy code is deleted before its replacement is visually
   confirmed (Session 4.1 depends on Session 3.6 `[x]`). For
   `_compute_racing_line_from_shape` specifically the design says "deleted
   only if the Mugello gate retires it" (Section 4.4), but that function is
   also still the only code deriving the Mugello centre/edges from the
   authored line (Section 6, steps 2–3) — so for this one function,
   confirmation is necessary before deletion, not by itself sufficient: it
   stays until a replacement centre derivation is designed and confirmed.
4. **What if the new line jumps sideways too fast? — DECIDED (follow
   TUM/CommonRoad: measure first, no penalty up front; Case B checkpoint
   explicitly confirmed needed by the user, 2026-12-06).** Plain version:
   slices are ~10px apart along the track. `dv_max` is the biggest sideways
   jump between two neighbouring slices on the racing line (e.g. −20px on
   one slice, +5px on the next = a 25px jump). The kart guide can only slide
   sideways at 140px/s, so at 300px/s forward speed it can follow about
   4.7px of sideways jump per slice — today's old line caps jumps at 4.5px.
   What TUM/CommonRoad do (checked in TUM's `opt_min_curv.py`, which the
   CommonRoad planner wraps): **no sideways-jump penalty and no jump cap at
   all.** Their QP has exactly two constraint kinds — box limits on each
   offset, and hard limits on curvature itself (`|kappa| <= kappa_bound`).
   Smoothness comes from (a) the curvature objective — a jagged sawtooth
   offset has huge second differences, hence huge curvature, hence is
   punished directly — and (b) the path being a smooth cubic spline through
   the points. Both safeguards are weaker in this project: our design
   defers the curvature-bound constraints (design Section 4.5, needs a
   bigger solver) and uses discrete per-slice offsets instead of splines,
   and our 140px/s guide cap is a game mechanism TUM does not have. So the
   decision is: Sessions 2.2/2.3 measure `dv_max` as planned; Session 2.1
   adds **no** jump penalty. Exactly what Session 2.4 then does with those
   numbers (full text in Session 2.4's tasks):
   - **Case A — every circuit ≤ 4.7px/slice:** do nothing, record
     "dv_max OK — no step penalty", proceed to GO/NO-GO.
   - **Case B — any circuit > 4.7px/slice:** Session 2.4 **stops** — no
     penalty added, session not ticked, Phase 3 does not start. It records
     the per-circuit numbers, shows them to the user, and asks for
     **explicit confirmation** that a remedy is needed. Only on an explicit
     yes does it add the one named penalty constant (`LAMBDADV`, a
     first-difference penalty still solvable by the existing box-QP FISTA),
     re-measure, and record the result; if jumps are still > 4.7px/slice or
     the gates fail, it stops again and records a design gap. If the user
     declines, the decline is recorded and proceeding anyway becomes part
     of the GO/NO-GO decision.
   **Explicit confirmation given (user, 2026-12-06):** the Case B
   checkpoint is needed exactly as written — Session 2.4 stops and asks
   before any penalty exists.
5. **Mugello line choice — DECIDED (authored line is comparison-only).**
   User decision overruling the design's safety-valve switch: the
   hand-authored Mugello line is used only for comparison against the
   generated line (Session 2.3 harness numbers, Session 3.5 overlay) and to
   derive the centre/edges. The generated (optimised) line ships for
   Mugello in Session 3.2 — there is no gate decision and no authored
   fallback racing line. Optimised-vs-authored deviation is recorded as
   centre-derivation quality data; if it is ever large, the follow-up is
   fixing centre derivation (Future improvements), not reverting to the
   authored line.

## Future improvements (not sessions)

- `kappa_bound` constraints inside the QP (design Section 4.5) — deferred:
  coupled constraints need a general active-set QP solver; phase 1 only
  reports max line curvature. Generator already rejects centre curvature
  above 0.035 (`CircuitGenerator.MAX_ABS_CURVATURE`).
- Shortest-path/length blend term in the objective (design Sections 2/4.3) —
  revisit only if gate data demands it; TUM's `shortest_path` is a separate
  objective.
- Corner zones, mistake rolls and pass scoring on line curvature instead of
  centre curvature (design Section 5) — explicit phase-1 non-change; ENTRY
  trigger timing would move, so it is a playtest-led follow-up design.
- Mugello centre-derivation fix (e.g. smoothing authored points) — recorded
  input-quality risk in design Section 6; separate future task.
- Minimum-time (`mintime`) objective — rejected for now (design Section 10):
  needs a g-g-g vehicle model and friction data this project does not have.
- Spline control-point QP (Xue & Dolan) — revisit only if discrete-alpha
  smoothness proves inadequate in the harness (design Section 10).
- Economy rebalance for the faster laps the line-curvature speed profile
  produces — flagged in design Section 5, explicitly out of scope here.
