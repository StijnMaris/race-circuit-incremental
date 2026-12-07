# TODO

## Next (safe alongside racing-line work)
- [ ] Fix the racing line follower: the kart body does not reliably follow `slice.racing_line_v` through corners — it can trail toward the centre line or spin/slide in tight corners even with events off (F5 toggle). Guide lateral lookahead trades off phase shift vs body anticipation (tested factors 0.0/0.18/0.35; see `Baselines/RacingLineBaselines.md` Session 3.6 addenda, `Tests/diag_follow.gd`, `Tests/diag_spin.gd`). Fix the follower/body steering, not by smoothing the line.
- [ ] UI pass, first slice: shared theme/fonts/StyleBoxes for the HUD money label and upgrades menu (still a black ColorRect + plain labels, placeholder upgrade-node buttons)

## After racing line (don't touch CircuitBuilder/CircuitGenerator/Economy yet)
- [ ] Procedural generator variety redesign: replace the ellipse base loop (heading-segment complex stitching or random star-shaped control polygon) so layouts aren't all ovals; place start/finish on the longest straight instead of fixed east θ=0; place the garage/pit building beside the start straight with randomized side/offset per layout and have it follow F3 layout switches (from HybridRubberLeashExecutionPlan future improvements)
- [ ] Core loop stage 1: let the player choose the next kart class (Rental vs Sport) instead of auto-cycling classes by kart count (`Track.gd` _spawn_kart)
- [ ] Core loop stage 2: clean-pass pay — `OvertakeCompleted` is already emitted, but Economy only pays per lap today
- [ ] Add more upgrades to the UpgradeDatabase.tres (10 today; after the racing-line lap-time/economy re-check)

## AI & Driving (needs a design decision first)
- [ ] Upgrade → AI difficulty mapping: map upgrades to driver traits/class mix, not just the equal global speed bonus (`Track.gd` _apply_global_speed_to + OnIncreaseCarBaseSpeed/OnIncreaseCarSpeedMultipier today)
- [ ] Off-track details: the basic runoff slowdown is in (grip ×0.55, speed ×0.65); remaining: give KERB a real effect (currently visual only) and depth-based runoff intensity

## Later — review when the core loop is in a good state
- [ ] Pit-spawn feedback review: the delay itself is handled (karts spawn from the queue after the upgrades menu closes), but silently. Revisit a "waiting in pits" indicator or max-delay spawn once the buy-next-kart flow (core loop stage 1) is settled (from HybridRubberLeashExecutionPlan future improvements)
- [ ] Drafting behaviour (explicitly not in the first core-loop tests)
- [ ] Lap accuracy features (bonus — GameVision: not important)
- [ ] Collision physics toggle (separation vs physics; today: positional separation + bump impulse)

## Tech / Polish (later)
- [x] Fix the boost Tween + one-shot Timer timing — replaced click+Timer boost with hold-to-boost: spool/release ramp in `Track.gd` (tuning in `ConfigData`: max multiplier/spool/release), boost scales top speed, acceleration and corner speed in `RaceSimulator.gd`, and holding boost over a corner's safe speed risks running wide/oversteer/spin (`_boost_risk_chance_per_sec`). Feel/tuning still to playtest.
- [ ] UI pass for the whole game, beyond the first slice: rest of the HUD and menus on the shared theme

## Core-loop follow-ups (2026-12-06, from Design/CoreLoopDesign.md)

Stage order (each test measured before the next is tuned):

- [ ] Stage 1 — mixed-field test: Rental-vs-Sport next-kart choice with visible pit merge; compare passes/min all-Rental vs mixed, and note whether purchases are chosen to create passes
- [ ] Stage 2 — clean-pass pay test: modest base + bonus on finished passes; measure income split (base vs pass bonus), passes/min by class pair, popup rate at 1×/4×, and anti-farm behaviour (incl. the max-paid-passes rule)
- [ ] Decide/test final base pay: per lap vs per racing minute (laps as payout moments) before pricing classes/circuits
- [ ] Stage 3 — automatic servicing, separate tracks: fuel gauge (by speed/class) and tyre wear (by slip/cornering/off-track/aggression) with visible grip degradation (earlier braking, wide lines, smoke, mistakes)
- [ ] Automatic pit visits: fuel only / tyres only / both, opportunistic top-up rule for the healthier system, empty-fuel behaviour, rejoin via pit exit; count visits by type
- [ ] Separate pit stations: start small (1 fuel rig + 1 tyre station, 3–4 karts); measure queue/retry laps per station, dwell/laps missed, share of field in pits, fresh-vs-worn lap-time drift; settle station layout/capacity without lane gridlock
- [ ] Upgrade catalogue pass: prioritise/cut the axes map in CoreLoopDesign (pace parts, fuel endurance, tyre durability, pit-ops count/speed, driver/staff, track, field/class, income/spectacle, meta) and record rejected axes with reasons in CoreLoopDesign
- [ ] Per-kart/per-class upgrade scope + part naming: class templates with a few slots (pace/fuel/tyres) and fun/realistic names; global scope only for shared pit-ops/track/income; simple per-kart UI later (inside the UI-pass item above, not in first tests)
- [ ] Pace-part upgrades (speed/acceleration/braking/grip/turn rate) with visible effect (lap delta, catching traffic) and downsides (fuel burn, tyre wear, mistakes)
- [ ] Fuel upgrades (tank/efficiency) and tyre upgrades (durability, worn grip): measurable uptime payoff vs cost
- [ ] Pit-ops upgrades (fuel rigs/tyre crews count, fueling/tyre-swap speed, service boxes): bought for the observed bottleneck station; verify that station's queue/dwell actually falls
- [ ] Balance loop over all axes: payback comparisons, first-buy dominance checks, adjust cost/effect/downside iteratively (expected to be a lot of tuning)
- [ ] Menu grouping for the two motivations: fix-it upgrades surfaced against visible bottlenecks (tyre queue, fuel stops, processions) vs plain power upgrades always available ungated
- [ ] Early-click test: tow-spun/send-out vs battle-aimed click; retire it if it becomes cooldown-only or unused after first purchases
- [ ] Feel additions, one at a time only: spotlight pulse first (pass/spin moment + pit merge and waiting bought kart — extends the pit-spawn feedback item under Racing Features); then separately slide trails/busy-corner scars, one-line marshal board, marshals/crowd reactions; cut any that read as clutter

Deferred (triggers in CoreLoopDesign — not current priority):

- [ ] Show race (later candidate): only if continuous running + auto pits leave a proven need for a finish; then test grid-reset presentation, finite laps, optional early pit override (auto backstop), small shared results bonus
- [ ] Circuit-move rules once generator triggers are met (builds on Content & Tracks items above): what carries over (hypothesis: karts/unlocks carry, old track upgrades reset), field capacity per circuit; do not balance on the ellipse
- [ ] Prestige rules once circuit stage works: what resets/keeps/is granted and the trigger (hypothesis recorded in CoreLoopDesign, not decided)
- [ ] Session/offline/save/presentation/endgame decisions after an active continuous session is proven engaging (offline average-rate is a hypothesis only)
