# Core Loop Design

Status: decided — loop sequence (user picked option 1, 2026-12-06), plus follow-up
decisions on running format, automatic pits, and fuel (2026-12-06). Tuning and
sub-choices below marked open/assumption are **not** final decisions.
Vision doc: [GameVision.md](GameVision.md) · Track/kart shape: [ThreePathCruiseDesign.md](ThreePathCruiseDesign.md) (former: [HybridRubberLeashDesign.md](Archive/HybridRubberLeashDesign.md))

## Problem

How does the idle track owner earn money, decide what to buy next, and keep
having something worth watching and deciding from the first minute through
growing the field/track, moving to bigger circuits, and prestige — instead of
just watching a per-lap money counter tick up?

Today (placeholder, per the vision doc): 1 money per lap, global speed/income
upgrades, and a boost-button click. None of that pays the player for the thing
the vision says to watch first — clean overtakes — and identical karts may not
pass often enough to measure a pass-based income anyway.

## Proposal

Build the loop in this test sequence — smallest test first, expensive parts later:

1. **Mixed field first (buy the mix, lite).** The player chooses the next kart —
   a cheap Rental or a costlier, faster Sport Kart — and sees it join the track
   from the pit lane. Example: tomorrow's Sport Kart catches a Rental into a
   hairpin, brakes later, and gets past. No driver-management screens in this
   stage; driver traits are background variety (why two similar karts take
   different lines), not a purchase yet.
2. **Then clean-pass pay.** On top of a modest base income, a finished clean
   pass pays a visible bonus — the money moment happens on screen, at the pass.
   A mistake by itself pays nothing; if the kart behind undercuts it cleanly,
   that pass can still pay. Success is measured, then the bonus size is tuned.
3. **Then automatic servicing — the track stays infinite.** Running is continuous
   (no heats, no finish, the field never closes). When fuel/tyres run down, the
   kart pits itself: no player button, no cash bill, cost is time off track.
   Example: your Sport Kart burns fuel faster and slides wider every lap, pulls
   in on its own, and rejoins fresh while a Rental laps on. Fuel and tyres are
   **separate service tracks** — separate wear, separate pit stations, separate
   crews — so the owner's investments can differ: more/faster fuel rigs, more/
   faster tyre crews, bigger tanks, tougher tyres. Every one of those upgrades
   pays in the same currency: less time lost to servicing queues and stops,
   i.e. longer on-track earning time. A kart services what is worn (fuel only,
   tyres only, or both); when each gauge triggers a visit, and whether the
   other system is topped up opportunistically, is a test question below.
   Test guardrail: a pass created only by pit entry/exit reordering must not
   pay the clean-pass bonus.
4. **Deferred: track-building, circuit moves, prestige, and show races.** A short
   grid race with a finish (the “show race” idea) is liked but **not a priority
   now** — revisit later, only if continuous running leaves a proven need for a
   finish-line climax. Track/circuit/prestige revisit only when
   (a) the automated generator can make at least two clearly different
   corner-complex circuits, (b) the mixed field already makes readable passes,
   and (c) players actually hit a field-size cap and want another circuit.
   Until then, at most a preview/locked “next circuit” button to gauge demand.

Design for the future shape throughout: several vehicle classes sharing one
generated corner-complex circuit (esses, chicane, hairpin, carousel). Today's
ellipse is a measuring stand-in, never the thing being balanced for.

## Player experience

- Moment-to-moment: watch for passes and mistakes (the paid moments); between
  them, decide the next purchase — another kart, a better class, a fuel/stint
  upgrade, or saving for one. Pitstops need no click and no babysitting: worn
  karts pit themselves and come back fresh. Early click, if kept, is a hypothesis
  to test later (tow a spun kart / send the next kart out), not decided here.
- Session shape: first minutes — send karts out, see a first pass, buy a visible
  kart joining from the pits. Mid-game — a mixed field produces regular passes,
  stints cycle through automatic pitstops, and the choice is mix, class, and
  stint length, not only “+speed”. Long-term (deferred) — bigger circuit, then
  prestige, then grow again; a show race is a later candidate, not a priority.
- Visible cue: the pass popup/earnings at the corner where it happened, the new
  kart physically merging from the pit lane, and wear showing as behaviour —
  earlier braking, wider lines, smoke — before a kart pits itself. If the player
  only watches the money counter, the design has failed — see “How we'll know it works”.

