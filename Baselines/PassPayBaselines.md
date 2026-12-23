# Pass-Pay Baselines (Stage 2, first measurement)

Recorded 2026-12-17 for execution-plan Session 3.1
(`Design/ExecutionPlans/CoreLoopStage2ExecutionPlan.md`). This session changed no
production code and no tuning values; it ran the existing harness once and records
the printed numbers. The only file written is this one.

Starting tuning values (unchanged by this session):

| Setting | Value | Where |
|---|---|---|
| `pass_bonus_amount` | 2 | `Resources/ConfigData.gd`, `Resources/ConfigData.tres` |
| `max_paid_passes_per_kart_per_lap` | 1 | `Resources/ConfigData.gd`, `Resources/ConfigData.tres` |
| `pass_pay_enabled` | runtime toggle (off for phase OFF, on for phase ON) | `Scripts/Economy.gd` export, not a tuning value |

How to reproduce (PowerShell, Godot is not on PATH):

```powershell
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/pass_pay_playtest.tscn
```

The harness prints `PASSPAY ...` lines and ends with `PASSPAY ALL DONE` (watchdog
320 s). The run recorded here reached `PASSPAY ALL DONE`.

## Setup

- **Field:** mixed field of 2 Rentals + 1 Sport. The harness emits
  `GameEvents.IncreaseCarAmountForClass(2, &"RentalKart")` and then
  `GameEvents.IncreaseCarAmountForClass(1, &"SportKart")` on top of the starting
  kart, with short waits between spawns so the field settles.
- **Sim speed:** 4× (`simulator.time_scale = 4.0`, confirmed by the run:
  `PASSPAY start time_scale=4.0`).
- **Windows:** two 60-real-second windows at 4× = 240 sim seconds = 4 sim minutes
  per phase. Phase OFF (`pass_pay_enabled = false`) first, then phase ON
  (`pass_pay_enabled = true`). Same field, same track, back-to-back.
- **Events:** on (default). Mistakes, overtaking brain and bump impulses active.
- **Config wiring:** `PASSPAY configData_present=true` — the Economy node loads its
  `ConfigData` sub-resource, so the tuning values above are the ones in effect.
- **Track:** the current ellipse-based generated circuit (measuring stand-in — see
  the transfer caveat at the end).

## OFF vs ON

| Phase | sim_seconds | passes | paid | money_delta | income_per_min |
|---|---|---|---|---|---|
| OFF (`pass_pay_enabled = false`) | 240.0 | 0 | 0 | 29 | 7.25 |
| ON (`pass_pay_enabled = true`) | 240.0 | 3 | 3 | 34 | 8.5 |

Verbatim harness lines:

```
PASSPAY phase=OFF sim_seconds=240.0 passes=0 paid=0 money_delta=29 income_per_min=7.25
PASSPAY phase=ON sim_seconds=240.0 passes=3 paid=3 money_delta=34 income_per_min=8.5 paid_per_min=0.75 popup_rate_per_sec=0.05 popup_rate_per_sec_at_1x=0.01 base=28 bonus=6
```

Derived per-minute rates (4 sim minutes per window):

- OFF: 0 passes/min, 0 paid/min, 7.25 income/min.
- ON: 0.75 passes/min, 0.75 paid/min (every completed pass paid, 3 of 3),
  8.5 income/min.
- Pass pay therefore added 1.25 income/min on top of the OFF baseline
  (8.5 − 7.25).

## Income split in the ON phase

| Component | Money (4 sim min) | Share of ON income |
|---|---|---|
| Base (per-lap income) | 28 | 82.4% |
| Pass bonus | 6 | ~17.6% |
| Total | 34 | 100% |

The bonus share is 6 / 34 = 17.6%, computed from the harness's own `base=28` /
`bonus=6` split (base = money_delta − paid bonus money). That sits inside the
design's ~10–25% band.

## Anti-farm observation

```
PASSPAY antifarm max_paid_per_kart_per_lap_observed=1
```

The most paid passes any single kart received in one lap was 1, matching
`max_paid_passes_per_kart_per_lap = 1`. No farm was observed in this run: the cap
held (the harness resets its per-kart counter on `GameEvents.LapCompleted`). With
only 3 paid passes in 4 sim minutes, this is a thin sample — it shows the cap was
not exceeded, not that repeat passes were being blocked often.

## Popup rate

- At 4×: 3 paid passes / 60 real seconds = 0.05 paid/sec, i.e. one paid moment per
  ~20 s of real time.
