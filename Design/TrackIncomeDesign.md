# Track Income Design

Status: decided (design only, not built)
Vision doc: [GameVision.md](GameVision.md) · Core loop: [CoreLoopDesign.md](CoreLoopDesign.md)

## Problem

Today the track owner earns 1 money per kart lap (an explicit placeholder) plus a
clean-pass bonus. Income comes from an abstract lap counter, not from the place
the player owns. The player should feel that the circuit and its buildings earn
money, and buying upgrades should never make an income stream go backwards.

## Proposal

**Pit-lane takings.** When a kart leaves the pit building after a completed
automatic service (fuel, tyres, or both), the pit building pays a takings amount
proportional to the distance run since that kart's previous service (its laps in
the stint, scaled by circuit lap length). There is no fixed fee per visit. This
follows the same per-distance measure as base pay (C0 decision, 2026-12-22).

- A 20-lap stint pays half of what a 40-lap stint pays, but arrives half as often.
- Faster rigs/crews and extra stations mean less time per stint lost in the
  pits, so more stints (and more takings) per minute.
- Fuel efficiency, tank size and tyre durability leave takings per minute
  unchanged and only add the uptime gain.
- Power parts that burn more fuel simply move the same earnings through the pit
  lane in smaller, more frequent lumps.

Plain consequence: work-scaled takings are economically a slice of base pay
handed over at the garage instead of at the line (a garage rate per on-track
minute or per lap in the stint). That is deliberate: the aim is visible facility
income tied to the pit building, not a second unrelated income curve.

## Player experience

- Moment-to-moment: when a kart exits the pit lane after a stint, the player sees
  a lump of money tied to that work; queued karts delay the next payout.
- Session shape: early-game income still comes mostly from track time and
  passes; mid-game pit-ops and endurance upgrades visibly protect and grow the
  garage handover.
- Visible cue: the payout moment at the pit building/pit exit (currently the HUD
  money tick; a garage popup stays in the deferred feel-additions list).

## Core loop impact

Adds facility income to earn -> spend -> grow. It gives the planned D1 garage
building a job, makes Stage 3 pit ops upgrades show up in the money counter, and
does not add a new loop, a button, or player-called pits.

## Decisions

- Decided (2026-12-22, 3-lens panel): **work-scaled pit-lane takings** as the
  ownership income source to design for — because it pays from a visible place
  on the owned track and reuses the planned Stage 3 pits and D1 garage.
- Decided: **work-scaled only, no fixed per-visit fee** — a flat fee makes
  endurance upgrades cut income and rewards fuel-burning power parts with extra
  fees.
- Decided: takings are paid when a service is completed and the kart leaves the
  pit building; stint work is measured as distance run since the kart's previous
  service.
- Decided (2026-12-22, C0): base pay is per distance (track usage fee), and
  pit-lane takings follow the same measure. Faster classes cover more distance
  per minute, so they earn more takings without a separate class multiplier in
  the first test.
- Decided: implementation waits for Stage 3 (fuel/tyres/automatic pits) and the
  D1 garage building; this doc is design only.

## Alternatives considered

- **Flat fee per pit visit** — rejected: fuel efficiency and bigger tanks would
  halve visit count and cut fee income; power parts burning more fuel would earn
  extra fees.
- **Work-scaled fee plus a small fixed booking fee** — rejected for now: kept a
  small endurance trade-off and "booking fee" flavour, but even a small fixed
  fee fights the rule that upgrades should stay positive.
- **Corner crowd stands** (seats at a corner pay a gate drop when they see a
  clean pass) — deferred, not rejected: all three lenses surfaced it and it pays
  watch priority #1 at a place, but it needs D1 corners and stand art and sits
  close to the rejected grandstand multiplier. If revisited, carve it out of
  the pass-bonus band rather than stacking on top, after D1.
- **Timing tower** (best lap per class at the start/finish gantry pays a
  one-time purse when beaten) — not picked now: testable today and rewards pace
  parts, but income is lumpy and dries up at equilibrium. Candidate small source
  if a new income stream is wanted before Stage 3.
