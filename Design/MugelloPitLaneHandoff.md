# Mugello pit lane alignment - handoff (2026-12-19)

## STATUS: DONE (2026-12-19, "good enough for now")
Implemented. Per-track exports on Track (index 0 = Mugello, -1 = generic):
trackPitEntryDistance 170, trackPitLaneOffset 82, trackPitExitDistance 250,
trackPitBoxDistance 140 (along the lane from its start), trackPitBoxOffset 120
(karts slide into the painted white boxes over PIT_BOX_SLIDE_DISTANCE = 30),
trackPitEntryRampLength 80, trackPitExitRampLength 150. Live-tunable with F1.
RaceSimulator works in lane coordinates (lane_d) to handle the start-line seam.
Values were measured against a distance/offset grid drawn on a clean
screenshot, then nudged by user feedback. Note: diag_spawn max heading error
rose to ~45 deg (spawn now slides out of the box sideways) - expected.
The sections below are the original pre-implementation notes.

## Goal
Make the simulated pit lane on **Mugello only** match the painted pit lane in the
background image. Generated (procedural) tracks are out of scope for now.

## Decided with the user
- Cars that need fuel/tyres turn in at the **painted pit entry** (before the
  start/finish line), drive the whole lane, stop at the pit boxes, and rejoin
  at the **painted pit exit** (end of the pit building, already roughly right).
- New/bought cars spawn at the pit boxes (spawn point on the lane).
- Values are per-track, exported on the Track node so the user can fine-tune
  them live in the inspector with F1 on. Agent gives a first guess from a
  screenshot (Tests/shot_pitlane.tscn).

## Current state (what exists now)
- Pit lane is generic: `CircuitBuilder.gd:243` sets `pit_lane_offset =
  width_right + 24` and `pit_merge_distance = min(lap*0.12, 180)`.
  Lane runs from distance 0 (start line) to `pit_merge_distance`.
- Pit entry: `RaceSimulator._check_pit_entry` fires when the guide distance is
  0..`pit_entry_check_distance` (5 px), then PIT_ENTRY slides sideways at
  LATERAL_SPEED onto the lane -> cuts across the painted pit wall at the start line.
- Pit exit: `RaceSimulator._pit_exit_lateral_at` / `pit_merge_ramp_start`:
  ramp ENDS at `pit_merge_distance`, max half the lane long (this session).
- Spawn: `Track._spawn_kart(true)` at distance 0, lateral `pit_lane_offset`;
  `_pit_exit_clear()` waits for a clear spot.
- Debug: `TrackDebugDrawer.gd` pit section draws lane, ramp, markers
  (PIT IN / SPAWN, MERGE START, MERGE END), approx entry path, per-kart exit path.
- Existing per-track arrays in Track.gd to copy the pattern from:
  `trackVisualHalfWidths`, `trackCarScales`, `trackCurveIsRacingLine`.

## Suggested design
- Per-track exports in Track.gd (index 0 = Mugello): `trackPitEntryDistance`
  (px before the start line, i.e. lane starts at lap_length - entry),
  `trackPitLaneOffset`, `trackPitExitDistance` (px after start line),
  `trackPitBoxDistance` (spawn/stop point). Negative/unused = keep generic.
- Pass them into the circuit dict / `RaceSimulator.set_circuit`.
- Generalise the lane to run from `pit_entry_distance` (wrapping across the
  start line) to `pit_exit_distance`; entry gets a ramp like the exit
  (reuse `_pit_exit_lateral_at` idea for both ends).
- Pit-entry check moves to just before the entry ramp; PIT_STOP happens at
  the pit box distance; spawn there too.
- Watch the lap-seam wrap (lane crosses distance 0): lap counting, the
  `lap_length * 0.5` wrap trick in `_pit_exit_lateral_at`, and the
  merge-done check in `_step_guide` PIT_EXIT branch.

## Verify
- `Tests/smoke_test.tscn`, `Tests/diag_spawn.tscn`, `Tests/diag_backwards.tscn`
  (0 wrong-way episodes expected), windowed `Tests/shot_pitlane.tscn -- <png>`
  and compare yellow lane with the painted lane.
