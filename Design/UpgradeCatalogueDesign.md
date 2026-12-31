# Upgrade Catalogue Design

Status: decided (user picked option A + kept 1–2 capped income steps, 2026-12-10).
Tuning numbers below are **hypotheses to test**, not final values.
Vision doc: [GameVision.md](GameVision.md) · Loop sequence & axes map: [CoreLoopDesign.md](CoreLoopDesign.md)

## Problem

How does the idle track owner earn money, decide what to buy next, and keep
having something worth watching and deciding — instead of just watching a
per-lap money counter tick up from a list of 10 placeholder global upgrades?

Today (facts, checked): `Resources/UpgradeDatabase.tres` holds 10 tiles in two
global chains — Speed → Acceleration → Max Speed → Turbo → Overdrive (+Boost
branch), and Extra Car → Income Amount → Prize Money → Sponsorship. Costs are
flat per level (no growth in `Scripts/UpgradeManager.gd`), only 4 attribute
types exist (`CAR_ACCELERATION`, `CAR_AMOUNT`, `CAR_SPEED`, `INCOME_PER_LAP`),
and the Acceleration tile currently buys nothing visible because
`UpgradeManager.ApplyEffect` has no acceleration branch. Income Amount costs 2
and repeats flat, so it is the automatic first buy — the living example of a
dominance failure. `GameVision.md` already labels this model a placeholder;
`CoreLoopDesign.md` maps the future axes but left the catalogue undecided
(TODO: "upgrade catalogue pass").

Plain words for two terms used below: **payback** = how many racing minutes a
tile needs to earn its own cost back in extra money (cost ÷ extra
money-per-minute it measurably buys). **Scope** = who a bought part applies to:
*global* = every kart, *per-class* = every Rental or every Sport, *per-kart* =
one individual kart.

## Proposal

Adopt the **narrow phased core** catalogue: only axes whose payback can be
measured in the current core-loop stage are purchasable; the rest is designed
here on paper and enters behind the measured trigger that justifies it.
Order follows the decided `CoreLoopDesign.md` sequence — mixed field →
clean-pass pay → automatic servicing — so each system is measured before the
next one confounds it.

### Full catalogue (what will exist, in entry order)

| Axis | Tiles (scope) | Enters when |
|---|---|---|
| Field/class | Buy next Rental; Buy next Sport; Convert a Rental to Sport (per-class choice + 1 upgrade action) | Stage 1 — the first slice (below) |
| Pace parts | **Power** (top speed + acceleration, one tile) and **Corner** (braking + grip, one tile) per class = 4 tiles, per-class, one-shot each. Fun part names per class, e.g. Sport: “Carbon Brake Pads”, “Slingshot Gearbox”; Rental equivalents later | Stage 1 — first slice |
| Income (kept small) | At most **2 global, capped, one-shot steps**: a Base-Pay step and a Pass-Bonus-Value step, both priced to pay back *slower* than field/pace on purpose | Base-Pay step parked until the per-lap vs per-minute base-pay question is settled; Pass-Bonus step at Stage 2 |
| Fuel endurance | Tank size per class (2 tiles, per-class). Efficiency deferred — enters only if tank alone can't fix the observed fuel bottleneck | Stage 3, behind trigger below |
| Tyre endurance | Tyre durability per class (2 tiles, per-class). Worn-grip retention deferred — enters only if durability alone can't fix observed wide/smoky worn laps | Stage 3, behind trigger below |
| Pit operations | **Pit branch** (global, one-shot), shape decided in `Design/PitstopDesign.md`: Fuel column (Second fuel rig → Fast fuel crew → Third fuel rig), Tyres column (Second tyre crew → Quick tyre change → Third tyre crew), plus the **Multi-service bay** keystone requiring both speed nodes | Stage 3, behind trigger below |
| Driver/staff | **Driver branch** (team-wide, one-shot, 16 tiles): see `Design/DriverUpgradesDesign.md` (decided 2026-12-25). Still no driver screens | Now |
| Track surface/layout | Deferred (corner width, runoff, surface grip) — global when it enters | Behind generator triggers |
| Meta | Deferred (offline rate, automation, prestige perks) | Behind circuit/prestige triggers |

