# Racing Line Baselines (legacy, before minimum-curvature)

Recorded 2026-12-06 for execution-plan Session 1.1
(`Design/Archive/RacingLineGenerationExecutionPlan.md`). These numbers describe the
legacy racing line (rubber band + window-bump minimum-bend search in
`CircuitBuilder`) and the centre line, on the tree as it stood before any
production racing-line code changed. No production code was changed in this
session; the only code change was the harness-only lap-time estimator added
to `Tests/diag_racing_line.gd` (see "Lap-time estimator" below), plus this
file.

How to reproduce (PowerShell, Godot is not on PATH):

```powershell
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Archive/Tests/diag_racing_line.tscn
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Archive/Tests/diag_minicurv.tscn
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/slip_baseline.tscn
```

`diag_racing_line` uses generated seeds `4242 + seed_index * 104729` for
seed_index 0–9 (printed as seed=0..9), slice spacing request 10.0, then boots
the real game (`Scenes/main.tscn`) and measures Mugello (authored) separately.
It prints `DIAG ALL DONE`; `diag_minicurv` prints `DIAG2 ALL DONE`;
`slip_baseline` prints `SLIPBASE ALL DONE`. On every run below, Godot also
printed quit warnings after the ALL DONE line ("3 ObjectDB instances were
leaked at exit", "2 resources still in use at exit"); all numbers were
printed before those warnings. Only numbers actually seen in the output are
recorded here.

## Headline numbers

| Metric | Value |
|---|---|
| Generated legacy lap estimate, median of 10 seeds | 8.22 s |
| Generated centre-line lap estimate, median of 10 seeds | 8.54 s |
| Mugello (authored line) lap estimate | 14.16 s |
| Mugello centre-line lap estimate | 14.88 s |
| Generated bending energy, line vs centre (10-circuit aggregate) | 3.3 vs 3.9 |
| Mugello bending energy, line vs centre | 0.3 vs 0.6 |
| Generated centre-on-curved share | 18.2% |
| Mugello centre-on-curved share | 36.0% |
| Generated pinned-to-edge share | 4.9% |
| Generated `dv_max` (worst sideways step in aggregate) | 3.5 px |
| Mugello `dv_max` | 2.6 px |
| Slip baseline (3 runs, see slip section for all) | median 2.9–3.1°, p95 15.5–20.0°, max 43.3–63.8° |

Median definition for the generated lap times: sort the 10 per-seed values;
with an even count the median is the average of the two middle values
(computed from the unsnapped values, then printed snapped to 0.01 s).

## Lap-time estimator (design Sections 5 and 7.1, harness only)

Implemented in `Tests/diag_racing_line.gd` (`_estimated_lap_time`), constants
duplicated in the harness (`EST_*`); production truth stays in
`CircuitBuilder.gd`:

- Offset polyline: `p[i] = slice.get_world_pos(alpha[i])`.
- Signed line curvature: signed turn angle between segments
  `p[i]-p[i-1]` and `p[i+1]-p[i]` divided by their average length
  (`incoming.normalized().angle_to(outgoing.normalized())`, the same sign
  implementation as centre curvature in `CircuitBuilder` line ~221;
  positive = right bend on screen).
- Wrapped moving-average smoothing of ±4 slices (9 slices) on that curvature.
- Three-pass speed profile: `v = clamp(sqrt(576 / max(|kappa_smooth|, 0.0005)), 80, 320)`,
  then 2× wrapped backward/forward passes with braking/acceleration 140 and
  per-slice line segment lengths `seg[i] = |p[i+1]-p[i]|`. The backward pass
  into slice i uses `seg[i]`; the forward pass from the previous slice uses
  `seg[prev]`, the segment actually travelled between the two slices.
- Lap time: `t = Σ seg[i] / avg(v[i], v[i+1])`, indices wrapped.

For each circuit the harness prints `lap_est` for the built line
(`alpha[i] = slice.racing_line_v`) and `lap_est_centre` for the centre line
(`alpha = 0` everywhere).

## diag_racing_line — per generated seed

Spacing printed for every seed was 10.0. `lap` is the printed integer lap
length in px.

| seed | slices | lap (px) | worst_turn_line_deg | at_u | worst_turn_centre_deg | lap_est (s) | lap_est_centre (s) |
|---|---|---|---|---|---|---|---|
| 0 | 201 | 2012 | 46.7 | 1862 | 49.4 | 8.4 | 8.67 |
| 1 | 213 | 2128 | 36.1 | 229 | 35.5 | 8.21 | 8.31 |
| 2 | 204 | 2042 | 27.1 | 220 | 27.4 | 7.41 | 7.91 |
| 3 | 211 | 2110 | 27.5 | 1840 | 28.1 | 8.22 | 8.61 |
| 4 | 202 | 2019 | 22.7 | 1039 | 25.3 | 7.54 | 7.82 |
| 5 | 218 | 2182 | 38.2 | 871 | 40.0 | 7.95 | 8.58 |
| 6 | 233 | 2330 | 39.4 | 1230 | 41.9 | 9.78 | 10.22 |
| 7 | 191 | 1908 | 43.3 | 849 | 45.0 | 8.02 | 7.91 |
| 8 | 229 | 2293 | 36.9 | 1151 | 35.3 | 9.21 | 9.82 |
| 9 | 212 | 2122 | 31.8 | 1051 | 29.5 | 8.23 | 8.51 |

Measured note: on seed 7 the legacy line's estimate (8.02 s) is slower than
its centre-line estimate (7.91 s); on the other nine seeds it is faster.
This is a measured value from the run, not an eyeball reading.

Generated median line printed by the harness:

```
DIAG generated lap_est_median=8.22 lap_est_centre_median=8.54 n=10
```

## diag_racing_line — generated aggregate (10 seeds)

Aggregate values are totals across all 10 circuits as printed by the harness
(including `bend_line`/`bend_centre`, which are sums over the 10 circuits,
not per-circuit means).

- slices=2114, curved=1750, centre_on_curved=18.2%, mean_inside_on_curved=8.4px

| Zone | n | mean_inside (px) | mean_absv (px) | centre (%) | pinned (%) |
|---|---|---|---|---|---|
| STRAIGHT | 364 | 0.0 | 10.1 | 15.9 | 4.4 |
| ENTRY | 789 | 7.2 | 10.2 | 23.3 | 4.2 |
| APEX | 484 | 9.7 | 12.7 | 14.7 | 7.6 |
| EXIT | 477 | 9.3 | 12.0 | 13.4 | 3.8 |

- apex_outside_wrong=49, apex_inside_ok=364, entry_inside_wrong=505
- pinned_all=4.9%, max_pinned_run=22, max_inside_run=39, max_outside_run=24, max_centre_run=16
- dv_mean=1.2px, dv_max=3.5px, dv_over_4_5=0
- turn_line_mean_deg=4.2, turn_centre_mean_deg=4.8
- bend_line=3.3, bend_centre=3.9
- apex_peaks=72
- Apex-relative inside offsets (mean px, negative = outside; offset in slices from each curvature peak):

| offset | -30 | -20 | -10 | -5 | +0 | +5 | +10 | +20 | +30 |
|---|---|---|---|---|---|---|---|---|---|
| generated mean inside (px) | 3.3 | 0.8 | 0.8 | 7.4 | 11.4 | 7.9 | 2.4 | 1.9 | 3.5 |

## diag_racing_line — Mugello (authored, real game slices)

- slices=338, curved=258, centre_on_curved=36.0%, mean_inside_on_curved=3.5px
- worst_turn_line_deg=33.6 at_u=479, worst_turn_centre_deg=35.2, spacing=10.0
- Mugello lap line printed by the harness:

```
DIAG mugello(authored) lap_est=14.16 lap_est_centre=14.88
```

| Zone | n | mean_inside (px) | mean_absv (px) | centre (%) | pinned (%) |
|---|---|---|---|---|---|
| STRAIGHT | 80 | 0.0 | 1.4 | 83.8 | 0.0 |
| ENTRY | 114 | 2.1 | 3.5 | 49.1 | 0.0 |
| APEX | 62 | 6.6 | 6.6 | 27.4 | 0.0 |
| EXIT | 82 | 2.9 | 4.5 | 24.4 | 0.0 |

- apex_outside_wrong=0, apex_inside_ok=45, entry_inside_wrong=47
- pinned_all=0.0%, max_pinned_run=0, max_inside_run=11, max_outside_run=2, max_centre_run=20
- dv_mean=0.8px, dv_max=2.6px, dv_over_4_5=0
- turn_line_mean_deg=3.8, turn_centre_mean_deg=4.6
- bend_line=0.3, bend_centre=0.6
- apex_peaks=12
- Apex-relative inside offsets (mean px, negative = outside):

| offset | -30 | -20 | -10 | -5 | +0 | +5 | +10 | +20 | +30 |
|---|---|---|---|---|---|---|---|---|---|
| Mugello mean inside (px) | 0.2 | -1.3 | -3.1 | 2.7 | 7.5 | 4.2 | -1.4 | -2.7 | -0.9 |

## diag_minicurv — DP lane-search candidate shoot-out harness

Existing harness curves: generated seeds 0–1 (same seed formula), stadium
(slices=194), roadcourse (slices=225). Candidates per curve: centre
(alpha=0), current (legacy built line), minicurv-lanesearch (DP prototype).
This harness prints no lap estimate; its offsets are -30,-20,-10,0,+10,+20,+30.

### generated0 (slices=201, curv_pos=132, curv_neg=48, peaks=8)

| Candidate | bend | mean_absv | mean_inside_curved | centre_on_curved % | pinned % | dv_max |
|---|---|---|---|---|---|---|
| centre | 0.6 | 0.0 | 0.0 | 100.0 | 0.0 | 0.0 |
| current | 0.6 | 9.9 | 8.6 | 13.3 | 0.0 | 3.0 |
| minicurv-lanesearch | 0.3 | 10.6 | -3.4 | 4.4 | 0.0 | 6.3 |

Apex-relative (px): centre all 0.0 at -30,-20,-10,0,+10,+20,+30.
Current: -30:2.8, -20:2.1, -10:-2.1, +0:8.6, +10:3.9, +20:0.9, +30:2.0.
Minicurv-lanesearch: -30:-3.5, -20:6.1, -10:-1.4, +0:0.1, +10:-4.8, +20:-1.4, +30:-4.8.

### generated1 (slices=213, curv_pos=133, curv_neg=28, peaks=6)

| Candidate | bend | mean_absv | mean_inside_curved | centre_on_curved % | pinned % | dv_max |
|---|---|---|---|---|---|---|
| centre | 0.3 | 0.0 | 0.0 | 100.0 | 0.0 | 0.0 |
| current | 0.3 | 13.5 | 8.1 | 9.9 | 5.2 | 3.2 |
| minicurv-lanesearch | 0.3 | 22.1 | -16.0 | 3.7 | 84.5 | 6.0 |

Apex-relative (px): centre all 0.0 at -30,-20,-10,0,+10,+20,+30.
Current: -30:-3.8, -20:1.1, -10:5.6, +0:12.2, +10:4.9, +20:7.6, +30:8.2.
Minicurv-lanesearch: -30:-16.0, -20:-16.0, -10:-20.0, +0:-20.2, +10:-10.7, +20:-5.2, +30:-11.8.

### stadium (slices=194, curv_pos=104, curv_neg=0, peaks=5)

| Candidate | bend | mean_absv | mean_inside_curved | centre_on_curved % | pinned % | dv_max |
|---|---|---|---|---|---|---|
| centre | 0.0 | 0.0 | 0.0 | 100.0 | 0.0 | 0.0 |
| current | 0.0 | 14.9 | 22.0 | 0.0 | 33.0 | 2.0 |
| minicurv-lanesearch | 0.0 | 24.0 | -24.0 | 0.0 | 100.0 | 0.0 |

Apex-relative (px): centre all 0.0 at -30,-20,-10,0,+10,+20,+30.
Current: -30:5.9, -20:11.2, -10:18.9, +0:23.4, +10:18.7, +20:12.4, +30:8.0.
Minicurv-lanesearch: -24.0 at every offset -30,-20,-10,0,+10,+20,+30.

### roadcourse (slices=225, curv_pos=139, curv_neg=25, peaks=5)

| Candidate | bend | mean_absv | mean_inside_curved | centre_on_curved % | pinned % | dv_max |
|---|---|---|---|---|---|---|
| centre | 0.3 | 0.0 | 0.0 | 100.0 | 0.0 | 0.0 |
| current | 0.3 | 13.5 | 5.9 | 11.0 | 5.8 | 3.2 |
| minicurv-lanesearch | 0.3 | 19.7 | -14.3 | 12.8 | 68.9 | 15.0 |

Apex-relative (px): centre all 0.0 at -30,-20,-10,0,+10,+20,+30.
Current: -30:-0.6, -20:-5.3, -10:-0.4, +0:10.3, +10:-6.3, +20:-4.0, +30:-0.3.
Minicurv-lanesearch: -30:-1.2, -20:0.0, -10:-4.4, +0:-5.3, +10:-14.3, +20:2.5, +30:10.2.

## slip_baseline — Mugello slip-angle baseline

Method (harness as run): boots the real game, requests 3 extra cars
(`GameEvents.IncreaseCarAmount.emit(3)`), samples `|slip_angle|` every 0.1 s
for ~25 s of game time. Every run printed `SLIPBASE karts=2` at sampling
start and `n=991` samples in the final line. The 120 s watchdog added by the
parallel Session 1.2 was already present in `Tests/slip_baseline.gd` when
these runs executed (read and verified: watchdog only, sampling logic
unchanged); it did not trigger.

Three consecutive headless runs on the same tree did **not** give identical
tail numbers, so all three are recorded (measured variability, cause not
investigated in this session):

| Run | n | median (°) | p95 (°) | max (°) | % over 14° | % over 18° | % over 25° |
|---|---|---|---|---|---|---|---|
| 1 | 991 | 3.1 | 20.0 | 63.8 | 9.3 | 5.9 | 2.8 |
| 2 | 991 | 2.9 | 16.2 | 43.6 | 6.6 | 3.8 | 1.8 |
| 3 | 991 | 2.9 | 15.5 | 43.3 | 6.3 | 3.4 | 1.3 |

Range across the three runs: median 2.9–3.1°, p95 15.5–20.0°, max
43.3–63.8°, % over 14°: 6.3–9.3, % over 18°: 3.4–5.9, % over 25°: 1.3–2.8.
Verbatim final lines:

```
SLIPBASE n=991 median=3.1 p95=20.0 max=63.8 pct_over_14=9.3 pct_over_18=5.9 pct_over_25=2.8
SLIPBASE n=991 median=2.9 p95=16.2 max=43.6 pct_over_14=6.6 pct_over_18=3.8 pct_over_25=1.8
SLIPBASE n=991 median=2.9 p95=15.5 max=43.3 pct_over_14=6.3 pct_over_18=3.4 pct_over_25=1.3
```

Later feel comparisons should therefore compare against this range, not
against a single run's tail values.

## Session 2.4 — Record gate decision (2026-12-06, record-only)

Recorded 2026-12-06 after the Session 2.1 solver safeguard fix. This
session changed no production code: no constant was changed in
`Scripts/Track/RacingLineOptimizer.gd`, and no LAMBDADV/step-penalty term
was added. All numbers below are from the orchestrator's central runs
(`diag_racing_line`, `diag_minicurv`, plus the finite-difference/KKT and
fold diagnostics quoted in "Why the generated circuits fold" below); no
new Godot run was made for this record. Only numbers actually given from
those runs are recorded here; anything else is labelled as not measured.

### Gate table (design Section 7.2 gates)

| Gate | Result | Measured values |
|---|---|---|
| Bending: QP <= legacy (median) | FAIL | aggregate bending qp 3.6 vs legacy 3.3 (centre 3.9) |
| Lap: QP <= legacy (median) | FAIL | medians qp 8.54 s vs legacy 8.22 s (centre 8.54 s) |
| Lap: QP < centre everywhere | FAIL | QP equals centre on 9/10 seeds (centre fallback); only seed 2 is faster (6.36 s vs centre 7.91 s) |
| dv_max vs 4.7 px/slice | FAIL — Case B TRIGGERED | seed 2 qp dv_max=11.6 px, dv_over_4_5 count=15 (the only non-fallback circuit) |
| Solve time vs <200 ms median placeholder | FAIL | median 826 ms across seeds 0–9; Mugello 1333 ms |

### diag_racing_line — generated seeds 0–9 (post-safeguard)

Per-seed lap estimates are legacy / centre / qp, in seconds.

| seed | lap_est legacy / centre / qp (s) | qp ok | solve_ms |
|---|---|---|---|
| 0 | 8.4 / 8.67 / 8.67 | false (centre fallback) | 423 |
| 1 | 8.21 / 8.31 / 8.31 | false (centre fallback) | 887 |
| 2 | 7.41 / 7.91 / 6.36 | true | 1144 |
| 3 | 8.22 / 8.61 / 8.61 | false (centre fallback) | 891 |
| 4 | 7.54 / 7.82 / 7.82 | false (centre fallback) | 846 |
| 5 | 7.95 / 8.58 / 8.58 | false (centre fallback) | 766 |
| 6 | 9.78 / 10.22 / 10.22 | false (centre fallback) | 260 |
| 7 | 8.02 / 7.91 / 7.91 | false (centre fallback) | 343 |
| 8 | 9.21 / 9.82 / 9.82 | false (centre fallback) | 971 |
| 9 | 8.23 / 8.51 / 8.51 | false (centre fallback) | 806 |

- Medians: legacy 8.22 s, centre 8.54 s, qp 8.54 s.
- QP ok per seed: seed 2 only ok=true (1/10); seeds 0, 1, 3–9 ok=false
  (centre fallback, lap_qp == lap_centre, centre_on_curved_qp=100%).
- Aggregate bending (harness bend definition): qp 3.6, legacy 3.3,
  centre 3.9.
- dv_max: seed 2 qp dv_max=11.6 px, dv_over_4_5 count=15 (the ONLY
  non-fallback circuit); all other seeds dv_max_qp=0.0 (fallback).
  Legacy aggregate dv_max=3.5 px. This triggers plan Case B (any circuit
  > 4.7 px/slice).
- Solve times ms per seed: 423, 887, 1144, 891, 846, 766, 260, 343, 971,
  806 (median 826 ms). Mugello solve 1333 ms.

### diag_minicurv — shoot-out curves (post-safeguard)

| Curve | centre | current (legacy) | minicurv-lanesearch | qp |
|---|---|---|---|---|
| generated0 | bend 0.6, lap 8.67 | bend 0.6, lap 8.4 | bend 0.3, lap 8.23 | ok=false, objective 0.697712, max_curvature_error 0.021133, iterations 1545, solve_ms 418; qp bend 0.6, lap 8.67 (= centre fallback) |
| generated1 | bend 0.3, lap 8.31 | bend 0.3, lap 8.21 | bend 0.3, lap 8.46 | ok=false, objective 4.049336, error 0.363146, iterations 2977, solve_ms 841; qp = centre |
| stadium | lap 6.29 | lap 5.94 | lap 6.57 | ok=true, objective 0.041258, error 0.000008, iterations 1007, solve_ms 271; qp lap 6.18, qp dv_max 1.2, qp bend printed 0.0 (snapped, same as centre/legacy at this precision) |
| roadcourse | bend 0.3, lap 9.38 | bend 0.3, lap 9.16 | bend 0.3, lap 9.58, dv_max 15.0 | ok=false, objective 0.365527, error 0.003313, iterations 1072, solve_ms 319; qp = centre |

### Mugello — informational only (Open Question 5)

Mugello is comparison only per the user's Open Question 5 decision; a
deviation here does not revert anything. Numbers from the
qp_vs_authored line in this run:

- qp ok=true, objective 0.27184, max_curvature_error 0.003179,
  iterations 2893, solve_ms 1333.
- lap_est qp 13.13 vs authored 14.16 vs centre 14.88.
- bend qp 0.25 vs authored 0.37 (harness-snapped; this file earlier
  printed authored bend_line 0.3 from `_format_totals` rounding — the
  qp_vs_authored values 0.25/0.37 are the ones printed in this run).
- mean |alpha_opt − alpha_authored| 4.32 px, max 14.86 px.
- max |line curvature| qp 0.032595 vs authored 0.064358.

### Why the generated circuits fold (root-cause summary)

The solver itself was checked and found correct: the gradient matches
finite differences to ~1e-14 relative, the Gershgorin bound came out
1.33× the true lambda-max on generated0, and round-1 FISTA stopped by
step tolerance at 1545 iterations with gradient-mapping norm 3.8e-6.
The problem is the problem, not the solver: the correctly-solved
round-1 optimum folds on generated circuits — generated0 round-1 true
bending = 20.56 vs centre 0.6189 (33×).

In plain words: the generated centre line has sharp kinks that the
smoothed curvature hides. The worst raw centre turn on generated0 is
49.4 deg/slice (raw kappa 0.122, radius 8.2 px; min centre segment
6.9 px), but `slice.curvature` after ±4 smoothing peaks at only 0.0252
(radius 39.6 px), so inside-bend compression allows 17.8–19.9 px inward
offset at slices whose raw radius is 8–18 px. Example: generated0 slice
198, raw kappa 0.0563 (R=17.8 px), smoothed curvature 0.0168
(usable_hi=26 px), round-1 alpha=17.4 px inward passes through the
centre of curvature, true kappa there = 1.263 (78% of that round's
bending). The frozen-r linearised model keeps rewarding inward offset
through the 1/(R−a) singularity it cannot see. Mugello survives because
its corridor (usable <=15.8 px, widths 22) stays below its raw radius
(25.3 px at worst slice).

Safeguard behaviour (Session 2.1 fix): best-so-far alpha by true
bending across IQP rounds, plus a fold check MIN |q'|^2 before
linearising (LINEARISATION_FOLD_SPEED_SQ=0.05). Failures now degrade
gracefully to centre with sane objectives instead of exploded
coefficients. The public API, objective, corridor and constants are
unchanged by the safeguard (LAMBDACENTRE=1e-6,
IQP_CURVATURE_TOLERANCE=1e-4, LAMBDAPEX=0 remain the Session 2.1
starting values).

### Decisions recorded

- GO/NO-GO: NO-GO recommended (gates fail; Phase 3 does not start) - awaiting user confirmation at this checkpoint
- Case B dv: TRIGGERED (seed2 dv_max 11.6px/slice > 4.7) - no LAMBDADV added, no remedy applied, awaiting explicit user confirmation before any remedy per Open Question 4
- Constants: NOT fixed in this session - LAMBDACENTRE (1e-6) and IQP_CURVATURE_TOLERANCE (1e-4) stay at Session 2.1 starting values because generated-circuit shoot-out data does not exist (9/10 centre fallback); fixing them from Mugello/stadium alone would be unjustified
- Solve-time budget: <200ms placeholder NOT confirmed (826ms median measured); any budget revision is part of the user's redesign decision

### Future-design options — UNDECIDED, not implemented

These came out of the diagnostic as discussion points for the user.
None of them is decided, chosen, or implemented:

- Raw-curvature-radius-aware corridor cap: inward offset must stay
  below the raw local bend radius.
- kappa_bound constraints inside the QP (design Section 4.5, deferred —
  needs a bigger solver).
- Generator rejection/smoothing of raw centre kinks (worst raw turn
  49 deg/slice vs smoothed validation).
- Within-round acceptance of early FISTA iterates (measured
  observation: the generated0 FISTA path passed through
  bending-better-than-centre iterates around iteration 10, 0.518 vs
  centre 0.6189, before folding by iteration 100 — lap effect at those
  iterates unmeasured).

### What remains blocked

Session 2.4 is NOT complete pending user GO/NO-GO + Case B
confirmation. Phase 3 must not start.

### Session 2.4 — user decision (2026-12-06)

Recorded 2026-12-06 from the user's decision in chat. Viewing the
Mugello visual comparison (new `Tests/diag_qp_visual.gd`/.tscn diagnostic
harness; screenshot `Content/Temp/racing_line_qp_compare.png`), the user
said: "for a first pass the muggello line looks good compared to my hand
authored line" and "its not perfect but it looks like it just needs some
tuning. so definitely dont keep the old implementation. lets continue with
the build plan." The user also noted/corrected the evidence basis: the
Mugello track in the test is based on the hand-authored racing line, not a
generated centre line.

- User decision: GO — continue the build/execution plan (Phase 3 wire-in
  may start). The earlier "NO-GO recommended" in this file is superseded
  by this user decision. "Definitely don't keep the old implementation":
  in plan terms the legacy rubber-band/bump line is deleted in Session 4.1
  after the Session 3.6 visual confirmation; it is not kept as the
  shipping line.
- Correction to gate weighting (numbers unchanged): the generated-seed
  gates were based on the unfinished track generator (raw centre kinks up
  to 49deg/slice, raw kappa 0.122 / radius 8.2px on generated0, missed by
  smoothed-curvature validation), so those gates are
  inconclusive/contaminated as evidence about QP quality. The Mugello
  evidence is the primary positive evidence: a finished authored track
  where QP lap_est 13.13s beats authored 14.16s and centre 14.88s, bending
  0.25 vs authored 0.37, mean |alpha_opt-alpha_authored| 4.32px, max
  14.86px (user judgement after seeing the visual: "looks good for a first
  pass, not perfect, needs tuning").
- Mugello basis clarification (recorded plainly): the Mugello
  shoot-out/QP test used slices whose centre is derived from the
  hand-authored line (centre = authored point - normal*alpha_authored,
  edges rebuilt from the derived centre, per design Section 6). There is
  no independently generated Mugello centreline; the authored Path2D in
  `Scenes/track.tscn` is the only source. Session 3.2's planned Mugello
  restructure uses this same derived-centre basis, then ships the QP alpha
  (authored alpha kept only in `authored_racing_line_v`).
- Case B (dv): seed2 dv_max 11.6px/slice (and Mugello diagnostic dv
  ~7.8px) exceed the 4.7px guide-follow limit. The user's GO to continue
  the plan is recorded as proceeding without adding LAMBDADV in Session
  2.4 (user declined/deferred the remedy at this checkpoint); dv is judged
  again at the Session 3.6 in-game visual check and tuned in Session 4.2.
  No step-penalty term exists in the optimiser.
- Constants: LAMBDACENTRE=1e-6, IQP_CURVATURE_TOLERANCE=1e-4,
  LAMBDAPEX=0.0, EDGE_MARGIN=6.0 remain the Session 2.1/2.1-fix starting
  values for the Phase 3 wire-in first pass; tuning is Session 4.2
  (ridge/apex from harness + playtest data). Solve-time placeholder
  (<200ms median) remains unconfirmed (measured 826ms median seeds,
  1333ms Mugello, build-time only); revisit at 3.6/4.2.
- Status: Session 2.4 is complete with this recorded user GO
  (orchestrator ticks the checkbox); Phase 3 (3.1 onwards) may start.

## Session 3.6 — Wire-in verification, headless part (2026-12-06)

Recorded 2026-12-06 for execution-plan Session 3.6 (headless half only).
This session changed no code; it ran the three harnesses and recorded the
numbers below. The chosen QP line is now built into the game (Sessions
3.2–3.5), so `diag_racing_line` now measures the built QP line as its
`lap_est`/`bend_line` lines. Only numbers actually seen in the output of
these runs are recorded here.

How to reproduce (PowerShell, Godot is not on PATH; run sequentially, one
Godot process at a time):

```powershell
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_racing_line.tscn
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/slip_baseline.tscn
```

### smoke_test

- `SMOKE ALL DONE` reached: yes.
- Generator: `SMOKE generator valid=5/5 worst_curv=0.024
  worst_racing_v=26.0` — valid 5/5.
- Corridor: `worst_racing_v=26.0` and `mugello_max_v=16.0`, i.e. within the
  ~±26 px corridor (same values as the orchestrator's pre-3.6 run:
  26.0 / 16.0).
- Boot/cart lines seen: `SMOKE boot slices=338 lap=3379 karts=1
  mugello_max_v=16.0`, `SMOKE kart_moved_3s=391 state=1`.
- SCRIPT ERROR lines: none in the smoke output. The usual quit warnings
  after `SMOKE ALL DONE` ("3 ObjectDB instances were leaked at exit",
  "2 resources still in use at exit") appeared as before; all numbers were
  printed before them.

### diag_racing_line — after-numbers (built QP line)

Built `lap_est` matches the Session 2.4 QP record per seed, as expected
now that the QP line is built in: seed 2 = 6.36 s, all other seeds equal
their centre-line values (QP centre fallback, `ok=false`). `bend_qp` in the
harness `DIAG qp` line is recorded below as the built bend per seed (the
built line is the QP/fallback line; the aggregate built `bend_line` below
equals the aggregate `bend_qp`, confirming this).

| seed | slices | built lap_est (s) | centre lap_est (s) | built bend (bend_qp) | dv_max (dv_max_qp, px) | qp ok |
|---|---|---|---|---|---|---|
| 0 | 201 | 8.67 | 8.67 | 0.49 | 0.0 | false (centre fallback) |
| 1 | 213 | 8.31 | 8.31 | 0.27 | 0.0 | false (centre fallback) |
| 2 | 204 | 6.36 | 7.91 | 0.06 | 11.6 | true |
| 3 | 211 | 8.61 | 8.61 | 0.34 | 0.0 | false (centre fallback) |
| 4 | 202 | 7.82 | 7.82 | 0.21 | 0.0 | false (centre fallback) |
| 5 | 218 | 8.58 | 8.58 | 0.27 | 0.0 | false (centre fallback) |
| 6 | 233 | 10.22 | 10.22 | 0.69 | 0.0 | false (centre fallback) |
| 7 | 191 | 7.91 | 7.91 | 0.39 | 0.0 | false (centre fallback) |
| 8 | 229 | 9.82 | 9.82 | 0.67 | 0.0 | false (centre fallback) |
| 9 | 212 | 8.51 | 8.51 | 0.3 | 0.0 | false (centre fallback) |

Generated medians line (verbatim):

```
DIAG generated lap_est_median=8.54 lap_est_centre_median=8.54 lap_est_qp_median=8.54 n=10
```

Generated aggregate (built line, totals as printed): slices=2114,
curved=1750, centre_on_curved=93.0%, mean_inside_on_curved=0.7px,
dv_mean=0.2px, dv_max=11.6px, dv_over_4_5=15, turn_line_mean_deg=4.6,
turn_centre_mean_deg=4.8, bend_line=3.6, bend_centre=3.9, apex_peaks=72.
Verbatim comparison line:

```
DIAG generated_qp_vs_legacy_vs_centre bend_qp=3.6 bend_line=3.6 bend_centre=3.9 centre_on_curved_qp_pct=93.0 centre_on_curved_legacy_pct=93.0 pinned_qp_pct=0.3 pinned_legacy_pct=0.3 dv_max_qp=11.6 dv_max_legacy=11.6 dv_over_4_5_qp=15 dv_over_4_5_legacy=15
```

Mugello (built QP line, from the harness `DIAG mugello(authored)` totals
line — post wire-in this line measures the built QP line, not the old
authored line):

```
DIAG mugello(authored) lap_est=13.13 lap_est_centre=14.88
DIAG mugello(qp) ok=true solve_ms=1212 objective=0.27184 max_curvature_error=0.003179 iterations=2893
DIAG mugello(qp_vs_authored) lap_est_qp=13.13 lap_est_authored=13.13 bend_qp=0.25 bend_authored=0.25 mean_abs_alpha_diff_px=0.0 max_abs_alpha_diff_px=0.0 max_abs_curvature_qp=0.032595 max_abs_curvature_authored=0.032595
```

- Mugello built lap_est 13.13 s (matches the Session 2.4 QP value);
  centre 14.88 s. Totals line: slices=338, curved=258,
  centre_on_curved=14.0%, mean_inside_on_curved=5.6px, dv_mean=1.6px,
  dv_max=7.8px, dv_over_4_5=12, turn_line_mean_deg=3.4,
  turn_centre_mean_deg=4.6, bend_line=0.3, bend_centre=0.6, apex_peaks=12.
- Artefact, recorded plainly: `qp_vs_authored` reads a 0.0 diff
  (lap 13.13 vs 13.13, bend 0.25 vs 0.25, mean/max |alpha diff| 0.0 px)
  because that harness line snapshots `racing_line_v`, which is now the
  built QP line itself. It is not a comparison against the old authored
  line any more. The Session 2.4 authored comparison (authored lap
  14.16 s, mean |alpha diff| 4.32 px) remains in the 2.4 section above.
- `DIAG ALL DONE` reached: yes. No SCRIPT ERROR lines in the diag output;
  the usual quit warnings after ALL DONE appeared as before.

### slip_baseline — first slip run with the new speed profile

Session 3.3 (target speeds from line curvature) only went live at the end
of Phase 3 Batch C, so this slip run is the first with the new speed
profile in the real game.

Session 1.1 baseline ranges for comparison: median 2.9–3.1°, p95
15.5–20.0°, max 43.3–63.8°, % over 14°: 6.3–9.3, % over 18°: 3.4–5.9,
% over 25°: 1.3–2.8. Run 1's median fell outside its range, so slip was
run one more time per the Session 3.6 instructions; both runs are recorded.

| Run | n | median (°) | p95 (°) | max (°) | % over 14° | % over 18° | % over 25° |
|---|---|---|---|---|---|---|---|
| 1 | 991 | 3.5 | 18.9 | 59.8 | 7.8 | 5.4 | 2.4 |
| 2 | 991 | 3.5 | 22.5 | 153.0 | 11.0 | 8.6 | 4.1 |

Verbatim final lines:

```
SLIPBASE n=991 median=3.5 p95=18.9 max=59.8 pct_over_14=7.8 pct_over_18=5.4 pct_over_25=2.4
SLIPBASE n=991 median=3.5 p95=22.5 max=153.0 pct_over_14=11.0 pct_over_18=8.6 pct_over_25=4.1
```

Comparison to the 1.1 ranges, plainly: the median (3.5° in both runs) sits
above the old 2.9–3.1° range in both runs — a consistent, modest worsening
of the median. The p95 was inside the old range in run 1 (18.9°) and above
it in run 2 (22.5°); run 2's tail values (max 153.0°, % over 14/18/25° =
11.0/8.6/4.1) are all above their old ranges, while run 1's are all inside.
So: median materially worsens vs the 1.1 range in both runs; p95/tail
worsen in run 2 only. No cause is claimed here (run-to-run variability was
already large in Session 1.1); any explanation would be a hypothesis and is
not measured in this session. `SLIPBASE ALL DONE` reached in both runs; no
SCRIPT ERROR lines.

### Expected side effect (noted, not measured here)

Apex target speeds now come from the built line's curvature (Session 3.3),
which can raise pace and therefore income-per-minute. Any economy
rebalance for that is out of scope for Session 3.6.

### Visual check — still pending

This section is the headless half of Session 3.6 only. The visual check
still needs the user in the editor (F1 on Mugello + a generated circuit,
F3 x10, watch a lap) and Session 3.6 is NOT complete until the user
confirms it. No visual result is claimed in this section.

### Session 3.6 addendum — guide lateral phase-shift fix (2026-12-06)

Recorded 2026-12-06 after the Session 3.6 headless record above. User
visual check finding (Session 3.6): on a generated track with F1 on, the
racing line apexes correctly but the car follows the magenta centre line
almost perfectly (user screenshot reviewed). Diagnosis used
`Tests/diag_follow.gd` (guide/body tracking diagnostic, kept in `Tests/`).

Before the fix: guide lateral offset vs the line at its own position had
gain 0.26 (Mugello) / 0.36 (generated seed 2); vs the lookahead line
1.00 / 0.99; kart body vs line at body position 0.71 / 0.41. Cause: the
CRUISE/REJOIN lateral target sampled the lookahead slice (35–85 px ahead
of the guide), phase-shifting the target past narrow QP apex peaks; body
anticipation already comes from the leash gap.

Fix (`Scripts/Track/RaceSimulator.gd` only; racing line/optimiser
untouched): the lateral target for CRUISE/REJOIN_LINE and the PIT_EXIT
merge now uses the slice at the guide's own distance (`risk_slice` from
`get_slice_at_distance(kart.distance_along_track)`); leader-defense clamp
bounds likewise; the two REJOIN completion checks (in
`_update_overtaking` and `_reset_pass_to_line`) now compare against the
current slice instead of the lookahead slice. `_lookahead_slice`,
`LOOKAHEAD_*` constants, `_desired_speed` braking lookahead, and
`LATERAL_SPEED` are unchanged. The FOLLOW branch is untouched.

