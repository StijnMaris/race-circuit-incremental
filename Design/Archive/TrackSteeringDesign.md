# Track & Steering Design

Detailed design for the track geometry and car steering model. This is the companion to
[RacingGameDesign.md](RacingGameDesign.md), which keeps the high-level approach and points here
for the track/corridor model.

Status: **design agreed; implementation pending.**

## Goal

- Replace the single-centerline + fixed off-track threshold model with an explicit drivable
  corridor.
- Support tracks whose width is both **non-constant along the track** and **asymmetrical across
  it** (e.g., wider on the outside of a corner).
- Keep authoring automated: no hand-placed waypoints/outlines, per [GameVision.md](GameVision.md).

## Core model

The track is built from three layers:

1. **Centerline** — a generated closed loop (spline/tessellated points). This is the generation
   spine and the current source for seek/lookahead.
2. **Track edges** — inner and outer limit curves derived from the centerline and per-segment
   widths.
3. **Racing line** — a later, optimized driving path. Once introduced, it becomes the main
   steering line.

## Track width

Width is **per segment**, not constant around the track.

- Inner and outer widths are **independent**. Each segment carries an inner half-width and an
  outer half-width, so the corridor can be asymmetrical.
- Canonical data: two per-segment arrays (`innerWidths`, `outerWidths`) parallel to the
  centerline segments.
- Per-waypoint width may be used as an authoring convenience, but the canonical model is
  per-segment.

## Track edges

- For each centerline point, offset along the track normal by the segment's inner/outer width to
  get the inner/outer edge point.
- Join the edge points into closed inner and outer curves (mitered joins at corners).
- The drivable corridor is the area between the inner and outer edges.

## Off-track detection

- A car is **off-track** when it is outside the drivable corridor — beyond either the inner or
  outer edge.
- Use the edge the car has crossed (the nearest edge) to measure deviation and drive recovery.
- Off-track state for now:
  - Speed clamps to a flat `OFF_TRACK_SPEED`.
  - Per-surface slowdown intensity is deferred.
  - Steer-back targets the nearest point on the crossed edge; normal seek resumes once back
    inside the corridor.
- **Runoff** exists outside both edges. Being off-track does not imply a collision; runoff is a
  surface/slowdown concept.
- **Walls** (some tracks have them) are a later feature, not part of this slice.

## Steering

- Current prototype: seek + lookahead + separation on the centerline.
- Once a racing line exists:
  - The racing line becomes the **main steering line** (seek/lookahead target).
  - The physical inner/outer edges remain independent track limits.

## Speed profile

- Per-segment target speeds (formerly "braking lines"; renamed to **speed profile**).
- Deferred until the racing line exists, since the two influence each other.

## Relationship to current code

- `Scripts/Steering/SteeringTrack.gd` currently exposes centerline queries (`GetNearestPoint`,
  `GetLookaheadPoint`, `GetDistanceAlongPath`, `GetTargetSpeed`) plus a single
  `OFF_TRACK_THRESHOLD` path used by `Scripts/Steering/SteeringCar.gd`.
- This design replaces the fixed threshold with inner/outer edge curves and per-segment widths.
- Off-track detection should test against the corridor rather than centerline distance alone.

## Deferred / future

- Racing line implementation and skill/speed integration.
- Speed profile derivation from curvature / racing line.
- Per-surface off-track slowdown.
- Walls as track features.
- Lap/distance reference once the racing line becomes the main steering line (currently
  centerline-based).

## Open questions

- What becomes the lap-counting/distance reference when the racing line replaces the centerline
  as the main steering line?
- How the per-segment width arrays are produced from track-generation parameters in practice.
