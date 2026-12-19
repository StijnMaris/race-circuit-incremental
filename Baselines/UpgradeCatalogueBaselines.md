# Upgrade Catalogue Baselines (Session 3.2 slice playtest)

Recorded 2026-12-10 for execution-plan Session 3.2.

This is **one automated headless run**, not statistics and not a human playtest.
The harness `Tests/catalogue_playtest.gd` booted the real game once on the
Mugello circuit, ran at **4x sim speed**, and measured three back-to-back
windows of 4 sim-minutes each (60 real seconds per window). The windows are
cumulative (A -> B -> C in one process), so each window keeps the changes made
before it. No shop buys were made and no money was spent in any window.

How to reproduce (PowerShell; Godot is not on PATH):

```powershell
& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/catalogue_playtest.tscn
```

## What the windows measured

Plain-words definitions for the columns:

- **Passes** = `GameEvents.OvertakeCompleted` emissions counted in the harness
  during the window. This is the code's own "a clean pass finished" signal, not
  an eyeball count.
- **Laps paid / money_delta** = `Economy` payouts for completed kart laps while
  the window ran. Pay was 1 money per completed kart lap, and no income tile was
  bought. No F4/cheat money was added, so every point of money_delta is earned
  income. Because pay is exactly 1 per lap, `income/min` and `laps/min` are the
  same number here.
- **Pace applied** = the harness emits the same four `GameEvents` signals a shop
  purchase fires (`IncreaseClassSpeedMultiplier`,
  `IncreaseClassAccelerationMultiplier`, `IncreaseClassBrakingMultiplier`,
  `IncreaseClassGripMultiplier`), +10% each, for one class. That is the same
  effect as one Power Kit plus one Corner Kit, but it is a signal emit, not a
  purchase, so money_delta stays pure income.
- **Baseline field = 3 Rental karts** because a 1-kart field has nobody to
  overtake. The harness adds 2 Rentals before window A; they are roster setup,
  not a measured buy.

| Window | Field | Pace applied | Sim min | Passes | Passes/min | Laps paid (money_delta) | Income/min | Karts |
|---|---|---|---|---|---|---|---|---|
| A | 3 Rental, stock | none | 4 | 0 | 0.00 | 21 | 5.25 | 3 |
| B | 3 Rental + 10% pace | Rental: speed, accel, braking, grip +10% | 4 | 0 | 0.00 | 23 | 5.75 | 3 |
| C | B + 1 Sport kart | Rental as in B; Sport kart +10% the same four stats | 4 | 0 | 0.00 | 32 | 8.00 | 4 (1 Sport) |

Window-to-window changes:

| Change | Money/min | Laps in window | Plain reading |
|---|---|---|---|
| A -> B (Rental pace pair) | +0.50 | 21 -> 23 (+2, +9.5%) | A +10% pace kits on 3 Rentals bought about +10% lap income |
| B -> C (Sport kart + its pace pair) | +2.25 | 23 -> 32 (+9) | Mostly the fourth kart's laps at 1 money each, plus its pace |

Per-kart figures (derived from the rows above, not separately counted):
Window A = 5.25 / 3 karts = **1.75 money/min per kart**. Window C = 8.00 / 4
karts = **2.00 money/min per kart** at the field average.

## Passes: zero in all three windows

No pass completed in 12 sim-minutes of measurement. The harness snapshots at
each window end showed karts in CRUISE or FOLLOW, with pace multipliers at 1.1
where the pace emit had been applied. That is consistent with the code:
`OvertakeCompleted` only fires after the full FOLLOW -> PASS_SETUP ->
PASS_COMMIT chain inside `RaceSimulator._update_overtaking`, which needs lateral
separation. With only 3-4 karts spread over the 3,449-unit Mugello lap at
similar corner speeds, no pass chain finished during the run.

Record this honestly for what it is: **a small-field harness property, not
proof that passes never happen in editor play.** The plan's visual check exists
to replay a bigger bought field at 1x and look for readable passes.

## First buy and "noticed unprompted": not measurable here

The automated harness never opens the shop and no human watched the screen, so
these three items are **not measured** and no value is claimed:

- which tile was bought first in the session;
- the player's stated reason for that first buy;
- whether each pace tile's effect was noticed without prompting.

The measurable numeric proxy is the pace effect itself: Window B paid +9.5%
more laps than A, and Window C's field average rose to 2.00 money/min per kart.
Judging "noticed unprompted" needs the user's replay; this session stays
`[VISUAL CHECK]` for that reason.

## Payback per tile

Formula used for every row:

```
payback_min = cost / extra_income_per_min
```

Caveats that apply to the whole table:

- All measured deltas are **window-to-window bundle deltas**, not one-tile
  isolation. Window B emitted both Rental kits together; Window C added the
  Sport kart and both Sport kits together.
- Windows were 4 sim-minutes, so a 2-lap difference is within run noise. Treat
  the measured paybacks as order-of-magnitude, not precise values.
- "Computed" rows use measured laps/min from the table, but the tile itself was
  never bought and its effect never ran in this harness.

| Tile / group | Cost | Extra income/min | Payback | Label |
|---|---|---|---|---|
| Rental Power + Rental Corner (pair) | 50 | +0.50 (B vs A) | **100 min** | Measured bundle delta |
| Rental Power alone (assumed half of pair) | 25 | ~+0.25 | **~100 min** | Assumption: the two kits were emitted together, so the delta is split evenly by cost. Not isolated |
| Rental Corner alone (same assumption) | 25 | ~+0.25 | **~100 min** | Same split assumption, not isolated |
| BuyNextSport + SportPower + SportCorner (bundle) | 200 | +2.25 (C vs B) | **~89 min** | Measured bundle delta; the new kart's laps dominate it |
| BuyNextSport alone (rough attribution) | 50 | ~+2.00 (Window C field average per kart) | **~25 min** | Rough only. Per-kart lap income was not separately counted and the Sport kart and its pace kits entered together |
| SportPower alone | 75 | unknown | **unknown** | Not isolated, not measured |
| SportCorner alone | 75 | unknown | **unknown** | Not isolated, not measured |
| BasePayStep | 120 | +5.25 (= +1/lap x 5.25 laps/min, Window A rate) | **~23 min** | **Computed, not measured**: the tile was never bought. At Window C's 8.00 laps/min the same formula gives 15 min |
| BuyNextRental | 5 | ~1.75 (Window A per-kart rate) | **~3 min** | Computed, same caveat (tile not bought in the harness) |
| BuyNextGT | 150 | unknown | **unknown** | Not measured: the harness only ran Rental and Sport |
| GTPower | 225 | unknown | **unknown** | Not measured |
| GTCorner | 225 | unknown | **unknown** | Not measured |
| BuyNextFormula | 450 | unknown | **unknown** | Not measured |
| FormulaPower | 675 | unknown | **unknown** | Not measured |
| FormulaCorner | 675 | unknown | **unknown** | Not measured |

### Comparison with the plan's bands