Rough count: **~15 purchasable types** in the full catalogue; **5 tiles**
visible in the first slice. Today's other 5 placeholder tiles are frozen
(hidden) until the slice replaces them — they are not extended.

**Note (2026-12-16, see `Design/UpgradeTreeDesign.md`):** the ~15-type
count and the 5-class assumption are **Stage-1 slice counts**, not end
states. The end goal is 20+ kart types; the tree (fog-of-war, computed
layout) is designed for that scale. The 2-class *test* scope stays small
on purpose.

**Decided cuts (recorded so they are not re-proposed):**

- The repeatable flat income-per-lap stack (Income Amount → Prize Money →
  Sponsorship as purchasable +money tiles) and purchasable sponsor-board /
  grandstand income multipliers — flat-cost repeatable income is a proven
  snowball; sponsor boards may exist later as decoration at passing zones,
  never as an income multiplier tile.
- Duplicate speed multipliers as separate tiles (Boost/Turbo/Overdrive as
  three tiles doing one job) — collapsed into the per-class Power tile.
- Standalone bare-stat rows you cannot see at top-down scale (a lone
  “+5% grip” or “+5% turn rate” tile) — folded into the named Power/Corner
  parts. Grip/turn-rate/efficiency as separate *stats* may exist inside a
  part; as separate *shop tiles* they are cut.
- Service boxes and service-speed tiles *before* queues are measured — count
  first (rigs/crews), speed/boxes only on evidence. The pit branch now defines
  them (`Design/PitstopDesign.md`), but the entry order and the Stage-3
  trigger still gate them.
- Per-kart upgrade pages and per-kart part trees in the first tests (decided
  in `CoreLoopDesign.md`; per-kart slots max 3 — Pace/Fuel/Tyres — are a
  later candidate, revisited only after Stages 1–3 baselines exist).
- The full 5-class catalogue in the first tests (2 classes only).

### First playable slice (buildable on today's systems)

Smallest slice that tests the vision bet — *a mixed field produces readable
clean passes* — using only systems that exist or are small wirings:

1. **Next-kart choice replaces “Extra Car”.** The player picks Rental vs
   Sport as the next kart; it visibly merges from the pits (pit-spawn
   queueing already exists). This is Core Loop Stage 1, not a new system.
2. **Per-class pace tiles (4):** Power and Corner for Rental, Power and
   Corner for Sport, one-shot each. Built with today's attribute types where
   wired (`CAR_SPEED`); the dead Acceleration branch gets wired as part of
   the Power tile's effect or the tile is dropped — a part that buys nothing
   visible never ships silently.
3. **One repriced Base-Pay step** may stay visible during the slice only as a
   placeholder so money keeps moving; the old income chain (cost-2 repeatable
   stack) is frozen. If per-class pace tiles slip, cut the Rental tiles
   first — never revert to a global speed bonus, because a flat global bonus
   preserves the absolute Rental–Sport gap but shrinks the *relative* gap,
   which likely reduces passes, the opposite of Stage 1's job.
4. **No pass pay yet** (baseline first), no fuel/tyres/pit ops, no per-kart
   UI. Stage 2 adds pass pay as a *system rule* (popup/spotlight at the pass
   = feel cue borrowed from the spectacle option, not a purchasable tile);
   Stage 3 adds endurance + rig/crew count.

Entry trigger for Stage-3 tiles (borrowed from the full-map option, applied
to Phase 3 only): endurance and station tiles unlock only when measured
pit + queue time exceeds roughly **10–15% of earning time** (hypothesis) —
i.e. when karts visibly lose laps to servicing. Rig/crew *count* before
service *speed*: a second rig fixes a queue; faster service has diminishing
returns once no queue exists.

