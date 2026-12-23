# Pitstop Design

Status: decided (user confirmed direction, 2026-12-18)
Vision doc: [GameVision.md](GameVision.md) · Loop sequence: [CoreLoopDesign.md](CoreLoopDesign.md) · Catalogue: [UpgradeCatalogueDesign.md](UpgradeCatalogueDesign.md)

## Problem

How do automatic pitstops work in detail? When does a kart pit, what gets
serviced, how do the pit stations work, and what does the player see? The
direction is already decided (automatic only, fuel + tyres separate, no cash
cost, small field first), but the rules themselves are open: visit triggers,
top-up rules, empty-fuel behaviour, station layout, rejoin, and visible cues.

## Proposal

Build a **telemetry-first** pitstop system with **world-space wear cues** and
**deferred spatial stations**. Gauges and service progress are **only visible
while a kart is actually in the pit** — never on the track — to avoid clutter.
Everything else is config-driven.

Concretely:

1. Add fuel + tyre gauges to `Kart` (0–100, random ±8% at spawn so the field
   does not pit in lockstep).
2. Add a `PIT_ENTRY → PIT_STOP → PIT_EXIT` state chain in `RaceSimulator`,
   reusing the existing pit-exit merge (`PIT_EXIT`, `pit_lane_offset`,
   `pit_merge_distance`, `VehicleMergedFromPit`).
3. Stations are **abstract single-server queues** (counters with service
   times), not geometry. No spatial station positions yet.
4. `service_mode` config toggle: **strict** (service only what is over
   threshold) first, then **top-up** (also service the other system if below
   ~50%). Same code, config flip.
5. Wear shows as behaviour on the track: tyre cue = grey smoke + wide lines;
   fuel cue = amber sputter + shortening speed tail. Three cue stages at
   ~40/70/90% wear. **No gauge bars on track.**
6. In the pit, show: a per-station progress bar above the rig/crew box, and
   the kart's gauges (fuel + tyre) visible only while servicing. A small
   queue count may appear in the upgrades menu.
7. Pass-pay guardrail: tag pit-adjacent overtakes in the simulator and refuse
   to pay them in `Economy`.
8. Empty-fuel fail-safe: crawl at ~50% speed to pit entry, never dead-stop on
   the racing line.

## Player experience

- Moment-to-moment: the player watches wear build up (smoke, wide lines,
  slower pace) and sees a worn kart peel into the pit lane on its own. In the
  pit, a progress bar fills and the kart's gauges are visible. On rejoin, a
  merge pulse signals "fresh kart back on track."
- Session shape: first tests use 3–4 karts so per-station queues are visible
  without chaos. The player diagnoses which station is the bottleneck by
  watching the queue, then buys the matching rig/crew upgrade.
- Visible cue: wear behaviour before the pit; progress bar + gauges during
  service; merge pulse on rejoin. **No gauge clutter on track.**

## Core loop impact

Sits inside the earn → spend → grow loop as the **uptime cycle**: run → wear
down → automatic pit → fresh → run. Pit time = lost income (no laps = no
money), so uptime upgrades (tank, tyres, rigs, crews) pay in the same
currency: longer on-track earning time. Does not add a new loop.

## Pit upgrade branch (decided 2026-12-22)

The pit is a branch of the one upgrade tree, shaped as **one column per
service type plus a shared keystone** — the "repeating template per type +
cross-type gates" shape already decided in
[UpgradeTreeDesign.md](UpgradeTreeDesign.md) (decision 6). Scope is **fuel and
tyres only**; further service types are candidates, not designed (see open
questions).

All nodes are **global** (not per-class) and **one-shot** (`maxLevel` 1), so
today's "prerequisite bought at least once" check gates them with no data
change (`Scripts/UpgradeManager.gd:25`). They work on the abstract station
model: a "bay" is one more server in that service type's queue, not a place in
the lane (spatial stations stay deferred).

