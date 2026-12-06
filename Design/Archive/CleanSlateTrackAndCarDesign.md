# Clean-Slate Track and Car Design

Status: proposed design, written from scratch. It deliberately does not depend
on any existing track or car implementation.

## 1. Purpose

Design the track and kart movement for a top-down idle racing game where:

- The player owns the circuit and watches AI-driven karts race on it.
- The player never drives a kart.
- Money comes from the racing, but the final income model is separate from
  this design.
- The enjoyable spectacle is clean overtaking, varied racing lines, visible
  mistakes, and occasional crashes.
- Karts should ideally never visibly overlap.

This document covers the circuit representation, kart simulation, overtaking,
mistakes, time scaling, and rendering interface. It does not decide the final
economy, upgrades, prestige rules, or crash penalties.

## 2. Requirements and assumptions

### Confirmed direction

- **Field size:** as many karts as possible without removing overtaking,
  varied lines, mistakes, and crashes. Faked behaviour is acceptable if it
  looks right from above.
- **Circuits:** extreme variety based on real circuits, including hairpins,
  chicanes, fast corners, and sections that pass close to each other.
- **Crash consequences:** deferred. The movement system must report mistakes
  and crashes so a later design can attach time, money, repair, or downtime
  costs without rewriting movement.
- **Simulation speed:** 2x to 4x is required initially. 10x and offline
  progress are desirable later.
- **Realism:** not a goal. Reliability, readability, and spectacle matter more.

### Working assumption

Real circuits enter the game as simplified centreline data: an ordered list of
points describing the middle of the track. The game automatically derives the
driving surface, racing line, corner speeds, corner zones, and validation
results from that point list.

This avoids hand-building each circuit inside the game scene while still
allowing real circuit shapes.

## 3. Core idea: simulate in track coordinates

Every circuit is converted into a one-dimensional centreline with a known
length. A kart's main racing position is described by two values:

- **`u`**: how far along the lap the kart has travelled, measured from the
  start/finish line.
- **`v`**: how far sideways the kart is from the centreline. Positive values
  are to one side; negative values are to the other.

Example: `u = 1,240` means "1,240 metres around this lap." `v = -6` means
"six metres to the left of the centreline."

The simulation works in `(u, v)` space. Rendering converts that position back
to a 2D position beside the centreline. Because each kart stores its own `u`,
the game never has to guess which nearby section of a real circuit a kart is
on. This is essential where two parts of a circuit run parallel and close
together.

## 4. System overview

```text
Simplified real-circuit centreline points
                  |
                  v
          Circuit preparation
  resample -> width -> speeds -> racing line -> corner zones
                  |
                  v
             Prepared circuit
                  |
                  v
            Race simulation
  advances karts in fixed ticks using (u, v), speed, and state
                  |
        +---------+---------+
        |                   |
        v                   v
   Race events          Renderer
 laps, mistakes,      converts (u, v)
 crashes, overtakes   to screen position
```

The race simulation is separate from rendering and from any future economy.
It does not need physics bodies for normal racing, overtaking, mistakes, or
crashes.

## 5. Circuit preparation

Circuit preparation runs when a circuit is loaded. It may also be run
offline during development to validate circuit data before shipping it.

### 5.1 Input

For each circuit:

- An ordered, closed list of centreline points.
- A circuit name.
- A nominal track width, or a width value for each input section if the real
  circuit has important narrow or wide parts.
- Optional metadata such as the intended start/finish location.

The input points describe the shape of the circuit. They are not the final
simulation data.

### 5.2 Centreline generation and resampling

1. Build a smooth closed loop through the input points.
2. Resample it into points separated by a consistent distance.
3. Use shorter spacing in tight corners and longer spacing on straights, or
   use one small uniform spacing everywhere.