- At 1×: 0.05 / 4 = 0.0125 paid/sec, printed snapped as `0.01` — roughly one paid
  moment per ~80–100 s of real time. The 1× figure is a derivation (divide the 4×
  rate by the time scale), not a separately measured run.

This is a low rate: no spam of paid moments, and well below the plan's "wrong"
threshold of about one paid moment per second at 4×.

## Read

Pass pay added about 1.25 income/min on top of the base 7.25/min — a visible but
modest bump. The bonus share was ~18% of ON-phase income, inside the ~10–25% band,
so bonuses did not dominate. No farming was observed: the per-kart-per-lap cap of 1
held. The paid-moment rate was low (0.05/sec at 4×, one per ~20 s real), so there
was no popup spam; with 3 paid passes in 4 sim minutes the money moment is sparse
enough to stay noticeable rather than background noise. Caveat on the sample: an
earlier run of the same harness recorded 0 passes in both phases, so these numbers
are a single-session read, not statistics — the pass count (3) is small and the
OFF/ON difference is within plausible run-to-run variance of base income.

## Guardrail fix (post-Session 3.2)

The original guardrail blocked payment when **either** kart had `laps_completed == 0`.
That was too aggressive: a freshly bought Sport Kart catching and passing a mature
Rental on its first lap is a legitimate pass, not a pit-exit reorder, but it was
being skipped (explaining "no money gain from overtakes" in play). The guardrail
now blocks payment only when the **passed** kart has `laps_completed == 0`
(i.e. the leader is the freshly spawned/merging kart). After the fix the harness
recorded 2 passes / 2 paid in the ON phase (bonus = 4).

## Tuning decision (Session 3.2)