## Core loop impact

Strengthens the vision loop (watch → earn → spend → grow → prestige) at the
earn/spend joint. Replaces, in test form, two placeholders: per-lap-only income
(now base + clean-pass bonus) and the abstract “Extra Car” upgrade (now a
visible next-kart choice). Adds a servicing cycle inside the loop (run → wear
down → automatic pit → fresh → run) that gives spend a new job — longer stints
and faster service mean more earning time — without adding a new loop or any
player pit decisions. Circuit/prestige stages of the vision loop are unchanged
but explicitly deferred behind triggers above; the track runs infinitely.

## Upgrade axes map (brainstorm candidates — not a decided catalogue)

Every candidate axis buys pace, uptime, or income rate — and should answer a
problem the player can *see* (a procession with no passes, a queue at the tyre
station, a kart sliding wide on worn tyres). Scope direction (decided
follow-up): kart-specific upgrades (pace parts, kart fuel/tyre fitments) default
to **per-kart or per-class/type**, because two karts of the same type can be
built differently (one fast, one long-stint) and part names can be fun or
realistic per type — e.g. “carbon brake pads”, “oversized tank”. Shared/global
scope is reserved for things that truly are shared: pit stations/crews, track
surface/layout, and any income-rate upgrade. Nothing below is in the first
tests except the next-kart choice; per-kart upgrade pages stay out until after
the mixed-field and pass-pay baselines.

Two purchase motivations (decided follow-up, as amended by the owner):

1. **Fix-it upgrades** answer a bottleneck you just watched. Example: the Sport
   Kart keeps sliding wide and pitting for tyres, and the tyre-side queue is
   long — so the natural buy is tyre durability or a second tyre crew. If
   instead racing is clean but nobody can pass, the natural buy is brakes/grip
   or another class of kart. The menu should make these easy to spot when the
   track is already showing the problem.
2. **Plain power upgrades** need no problem to fix: top speed, acceleration,
   engine/brake parts are bought because faster is its own reward in an
   incremental game. Their payoff must still be *visible* — the kart pulling
   harder out of the hairpin, catching the Rental sooner, lap times dropping —
   not only a bigger number in a menu. Their tension is consumption: more
   power burns more fuel, wears tyres faster, and invites more mistakes.

| Axis group | Candidate upgrades | Buys | Visible problem it answers |
|---|---|---|---|
| Pace parts | Top speed, acceleration, braking, grip, turn rate (stats the sim already has) | Pace | Processions, nobody can pass / laps too slow |
| Fuel system | Tank size, fuel efficiency | Uptime | Frequent fuel pits, fast class always off track |
| Tyres | Durability, grip retained when worn | Uptime + pace retention | Smoking/wide karts, constant tyre pits |
| Pit operations | Fuel rigs and tyre crews (count), fueling speed, tyre-swap speed, service boxes | Uptime | Queues at one station type, long stops |
| Driver/staff (later candidate) | Consistency, corner confidence/aggression, spin-recovery speed | Uptime + passes | Constant spins, tame or chaotic driving |
| Track surface/layout (later) | Corner width, runoff/recovery, surface grip | Passes + uptime | Single-file corners, long spin recoveries |
| Field/class | Add a kart, upgrade a kart to next class, class-only tunes | Income + mix | Empty track, nobody to overtake |
| Income/spectacle (candidates, dominance risk) | Base pay rate, clean-pass bonus value, grandstand/sponsor boards | Income rate | Good racing that pays too little |
| Meta (deferred) | Offline rate, automation, prestige perks | Pacing | Nothing to do while away; prestige reset |

Deliberate tensions to preserve (hypotheses to test, not rules yet): pace parts
burn more fuel, wear tyres faster, and invite more mistakes; an aggressive
driver creates paid passes and also spins and wear. An axis with no downside
and the best payback will simply be bought first every time — watch purchase
choices, not just numbers. Balance is expected to be a lot of ongoing work
(decided follow-up): compare each upgrade's payback (cost vs extra pace/uptime/
income it measurably buys), watch which axis players buy first every time, and
adjust cost/effect/downside until real choices exist between axes — a starting
number is never a final number.

## Decisions