4. Store each sample's:
   - 2D position.
   - Direction of travel.
   - Sideways direction.
   - Distance along the lap (`u`).
   - Bend severity.
   - Usable half-width.
   - Target speed.
   - Preferred sideways racing-line position.
   - Corner-zone tags.

Uniform spacing makes lookup fast: a kart's approximate sample can be found
from `u`, then advanced or checked against nearby samples.

### 5.3 Bend severity and speed profile

For each sample, calculate how sharply the circuit bends there. Sharp bends
receive lower target speeds.

A usable first calculation is:

```text
corner speed = sqrt(max sideways acceleration / bend sharpness)
```

In plain words: a tighter bend has a lower safe speed.

That raw corner-speed list is not enough. Cars must also slow down *before*
the bend and accelerate *after* it. Prepare the speed profile in two passes:

1. **Backward braking pass:** starting from each slow corner, work backwards
   to calculate the highest speed from which a kart can still brake safely
   before reaching that corner.
2. **Forward acceleration pass:** starting from each corner exit, work
   forwards to calculate how quickly speed can increase without unrealistic
   jumps.

The result is a smooth target-speed profile for the whole lap. Individual
drivers use a percentage of that profile according to skill and aggression.

### 5.4 Preferred racing line

For every sample, calculate a preferred sideways position called the racing
line. In simple terms:

- Enter a corner toward the outside.
- Clip the inside near the apex.
- Move back toward the outside on exit.
- Compromise when corners follow each other closely.
- Rejoin a sensible line on straights rather than wandering.

The prepared line is the neutral line for an average driver. Each driver
scales and varies it according to aggression, confidence, traffic, and
mistakes.

A smoothing pass is required so the preferred line does not jump sideways
between neighbouring samples.

### 5.5 Corner zones and passing zones

Mark contiguous samples as corner zones and classify useful parts:

- **Entry:** where braking and turn-in happen.
- **Apex:** where the circuit is tightest.
- **Exit:** where acceleration and running wide are most visible.
- **Direction:** left-hand or right-hand.
- **Severity:** how tight or demanding the corner is.

Also identify likely passing zones:

- Long straights.
- Wide sections.
- Areas before a slow corner, where a faster kart can gain under braking.
- Sections after a corner with different exit speeds.

Passing zones are preferences, not absolute restrictions. A pass may happen
elsewhere if the gap and sideways space are suitable.

### 5.6 Validation

Reject, warn about, or flag a circuit if:

- The centreline intersects itself.
- The derived driving surface overlaps itself badly.
- A bend is tighter than the track width and kart size can handle.
- Neighbouring samples change direction too abruptly.
- The preferred racing line jumps sideways.
- The target-speed profile demands impossible braking or acceleration.
- Two non-adjacent sections are so close that their drawn surfaces merge.

Close parallel sections are allowed if the surfaces remain visually separate.
The `(u, v)` system remains correct even when the sections are near each
other because karts never identify their position by searching for the nearest
section.

### 5.7 Inner-side compression on tight bends

Sideways offsets are measured along the sideways direction from the
centreline. On the inside of a tight bend, those offset lines become closer
together. Two karts can therefore appear to overlap on the inside of a
hairpin even when their centreline offsets look acceptable.

Clamp lateral movement using the local bend radius and kart dimensions. In
plain terms: do not allow the inside kart to move so far inside that its
drawn body crosses the inside kart's path.

## 6. Kart model

Karts are simulation data updated by one race simulation. They do not need a
physics body or an independent per-kart update loop.

### 6.1 Dynamic state

Each kart stores:

| Field | Meaning |
|---|---|
| `u` | Distance travelled around the current lap |
| `lap` | Completed laps |
| `v` | Current sideways offset from the centreline |
| `target_v` | Sideways offset the kart is currently trying to reach |
| `speed` | Current speed along the lap |
| `visual_yaw` | Extra drawn rotation used for drift or spin effects |
| `state` | Current racing state, described below |
| `state_timer` | Time remaining in a timed state |
| `mistake_cooldown` | Time before another mistake can be triggered |

