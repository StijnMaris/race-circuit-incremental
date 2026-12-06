# Racing Game Design — Circuit Cars

Design document for the incremental racing game (Godot). Captures the **current design** for
car-following behaviour and open questions.

## Related design documents

- [Track & Steering Design](TrackSteeringDesign.md) — track corridor model (inner/outer edges,
  asymmetric per-segment widths, off-track detection) and steering/racing-line direction.

## Custom steering separation — new scene implementation (in progress)

The "custom steering separation" approach is being prototyped in a **new, separate scene** so the
current car (`Scripts/Car.gd`) and track (`Scenes/track.tscn`) stay untouched.

- New scene: `Scenes/Steering/SteeringGame.tscn`
- New scripts: `Scripts/Steering/SteeringCar.gd`, `Scripts/Steering/SteeringTrack.gd`, `Scripts/Steering/SteeringRaceManager.gd`,
  `Scripts/Steering/SteeringGame.gd`

### Design slice 1 status (new scene)

- [x] Steering: seek + lookahead.
- [x] Off-track slowdown + steer-back.
- [x] Steering separation scaffolding.
- [ ] Steering: separation tuning (force / radius / caps).
- [ ] Speed profile / per-segment target speeds (placeholder in `SteeringTrack.GetTargetSpeed` for now).
- [ ] Racing lines / skill-parameterized AI (upgrade → AI difficulty mapping still open).

### Notes

- The steering car starts AI-driven (pure pursuit + lookahead); player control is not in the current plans.
- The scene is self-contained (SteeringTrack + SteeringRaceManager); moving it into the main game scene later should be low friction.

## Design slice 2 — separation tuning (finalized)

Separation is the first component to move from scaffolding to tuned behaviour. Decisions:

- **Influence radius:** `COLLISION_RADIUS = 30.0`. Separation activates once another car is within this distance.
- **Avoidance gap:** `STEERING_CAR_RADIUS = 10.0`. The steer target is nudged out to `COLLISION_RADIUS + STEERING_CAR_RADIUS` (40.0) from the other car, so cars stop just short of visual overlap.
- **Force model:** capped repulsion via steer-target nudge. Correction magnitude = desired separation − current distance, clamped by a per-physics-frame cap; the nudge moves the seek target only, speed stays with the target-speed logic (speed profile, next slice).
- **Closing-only:** separation applies only when the other car is closing (distance decreasing); cars pulling away are ignored (no herding).

Resolved tuning decisions:

1. Force curve: **overlap-proportional correction with per-frame cap** (simple, smooth; supersedes constant-force scaffolding).
2. Cap strategy: **per-frame steer-target nudge** (speed-based overlap handling deferred to the speed profile).
3. Rear-end behaviour: **hard separation via nudged steer target** (gradual slowdown deferred).

Implementation notes: constants live in `SteeringCar` (`COLLISION_RADIUS`, `STEERING_CAR_RADIUS`, new `DESIRED_SEPARATION`, `MAX_SEPARATION_CORRECTION`); concrete tuning values to be confirmed in playtest.

## Test scenarios (kept)

Overtake / avoidance / off-track behaviours are covered by permanent test scenarios in the Steering
prototype:

- **Overtake** (`SCENARIO_OVERTAKE`): faster follower behind slower leader → catch-up, avoid, overtake.
- **Avoidance** (`SCENARIO_AVOIDANCE`): faster follower closing on slower leader → separation absorbs catch-up.
- **OffTrack** (`SCENARIO_OFF_TRACK`): leader placed off track; faster follower avoids while leader recovers.

Run all scenarios headless via: `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Scenes/Steering/SteeringTest.tscn`

## Converged design — car following (chosen approach: custom steering separation)

- **Track:** Generated closed loop (generation method still open).
- **Car control:** Kinematic body + custom steering.
- **Steering behaviours:** seek (lookahead), separation, off-track slowdown, steer-back.
- **Mistakes:** Emerge from the speed profile (per-segment target speeds) → speed-profile
  deviations cause deep lines / off-track / collisions / crashes.
- **Feel strategy:** Skill-parameterized AI (deterministic-ish, not random); smooth avoidance;
  racing-line variety via skill, not noise.
- **Collisions:** Steering-based separation. Physics-based collisions deferred.

## Design — chosen approach: custom steering separation

- Movement: KinematicBody2D (top-down).
- Components:
  - **Seek:** target = lookahead point; target speed from current track segment's racing line.
  - **Separation:** repulsion within collision radius; capped force; tuned for no-overlap + smoothness.
  - **Off-track slowdown:** slowdown when off line (details deferred).
  - **Steer-back:** resume seek after off-track / slowdown.
- Collisions/avoidance: custom steering separation.

## Open questions

1. Track generation method: procedural-from-params vs tilemap-assembled vs generated spline.
2. Upgrade → AI difficulty mapping (braking skill / aggression scaling).

## Near-term implementation checklist (custom steering approach)

- [ ] Steering: seek + lookahead.
- [ ] Steering: separation (tune force/radii/caps).
- [ ] Off-track slowdown + steer-back.
- [ ] Racing lines / speed profile per segment.
- [ ] Playtest / feel tuning.
