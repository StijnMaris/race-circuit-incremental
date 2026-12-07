# TODO

## Next (safe alongside racing-line work)
- [ ] Boost clicks: confirm re-click = extend (not stack), and whether karts spawned mid-boost should get the multiplier (`Track.gd` BoostCarSpeed, lines 303-322; the old Tween is gone, only the one-shot Timer remains)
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
- [ ] UI pass for the whole game, beyond the first slice: rest of the HUD and menus on the shared theme