### 6.2 Driver and kart properties

Each kart also has fixed or upgradeable properties:

| Property | Effect |
|---|---|
| Top speed | Maximum speed on straights |
| Acceleration | How quickly it gains speed |
| Braking | How quickly it slows under control |
| Corner confidence | Percentage of the prepared corner speed the driver uses |
| Aggression | How late it brakes, how willingly it attempts passes, preferred line use |
| Consistency | How much its pace varies from lap to lap |
| Defensive tendency | How strongly it protects its line when another kart approaches |
| Patience | How long it will follow before attempting a pass |
| Mistake tendency | How often errors are triggered in demanding zones |

These properties create different-looking drivers without requiring separate
driving code for every kart.

### 6.3 Racing states

| State | Meaning |
|---|---|
| `CRUISE` | Following the racing line at the driver's normal pace |
| `FOLLOW` | Closing on or stuck behind another kart |
| `PASS_SETUP` | Moving sideways and preparing to overtake |
| `PASSING` | Side-by-side or in the act of completing the pass |
| `REJOIN_LINE` | Returning to the normal racing line after a pass |
| `DEEP_ENTRY` | Braked too late or entered a corner too fast |
| `RUNNING_WIDE` | Drifting toward or beyond the track edge on exit |
| `OFF_TRACK` | Beyond the usable surface; speed is limited and recovery begins |
| `SPINNING` | Temporarily stopped or nearly stopped with visual rotation |
| `RECOVERING` | Returning safely to the racing line after an error |

The state is part of the simulation, but the eventual cost of a state is not.
For example, entering `SPINNING` can later be connected to repair costs or
downtime by an economy system listening for the spin event.

## 7. Simulation tick

The race uses fixed simulation steps. Rendering frames may vary, but racing
decisions advance in consistent ticks.

A suggested starting point is a 60 Hz simulation tick, tuned by prototype
tests. The important rule is that the tick size is based on simulated time,
not on how many graphical frames were drawn.

Each tick:

1. Advance simulation time by one fixed step.
2. Sort karts by `u`, or maintain that order incrementally.
3. For each kart, look only at nearby karts ahead and behind.
4. Decide target speed and target sideways position.
5. Accelerate, brake, and move sideways toward those targets.
6. Update `u` from speed.
7. Detect lap completion when `u` wraps past the lap length.
8. Update mistakes, state timers, and recovery.
9. Emit race events.
10. Store the new state for rendering.

### 7.1 Neighbour search

Karts are sorted by `u`. For each kart, only a limited window ahead and
behind needs to be examined.

In simplified form:

```text
for each kart:
    find karts ahead within the interaction distance
    ignore karts whose sideways bodies do not overlap
    negotiate speed and sideways space with the remainder
```

This avoids checking every kart against every other kart. The cost per kart
stays manageable as the field grows.

### 7.2 Target speed

A kart's initial target speed is the lowest applicable value from:

- Its top speed.
- The prepared speed profile at its current and upcoming samples.
- Its driver's corner-confidence percentage.
- A following limit imposed by a kart ahead.
- A mistake or off-track speed limit.
- A temporary recovery limit after a spin.

The kart then accelerates or brakes toward that target using its own limits.
This produces smooth speed changes and prevents instantaneous speed jumps.

### 7.3 Sideways movement

Each kart moves toward its current `target_v`. The sideways speed should be:

- Smooth rather than instantaneous.
- Faster when correcting a mistake than during a normal pass.
- Limited so karts do not snap between lines.
- Clamped to the usable track width minus half the kart's width.
- Further clamped on the inside of tight bends.

Normal cruising uses the preferred racing line, adjusted by driver
aggression. Traffic and mistakes modify that target temporarily.

## 8. Following and overtaking

### 8.1 Following

When a faster kart approaches a slower kart:

1. Calculate the remaining longitudinal gap.
2. Predict whether the sideways paths overlap.
3. If a pass is not yet safe or sensible, cap speed smoothly behind the kart
   ahead.
4. Avoid an abrupt speed change by using a following controller: the closer
   the gap, the more closely the follower matches the leader's speed.

Following is important because it creates pressure before a pass and makes
later braking-zone overtakes possible.

### 8.2 Choosing a side

When a pass is attempted, choose the side using:

- Free sideways space beside the kart ahead.
- The direction and severity of the next corner.
- Whether the following corner favours the inside or outside.
- Remaining straight length.
- Driver aggression and patience.
- The defending kart's likely line.

The inside is usually preferred before a slow corner. The outside may be
preferred after a corner or when the inside is blocked.

### 8.3 Pass commitment

A pass needs phases rather than a constantly recalculated sideways target:

1. **Setup:** move toward the chosen side while still behind.
2. **Commit:** continue alongside even if the gap has not fully closed.
3. **Complete:** move ahead and create a safe longitudinal gap.
4. **Rejoin:** return toward the racing line.

A pass can be abandoned during setup if the corner arrives too soon, another
kart occupies the space, or the gap is not closing. Once committed beside the
leading kart, the passing kart should not repeatedly dart back and forth.

### 8.4 Leader behaviour

The kart being approached may:

- Take its normal racing line.
- Defend slightly toward the likely passing side.
- Yield early if it is much slower.
- Defend aggressively if its driver personality favours it.

Defending must remain modest. Extreme blocking would create collisions,
frustration, and unrealistic concertina effects through the field.

### 8.5 Preventing overlap

Treat each kart as a moving rectangle in `(u, v)` space for interaction
purposes: a length along the lap and a width across it.

If two karts' longitudinal and lateral extents would overlap:

- The following kart should already be in a passing state with a separate
  lateral target, or
- Its speed should be capped behind the other kart, or
- Its lateral movement should be delayed until space is available.

The visual model then uses the same `(u, v)` result, so the logic and the
display cannot disagree about which line each kart occupies.

## 9. Mistakes and crashes

Mistakes are simulated events attached to demanding parts of the circuit.

### 9.1 Risk calculation

At corner entry, calculate a simple risk value from:

- How much of the prepared corner speed the driver intends to use.
- Driver consistency and mistake tendency.
- Whether the driver is following another kart.
- Whether the driver is attempting a pass.
- Corner severity.
- The driver's current state and cooldown.

A higher risk increases the chance of an error. It must not guarantee one.

### 9.2 Mistake types

| Mistake | Simulation effect | Visual effect |
|---|---|---|
| Deep entry | Brakes later, target entry line moves outside, small speed loss | Wider entry and visible slip angle |
| Locked front wheels | Reduced cornering for a short period | Brief yaw and a straighter path |
| Running wide | `v` moves beyond the preferred line and possibly beyond the edge | Drift toward the outside on exit |
| Off-track | Speed is capped until the kart returns | Slower recovery over the edge area |
| Spin | Speed falls to near zero for a timed period | Rotating kart, then controlled rejoining |
| Hesitation | Acceleration is delayed after a corner | Small straight-line angle, no major yaw |

Ordinary mistakes should be more common than spins. Spins need a cooldown so
the field does not become a sequence of constant accidents.

### 9.3 Recovery

After a mistake:

- `OFF_TRACK` limits speed and guides `v` back inside the usable width.
- `SPINNING` keeps speed near zero for a short period.
- `RECOVERING` moves the kart back toward a safe racing line.
- The kart does not instantly regain its normal corner confidence.

Recovery is modelled in `(u, v)` space, so the kart continues around the lap
with the field rather than searching for the circuit again from its 2D
position.

### 9.4 Deferred consequences

The simulation emits events but does not charge the player for them:

- `MistakeOccurred(kart, corner_zone, mistake_type)`
- `KartWentOffTrack(kart)`
- `KartSpun(kart)`
- `KartRecovered(kart)`

A later design can decide whether these events affect income, repair costs,
kart availability, driver condition, or nothing at all. Because movement and
economy are separated, changing that decision should not require redesigning
kart movement.

## 10. Time scaling and offline progress

### 10.1 Live time scaling

Simulation time is accumulated separately from rendering.

At normal speed, the renderer consumes simulation ticks as they become due.
At 2x or 4x, more ticks are consumed per rendered frame. If one rendered
frame contains too much simulated time, divide it into fixed substeps rather
than taking one large step. This prevents karts tunnelling through each other
or making unstable pass decisions at high speed.

### 10.2 Render interpolation

For smooth displayed movement, keep the previous and current simulation
positions. The renderer interpolates between them according to elapsed
render time.

This is particularly useful when the simulation runs at a different rate
from the display.

### 10.3 Offline progress

The same fixed-tick simulation can run without rendering for offline
progress. Visual-only effects such as drift angle can be simplified or
skipped. Lap, mistake, spin, and recovery events still occur so income or
other state can be calculated consistently.

A larger offline step may be possible later, but the live and offline models
should remain the same core simulation to avoid divergent behaviour.

## 11. Rendering interface

The renderer receives, for each kart:

- Current and previous `u`.
- Current and previous `v`.
- Visual yaw offset.
- Kart appearance or rendering identity.

Its job is to:

1. Find the centreline sample for `u`.
2. Interpolate position and direction between nearby samples.
3. Offset that position by `v` along the sideways direction.
4. Apply visual yaw for drift or spinning.
5. Draw the kart sprite with the correct rotation and layering.

Rendering must not change racing state. Any visual-only recovery animation
should be driven by the simulation state rather than inventing a second
position model.

### Rendering scale

Start with one lightweight drawn object per kart. This is suitable for the
prototype and likely for tens of karts.

Profile before optimising. If the design later needs hundreds of karts,
switch the visual layer to pooled or bulk-instanced drawing while retaining
the same simulation. The simulation data is already separated from nodes, so
this should not require a racing redesign.

## 12. Laps, sectors, and race events

When `u` passes the end of the prepared lap:

- Increment the kart's lap count.
- Wrap `u` back to the beginning.
- Preserve any speed or lateral offset that makes sense across the line.
- Emit a lap-completed event containing the kart and lap time if timing is
  required.

Optional sector boundaries can be placed at useful circuit features, such as
the end of long straights or major corner complexes. Sectors are not required
for movement, but may help future income, commentary, upgrades, or analysis.

Lap timing does not need to be perfectly realistic. The vision prioritises a
watchable race over exact lap accuracy.

## 13. Determinism and randomness

Mistakes, pass choices, and driver variation use random values. Give the
simulation a seed so that:

- Prototype problems can be reproduced.
- Tuning changes can be compared fairly.
- Saved or offline simulations can be tested consistently.

The simulation should not depend on graphical frame rate for its random
decisions.

## 14. Performance targets

These are prototype targets, not guarantees:

1. **12 karts:** establish believable overtaking and mistakes.
2. **40 karts:** maintain clean passes at normal speed and 4x.
3. **100 karts:** test whether simulation and rendering remain smooth; move
   to bulk rendering if drawing becomes the bottleneck.

The design protects performance by:

- Preparing circuit data once.
- Sorting karts by `u` and checking only neighbours.
- Avoiding physics-body interactions for normal racing.
- Avoiding repeated nearest-section searches.
- Using fixed ticks and substeps.
- Keeping rendering separate from simulation.

Actual limits must be measured on the target machine and display setup.

## 15. Prototype plan

### Phase 1: Prepared circuit

- Load one simplified real-circuit centreline.
- Generate samples, widths, target speeds, racing line, and corner zones.
- Draw the circuit surface.
- Validate hairpins, chicanes, and close parallel sections.