Recorded 2026-12-17 for execution-plan Session 3.2. Three harness runs this
session (all reached `PASSPAY ALL DONE`; the `exit code 1` / "resources still in
use at exit" line is Godot's normal shutdown warning, not a harness failure).

### Runs

| Run | `pass_bonus_amount` in `ConfigData.tres` | ON passes | ON paid | base | bonus | Bonus share |
|---|---|---|---|---|---|---|
| Session 3.1 reference | 2 | 3 | 3 | 28 | 6 | 17.6% |
| 3.2 run 1 | 2 | 0 | 0 | 28 | 0 | 0% |
| 3.2 run 2 | 2 | 1 | 1 | 28 | 2 | 6.7% |
| 3.2 run 3 | 3 (written, then reverted) | 1 | 1 | 28 | 2 | 6.7% |

Run 1's OFF phase had 2 passes; the ON phase had none. Run 2's OFF phase had 0
passes, ON had 1. Run 3's OFF had 1, ON had 1. Pass frequency itself swings
between 0 and 3 per 4-sim-minute window, so the share moves with the pass count,
not with the bonus amount.

### Chosen value

**`pass_bonus_amount` = 2, unchanged.** `Resources/ConfigData.tres` was changed
to 3 for run 3 and then reverted to 2, so the file has no net change.

### Rationale

The share is `bonus_amount * passes / (base + bonus_amount * passes)` with base
≈ 28. At value 2 the share lands in the ~10–25% band only when 2–4 passes happen
in the window (2 → 12.5%, 3 → 17.6%, 4 → 22.2%); 1 pass gives 6.7% and 0 passes
gives 0%. At value 3 the same counts give 9.7% / 17.6% / 24.3%, i.e. a better
centre for the observed 0–3 passes, and it is still far from the ~40–50%
ceiling (value 2 needs ~10 passes to reach 40%; 3 needs ~8). So a value of 3 is
the better fit for the measured pass rate — but it cannot be applied in this
session (see blocker).

### Blocker: `ConfigData.tres` is not read at runtime

Run 3 proves the wiring gap: with `pass_bonus_amount = 3` in
`Resources/ConfigData.tres`, the harness still paid `bonus=2` for its single
paid pass. `Scenes/Economy.tscn` assigns the Economy node an **inline**
`ConfigData` sub-resource (`Resource_cfgdata`) that carries no explicit values,
so it falls back to the script defaults in `Resources/ConfigData.gd`
(`pass_bonus_amount = 2`, `max_paid_passes_per_kart_per_lap = 1`). Nothing in
the project references `res://Resources/ConfigData.tres` (grep: no `.tscn`/`.gd`
loads it). The harness's `PASSPAY configData_present=true` only proves a
ConfigData object exists (the inline one), not that the `.tres` is in effect —
the earlier statement in this file that the `.tres` values "are the ones in
effect" is only true by coincidence, because the script defaults match.

Consequence: editing `Resources/ConfigData.tres` cannot move the paid amount.
Fixing it needs `Scenes/Economy.tscn` (outside this session's file list):
either point `configData` at `res://Resources/ConfigData.tres` via an
`ExtResource` (one source of truth, matching the AGENTS.md rule that tuning
lives in `Resources/`) or put the values in the inline sub-resource and keep
them in sync. Once wired, re-run the harness before adopting 3.

`Scenes/track.tscn` has the same pattern for the boost tuning (inline
`ConfigData` sub-resource, `.tres` unused) — worth the same fix, out of scope
here.

### Anti-farm cap

`max_paid_passes_per_kart_per_lap` stays at 1. Runs 2 and 3 observed
`max_paid_per_kart_per_lap_observed=1`, matching the cap; with only 1 paid pass
in each of those windows this confirms the cap held but says nothing about
whether legitimate repeat passes are being blocked. Nothing in the runs shows
that, so the cap is left alone.

## Transfer caveat

The track used here is the ellipse-based generated circuit, which is a measuring
stand-in, not a shipping circuit. Pass frequency depends heavily on how often a
faster kart catches a slower one, which depends on corner structure, so these
income/min and paid/sec numbers should be re-judged on the generated
corner-complex circuits before they are treated as production tuning evidence.

## Phase 4 baselines (C0 per-distance base pay)

Recorded 2026-12-22 for execution-plan Session 4.6
(`Design/ExecutionPlans/CoreLoopStage2ExecutionPlan.md`).

Effective tuning and wiring (from the harness `PASSPAY config_path=...` line):

| Setting | Value |
|---|---|
| `config_path` | `res://Resources/ConfigData.tres` |
| `base_pay_rate_per_px` | 0.00029 |
| `income_tier` | 1 |
| `pass_bonus_amount` | 2 |
| `max_paid_passes_per_kart_per_lap` | 1 |
| Track / circuit | Mugello authored circuit (harness start; no F3 switch), `lap_length` = 3707.81 px |

Harness settings: mistakes off (F5), overtaking on, 4x time scale, mixed field
(2 Rentals + 1 Sport added to the starting Junk kart), two 60-real-second windows
(240 sim seconds = 4 sim minutes each).

Verbatim OFF and ON lines:

```
PASSPAY phase=OFF sim_seconds=240.0 passes=8 paid=0 money_delta=8 income_per_min=2.0 laps=8 base_expected=8.6 base_observed=8.0 base_diff=-0.6 pairs=RentalKart->JunkKart:1,SportKart->JunkKart:3,SportKart->RentalKart:4 paid_pairs=
PASSPAY phase=ON sim_seconds=240.0 passes=3 paid=1 money_delta=15 income_per_min=3.75 paid_per_min=0.25 popup_rate_per_sec=0.02 popup_rate_per_sec_at_1x=0.0 base=13 bonus=2 laps=12 base_expected=12.9 base_observed=13.0 base_diff=0.1 pairs=SportKart->JunkKart:1,SportKart->RentalKart:2 paid_pairs=SportKart->RentalKart:1
```

Derived rates (4 sim minutes per window):

- OFF: 8 passes = 2.0 passes/min, 0 paid/min, income 2.0/min.
- ON: 3 passes = 0.75 passes/min, 1 paid = 0.25 paid/min, income 3.75/min.
- Passes by class pair: OFF `RentalKart->JunkKart:1`, `SportKart->JunkKart:3`,
  `SportKart->RentalKart:4`. ON `SportKart->JunkKart:1`,
  `SportKart->RentalKart:2`.
- Paid passes by class pair: OFF none. ON `SportKart->RentalKart:1`.
- Popup rate: 1 paid pass / 60 real s at 4x = 0.02 paid/sec (about one per 50 s
  real); derived at 1x = 0.005 paid/sec (printed snapped as `0.0`, about one per
  200 s real). The 1x figure is a derivation, not a separate run.

Income split in the ON phase:

| Component | Money (4 sim min) | Share of ON income |
|---|---|---|
| Base (per-distance pay) | 13 | 86.7% |
| Pass bonus | 2 | 13.3% |
| Total | 15 | 100% |

Anti-farm observation:

```
PASSPAY antifarm max_paid_per_kart_per_lap_observed=1
```

Base-pay check: expected base = `base_pay_rate_per_px * income_tier * lap_length`
per completed lap. OFF: expected 8.6, observed 8.0, diff -0.6 (8 laps). ON:
expected 12.9, observed 13.0, diff 0.1 (12 laps). Both within the plan's ±2
tolerance (floor rounding plus the carried fractional balance).

Read: on the per-distance base the pass bonus lands inside the design's ~10–25%
band (2 / 15 = 13.3%) and far below the ~40–50% ceiling; base pay tracks the
per-distance formula within a fraction of one money. Only 1 of the ON phase's 3
completed passes paid (the per-pass skip reasons are no longer printed, so which
guardrail blocked the other two was not measured); the OFF
phase had 8 passes, so pass counts vary strongly run to run. Caveats: the rate
was sized for a 3,449.88 px Mugello lap, while this harness ran the authored
Mugello at 3707.81 px (about 1.07 money per lap); the harness does not switch
circuits, so length neutrality is untested here; and the 3-pass ON sample is
thin, so the share is one observation, not a stable average.

### Phase 4 tuning

Recorded 2026-12-22 for execution-plan Session 4.7. Both runs used the same
effective config (`ConfigData.tres` via `Scenes/Economy.tscn`):
`pass_bonus_amount = 2`, `max_paid_passes_per_kart_per_lap = 1`,
`base_pay_rate_per_px = 0.00029`, `income_tier = 1`, Mugello `lap_length = 3707.81`.
Each run printed `pass_bonus_amount=2` in its config line and paid 2 per bonus.

| Run | `pass_bonus_amount` | ON passes | ON paid | base | bonus | Bonus share |
|---|---|---|---|---|---|---|
| Phase 4.6 run | 2 | 3 | 1 | 13 | 2 | 13.3% |
| Phase 4.7 run | 2 | 4 | 2 | 14 | 4 | 22.2% |

Phase 4.7 run verbatim lines:

```
PASSPAY phase=OFF sim_seconds=240.0 passes=7 paid=0 money_delta=8 income_per_min=2.0 laps=8 base_expected=8.6 base_observed=8.0 base_diff=-0.6 pairs=RentalKart->JunkKart:1,SportKart->JunkKart:2,SportKart->RentalKart:4 paid_pairs=
PASSPAY phase=ON sim_seconds=240.0 passes=4 paid=2 money_delta=18 income_per_min=4.5 paid_per_min=0.5 popup_rate_per_sec=0.03 popup_rate_per_sec_at_1x=0.01 base=14 bonus=4 laps=13 base_expected=13.98 base_observed=14.0 base_diff=0.02 pairs=SportKart->JunkKart:2,SportKart->RentalKart:2 paid_pairs=SportKart->JunkKart:1,SportKart->RentalKart:1
```

`max_paid_per_kart_per_lap_observed=1` in both runs, so the cap of 1 holds and
nothing suggests legitimate repeat passes are blocked.

Chosen value: **`pass_bonus_amount` = 2, unchanged.** Across both runs the ON
pass-bonus share was 13.3% and 22.2%, inside the ~10–25% band and below the
~40–50% ceiling; the bonus is visible (1–2 paid passes per 4 sim minutes) and
grows monotonically with the pass count, so there is no reason to raise it (near
0% / invisible) or lower it (above ceiling). The two shares differ only because
the pass count varied (3 vs 4), not because of tuning. `ConfigData.tres` was not
changed in this session.

## Every overtake pays (2026-12-23)

Rules: `pass_bonus_amount = 1`, no per-lap cap, no first-lap rule, position-based
overtake detection. Replaces the Phase 4 pass-pay rules.

`pass_pay_playtest`, 4x, mistakes off, income tier 1:

```
PASSPAY phase=ON sim_seconds=240.0 passes=5 paid=5 money_delta=18 income_per_min=4.5 paid_per_min=1.25 popup_rate_per_sec=0.08 popup_rate_per_sec_at_1x=0.02 base=13 bonus=5 laps=12 base_expected=12.9 base_observed=13.0 base_diff=0.1
```

Bonus share 5 / 18 = 27.8%.

`diag_pass_missed`, 4x, 240 sim seconds per setup, income tier 2. The run paid 2
per pass; shares are recalculated for 1 per pass.

| Setup | On-track position changes | Matched to a paid pass | Paid passes | Base | Share at 1 per pass |
|---|---|---|---|---|---|
| One Sport Kart (4 karts), mistakes on | 10 | 8 | 8 | 15 | 34.8% |
| All cars (8 karts), mistakes on | 59 | 56 | 57 | 60 | 48.7% |
| All cars, boost held, mistakes on | 114 | 86 | 87 | 71 | 55.1% |
| All cars, boost held, mistakes off | 159 | 86 | 86 | 62 | 58.1% |

Read: passes are above the ~10-25% band in every setup and above the ~40-50%
ceiling with boost held. Most unmatched changes involve a kart in a pit state,
which is intended. One run per setup, so treat the shares as rough.