| Column | Nodes, in order | Effect |
|---|---|---|
| Fuel | Second fuel rig → Fast fuel crew → Third fuel rig | +1 fuel bay; fuel service time −25%; +1 fuel bay |
| Tyres | Second tyre crew → Quick tyre change → Third tyre crew | +1 tyre bay; tyre service time −25%; +1 tyre bay |
| Keystone | **Multi-service bay** — requires Fast fuel crew **and** Quick tyre change | One extra bay that accepts any service; a kart needing both is worked by both crews at once |

- The keystone cuts **dwell**, not queueing: a both-needing kart waits
  `max(fuel, tyre)` instead of `fuel + tyre` (roughly 5–8 sim-s instead of
  8–15). It is one bay, so the columns still matter and the split is never
  undone.
- Visible cue: two progress bars filling together above that bay.
- This is not the rejected "always combined visit": a visit still services only
  what is worn, and only a kart that needs both uses the keystone's parallel
  crews.
- The gate sits on the two speed nodes on purpose: "cross-trained crew" in
  plain words, and it needs real spend in both columns instead of one cheap
  node in each.
- Entry order stays **count → speed → keystone**, behind the same measured
  pit + queue trigger as the rest of Stage 3. Prices are set in the pit test.

## Decisions

- Decided (2026-12-22): **pit upgrades form one column per service type
  (fuel, tyres) plus a multi-service keystone gated by both speed nodes**, all
  global and one-shot. Reason: per-type columns keep each queue diagnosable
  (the player still sees *which* type is backed up), the keystone's value grows
  if more service types land later, and the split stays permanent instead of
  being a step the keystone undoes.
- Decided (2026-12-23): **the multi-service bay tops up the other service** at
  or below `topup_floor` (50%) when it is free. Replaces "only a kart that
  needs both uses the keystone": in a short test 0 of 8 natural stops needed
  both, so the bay sat unused. Normal bays stay strict.
- Decided: **automatic pits only** (kart pits itself) — already decided in
  CoreLoopDesign; no player pit-calling.
- Decided: **fuel and tyres are separate service tracks** — separate wear,
  separate stations, separate crews.
- Decided: **no cash cost in first tests** — time cost only (lost laps).
- Decided: **telemetry-first stations** — abstract queues, not geometry, until
  the visit histogram proves separation earns its keep.
- Decided: **`service_mode` config toggle** — strict (floor = 0) first, then
  top-up (floor ≈ 50%). Same code, config flip.
- Decided: **gauges hidden on track** — only visible while servicing in the
  pit. No gauge bars, rings, or HUD clutter during racing. (User decision,
  2026-12-18.)
- Decided: **pass-pay guardrail ships with the first pit build** — tag
  pit-adjacent overtakes, refuse to pay them. Today's `laps_completed == 0`
  check is insufficient for mid-race pit reordering.

## Alternatives considered

- **Spatial stations from day one (Option B from scope/risk lens)** —
  rejected for the first build: ~2–3× the work, station positions risk
  hard-coding today's ellipse, and the visit histogram must first prove
  separation earns its keep. Deferred until strict/top-up runs are done.
- **Predictive pit window + shortest-queue dispatch (Option C)** —
  rejected for the first test: earns its complexity only with bigger fields
  and colliding queues. Right second step, not first.
- **Gauges always visible (HUD rings per kart)** — rejected by the user:
  too much clutter on track. Gauges shown only during servicing.
- **Combined visits only (no separation)** — rejected as the default: the
  whole point of separate stations is to let the player invest in the actual
  bottleneck. Collapsing to combined is the fallback if ~every visit does
  both anyway.
- **Linear pit ladder** (split → more boxes → a box that does both) — rejected:
  a combined box at the end makes the split read as a toll you paid to remove
  unless it costs clearly more per bay, and a fixed ladder leaves no choice of
  which bottleneck to fix.
- **Shared trunk, then fork** (buy pit-building upgrades first, specialise
  after) — rejected: every player buys the same first nodes, so the queue they
  were watching stops pointing at their next buy.