### Phase 2: Single-kart movement

- Move one kart using the speed profile and preferred racing line.
- Confirm smooth braking, cornering, acceleration, and lap wrapping.
- Confirm the renderer matches simulation position.

### Phase 3: Traffic

- Add karts with different top speeds and corner confidence.
- Implement following, pass setup, pass commitment, completion, and rejoining.
- Test dense and free-flowing traffic on straights, hairpins, and chicanes.

### Phase 4: Mistakes

- Add corner-entry risk and the mistake types from section 9.
- Confirm ordinary mistakes are common and visible, while spins stay rare.
- Confirm every mistake state recovers without external correction.

### Phase 5: Scale and time

- Test at 2x and 4x with fixed substeps.
- Grow the field toward 40 karts, then profile toward 100.
- Prototype offline fast-forward using the same simulation ticks.

## 16. Acceptance criteria

Using one demanding real circuit with a hairpin, a chicane, a fast corner,
and two sections passing close to each other, run twelve karts with varied
pace and aggression for several minutes. The prototype passes if:

- No karts visibly overlap.
- Passes complete before braking zones or are abandoned cleanly.
- Different corners produce different kinds of mistakes.
- Karts recover from spins and off-track excursions on their own.
- The simulation remains stable at 4x.
- Growing the field toward 40 karts increases density and traffic tactics
  without breaking overtaking.

## 17. Alternatives considered

### Coordinate-space simulation (chosen)

Simulate distance along the lap and sideways offset, then convert to a 2D
position for drawing. Strong on extreme circuits, large fields, time scaling,
and overlap prevention. Its main risk is the upfront design and tuning of
following and overtaking decisions.

### Free 2D steering agents

Karts steer in genuine 2D space toward a point ahead. Movement looks organic
and mistakes can emerge, but close parallel circuit sections are ambiguous,
karts can cut corners or get stuck, and dense-traffic overlap is hard to
prevent.

### Physics-led arcade karts

Vehicle grip, steering, and collisions create emergent crashes and contact.
However, a stopped kart can block a narrow corner, tuning across extreme
circuits is brittle, and high time multipliers plus offline progress are
expensive because physics needs small steps.

### Precomputed personal racing lines

Each driver style follows a prepared lateral line and speed profile. Corners
can look polished, but generating good lines for arbitrary circuits is hard,
and traffic still needs a separate overtaking system. Used here only as the
neutral preferred line inside the chosen design.

### Sector-time race theatre

Race progress is simulated abstractly by sectors, and overtakes are staged in
passing zones. This scales superbly and suits offline play, but close-up
traffic looks scheduled rather than caused by the racing.

### Gate-flow crowd simulation

Karts flow through a sequence of gates under local pressure from nearby
karts. Traffic stays lively at scale, but clean skill-based overtakes are
harder to guarantee and karts may jitter or overlap in clusters.

## 18. Open questions

These do not block the first prototype:

- What is the exact source and format for simplified real-circuit centreline
  data?
- How much does usable width vary within a circuit?
- Where does the starting grid place karts, and how does a standing start
  work?
- Should karts pit, wear tyres, or need fuel? None of these is assumed here.
- What cost, if any, should mistakes and crashes eventually carry?
- What is the real maximum field size worth optimising for?
- At what field size does bulk-instanced rendering become necessary?

## 19. Design summary

Prepare each real circuit once into samples with widths, speeds, a preferred
racing line, and corner zones. Simulate every kart by distance around the
lap and sideways offset, using fixed ticks and only nearby traffic. Let
mistakes happen in corner zones and report them as events. Render from the
same simulated position.

That separation - circuit preparation, race simulation, events, and
rendering - is what lets the design support extreme circuits, large fields,
faster simulation, offline progress, and deferred crash consequences without
redesigning kart movement each time.
...[truncated 1201 chars]