| Circuit | Before fix: guide gain (own position) / body gain | Fix-session run: guide gain (`gain_lat_vs_alpha`) / body gain / mean_lat_err | Orchestrator central re-run: guide gain / body gain / mean_lat_err |
|---|---|---|---|
| Mugello | 0.26 / 0.71 | 0.99 / 1.14 / 0.5 px (from 0.26 / 0.71) | 0.93 / 1.11 / 1.2 px |
| Generated seed 2 | 0.36 / 0.41 | 0.97 / 0.98 / 0.9 px (from 0.36 / 0.41) | 0.83 / 1.19 / 1.8 px |

Orchestrator central re-run was scan clean, smoke `SMOKE ALL DONE`
valid=5/5, and `diag_follow` as tabled above. The seed 2 central run
included SPIN_RECOVERY samples / run-to-run variance; body gain > 1 =
mild overshoot. Direction confirmed on both runs: the guide now tracks
the line at its own position.

Slip (run once, fix session): median=3.3 p95=18.2 max=43.4
pct_over_14=8.0 pct_over_18=5.1 pct_over_25=2.1 — vs post-wire-in 3.5
and the Session 1.1 ranges (median 2.9–3.1, p95 15.5–20.0, max
43.3–63.8). Smoke (fix session): `SMOKE ALL DONE` valid=5/5.

