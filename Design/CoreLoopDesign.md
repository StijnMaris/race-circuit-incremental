# Core Loop Design

Status: decided — loop sequence only (user picked option 1, 2026-12-06). Tuning
and sub-choices below marked open/assumption are **not** final decisions.
Vision doc: [GameVision.md](GameVision.md) · Track/kart shape: [HybridRubberLeashDesign.md](HybridRubberLeashDesign.md)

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
3. **Deferred: track-building, circuit moves, prestige.** Revisit only when
   (a) the automated generator can make at least two clearly different
   corner-complex circuits, (b) the mixed field already makes readable passes,
   and (c) players actually hit a field-size cap and want another circuit.
   Until then, at most a preview/locked “next circuit” button to gauge demand.

Design for the future shape throughout: several vehicle classes sharing one
generated corner-complex circuit (esses, chicane, hairpin, carousel). Today's
ellipse is a measuring stand-in, never the thing being balanced for.

## Player experience

- Moment-to-moment: watch for passes and mistakes (the paid moments); between
  them, decide the next purchase — another kart, a better class, or saving for
  one. Early click, if kept, is a hypothesis to test later (tow a spun kart /
  send the next kart out), not decided here.
- Session shape: first minutes — send karts out, see a first pass, buy a visible
  kart joining from the pits. Mid-game — a mixed field produces regular passes;
  the choice is mix and class, not only “+speed”. Long-term (deferred) — bigger
  circuit, then prestige, then grow again.
- Visible cue: the pass popup/earnings at the corner where it happened, and the
  new kart physically merging from the pit lane. If the player only watches the
  money counter, the design has failed — see “How we'll know it works”.

## Core loop impact

Strengthens the vision loop (watch → earn → spend → grow → prestige) at the
earn/spend joint. Replaces, in test form, two placeholders: per-lap-only income
(now base + clean-pass bonus) and the abstract “Extra Car” upgrade (now a
visible next-kart choice). Adds no new loop. Circuit/prestige stages of the
vision loop are unchanged but explicitly deferred behind triggers above.

## Decisions