- **Signature corners** (generator tags 2-4 landmarks with a speed trap, dive
  zone or drift zone that pays a purse) — deferred behind D1 and A8: strongest
  circuit identity but needs new trick detection and doubles up pass pay at
  hairpins.
- **Featured-corner camera** (player points one camera at a corner; passes
  caught there pay a broadcast fee) — not picked: still a pass bonus and risks
  being set-and-forget.
- **Tonight's headline** (a start/finish marquee offers one featured event that
  pays a purse) — not picked: quest-board feel, least diegetic, and pushes pass
  share toward the ceiling.
- **Attendance / gate receipts** (base income = fans × ticket price; fans grow
  with field size, classes and clean passes) — deferred, not picked: strongest
  ownership fantasy of the explored sources, but it needs crowd visuals and an
  attendance curve, risks snowball, and is harder to read than a rate. Tracked
  as a later TODO.

## Numbers / tuning

All values are hypotheses (unmeasured); they will live in `Resources/ConfigData`
and the upgrade database, not in scripts or this doc as final constants.

| Name | Starting value or range | Why this starting point | What would move it |
|---|---|---|---|
| Pit-lane takings share of total income | ~10–20% | Visible facility income without rivalling base pay or pass bonus | Raise if players do not notice the garage payout; lower if takings dominate or push pass share under ~10% |
| Garage rate per distance | ~25–50% of the base-pay rate per distance run in the stint | A 20-lap stint lands one visible lump without doubling income | Tune with base pay and field size once Stage 3 stint lengths are measured |
| Class scaling | No separate class multiplier in the first test: faster classes cover more distance per minute, so takings scale with pace | Keeps the class earning ladder consistent with base pay | Revisit only if the class earning band needs an explicit multiplier |
| Pass-bonus share | Keep in the existing ~10–25% band (ceiling 40–50%) | Existing Core Loop decision | Move as before |

## Non-goals

- No player-called pit stops, pit-wall decisions or station management screens.
- No fixed booking fee in v1.
- No cash bill for spins, crashes or repairs.
- No new income popup UI in this design; the HUD money tick is the visible
  moment until the feel-addition pass.
- No implementation before Stage 3 pits exist.

## Open questions

- How is a visit that services both fuel and tyres counted: one takings payment
  per completed stint, or split per station? Hypothesis: one per completed visit
  to avoid double payment.
- Where the payout is shown (HUD tick only vs a popup at the garage) belongs to
  the feel-additions pass.
- Deferred sources above have revisit triggers: crowd stands after D1; timing
  tower if an early new source is wanted before Stage 3.

## How we'll know it works

- Hypothesis: work-scaled takings stay positive under endurance upgrades ->
  Check: Stage 3 A/B run, stock tank/tyres vs upgraded endurance; takings per
  minute should stay about flat while total income per minute rises (less pit
  time). Wrong if takings per minute fall after an endurance upgrade.
- Hypothesis: pit-ops upgrades raise takings -> Check: faster crew/more stations
  raises takings per minute and cuts queue dwell. Wrong if pit ops never change
  takings or only shorten stops without extra earnings.
- Hypothesis: takings read as facility income without dominating -> Check:
  income split (base vs pass vs takings) and a short player read: can they say
  why the pit exit paid? Works if takings sit ~10–20% and players name the
  garage; wrong if >25–30% or nobody notices.
- Screen noise: payouts should stay one-per-completed-service (no spam at 4x).

## Risks

- Relabelled base pay: because takings scale with stint work, they may feel like
  base pay moved to the pit exit. Cheapest test: the Stage 3 A/B above plus the
  player read; if it reads as invisible, strengthen the pit-exit moment or drop
  the source rather than adding a fixed fee.
- Unmeasured stint lengths and pit dwell: all shares above are guesses until
  Stage 3 measurements exist.
- Tracker complexity: the sim needs "work since last service" per kart (fuel
  used / laps run), which is small but touches pit release code.
- Double payment when both systems are serviced on one visit; decide the count
  rule before tuning the rate.