- **Interleaved fuel/tyre ladder** (alternate nodes, must buy both to progress)
  — rejected: it forces spend on the branch that is not the bottleneck, which
  fights the decided "invest in the actual bottleneck".
- **Dead-stop on empty fuel** — rejected: a kart stopping on the racing line
  is a bug, not a design. Crawl to pit entry instead.

## Numbers / tuning

All values are **hypotheses to test**, live in `Resources/ConfigData`. None
are final.

| Name | Starting value | Why this starting point | What would move it |
|---|---|---|---|
| Fuel trigger threshold | ~20% remaining | Kart pits before running dry; leaves margin for queues | Raise if karts run dry; lower if they pit too often |
| Tyre wear trigger | ~80% worn | Visible degradation before the stop | Raise if karts pit with healthy tyres; lower if they spin out first |
| Fuel tank (Rental) | ~18 laps | Sport should cycle sooner (class difference visible) | Lengthen if no one pits; shorten if track empties |
| Fuel tank (Sport) | ~11 laps | ~2–3× earning rate means faster burn | Same as above |
| Tyre life (Rental, ellipse) | ~14 laps | Baseline for ellipse; corner-complex will be shorter | Re-judge on corner-complex circuits |
| Tyre life (Sport, ellipse) | ~9–10 laps | Faster cornering = more wear | Same as above |
| Fuel service time | ~4–6 sim-s | Dwell should cost ~one lap's earnings | Longer if stops are invisible; shorter if track empties |
| Tyre service time | ~5–8 sim-s | Tyre swap is the longer stop | Same as above |
| Total dwell | ~8–15 sim-s | Cost must be felt as missed laps | Move by laps/earnings missed |
| Top-up floor (strict run) | 0% (off) | Pure separation signal first | Flip to ~50% for the second run |
| Top-up floor (top-up run) | ~50% | Tests opportunistic top-up | Raise if too many both-visits; lower if too few |
| Spawn gauge variance | ±8% | Prevents synchronised pitstops with 3–4 karts | Increase if lockstep; decrease if random-looking |
| Empty-fuel crawl speed | ~50% of racing speed | Kart reaches pit without stopping on track | Adjust if crawl is too slow to reach pit |
| Pass-pay pit cooldown | ~3 sim-s after merge | Suppresses reordering passes | Raise until no paid pit-adjacent pass remains |
| Pit+queue share trigger | ~10–15% of earning time | Stage-3 unlock gate from CoreLoopDesign | Lower/raise by observed queue pain |
| Service queue cap | ~2–3 per station | Smallest setup where a queue can be seen | Add station only when queue is observed |
| Service speed step (per column) | −25% service time per node (hypothesis) | Must be felt as fewer queue laps, not measured in seconds | Make it smaller if stops feel instant; larger if a queue persists after the node |
| Multi-service bay dwell | `max(fuel, tyre)` instead of `fuel + tyre` (~5–8 sim-s) | The keystone must read as a visibly shorter stop | Change if both-needing visits turn out rare, so the bay rarely pays |

## Non-goals

- No spatial station geometry in the first build (abstract queues only).
- No crew animation or station art in the first build.
- No service-speed or extra-box upgrades before the Stage-3 pit + queue
  trigger fires (they are now defined in the branch above, still gated by it).
- No repair, cleaning or other service types in this build — candidates only
  (see open questions).
- No per-kart upgrade pages or per-kart gauges on track.
- No cash cost or repair bill in first tests (time only).
- No player-called pitstops or pit-wall babysitting. The player never decides which
  kart pits or when; acting on a stop already in progress is allowed (see
  [PitTapDesign.md](PitTapDesign.md), draft).
- No station positions baked into today's ellipse (use lap fractions when
  stations are added).

## Open questions

- Station layout and capacity: where fuel rigs and tyre stations sit along
  the pit lane so routing between them does not block the lane. Deferred
  until strict/top-up runs are done.
