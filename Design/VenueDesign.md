# Venue Design

**Status:** draft — first axis decided (capacity hosting, user pick A, 2026-12-22); scope and entry details proposed for confirmation.
**Vision doc:** [GameVision.md](GameVision.md)
**Related:** [CoreLoopDesign.md](CoreLoopDesign.md) · [UpgradeCatalogueDesign.md](UpgradeCatalogueDesign.md) · [UpgradeTreeDesign.md](UpgradeTreeDesign.md) · [TrackIncomeDesign.md](TrackIncomeDesign.md) · [PitstopDesign.md](PitstopDesign.md)

## Problem

The track owner spends on karts, pace parts, fuel, tyres, and pit operations, but nothing in the upgrade tree owns the *place* around the track. The venue should feel like a real circuit people attend, and spending on it should give the player more to watch — without that spend becoming a second income spine, and without gating the basic readability cues that are already planned as free feel additions (spotlight pulse, slide trails/corner scars, one-line marshal board, reacting marshals/crowd).

Today (facts, checked): no venue/facilities branch exists; attendance/gate receipts is a deferred candidate only; grandstand and sponsor-board income tiles are cut; the field cap is ~8 karts in tests; D1 will add corner complexes and a garage/pit building; the free feel cues are planned but not yet wired.

## Proposal

Adopt **capacity hosting** as the first venue axis: the venue's hosting capacity decides how many karts the circuit can hold. Spending raises that cap in tiers. It buys field size, not a rate multiplier, so it cannot become a second income spine. Spectacle tiers (lights, PA, crowd density, marshal coverage) are the second venue axis and only enhance the free cues; corner stands and attendance stay deferred.

## Player experience

- Moment-to-moment: the player watches the field grow as capacity tiers land; more karts means more passes, more mistakes, and more pit activity to watch. Between races, the next buy is "room for more karts" rather than another rate multiplier.
- Session shape: first minutes — field and pace decisions stay first; mid-game — once the cap binds, capacity becomes a real choice; long-term — spectacle tiers add venue feel, and attendance may land later as a separate system.
- Visible cue: more karts on track and a fuller field; a "capacity reached" state when the cap binds. No change to individual kart speed, grip, or wear.

## Core loop impact

Strengthens the spend joint with a growth-forced buy: money becomes more karts, which becomes more earning and more racing to watch. It does not add a new loop, a rate multiplier, or a player-called pit. It sits beside the field/class axis (buying a kart) without replacing it: class choice decides *which* kart, capacity decides *how many*.

## Decisions

- Decided (user, 2026-12-22): **first venue axis = capacity hosting** (option A) — because it is forced by real growth, reads as a venue decision ("can this place host 16 karts?"), and stays a cap rather than a multiplier.
- Decided: **free feel cues stay free** — spotlight pulse, slide trails/corner scars, marshal board, and reacting marshals/crowd remain baseline cues; no venue purchase may gate them.
- Decided: **no race-stat or rate changes** from venue spend — capacity changes how many karts can be on track; spectacle tiers change presentation only.
- Proposed (for confirmation): **capacity is per-circuit in first tests** — a moved-to circuit starts at the base cap, because hosting is place-specific. Global venue reputation is the alternative if circuit moves feel punishing.
- Proposed (for confirmation): **entry only when the cap repeatedly binds** — after the Stage 1 mixed-field and Stage 2 pass-pay baselines, so capacity does not distort early mix/pace measurements.

## Alternatives considered

- **Spectacle tiers first** (lights/PA/crowd/marshal coverage) — rejected as the *first* axis: lowest risk and very visible, but it is presentation-only and leaves the growth-forced field-cap question unanswered. Kept as the second venue axis.
- **Corner stands** (purse carved from the pass band) — rejected for now: needs D1 corners and a strict carve rule, and risks leaking into a second income spine. Deferred behind D1 + pass-pay baseline.
- **Attendance/gate receipts** — rejected for the first slice: strong ownership fantasy, but snowball risk, high reversal cost, and D1/crowd-art dependency. Recorded as a deferred candidate with its trigger.
- **Free venue cues only** — rejected as the whole branch: it may leave late-game money with no spend path; the free cues are the baseline, not the upgrade area.
- **Repeatable vanity sink** — not the first axis: valuable for late-game money absorption, but least likely to be noticed and hardest to price. Convert one spectacle tier to repeatable levels later if surplus cash becomes real.

## Numbers / tuning

All values are **hypotheses to test** (unmeasured). They belong in `Resources/ConfigData` / the upgrade database, never hard-coded, never final from this doc.