## Player experience

- Moment-to-moment: watch for passes and mistakes (the paid moments); between
  them, decide the next buy — another kart of the right class, a pace part
  for the class that needs it, or (later) the tank/tyres/rig that fixes the
  queue you just watched. Example: the Sport keeps catching the Rental but
  can't dive inside at the hairpin — the natural buy is Sport Corner parts
  (“Carbon Brake Pads”), and you watch the later, deeper dive happen.
- Session shape: first minutes — send karts out, see a first pass, buy a kart
  joining from the pits. Mid-game — mixed field + pass pay; the choice is
  mix, class pace, and (Stage 3) stint length vs station count. Long-term —
  deferred track/meta axes behind their triggers, then prestige.
- Visible cue per tile: new kart merging from pits; Sport visibly pulling out
  of corners harder / diving later (Power/Corner); longer stints before the
  pit pull-in (tank/tyres); shorter queue at the tyre station (crew). If a
  buy's effect cannot be seen at 1× or 4× within seconds, the tile has failed
  regardless of its payback maths — that is the fantasy lens's rule for this
  catalogue.

## Core loop impact

Strengthens the vision loop (watch → earn → spend → grow → prestige) at the
spend joint. It does not add a new loop: buying stays “reinvest racing
earnings into the operation.” What changes is *what a buy is for* — field mix
creates the racing, pace parts sharpen it, endurance/stations protect earning
time, and the 2 capped income steps are deliberately the worst payback so
they never replace watching. It replaces two placeholders: abstract “Extra
Car” (now a visible class choice) and the global speed/income chains (now
per-class parts + frozen income stack).

## Decisions

- Decided: **narrow phased core catalogue, ~15 types, 5-tile first slice** —
  because it is the smallest set in which every tile's payback is measurable
  today, it deletes both proven dominance engines (flat-cost repeatable
  income, duplicate global multipliers), and per-class pace protects the
  speed gap that creates passes. (Panel options B “full phased map” and C
  “spectacle/income spine” considered and recorded under Alternatives.)
- Decided: **keep at most 2 global, capped, one-shot income steps**
  (Base-Pay, Pass-Bonus-Value), priced slower-payback than field/pace, and
  parked until their measures are decided — because some income agency is
  wanted in an incremental game, but purchasable income must never be the
  automatic first buy. Pass pay itself remains a system rule, not a tile.
- Decided (2026-12-27, replaces the limit of 2 income steps above and the
  "no repeatable income" non-goal): **a big economy branch of 12 upgrades**,
  including repeatable ones. Every repeatable upgrade has a rising price and a
  maximum level, and GP track cars and kits cost twice as much to make up for
  the extra income. Numbers: `TuningNotes.md`, Scripts/Economy.gd.
- Decided (2026-12-22): base pay is per distance (track usage fee, `CoreLoopDesign.md`);
  the Base-Pay income step is unblocked for pricing against that measure.
- Decided: **per-class scope for kart parts; global only for rigs/crews**
  (and the 2 income steps) — follows the decided scope default; per-kart
  slots (max 3) are deferred behind Stages 1–3 baselines.
- Replaced 2026-12-31 by 5 parts per car with 3 tiers each, see
  [CarPartsDesign.md](CarPartsDesign.md). Before that: **pace collapses to 2 tiles per class** (Power = top speed +
  acceleration; Corner = braking + grip) — because bare single-stat tiles are
  invisible at kart scale and multiply balance surfaces without adding
  decisions. Whether Power splits into named Brakes/Gearbox/Engine parts
  later is an open tuning question, not a catalogue decision.
- Decided: **Stage-3 endurance/station tiles enter behind a measured
  trigger** (pit+queue time share), count before speed — because buying
  uptime before pits exist is a dead tile, and prices set by observed
  queues beat guesses.
- Decided: **no global speed bonus** — pace is per-class from the first
  slice, because a flat global bonus shrinks the relative class gap that
  creates passes.