Files changed for this fix: `Scripts/Track/RaceSimulator.gd` only, plus
this record; `Tests/diag_follow.gd`/.tscn are kept as the measurement
harness. Honest note: the first `diag_follow` run printed gain 0.0 due
to a `snappedf` step mistake in the harness, corrected and re-run.

Status: Sessions 3.5/3.6 remain [~] pending the user's in-game re-check
of the feel on generated + Mugello after this fix; no visual result is
claimed by this record.

### Session 3.6 addendum 2 — lateral lookahead factor tuning (2026-12-06)

Recorded 2026-12-06 after the follower fix recorded in the previous
addendum (lateral target = current slice, factor 0.0). The user reported
that cars sometimes spin out in corners since the lookahead shortening,
even with events off. An F5 toggle was added meanwhile: events off = no
mistake rolls, no overtaking brain, no bump impulses/grip loss/chain
spins, positional separation only; default on.

A separate lateral-lookahead factor was introduced in
`Scripts/Track/RaceSimulator.gd` (`LATERAL_LOOKAHEAD_TIME_FACTOR/MIN/MAX`,
helper `_lateral_target_slice`; braking/desired-speed lookahead via
`_lookahead_slice` unchanged; FOLLOW branch untouched) and tested at
factors 0.35 and 0.18 with `Tests/diag_follow.gd` (events on, gains
approximate run-to-run) and `Tests/diag_spin.gd` (events off,
near-deterministic). Factor 0.0 baselines are from the previous
addendum/diagnostic runs.

