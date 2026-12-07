# TODO

## AI & Driving
- [ ] Fix the racing line follower: the kart body does not reliably follow `slice.racing_line_v` through corners — it can trail toward the centre line or spin/slide in tight corners even with events off (F5 toggle). Guide lateral lookahead trades off phase shift vs body anticipation (tested factors 0.0/0.18/0.35; see `Baselines/RacingLineBaselines.md` Session 3.6 addenda, `Tests/diag_follow.gd`, `Tests/diag_spin.gd`). Fix the follower/body steering, not by smoothing the line.
- [ ] Add driver skill levels
- [ ] Crashes or events
- [ ] Upgrade → AI difficulty mapping
- [ ] Off-track slowdown details (surface-dependent intensity, etc.)

## Collisions & Movement
- [ ] Collision physics toggle (separation vs physics)

## Content & Tracks
- [ ] Different circuits / track layouts
- [ ] Track generation implementation
- [ ] Procedural generator variety redesign: replace the ellipse base loop (heading-segment complex stitching or random star-shaped control polygon) so layouts aren't all ovals; place start/finish on the longest straight instead of fixed east θ=0; place the garage/pit building beside the start straight with randomized side/offset per layout and have it follow F3 layout switches (from HybridRubberLeashExecutionPlan future improvements)

## Racing Features
- [ ] Drafting behaviour
- [ ] Lap accuracy features (bonus)
- [ ] Pit-spawn delay feedback: a bought kart silently waits in the pits while the upgrades menu stays open — add a "waiting in pits" indicator or spawn anyway after a max delay (from HybridRubberLeashExecutionPlan future improvements)

## Tech / Polish
- [ ] Fix the boost Tween + one-shot Timer timing
- [ ] Add more upgrades to the UpgradeDatabase.tres
- [ ] UI pass for the whole game — definitely the upgrade menu (no shared theme/fonts/StyleBoxes yet; current: plain HUD money label + pixel-art Upgrades button, black upgrades panel, placeholder upgrade-node buttons)

## Post-mortem follow-ups (2026-12-06 orchestrator session)
- [ ] Watchdog quit in every `Tests/` harness so a failed check terminates instead of hanging (2026-12-06-post-mortem-orchestrator-hybrid-rubber-leash.md item 1)
- [ ] Scan-then-runtime verification sequence: editor scan for new/renamed `class_name`, then runtime scene smoke — never parse-scan alone or `--script` form (item 2)
- [ ] Measure before diagnosing visual mismatches from screenshots: deviation px, bend radius, widths, counts (item 3)
- [ ] At long subagent/shell launches, state tracker file, what is running, and next checkpoint in the same message (item 4)
- [ ] Check mtime/dirty state since last read before editing a file the user may be live-tuning (item 5)
- [ ] Settle naming/scope decisions (loop counters, `Tests/` inclusion, ambiguous names) before launching a rename subagent (item 6)
- [ ] Parallelise disjoint-file plan sessions by default; serialise only real dependencies/visual gates (item 7)
- [ ] Prune addressed items from plan Future improvements when a session is ticked `[x]` (item 8)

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