Prototype assumptions carried over from `CoreLoopDesign.md` (not new here):
no cash repair bill / no per-stop cash charge in first tests (time cost
only); servicing tested small (3–4 karts, 1 rig + 1 station) after baselines;
no driver screens, per-kart pages, drafting, offline, circuit move, prestige,
or show race in the first tests; ellipse tuning is a legacy baseline only.

## Alternatives considered

- **Shim the placeholder** (tidy/reprice today's 10, keep global scope, no new
  systems) — rejected: tests nothing the vision cares about (pays for laps,
  not passes), entrenches what both docs label placeholder, and every price
  tuned on the ellipse is thrown away when pass pay / per-minute base pay
  lands. Its only virtue (cheap) is already captured by the 5-tile slice.
- **Full phased map (~26 types, all axes priced now with locked previews)** —
  rejected for now: ~26 paybacks before any measurement exists, compounding
  dominance paths, and locked tiles are spreadsheet clutter in a watch-first
  game. Its trigger-gating habit is borrowed for Stage 3 only.
- **Spectacle/income spine (~11 types, income upgrades as the core, pit-ops
  purchases cut)** — rejected: income-led catalogues snowball and farm by
  construction (one fast kart farming the same slow “lamb” every lap needs
  the max-1-paid-pass rule to survive); shallow pace lets processions return
  and passes dry up; cutting pit-ops purchases contradicts the decided
  “invest in the actual bottleneck station.” Its pass popup/spotlight is
  borrowed as a Stage-2 feel cue, not as a purchasable axis.
- **Fix-it uptime catalogue first (fuel/tyres/pit-ops built upfront)** —
  rejected: inverts the decided measurement order (servicing confounds the
  pass-pay baseline), highest UI cost on a placeholder menu, station layout
  tuned on today's ellipse would likely be demolished, and reversal cost is
  high (per-kart wear in save data, prices balanced against unmeasured
  queues). The axes survive — on paper, behind the Stage-3 trigger.
- **Garage of Individuals (per-kart workshop first)** — rejected for the
  first tests: deepest ownership fantasy but highest spreadsheet/UI risk and
  combinatorial balance cost; per-kart *names/builds* are deferred behind
  per-class templates (the prototype form in the slice), with per-kart slots
  (max 3) a later candidate once baselines exist.
- **Bottleneck Owner with zero purchasable income** — rejected by the user's
  decision above: some income agency is wanted; the 2 capped slow-payback
  steps are the compromise, fenced by the cuts (no repeatable stack, no
  sponsor multipliers).
- **Keep the placeholder (per-lap pay + global upgrades + boost click)** —
  rejected already in `CoreLoopDesign.md`; recorded here because this design
  replaces its spend side.

## Numbers / tuning

All values are **hypotheses to test** (live eventually in
`Resources/ConfigData` / the upgrade database — never hard-coded, never final
from this doc). “Payback” = minutes of racing needed for the tile's measured
extra earnings to repay its cost, over the same field/window (5-min A/B).

