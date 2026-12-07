# TODO

## AI & Driving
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
- [x] Fix the boost Tween + one-shot Timer timing — replaced click+Timer boost with hold-to-boost: spool/release ramp in `Track.gd` (tuning in `ConfigData`: max multiplier/spool/release), boost scales top speed, acceleration and corner speed in `RaceSimulator.gd`, and holding boost over a corner's safe speed risks running wide/oversteer/spin (`_boost_risk_chance_per_sec`). Feel/tuning still to playtest.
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