- Decided: **sequence — mixed field first, clean-pass pay second, track/circuit/prestige deferred** — because pass pay alone might measure almost nothing on identical karts today, while the mixed field + pit spawn are needed for the future design anyway; balancing a circuit move on the ellipse would be thrown away when the generator lands.
- Decided: **the paid spectacle is the clean pass** (watch priority #1), on top of a modest base that keeps money moving in traffic — because the player must be paid for what they are meant to watch.

Prototype assumptions for the first tests (defaults to test, **not** final):

- No cash repair bill in the first tests: a spin costs earning time while the kart recovers. Revisit only if that time-loss proves invisible in income.
- No driver screens, per-kart upgrade pages, drafting, offline earnings, circuit move, or prestige in the first tests.
- First mixed-field test compares income per racing minute between classes, so a faster class or a longer lap does not win by lap-counting alone. Whether final pay is per minute or paid out at lap completion stays open (see below).

## Alternatives considered

- Show pays alone, on today's identical field — rejected as the *first* test: passes may be too rare/messy on the ellipse, giving a false negative. Retained as stage 2 once a mixed field exists.
- Full race-card / driver management as the spine (buy and train driver traits) — rejected for now: spreadsheet risk, payoff delayed by laps, drifts toward team-owner fantasy. Traits stay background variety until the lite version works.
- Build the place first (track features, capacity, circuit move as the main purchase) — rejected for now: highest scope risk, and any balance done on the ellipse is redone for corner-complex circuits. Revisit triggers in Proposal.
- Repair bills for crashes — rejected for the first tests only: charging the owner for AI mistakes punishes watching priority #2 (visible mistakes). Cost is lost earning time; a bill can return if time-loss is invisible.
- Driver/kart characters as paid re-rolls — deferred with driver management above.
- Keep the placeholder (per-lap income + global upgrades + boost click) — rejected: the vision already labels these placeholders, and they never pay for watching a pass.

## Numbers / tuning

All values are **hypotheses to test**, live eventually in `Resources/ConfigData` / the upgrade database — never hard-coded, never final from this doc.

| Name | Starting value or range | Why this starting point | What would move it |
|---|---|---|---|
| Pass-bonus share of income | Test band ~10–25% of income; treat ~40–50% as a ceiling to investigate | Bonuses must be noticeable but stay a minority over the lap base (panel range was 10–40%; start low) | Move up if players can't see/feel pass money; move down/remove if bonuses dominate, farm, or spam |
| Paid passes per kart per lap | Max 1 in the test | Stops one fast kart farming the same slow kart every lap | Relax only if legitimate repeat passes break and farming absent |
| Test field | 2 classes only (Rental, Sport); start 3 Rentals, test cap ~8 karts | Smallest field that can produce class-difference passes | Raise cap only if density stays readable |
| Sport Kart earning rate | ~2–3× a Rental per racing minute (hypothesis) | Better class should feel exciting without instantly replacing the field | Lower if everyone saves for Sport and ignores Rentals; raise if nobody wants it |
| Sport Kart cost | ~8–15× first Rental, payback ~4–6 min (hypotheses) | Comparable to the earning gap so “cheapest kart” is not automatically correct | Reprice if cheapest always pays back fastest, or if Sport lands after boredom |

## Non-goals

- No manual driving, rivals/rival teams, realism goals, or hand-authored tracks.
- No full five-class catalogue, driver screens/training, or per-kart upgrade pages in the first tests.
- No track-building choices, circuit moves, prestige, offline income, or save migration in the first tests.
- No roguelite runs (vision: may be revisited later, not part of this design).

## Open questions

- Final base pay: per lap, or per racing minute (with laps only as the moment money is handed over)? Settle before pricing classes/circuits.
- Exact pass-bonus amount and anti-farm rule, once the share is measured.
- Do crashes ever carry a cash cost, or is lost earning time the whole cost? (First tests: time only.)
- Early click: tow-the-spun-kart / send-out, a click aimed at a forming battle, or retire the click once purchases take over?
- Full upgrade catalogue beyond “next kart”: per-kart tunes, per-class/global upgrades, track upgrades — and their order.
- Circuit move: when (triggers above), and what carries over? Panel hypothesis, *not decided*: karts/drivers/unlocks carry, old track-specific upgrades do not.
- Prestige: what resets, what is kept/granted, and when? Panel hypothesis, *not decided*: reset money/karts/circuit tier/track upgrades; keep unlocks and perks.
- Session length, offline progress, saving, presentation, and endgame (unchanged from the vision doc; untouched here).

## How we'll know it works

Measured counts first (passes per minute, income split lap-base vs pass-bonus, popups per second); watching behaviour second. All numbers below are checks, not hopes.

- Hypothesis: a mixed field races more readably than identical Rentals → Check: 5 min all-Rental vs 5 min mixed, count clean passes/minute; player chooses at least one purchase for a track reason (“the Sport will make passes”) and watches the result → Wrong if: passes don't rise, field is unreadable, or cheapest kart is always the pick.
- Hypothesis: pass pay makes the player watch the pass, not the counter → Check: pass bonus off 5 min vs on 5 min on a mixed field; bonus stays in/near the test band, no more than ~1 visible paid moment per second at test speed → Wrong if: player watches only the HUD money label, farms one fast + slow karts, or bonuses exceed the ceiling.
- Hypothesis (later, separate): a simple click entertains early without becoming a chore → Check: player uses it when a pass/spin is forming, then stops needing it after first purchases → Wrong if: they click only on cooldown, or never use it.
- Deferred-stage trigger check: players repeatedly check a locked next-circuit preview and hit the field cap → Wrong if: nobody reaches the cap; keep deferring.

## Risks

- False negative: identical karts on the ellipse barely pass, so stage 2 would look useless — mitigated by testing stage 1 with two distinct speeds first.
- Snowball/farm: more karts → more passes → more money → more karts; or one fast kart farming slow “lambs”. Cheapest early sighting: income-split and per-pair pass counts in the stage-2 check.
- Screen spam at 2×–4× time speed: pass popups become noise. Sight it by counting popups/second in the check above.
- Best-buy dominance: top class (or cheapest kart) always correct. Sight it in purchase choices during the stage-1 check; reprice before adding classes.
- Reversal cost: low while the bonus is a switchable listener with values in config; grows if prices/save data get balanced around it. Keep the first tests switchable and throwaway.
- Balancing on today's ellipse: any circuit/lap-length tuning done now is a legacy baseline only and must be re-judged when corner-complex generation lands.