- Visit-type distribution: will strict mode produce enough fuel-only and
  tyre-only visits to justify separate stations? Measured in the pit test.
- Queue behaviour: should a both-needing kart hold the lane between stations
  or release it? Test with 3–4 karts.
- Station capacity as a field-size limit: do queues dominate before the
  circuit does at 4 karts?
- Wear rates on corner-complex circuits: all numbers above are ellipse
  baselines; re-judge when corner-complex generation lands.
- Whether the marshal board (Option 3 from player-feel lens) is needed: test
  whether world-space cues alone are readable at 4×.
- **Candidate future service types: repair and cleaning** (raised by the user
  2026-12-22, not in `TODO.md`, not designed). If either lands it becomes a new
  column in the same branch; the keystone then reads "depth in any two
  columns" rather than "fuel + tyres". Do not design for them until a wear or
  work source exists for them.
- Whether the keystone is worth its price: it only pays on both-needing
  visits. If those stay rare in the pit test, either cut it or move its value
  to queue smoothing (any bay takes any kart).
- Whether players later want to pick which bay is the multi-service one (a
  per-bay property) instead of one global keystone — revisit only if the
  single keystone bay is too small an effect to notice.

## How we'll know it works

- Hypothesis: strict mode produces meaningful separation → Check: 10-minute
  run, count visits by type. Works if fuel-only and tyre-only visits are
  common; wrong if ~every visit is "both" (collapse to combined).
- Hypothesis: pit+queue time stays under ~15% of earning time → Check:
  logged share per kart. Works if under threshold; wrong if one station
  dominates and shows exactly which one.
- Hypothesis: wear reads as behaviour before pitting → Check: player can say
  why a kart pitted (wide, smoky, slow) with no HUD reading.
- Hypothesis: no paid pass is pit-adjacent → Check: logged
  `OvertakeCompleted` events with pit flag; none should be paid.
- Hypothesis: gauges-not-on-track avoids clutter → Check: player does not
  report missing information; in-pit gauges are sufficient for diagnosis.
- Hypothesis: count before speed → Check: buy order in the pit test; works if
  bay nodes are bought before speed nodes in each column, and if the column
  bought matches the queue the player was watching.
- Hypothesis: the keystone pays for itself → Check: share of both-needing
  visits and measured dwell on that bay. Works if both-visits are common and
  the stop visibly shortens; wrong if they are rare — then cut it or convert
  it to queue smoothing.

## Risks

- **Synchronised pitstops:** 3–4 karts bought/serviced together may pit
  together and empty the track. Mitigation: ±8% spawn variance + monitor
  simultaneous pits in logs.
- **Pit-reordered passes paying out:** today's `laps_completed == 0` check
  does not cover mid-race pit reordering. Mitigation: tag pit-adjacent
  overtakes in the simulator, refuse to pay them.
- **Separation that never separates:** if visit rules always service both
  systems, fuel-only/tyre-only stations are just extra detours. Mitigation:
  measure visit types; collapse to combined if needed.
- **Station routing gridlock:** deferred (no spatial stations in first build).
- **Ellipse transfer:** all numbers are legacy baselines; re-judge on
  corner-complex circuits.

## Handoff note

**Decided:** automatic pits, separate fuel/tyre tracks, no cash cost, strict
vs top-up toggle, gauges hidden on track (visible only in pit), telemetry-first
stations, pass-pay guardrail, empty-fuel crawl, and the pit upgrade branch
(one column per service type + multi-service keystone gated by both speed
nodes, all global and one-shot).

**Still open:** station layout, visit-type distribution, queue hold/release,
station capacity as field-size limit, wear rates on corner-complex, marshal
board need, whether the keystone pays, and repair/cleaning as candidate future
service types.

**Doc:** `Design/PitstopDesign.md`

**Next step (separate):** create an execution plan for the pitstop build, then
run the orchestrator on it.