Measured definitions: `gain_lat` = guide vs line at own slice;
`gain_body` = body vs line at body slice; spin = `diag_spin` events-off
22 s/circuit, `cum_abs_heading_rot_deg` / `max_abs_slip_deg` / high-slip
samples >60 deg.

| Factor | Circuit | gain_lat | gain_body | cum_abs_heading_rot_deg | max_abs_slip_deg | high-slip samples (>60°) |
|---|---|---|---|---|---|---|
| 0.0 | Mugello | 0.93 | 1.11 | 1448 | 41.1 | 0 |
| 0.0 | seed2 | 0.83 | 1.19 | 2603 | 62.2 | 7 |
| 0.35 (35.0/85.0px) | Mugello | 0.37 | 0.76 | 1773 | 39.0 | 0 |
| 0.35 (35.0/85.0px) | seed2 | 0.25 | 0.33 | 2085 | 26.0 | 0 |
| 0.18 (18.0/43.7px) | Mugello | 0.77 | 0.92 | 1469 | 38.5 | 0 |
| 0.18 (18.0/43.7px) | seed2 | 0.80 | 0.76 | 1973 | 53.1 | 0 |

Choice rule recorded: fewest high-slip samples first (0.35 and 0.18 tie
at 0; 0.0 had 7), then body gain closest to 1.0 (0.18 avg |gain-1| 0.16
vs 0.35's 0.455) -> 0.18 chosen and left in place. Caveat recorded:
seed2 max slip higher at 0.18 (53.1deg) than 0.35 (26.0deg), still below
the 60deg threshold; cum rotation lower at 0.18 on both.

Slip at 0.18 (two runs, events on): run1 median 3.8 p95 25.3 max 162.8
%14/18/25 = 12.7/9.2/5.2; run2 median 3.2 p95 20.1 max 138.0 % =
8.9/6.2/2.7. Baselines: median 2.9-3.1, p95 15.5-20.0, max 43.3-63.8.
Record plainly: run2 median/p95 at/inside baseline ranges; max in both
runs far above range, consistent with a randomly rolled scripted
spinout (not instrumented/confirmed — ambiguous, luck-dependent
single-run max). Neither run indicates a CRUISE pirouette at 0.18.

Smoke at 0.18: `SMOKE ALL DONE` (verified centrally by orchestrator too,
scan clean).

Files: `Scripts/Track/RaceSimulator.gd` only (factor constants +
`_lateral_target_slice` + target/REJOIN slice changes);
`Tests/diag_follow`/`diag_spin` kept as harnesses.

Status: Sessions 3.5/3.6 remain [~] pending user's in-game feel re-check
at factor 0.18 (generated + Mugello, events on and/or off); no visual
result claimed. Mugello edge-line/texture misalignment is a separate
known issue queued after follower confirmation (not part of this
record's measurements).

## Three-path cruise (current, pre-fix)

Recorded 2026-12-17 for execution-plan Session 1.1
(`Design/ExecutionPlans/ThreePathCruiseLookAndPassingExecutionPlan.md`).
No gameplay code was changed in this session: only the two harnesses and
this file. Both harnesses disable events by calling the game's own F5
toggle (`Track._unhandled_input` with `KEY_F5` -> `RaceSimulator.set_events_enabled(false)`);
no new flag was added.

How to reproduce (PowerShell, Godot is not on PATH; one process at a time):

```powershell
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_follow.tscn
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/pass_pay_playtest.tscn
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn
```

Both harness runs printed `Events:  off` (from Track.gd's F5 handler) and
their own `events_enabled=false` line. `diag_follow` printed
`FOLLOW ALL DONE` (run twice), `pass_pay_playtest` printed `PASSPAY ALL DONE`,
`smoke_test` printed `SMOKE ALL DONE`. No watchdog fired and no SCRIPT ERROR
lines appeared; the usual quit warnings ("3 ObjectDB instances were leaked at
exit", "2 resources still in use at exit") came after the ALL DONE lines, as
in earlier sessions.

### Harness-only changes in this session

- `Tests/diag_follow.gd`:
  - Dismisses the main menu the way the Play button does
    (`MainMenu.StartGame()`) before sampling. `MainMenu` (added 2026-12-16)
    boots with the scene tree paused, so before this fix the harness measured
    a paused tree (`guide_speed=0`, all gains 0.0 for the whole run) - this
    was seen on the first run of this session and fixed in the harness only.
  - Turns events off through F5 right after boot (`FOLLOW events_enabled=false`).
  - Adds the per-kart lap trace: one `FOLLOWLAP` line per kart at each window
    start (tagged `start`) and one each time that kart's `laps_completed`
    increases (tagged `lap`). Each line prints `guide_distance`
    (`distance_along_track`), `guide_v` (`lateral_offset`), the resolved
    `cruise_lane`, `_cruise_target_v` at the lateral-target slice, `target_v`,
    `ahead_gap` to the nearest kart ahead (`_nearest_leader_ahead` +
    `_distance_gap_ahead`; `-1` and `leader=-1` when there is none), `state`
    and `guide_speed`.
- `Tests/pass_pay_playtest.gd`: turns events off through F5 right after boot
  and prints `PASSPAY events_enabled=false`. Nothing else changed.

### What F5 (events off) covers - read from `Scripts/Track/RaceSimulator.gd`

F5 calls `RaceSimulator.set_events_enabled(false)`, which clears mistake,
spin, defense and pass bookkeeping and drops every kart back to CRUISE
except PIT_EXIT karts. While off:

| Item | Covered by F5? | Evidence in `Scripts/Track/RaceSimulator.gd` |
|---|---|---|
| late-braking | Yes for the mistake rolls that produce it; brake physics itself is untouched | The corner-ENTRY mistake roll (which picks `DEEP_ENTRY` / `LOCKED_BRAKES`) is gated on `events_enabled` (line 427). The `LOCKED_BRAKES` 0.4 turn/grip cut (lines 1035-1037) only applies while such a mistake is active, and none can start. There is no separate late-braking mechanic; `_step_body` braking (line 1104) is not gated. |
| off-track slowdown | No | `RUNOFF_SPEED_FACTOR` (lines 1466-1467) and `RUNOFF_GRIP_FACTOR` (lines 1112-1114) are not gated on `events_enabled`. With events off a kart is unlikely to end up in runoff (no running-wide/spin mistakes can roll), but if it does, the slowdown still applies. |
| corner overspeed risk | Yes | Both overspeed rolls gate on `events_enabled`: the corner-ENTRY roll (line 427) and the hold-to-boost roll (line 441). |
| forced REJOIN | Yes | `_update_overtaking` returns immediately when events are off (lines 543-544). `REJOIN_LINE` is only entered from the overtaking brain (`PASS_COMMIT` leader lost / completed at lines 692 and 714, and `_reset_pass_to_line` at lines 765-766), so it never happens with events off. |

Also disabled by the same flag: the whole overtaking brain (no FOLLOW,
PASS_SETUP or PASS_COMMIT; `OvertakeCompleted` is only emitted from the brain
at line 711, so no pass completes and pass pay never fires), and bump
impulses, bump grip loss and chain spins (line 1186). Still active with
events off: the positional bump separation itself (lines 1183-1185), the
runoff factors above, and all cruise-lane / road-following logic.

### F5 coverage - consequence for pass counts

`pass_pay_playtest` printed `passes=0` in both windows. That is expected with
events off: `OvertakeCompleted` (and therefore pass pay) is only emitted by
the overtaking brain, which F5 turns off. So the events-off windows measure
base per-lap income only and cannot give a pass-count baseline. Recorded
plainly as a gap: the plan asks for "pass counts window A/C"; the harness
prints its two windows as `phase=OFF` and `phase=ON` and both are recorded
below (no other A/C definition exists in the repo), but any pass-count
comparison (Session 3.1) needs events ON. The earlier events-on numbers in
`Baselines/PassPayBaselines.md` (0-3 passes per 4-sim-minute window) remain
the only pass-count figures for now.

### diag_follow - events off, two runs

Two consecutive headless runs on the same unchanged code, to show run-to-run
variability (driver traits are rolled per run). Each window is 18 s of game
time, 360 samples at 0.05 s. `events_enabled=false` in both runs; the same
two circuits as before (Mugello, then generated seed 2 = 4242 + 2*104729).
State 1 is CRUISE (`GameEnums.GuideState`).

| Run | Circuit | n | mean_abs_alpha | gain_lat_vs_alpha | gain_lat_vs_look | gain_body_vs_bodyalpha | mean_abs_lat | mean_abs_body | mean_abs_target | mean_abs_look | mean_lat_err | mean_body_err_vs_bodyalpha | mean_target_err | states |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Mugello | 360 | 8.0 | 0.86 | 0.86 | 0.59 | 7.5 | 7.6 | 8.0 | 8.0 | 1.1 | 5.5 | 0.4 | {1: 360} |
| 2 | Mugello | 360 | 8.0 | 0.85 | 0.85 | 0.59 | 7.5 | 7.7 | 8.0 | 8.0 | 1.2 | 5.4 | 0.4 | {1: 360} |
| 1 | generated seed 2 | 360 | 18.2 | 0.72 | 0.72 | 0.41 | 15.7 | 14.9 | 18.2 | 18.2 | 5.1 | 11.6 | 0.4 | {1: 360} |
| 2 | generated seed 2 | 360 | 18.2 | 0.69 | 0.69 | 0.41 | 15.7 | 15.2 | 18.2 | 18.2 | 5.6 | 12.4 | 1.2 | {1: 360} |

Verbatim aggregate lines:

```
FOLLOW mugello n=360 mean_abs_alpha=8.0 gain_lat_vs_alpha=0.86 gain_lat_vs_look=0.86 gain_body_vs_bodyalpha=0.59 mean_abs_lat=7.5 mean_abs_body=7.6 mean_abs_target=8.0 mean_abs_look=8.0 mean_lat_err=1.1 mean_body_err_vs_bodyalpha=5.5 mean_target_err=0.4 states={ 1: 360 }
FOLLOW generated-seed2 n=360 mean_abs_alpha=18.2 gain_lat_vs_alpha=0.72 gain_lat_vs_look=0.72 gain_body_vs_bodyalpha=0.41 mean_abs_lat=15.7 mean_abs_body=14.9 mean_abs_target=18.2 mean_abs_look=18.2 mean_lat_err=5.1 mean_body_err_vs_bodyalpha=11.6 mean_target_err=0.4 states={ 1: 360 }
FOLLOW mugello n=360 mean_abs_alpha=8.0 gain_lat_vs_alpha=0.85 gain_lat_vs_look=0.85 gain_body_vs_bodyalpha=0.59 mean_abs_lat=7.5 mean_abs_body=7.7 mean_abs_target=8.0 mean_abs_look=8.0 mean_lat_err=1.2 mean_body_err_vs_bodyalpha=5.4 mean_target_err=0.4 states={ 1: 360 }
FOLLOW generated-seed2 n=360 mean_abs_alpha=18.2 gain_lat_vs_alpha=0.69 gain_lat_vs_look=0.69 gain_body_vs_bodyalpha=0.41 mean_abs_lat=15.7 mean_abs_body=15.2 mean_abs_target=18.2 mean_abs_look=18.2 mean_lat_err=5.6 mean_body_err_vs_bodyalpha=12.4 mean_target_err=1.2 states={ 1: 360 }
```

Run-to-run note: means are stable to ~0.1 px; gains move by 0.01-0.03
(Mugello) and rise to a 0.03 gain / 0.5 px `mean_lat_err` spread on
generated seed 2. Treat the two-run range as the baseline, not a single run.

Mugello window headers (both runs): `spacing=9.9996 lap=3449.9 slices=345
karts=1`; generated seed 2: `spacing=10.0147 lap=2043.0 slices=204 karts=1`.
No lap completed inside the Mugello window in either run (the kart covered
~2050 px of the 3449.9 px lap), so only the `start` FOLLOWLAP line exists
for Mugello; generated seed 2 completed one lap in run 1 only.

FOLLOWLAP lines (run 1):

```
FOLLOWLAP mugello start kart=0 lap=0 state=1 guide_distance=14 guide_v=8.0 lane=2 cruise_target_v=8.0 target_v=8.0 ahead_gap=-1.0 leader=-1 guide_speed=55
FOLLOWLAP generated-seed2 start kart=0 lap=0 state=1 guide_distance=63 guide_v=18.2 lane=2 cruise_target_v=18.2 target_v=18.2 ahead_gap=-1.0 leader=-1 guide_speed=149
FOLLOWLAP generated-seed2 lap kart=0 lap=1 state=1 guide_distance=3 guide_v=18.2 lane=2 cruise_target_v=18.2 target_v=18.2 ahead_gap=-1.0 leader=-1 guide_speed=125
```

FOLLOWLAP lines (run 2):

```
FOLLOWLAP mugello start kart=0 lap=0 state=1 guide_distance=14 guide_v=8.0 lane=2 cruise_target_v=8.0 target_v=8.0 ahead_gap=-1.0 leader=-1 guide_speed=55
FOLLOWLAP generated-seed2 start kart=0 lap=0 state=1 guide_distance=61 guide_v=18.2 lane=2 cruise_target_v=18.2 target_v=18.2 ahead_gap=-1.0 leader=-1 guide_speed=147
```

Honest note on the trace: the diag_follow field is 1 kart on both circuits,
so every `ahead_gap=-1.0 leader=-1` means "no kart ahead" and no follower
or passing-chain line exists yet. Real gap numbers need more than one kart
on track (not changed in this session). What the trace does show here: the
resolved lane at the window starts is 2, `guide_v` and `target_v` sit on
that lane's path value (8.0 px on Mugello, 18.2 px on generated seed 2), and
`cruise_target_v` matches it.

### pass_pay_playtest - events off, one run

```
PASSPAY configData_present=true
PASSPAY events_enabled=false
PASSPAY start time_scale=4.0
PASSPAY phase=OFF sim_seconds=240.0 passes=0 paid=0 money_delta=30 income_per_min=7.5
PASSPAY phase=ON sim_seconds=240.0 passes=0 paid=0 money_delta=31 income_per_min=7.75 paid_per_min=0.0 popup_rate_per_sec=0.0 popup_rate_per_sec_at_1x=0.0 base=31 bonus=0
PASSPAY antifarm max_paid_per_kart_per_lap_observed=0
PASSPAY ALL DONE
```

| Window | sim_seconds | passes | paid | money_delta | income_per_min |
|---|---|---|---|---|---|
| OFF (pass pay off) | 240.0 | 0 | 0 | 30 | 7.5 |
| ON (pass pay on) | 240.0 | 0 | 0 | 31 | 7.75 |

Both windows are base per-lap income only (`base=31 bonus=0` in the ON
window) because no pass completes with events off (see the coverage table
above). The money_delta difference 30 vs 31 is run-to-run noise, not pass
pay: paid=0 in both and bonus=0.

### smoke_test - generator path_violations

```
SMOKE generator valid=5/5 worst_curv=0.024 worst_path_v=18.2 path_violations=0
```

- **path_violations=0**, valid=5/5, worst_curv=0.024, worst_path_v=18.2.
- Mugello boot: `SMOKE boot slices=345 lap=3449 karts=1 mugello_max_path_v=8.0`;
  `SMOKE mugello_paths_beyond_paint=0 visual_half=18.0`.
- `SMOKE ALL DONE`, no SCRIPT ERROR lines, no watchdog.

### Q3 gate note and open items from this session

- Q3 stays as resolved: keep the strict `ahead_gap > 3 x kart width` gate as
  the default. This session's gap trace has one kart only (`ahead_gap=-1`
  in every FOLLOWLAP line), so it contains no stalled-pass data; the gate
  decision is left for Session 3.1, which must measure with events ON to see
  passes at all.
- Open item: pass counts under events off are 0/0 by construction; an
  events-on pass-count measurement is still needed for Session 3.1's
  before/after comparison.
- Open item: the follower/passing FOLLOWLAP trace carries no real gap data
  until diag_follow runs with more than one kart on track.
- The diag_follow guide gain here (Mugello 0.86-0.85, seed 2 0.72-0.69)
  and body gain (0.59, 0.41) are lower than the Session 3.6 addendum-1
  central re-run numbers (guide 0.93 / 0.83, body 1.11 / 1.19, events on).
  No cause is claimed - recorded as measured, with events off, for
  Session 4.1 to compare against.

## Final (post-pass) — Session 5.1 (2026-12-18)

Recorded 2026-12-18 for execution-plan Session 5.1 (visual gate + baselines + TODO).
No gameplay code was changed in this session. The four harnesses were re-run
headless (one Godot process at a time) and all printed their `ALL DONE` lines;
the headless editor scan was clean (only the usual 3 leaked ObjectDB / 2
resources-at-exit warnings after the scan). Watchdog timers did not fire.

How to reproduce (PowerShell, Godot is not on PATH; one process at a time):

```powershell
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_follow.tscn
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_spin.tscn
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/pass_pay_playtest.tscn
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn
```

### Harness results

- `diag_follow`: `FOLLOW ALL DONE` (Mugello then generated seed 2, 18 s each,
  events off via F5). Mugello: `gain_lat_vs_alpha=0.84`,
  `mean_lat_err=1.3`, `gain_body_vs_bodyalpha=0.3`. Generated seed 2:
  `gain_lat_vs_alpha=0.72`, `mean_lat_err=5.1`,
  `gain_body_vs_bodyalpha=0.28`. States `{1: 360}` on both circuits.
- `diag_spin`: `SPIN ALL DONE` (Mugello then generated seed 2, 22 s each,
  events off). Both circuits: `cum_abs_heading_rot_deg=0`,
  `max_abs_slip_deg=0.0`, `high_slip_samples=0`, states `{1: 440}`.
  Note: this harness does not dismiss the main menu, so the tree stays paused
  and the sampled kart does not move; the zero-rotation result reflects that
  paused state rather than a moving-car measurement. Reported as measured.
- `pass_pay_playtest`: `PASSPAY ALL DONE` (events off via F5, 240 s per
  window). `phase=OFF`: passes=0 paid=0 money_delta=30 income_per_min=7.5.
  `phase=ON`: passes=0 paid=0 money_delta=30 income_per_min=7.5
  paid_per_min=0.0 popup_rate_per_sec=0.0 base=30 bonus=0.
  Pass counts are 0/0 by construction with events off (`OvertakeCompleted` is
  only emitted by the overtaking brain, which F5 disables); see the
  "Three-path cruise (current, pre-fix)" section for the coverage table.
- `smoke_test`: `SMOKE ALL DONE`. Generator `valid=5/5 worst_curv=0.024
  worst_path_v=18.2 path_violations=0`. Mugello boot
  `slices=345 lap=3449 karts=1 mugello_max_path_v=8.3`;
  `mugello_paths_beyond_paint=0`. No SCRIPT ERROR lines.

### Recorded constants (from `Scripts/Track/RaceSimulator.gd`)

| Constant | Value |
|---|---|
| `LATERAL_SPEED` | 200.0 |
| `LANE_WIDTH_FACTOR` | 1.0 |
| `LANE_MIN_SEPARATION_FACTOR` | 0.6 |
| `FOLLOW_CAP_MIN_GAP` | 4.0 |
| `FOLLOW_CAP_RATE` | 0.6 |
| `PASS_COMMIT_PACE_MULTIPLIER` | 1.12 |

### Summary numbers requested by Session 5.1

| Item | Value |
|---|---|
| Guide gain (Mugello / generated seed 2) | 0.84 / 0.72 |
| `mean_lat_err` (Mugello / generated seed 2) | 1.3 px / 5.1 px |
| Body gain (Mugello / generated seed 2) | 0.3 / 0.28 |
| Pass counts (OFF window / ON window) | 0 / 0 |
| Smoke `path_violations` | 0 |
| `LATERAL_SPEED` | 200.0 |

### Visual gate

The interactive visual checklist (Mugello + one F3 procedural circuit, F1 on,
events off) is a user step and is not claimed here; Session 5.1 remains `[~]`
until the user confirms it. No gameplay code changed in this session.