| Name | Starting value or range | Why this starting point | What would move it |
|---|---|---|---|
| Base field cap | ~8 karts (existing test cap) | Matches the current test field and keeps early mixes readable | Raise if early fields feel empty; lower if overcrowding appears |
| Capacity tier size | +4 karts per tier (8 → 12 → 16 → 20/24) | Big enough to feel like a real hosting decision, small enough to price between kart buys | Adjust by observed pass rate and queue pressure |
| Tier price | Above a kart in the same price band (hypothesis) | Capacity must not undercut buying another kart of the right class | Reprice if capacity takes > ~70% of first buys or is bought before any kart in the same band |
| First-buy dominance trigger | Investigate/reprice if one tile takes > ~70% of first buys | One tile always bought first = no real choice between axes | Reprice the dominant tile or its neighbours before adding tiles |
| Overcrowding check | Per-kart pass rate should not fall after a tier (hypothesis) | More karts must add racing, not dilute it | Lower tier size or add pit capacity if per-kart passes drop |
| Entry trigger | Repeated cap hits, after Stage 1/2 baselines | Capacity is dead spend until the cap binds and the core loop is measured | Lower if players ask for more karts earlier; raise if it distorts mix/pace tests |

## Non-goals

- No race-stat changes (speed, grip, uptime, wear) from venue spend.
- No uncapped income multipliers and no sponsor-board income tiles.
- No gating of the planned free cues.
- No per-kart or per-class venue tiles in first tests.
- No track surface/layout changes or hand-authored tracks.
- No attendance/gate income before D1 corners, crowd visuals, and an attendance curve exist.
- No capacity tier before the field cap repeatedly binds.

## Open questions

- Scope: per-circuit vs global venue reputation — proposed per-circuit for first tests; confirm before implementing.
- Tier sizes, count, and cost curve — hypothesis; set in the capacity test.
- Whether capacity should interact with pit operations (more karts imply more pit demand) or stay independent — decide when pit baselines exist.
- Whether "capacity reached" should be a visible UI cue or only an observed queue — belongs to the UI pass.
- Whether one spectacle tier should convert to repeatable levels as the late-game sink — links to the open "non-income repeatable sink" question in [UpgradeTreeDesign.md](UpgradeTreeDesign.md).
- Attendance/gate receipts — deferred candidate; trigger: D1 corners + crowd visuals + an attendance curve that does not snowball. Recorded here so it is not re-proposed as a first slice.
- Menu grouping for fix-it vs power — inherited from [UpgradeCatalogueDesign.md](UpgradeCatalogueDesign.md); capacity is a fix-it/growth buy, spectacle is plain power.

## How we'll know it works

- Hypothesis: capacity tiers are bought when the cap binds, not instead of class upgrades → Check: first-buy share and purchase order across the shop → Works if capacity buys happen after repeated cap hits and share stays spread; wrong if capacity dominates first buys or is bought before any kart in the same price band.
- Hypothesis: more karts add racing without diluting it → Check: passes per minute and per-kart pass rate before/after a tier → Works if both rise or hold; wrong if per-kart pass rate falls.
- Hypothesis: capacity reads as a venue decision, not a disguised income tile → Check: short player read after a tier → Works if they say "I needed room for more karts"; wrong if they say "it pays for itself" or cannot name the effect.
- Hypothesis: spectacle tiers (second axis) are noticed without clutter → Check: player names a pass/crash moment made clearer by lights/PA/crowd at 1× and 4× → Works if noticed unprompted; wrong if invisible or if readability complaints appear.

## Risks

- **Overcrowding:** more karts can reduce per-kart pass rate and turn the field into noise. Sight it by per-kart passes; mitigate with tier size and pit capacity.
- **Dominance:** if a tier is cheaper than a kart in the same band, capacity becomes a forced buy. Sight it by first-buy share; reprice before adding tiles.
- **Circuit-move reset:** per-circuit capacity may feel punishing on a move. Mitigate by making the first test per-circuit and revisiting global reputation if moves feel bad.
- **Attendance creep:** attendance is a deferred candidate; adding it too early risks a second income spine. Keep it behind its trigger and out of the first slice.
- **Ellipsis transfer:** capacity numbers measured on today's track are a legacy baseline only; re-judge tier size and price when D1 corner complexes land.

## Handoff note

**Decided:** first venue axis = capacity hosting (user pick A, 2026-12-22); free cues stay free; no race-stats or rate changes from venue spend. **Still open:** scope (per-circuit vs global), tier sizes/costs, pit interaction, UI cue, repeatable spectacle sink, and attendance trigger. **Doc:** `Design/VenueDesign.md`. **Next step (separate):** confirm the proposed scope/entry details, then an execution plan for the capacity tier and its measurement harness — not done here.