| Name | Starting value or range | Why this starting point | What would move it |
|---|---|---|---|
| Sport Kart cost / payback | ~8–15× first Rental; payback ~4–6 min (CoreLoop hypothesis, reused) | Comparable to the ~2–3× earning-rate gap so “cheapest kart” is not automatically correct | Reprice if cheapest always pays back fastest, or Sport lands after boredom |
| Pace-part payback (Power/Corner per class) | ~3–6 min at measured Δincome/min (hypothesis) | Belongs in the same band as the Sport decision so pace vs field is a real choice | Reprice if first-buy share concentrates (below) or lap-delta is invisible at 4× |
| Income-step payback | **Slower than field/pace on purpose** (hypothesis: clearly outside the pace band) | Income tiles must never be the automatic first buy (today's cost-2 tile is the counterexample) | Slow further if income steps take most first buys; speed up only if nobody ever buys them and the shop feels dead |
| Repeatable-step cost growth | Next level ≥ ~2× previous level (relative ratio — hypothesis) | Flat cost is today's bug: it makes repeatables strictly dominate one-shots | Raise growth if a repeatable still dominates; the 2 income steps are one-shot/capped so this mainly fences any future repeatable |
| First-buy dominance trigger | Investigate/reprice if one tile takes > ~70% of first buys (hypothesis trigger) | One tile always bought first = no real choice between axes | Reprice the dominant tile (or its neighbours) before adding any new tile |
| Stage-3 unlock trigger | Pit + queue time > ~10–15% of earning time (hypothesis) | Uptime tiles are dead buys until servicing measurably eats laps | Lower/raise by observed queue pain; if ~every visit services both systems, collapse to combined visits instead of more station tiles |
| Pass-bonus share (Stage 2, context) | ~10–25% of income; investigate above ~40–50% (CoreLoop band) | Bonuses must be noticeable but stay a minority over the base | Move up if pass money is invisible; down/remove if it dominates or farms |

## Non-goals

- No manual driving, rivals/rival teams, realism goals, or hand-authored
  tracks.
- No player-called pitstops or pit-wall babysitting — servicing stays
  automatic.
- No per-kart upgrade pages/trees, driver screens/training, drafting, or
  5-class catalogue in the first tests.
- No purchasable income multipliers as a spine, sponsor-board income tiles,
  or repeatable flat income stacks.
- No service-speed/box tiles, efficiency/worn-grip sub-tiles, track surface
  tiles, or meta/prestige tiles before their measured triggers fire (the pit
  branch's tiles are defined but stay behind that trigger).
- No balancing lap times, prices, or pass rates on today's ellipse beyond
  pass-*rate* comparisons (identical vs mixed), which transfer; locations,
  bonus sizes, and part balance do not.

## Open questions

- Does Power split later into separately named parts (Brakes / Gearbox /
  Engine) per class, or stay one collapsed tile? Decide by what's visible on
  hairpins once corner complexes exist — not before.
- Class-template part names and exact per-class tile text (fun/realistic per
  type, e.g. Rental chunky vs Sport slick) — naming pass after the slice
  proves the tiles are visible.
- Per-kart scope, later: class templates with a few per-kart slots
  (pace/fuel/tyres, max 3, one active part per slot, either/or not
  stack-everything) vs staying per-class forever. Revisit only after
  Stages 1–3 baselines; simple per-kart UI belongs to the UI pass, not the
  first tests.
- Stage-3 rule details inherited unchanged: visit triggers, opportunistic
  top-up of the healthier system, empty-fuel behaviour, station
  layout/capacity, and rig/crew counts/speeds — all set in the pit test,
  not here. The **pit branch shape** (per-service columns + multi-service
  keystone, gated by both speed nodes) is decided in
  `Design/PitstopDesign.md`; repair/cleaning are candidates there, not
  designed.
- Menu grouping for the two motivations (fix-it surfaced against visible
  bottlenecks vs plain power always available) — design with the UI pass;
  the catalogue only guarantees both groups exist.
- **UI shape / tree layout** is decided in `Design/UpgradeTreeDesign.md`:
  PoE-style fog-of-war tree at 20+ types; per-type pages rejected; computed
  layout from a repeating template; orientation via affordable pulse + lit
  path + zoom-to-next. Open sub-questions (fog reveal rule, template vs
  bespoke, late-game fork limit) are tracked there.
- **Venue/facilities branch** is designed in `Design/VenueDesign.md`: capacity
  hosting first (raises how many karts the circuit can hold); free feel cues
  stay free; no race stats or rate changes. Attendance/gate receipts stays
  deferred behind D1 corners, crowd visuals, and an attendance curve.

## How we'll know it works

Measured counts first (passes/min, income/min, first-buy share); watching
behaviour second. Each check names when the catalogue changes.

- Hypothesis: the mixed field races more readably than identical Rentals →
  Check: 5 min all-Rental vs 5 min mixed; count clean passes/min; player
  picks ≥1 kart/part for a stated track reason (“the Sport will make
  passes”, “brakes so it can dive”) and watches the result → Works if passes
  rise and purchases are track-reasoned; wrong if passes don't rise,
  cheapest kart always wins, or Sport is indistinguishable at 4×.
- Hypothesis: per-class pace beats global pace → Check: before/after
  income-per-minute and passes/min per pace tile; relative Rental–Sport gap
  preserved → Works if pace tiles raise passes/income without collapsing the
  class gap; wrong if a global-style flat bonus would have done the same
  (then per-class complexity earned nothing) or gains are invisible.
- Hypothesis: capped slow income steps never dominate → Check: first-buy
  share across the shop (trigger: investigate > ~70% for any tile);
  income-step buys happen sometimes, for a stated reason, never automatically
  first → Works if share stays spread; wrong if an income step (or any tile)
  is always first — reprice before adding tiles.
- Hypothesis (Stage 2): pass pay makes the player watch the pass, not the
  counter → Check: pass-pay off 5 min vs on 5 min, same mixed field; bonus
  stays in/near the ~10–25% band, ≤ ~1 visible paid moment/sec at test
  speed, no single kart-pair dominating → Works if eyes follow the pass;
  wrong if farming/spam/counter-watching (inherited from `CoreLoopDesign.md`).
- Hypothesis (Stage 3): endurance/station tiles sell *uptime for the observed
  bottleneck* → Check: unlock only past the pit-time trigger; count queue/
  retry laps per station and visits by type (fuel only / tyres only / both);
  player buys the matching tank/crew for the watched queue and that queue
  falls → Works if the bought station's queue measurably falls; wrong if
  ~every visit does both (collapse to combined visits), one station type is
  never used, or gains are invisible in counts.
- Hypothesis: plain power feels rewarding without a problem to fix → Check:
  player buys Power/Corner spontaneously (no bottleneck prompt), then notices
  the effect unprompted (pulls out harder, catches traffic sooner; lap delta
  counted) → Works if noticed at 1×/4× view; wrong if invisible — fix
  readability before adding more power tiles.

## Risks

- **First-slice pace dominance:** pre-servicing pace has no fuel/tyre
  downside yet, so pace may beat field buys every time. Cheapest sighting:
  first-buy share in the slice test; mitigation is one-shot parts priced in
  the ~3–6 min band, not a faked downside.
- **Dead-tile risk (Acceleration lesson):** a tile whose effect isn't wired
  or isn't visible ships as a money sink that teaches players upgrades lie.
  Sight it by the “notice unprompted” check above; wire or drop, never ship
  silently.
- **Income-step creep:** even capped steps can become the correct buy if
  priced inside the pace band. Sight it by first-buy share; the fence is
  slower payback by construction, verified per repricing.
- **Per-class complexity without payoff:** if per-class targeting needs
  wiring that slips, the fallback temptation is global pace — which erodes
  the class gap and suppresses passes. Prefer cutting the Rental tiles to
  reverting to global (recorded in the slice).
- **Ellipse transfer:** pass *rates*, lap deltas, and any field/pace pricing
  measured now are a legacy baseline only; re-judge bonus size, part
  balance, and station capacity when corner-complex generation lands.
- **Catalogue explosion (deferred, not avoided):** per-kart × per-part ×
  downsides later can become an unusable spreadsheet. Mitigation recorded
  here: class templates first, max 3 per-kart slots, one active part per
  slot, either/or choices — and only after baselines exist.
- **Reversal cost:** low for the slice (choice = spawn parameter + config
  values; pace tiles are data rows on existing attribute types if wired).
  Grows if class save-IDs/prices lock early or Stage-3 wear state lands in
  save data before the combined-vs-separate visit question is answered —
  keep slice values throwaway-tuned in config.