- Decided: **sequence — mixed field first, clean-pass pay second, track/circuit/prestige deferred** — because pass pay alone might measure almost nothing on identical karts today, while the mixed field + pit spawn are needed for the future design anyway; balancing a circuit move on the ellipse would be thrown away when the generator lands.
- Decided: **the paid spectacle is the clean pass** (watch priority #1), on top of a modest base that keeps money moving in traffic — because the player must be paid for what they are meant to watch.
- Decided (follow-up): **running stays infinite/continuous for now.** No heats or finish line as the game shape. A show race is liked but not a priority — later candidate only.
- Decided (follow-up): **pitstops are automatic only.** The kart/driver pits itself at a threshold; the player never calls karts in. Babysitting pitstops belongs to a strategy simulator, not this incremental game — and would break at 4× speed with a growing field.
- Decided (follow-up): **fuel is in scope** as a consumable, because it unlocks fuel-related upgrades whose incentive is karts staying on track longer and therefore earning more. Exact counters, costs, and catalogue stay open below.
- Decided (follow-up): **fuel and tyres are separate service tracks** — independent wear, separate pit stations (fuel rigs vs tyre crews), and separate upgrades around each (station count, service speed, and consumable endurance: tank size/efficiency, tyre durability). The owner invests in whichever bottleneck the field actually hits; they still never call a kart in.
- Decided (follow-up): **kart upgrades default to per-kart or per-class/type scope** (variety between individual karts, fun/realistic part names), with global scope only for shared things (pit operations, track, income rate). Exact scope per axis and the UI for it stay open; no per-kart pages in the first tests.
- Decided (follow-up): **balance will be a lot of ongoing tuning** — payback comparisons and observed purchase choices, revisited per axis, rather than one-time numbers.
- Decided (follow-up): **two upgrade motivations coexist** — fix-it upgrades that answer a watched bottleneck (tyre queue, fuel stops, processions), and plain power upgrades (speed, acceleration, parts) bought because faster is its own reward. Neither gates the other; power pays visibly in pace and costs fuel/tyres/mistakes.
- Decided (follow-up, 2026-12-22, after a 3-lens panel): **ownership income source — work-scaled pit-lane takings**, paid when a kart leaves the pit building after a completed automatic service, proportional to the work done since its previous service; no fixed fee per visit, so endurance upgrades never cut income. Lands with Stage 3 and the D1 garage. Doc: [TrackIncomeDesign.md](TrackIncomeDesign.md).
- Decided (2026-12-22, C0): **base pay is per distance ("track usage fee")** — each completed lap pays `base rate × circuit lap length`, handed over at the lap line. A longer circuit pays proportionally bigger laps but takes longer, so income per minute stays circuit-length neutral; faster classes cover more distance per minute, so class speed sets the base earning gap with no per-class base multiplier in the first test. Pit-lane takings follow the same distance measure.

Prototype assumptions for the first tests (defaults to test, **not** final):

- No cash repair bill in the first tests: a spin costs earning time while the kart recovers. Revisit only if that time-loss proves invisible in income. Automatic servicing is likewise time-only (no per-stop cash charge) in its first test.
- Servicing is switched on only after the mixed-field and clean-pass baselines exist, and is first tested small (3–4 karts, e.g. one fuel rig and one tyre station) so per-station queues are visible without chaos. A visit services the worn system(s); whether a second, healthier system is topped up opportunistically (and at what threshold) is part of the test — if every visit always does both, the station separation earns nothing and must be re-judged.
- No driver screens, per-kart upgrade pages, drafting, offline earnings, circuit move, prestige, or show race in the first tests.
- First mixed-field test compares income per racing minute between classes, so a faster class or a longer lap does not win by lap-counting alone. Base pay is decided as per distance, handed over at lap completion (see Decisions).

## Alternatives considered

- Show pays alone, on today's identical field — rejected as the *first* test: passes may be too rare/messy on the ellipse, giving a false negative. Retained as stage 2 once a mixed field exists.
- Full race-card / driver management as the spine (buy and train driver traits) — rejected for now: spreadsheet risk, payoff delayed by laps, drifts toward team-owner fantasy. Traits stay background variety until the lite version works. (2026-12-25: team-wide driver upgrades are now allowed, see [DriverUpgradesDesign.md](DriverUpgradesDesign.md); driver screens stay rejected.)
- Build the place first (track features, capacity, circuit move as the main purchase) — rejected for now: highest scope risk, and any balance done on the ellipse is redone for corner-complex circuits. Revisit triggers in Proposal.
- Repair bills for crashes — rejected for the first tests only: charging the owner for AI mistakes punishes watching priority #2 (visible mistakes). Cost is lost earning time; a bill can return if time-loss is invisible.
- Player-called pitstops (call each kart in, manage fuel/tyres) — rejected: pitstops were always meant automatic; calling pits turns an incremental watch-and-buy game into pit-wall babysitting, worst at 4× speed and with 8–16 karts.
- Discrete heats as the whole game (grid → laps → finish purse → repeat) — rejected for now: dead time between heats, missed finishes while away, and payout/save/offline lock-in. The finite-lap “show race” survives only as a later, non-priority candidate inside continuous running.
- Tyres-only wear (no fuel) — rejected as the sole consumable: fuel is wanted precisely because it unlocks fuel-related upgrades tied to on-track earning time. Tyre wear still matters as the *visible* sign of a kart running down.
- One combined service visit (always fuel + tyres together) — rejected as the default: separate stations only matter if a kart can service fuel only, tyres only, or both, and only then can the owner invest in the actual bottleneck (fuel rigs vs tyre crews). Combined visits remain the fallback if the pit test shows separation only adds detours.
- Driver/kart characters as paid re-rolls — deferred with driver management above.
- Keep the placeholder (per-lap income + global upgrades + boost click) — rejected: the vision already labels these placeholders, and they never pay for watching a pass.

## Numbers / tuning

All values are **hypotheses to test**, live eventually in `Resources/ConfigData` / the upgrade database — never hard-coded, never final from this doc.

| Name | Starting value or range | Why this starting point | What would move it |
|---|---|---|---|
| Pass-bonus share of income | Test band ~10–25% of income; treat ~40–50% as a ceiling to investigate | Bonuses must be noticeable but stay a minority over the lap base (panel range was 10–40%; start low) | Move up if players can't see/feel pass money; move down/remove if bonuses dominate, farm, or spam |
| Pit-lane takings share of income | ~10–20% (hypothesis; lands with Stage 3) | Visible facility income at the garage without rivalling base pay or pass bonus | Raise if players do not notice the garage payout; lower if takings dominate or push pass share under ~10% |
| Base-pay rate per distance | `rate × lap length`; no fixed number yet (hypothesis: tune so a Rental earns ~1/4.8 of an F1 per minute on Mugello, matching the A3 lap ratios) | Circuit-length neutral; class speed sets the earning gap | Raise/lower against the class earning band and pass-bonus share |
| Paid passes per kart per lap | No cap (was max 1 until 2026-12-23) | With a cap, most overtakes paid nothing and pay looked random to the player | Lower pay per pass or raise base pay if passes dominate income |
| Test field | 2 classes only (Rental, Sport); start 3 Rentals, test cap ~8 karts | Smallest field that can produce class-difference passes | Raise cap only if density stays readable |
| Sport Kart earning rate | ~2–3× a Rental per racing minute (hypothesis) | Better class should feel exciting without instantly replacing the field | Lower if everyone saves for Sport and ignores Rentals; raise if nobody wants it |
| Sport Kart cost | ~8–15× first Rental, payback ~4–6 min (hypotheses) | Comparable to the earning gap so “cheapest kart” is not automatically correct | Reprice if cheapest always pays back fastest, or if Sport lands after boredom |
| Laps between automatic services | Panel hypotheses differed: Rental ~15–25, Sport ~10–16 laps (measure; do not lock) | Sport should cycle sooner so class appetite for pits is visible in one session | Lengthen if a third of the field is routinely in pits; shorten if nobody pits in a session |
| Pit dwell | Roughly one lap's earnings in lost time, ~8–15 sim-seconds as a starting hypothesis | Cost must be felt as missed laps/passes, not measured in wall-clock seconds | Move by laps/earnings missed; longer if stops are invisible, shorter if the track empties |
| Fuel-upgrade payoff | No number yet — set in the pit test (e.g. laps per stint gained and/or pit seconds saved per level) | The upgrade must buy measurable on-track earning time | Reprice/retarget if players always buy it first, never buy it, or gains are invisible |
| Stations in first pit test | 1 fuel rig + 1 tyre station for 3–4 karts (hypothesis) | Smallest setup where a per-station queue can exist and be seen | Add a station/crew only when its queue/retry laps are actually observed |
| Crew/station upgrade effect | No number yet — set in the pit test (e.g. service seconds saved, or queue laps avoided per added station) | Crew upgrades must buy uptime, like endurance upgrades | Retarget if players cannot tell which station bottlenecked, or always buy one type |

## Non-goals

- No manual driving, rivals/rival teams, realism goals, or hand-authored tracks.
- No player-called pitstops, pit-wall alarms, or fuel/tyre micromanagement — servicing is automatic.
- No discrete heats/show races as the current game shape (show race is a later candidate only).
- No full five-class catalogue, driver screens/training, or per-kart upgrade pages in the first tests.
- No track-building choices, circuit moves, prestige, offline income, or save migration in the first tests.
- No roguelite runs (vision: may be revisited later, not part of this design).

## Open questions

- Exact pass-bonus amount against base pay, now that every on-track overtake pays (no cap since 2026-12-23).
- Do crashes ever carry a cash cost, or is lost earning time the whole cost? (First tests: time only.)
- Early click: tow-the-spun-kart / send-out, a click aimed at a forming battle, or retire the click once purchases take over?
- Full upgrade catalogue beyond “next kart”: **decided in [UpgradeCatalogueDesign.md](UpgradeCatalogueDesign.md) (2026-12-10)** — narrow phased core (~15 types): field/class + per-class pace (Power/Corner collapsed) now, tank/tyre durability + rig/crew count global at Stage 3 behind a measured pit-time trigger, at most 2 capped slow-payback income steps, driver/track/meta deferred; recorded cuts include the repeatable flat income stack, sponsor income multipliers, duplicate global speed tiles, and bare single-stat shop tiles. What stays open there: base-pay measure gating the income step, part naming/splitting, and later per-kart slots (max 3) after baselines. The axes map above remains the candidate record.
  - **Update (2026-12-16, see `Design/UpgradeTreeDesign.md`):** ~15 types and the five-class assumption are **Stage-1 slice counts**, not end states. End goal is 20+ kart types with a PoE-style fog-of-war tree UI; per-type pages rejected; 2-class *test* scope stays small.
- Circuit move: when (triggers above), and what carries over? Panel hypothesis, *not decided*: karts/drivers/unlocks carry, old track-specific upgrades do not.
- Prestige: what resets, what is kept/granted, and when? Panel hypothesis, *not decided*: reset money/karts/circuit tier/track upgrades; keep unlocks and perks.
- Fuel/tyre visit rules: when does each gauge trigger a visit (fuel only / tyres only / both), when is the healthier system topped up opportunistically so a kart does not pit again next lap, and what happens at empty fuel — coast in, stop, or never quite reach empty?
- Station layout and capacity: where fuel rigs and tyre stations sit along the pit lane so routing between them does not block the lane; how many of each before queueing needs staggering (stations may be the field-capacity limit before the circuit itself is)?
- Station/crew upgrade catalogue, per system: fuel tank/efficiency and tyre durability (endurance side), rig/crew count and service speed (station side); which exist, per-kart/class/global, and at what prices?
- Show race (later, not a priority): is it ever added, how do spread-out karts form a grid honestly, and how small must a results bonus be next to pass pay?
- Game-feel additions (panel shortlist, none decided): spotlight pulse at passes/pit merges (top candidate — cheap, fixes silently-waiting bought karts), fading slide trails/corner scars, one-line marshal board, reacting marshals/crowd. Test one at a time so the pass-pay measurement stays clean.
- Session length, offline progress, saving, presentation, and endgame. Continuous running is decided for now; offline treatment of a continuous field is *not* decided (panel hypothesis: average earnings while away).

## How we'll know it works

Measured counts first (passes per minute, income split lap-base vs pass-bonus, popups per second); watching behaviour second. All numbers below are checks, not hopes.

- Hypothesis: a mixed field races more readably than identical Rentals → Check: 5 min all-Rental vs 5 min mixed, count clean passes/minute; player chooses at least one purchase for a track reason (“the Sport will make passes”) and watches the result → Wrong if: passes don't rise, field is unreadable, or cheapest kart is always the pick.
- Hypothesis: pass pay makes the player watch the pass, not the counter → Check: pass bonus off 5 min vs on 5 min on a mixed field; bonus stays in/near the test band, no more than ~1 visible paid moment per second at test speed → Wrong if: player watches only the HUD money label, farms one fast + slow karts, or bonuses exceed the ceiling.
- Hypothesis (later, separate): a simple click entertains early without becoming a chore → Check: player uses it when a pass/spin is forming, then stops needing it after first purchases → Wrong if: they click only on cooldown, or never use it.
- Hypothesis: automatic servicing reads as wear, not as a random stop → Check: 3–4 karts, wear on ~20 min after pass-pay baseline; player can say why a kart pitted by watching it (wide lines, smoke, fading pace), and we count laps between services, share of field in pits, and retry/queue laps → Wrong if: stops look like bugs, nobody pits, or roughly a third of the field is routinely off track.
- Hypothesis: fuel upgrades sell *uptime* → Check: offered alongside a plain income/speed upgrade, player picks a fuel/stint upgrade at least sometimes for a track reason (“it stays out longer”) and measured laps-per-stint / earnings-per-minute actually rise → Wrong if: always or never bought, or the gain is invisible in counts.
- Hypothesis: separate fuel/tyre stations let the owner invest in the real bottleneck → Check: in the pit test, count queue/retry laps *per station* and visits by type (fuel only / tyres only / both); player buys the matching station/crew upgrade for the observed bottleneck and that queue falls → Wrong if: nearly every visit does both anyway (separation earns nothing), one station type is never used, or routing between stations blocks the pit lane more than it saves.
- Hypothesis: plain power upgrades feel rewarding without a problem to fix → Check: player buys a speed/acceleration part spontaneously (no bottleneck prompt), then notices the effect unprompted (kart pulls out of corners harder, catches traffic sooner; lap-time delta counted), while fuel/tyre costs visibly rise → Wrong if: the gain is invisible at normal/4× view, or power wins so completely that fix-it upgrades are never bought.
- Deferred-stage trigger check: players repeatedly check a locked next-circuit preview and hit the field cap → Wrong if: nobody reaches the cap; keep deferring. (The show race stays parked behind its own later trigger: players visibly wanting a finish.)

## Risks

- False negative: identical karts on the ellipse barely pass, so stage 2 would look useless — mitigated by testing stage 1 with two distinct speeds first.
- Snowball/farm: more karts → more passes → more money → more karts; or one fast kart farming slow “lambs”. Cheapest early sighting: income-split and per-pair pass counts in the stage-2 check.
- Screen spam at 2×–4× time speed: pass popups become noise. Sight it by counting popups/second in the check above.
- Best-buy dominance: top class (or cheapest kart) always correct. Sight it in purchase choices during the stage-1 check; reprice before adding classes.
- Reversal cost: low while the bonus is a switchable listener with values in config; grows if prices/save data get balanced around it. Keep the first tests switchable and throwaway.
- Balancing on today's ellipse: any circuit/lap-length tuning done now is a legacy baseline only and must be re-judged when corner-complex generation lands.
- Synchronised pitstops: karts bought/serviced together may all run down together, queueing at the pit entry and emptying the track. Sight it early with 3–4 karts (count simultaneous pits and retry laps); staggering/extra boxes are fixes, not reasons to add player pit-calling.
- Pit-cycle farming/confounding: fresh-vs-worn pace gaps (and pit reordering) can manufacture passes or distort the pass-pay measurement if servicing is switched on too early. Keep baselines first and the no-pay-for-reordering guardrail in the pit test.
- Fuel-upgrade dominance: if uptime is strictly the best buy, every other upgrade dies. Sight it in purchase choices during the pit test; reprice before building the wider catalogue.
- Separation that never separates: if visit rules always service both systems, fuel-only/tyre-only stations are just extra detours and queues. Sight it by counting visit types in the pit test (see checks); collapsing back to combined visits is the honest fallback, not more station machinery.
- Station routing gridlock: two station types in one pit lane can block each other when several karts pit together. Sight it with the small-field test before any layout is committed for generated circuits.
- Per-kart catalogue explosion: per-kart × per-type × many axes can become an unusable upgrade spreadsheet (the exact failure the no-driver-screens rule guards against). Mitigation to test later: class templates with a few per-kart slots (pace / fuel / tyres), not a free-form part tree per kart.
- Invisible power: a plain speed/acceleration upgrade whose effect cannot be seen at top-down scale (small karts, +5% lost in the blur at 4×) feels like spreadsheet numbers. Sight it by lap-time deltas and whether the player notices the kart catching traffic sooner; if invisible, the visual/readability fix comes before more power axes.