The plan's bands are pace parts **3-6 min** payback and the Sport kart
**4-6 min** (and ~8-15x the first Rental's cost). The measured values sit far
above both: ~100 min for the Rental pace pair, ~89 min for the Sport bundle.
That is not a measurement mistake; it follows from today's income:

- Income is a flat 1 money per completed lap, and there is **no pass-pay**.
  A +10% pace kit can therefore only add about +10% lap income. The measured
  +9.5% laps in Window B matches that ceiling.
- To land a 25-cost pace tile in the 3-6 min band, it would need to add
  **+4.2 to +8.3 money/min** (25/6 to 25/3). On a field earning 5.25/min, that
  is close to doubling all income from one 10% kit, which +10% pace cannot do.

One honest side effect: at today's flat income, a +1-per-lap BasePayStep is
worth roughly +100% income, so its computed ~23 min payback (15 min at Window C
rates) is *faster* than the measured pace paybacks. That is the opposite of the
design intent ("the income step is clearly slower than the pace band"). The run
does not reprice around this because the ordering is a property of a
temporary economy, not of the tiles: once Stage-2 pass-pay exists, pace should
earn through more passes, not only through +10% lap income.

## Before/after prices

User decision after seeing this run: **keep the current prices.** Every
`baseCost` below is therefore the same before and after this session. No
resource was edited.

| Tile (saveID) | Display name | Before | After | maxLevel | Effect |
|---|---|---|---|---|---|
| BuyNextRental | Buy Rental Kart | 5 | **5** | 1 | +1 RentalKart, FLAT_ADD |
| BuyNextSport | Buy Sport Kart | 50 | **50** | 1 | +1 SportKart, FLAT_ADD |
| BuyNextGT | Buy GT Car | 150 | **150** | 1 | +1 GTCar, FLAT_ADD |
| BuyNextFormula | Buy Formula Car | 450 | **450** | 1 | +1 FormulaCar, FLAT_ADD |
| RentalPower | Rental Power Kit | 25 | **25** | 1 | RentalKart speed + accel +10%, PERCENT_ADD |
| RentalCorner | Rental Corner Kit | 25 | **25** | 1 | RentalKart braking + grip +10%, PERCENT_ADD |
| SportPower | Slingshot Gearbox | 75 | **75** | 1 | SportKart speed + accel +10%, PERCENT_ADD |
| SportCorner | Carbon Brake Pads | 75 | **75** | 1 | SportKart braking + grip +10%, PERCENT_ADD |
| GTPower | GT Power Kit | 225 | **225** | 1 | GTCar speed + accel +10%, PERCENT_ADD |
| GTCorner | GT Corner Kit | 225 | **225** | 1 | GTCar braking + grip +10%, PERCENT_ADD |
| FormulaPower | Formula Power Kit | 675 | **675** | 1 | FormulaCar speed + accel +10%, PERCENT_ADD |
| FormulaCorner | Formula Corner Kit | 675 | **675** | 1 | FormulaCar braking + grip +10%, PERCENT_ADD |
| BasePayStep | Better Base Pay | 120 | **120** | 1 | income per lap +1, FLAT_ADD |

Verified against `Resources/UpgradeDatabase.tres` on 2026-12-10: all
`baseCost` values match the table, and all 13 rows carry an explicit
`maxLevel = 1` in the `.tres`, so every tile is one-shot. The script default in
`UpgradeData.gd` is 3, but the `.tres` sets 1 explicitly on every row, so that
default never applies here.

### Why the prices were kept

- Today's income economy is flat: 1 money per lap, no pass pay. The measured
  paybacks therefore describe a temporary economy, and repricing the shop to
  match them would tune the tiles to the wrong target.
- The user's decision is to re-judge payback when Stage-2 pass-pay income
  exists, and keep these prices as a known baseline until then.
- Plan/design transfer caveat, recorded plainly: today's authored Mugello is a
  **measuring stand-in**. Pass rates, lap deltas, and field/pace pricing
  measured on it are a legacy baseline only, to be re-judged when generated
  corner-complex circuits land. The prices in this file are that legacy
  baseline, not a balance verdict.

## What would move each number

- **Field size.** More karts means more completed laps per minute, so lap
  income and every payback shorten roughly in proportion. A bigger field also
  gives the pass chain more chances to finish, so passes/min should rise from
  0. BasePayStep and the per-kart rows scale with field laps/min; the pace
  percentage stays roughly +10%.
- **Pass-pay income (Stage 2).** Paying for clean passes would reward pace
  tiles directly, not only through +10% lap income. That is the main thing
  expected to move pace-tile payback toward the 3-6 min band. It is also the
  trigger for re-judging these prices.
- **Per-class lap income differences.** Today every class pays the same
  1 per lap, so the Sport kart's value in Window C is just its extra laps at
  the field average. If GT/Formula/Sport paid differently, the kart rows and
  the rough 25 min Sport attribution would all change.
- **Longer or repeated runs.** Window deltas of 2 laps over 4 min are within
  noise. Multiple runs or longer windows would give steadier deltas; a single
  run cannot separate a real +0.5/min from run-to-run variation.
- **Editor play at 1x with a bigger bought field.** This is the check the
  harness cannot do: watch whether passes become readable, whether pace parts
  are noticeable without prompting, and whether one tile still takes every
  first buy. That is the user's `[VISUAL CHECK]` replay; no visual result is
  claimed in this file.
