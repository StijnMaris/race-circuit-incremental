# RaceSimulator split - baselines (Session 1.1, 2026-12-19)

Working tree had uncommitted changes in RaceSimulator.gd when measured. No code changed.

## 1. Must-keep names (used outside RaceSimulator.gd)

Found by scanning Scripts/ and Tests/ for `<sim-var>.name` (any variable with "sim" in its name, incl. `RaceSimulator.X`) and for `.call/.get/.set/.has_method("name")` strings; kept only names defined in RaceSimulator.gd. The string-lookup scan is not receiver-aware, so a few entries may be false positives (harmless: keep them anyway).

**Functions (keep as forwarders on RaceSimulator):**
_active_mistake_type, _body_gap_ahead, _boost_risk_chance_per_sec, _build_racing_line, _cruise_target_v, _desired_speed, _distance_gap_ahead, _is_spinning, _kart_box_overlap, _kart_half_extents, _kart_width, _lateral_target_slice, _lookahead_slice, _nearest_leader_ahead, _nearest_local_slice, _pair_width, _pass_clearance, _pass_lane_bounds, _pit_entry_lateral_at, _pit_exit_lateral_at, _process, _resolve_bumps, _slice_index_at_distance, _step_body, _step_guide, _update_overtaking, _world_pos_at, add_kart, cruise_line_v, get_guide_world_pos, get_kart_box_corners, get_nearby_karts, get_slice_at_distance, lane_d, pit_box_distance_along_track, pit_entry_ramp_start, pit_lane_lateral, pit_lane_length, pit_lane_start, pit_merge_ramp_start, set_circuit, set_events_enabled, set_mistakes_enabled, set_overtaking_enabled, set_pit_geometry

**Fields / constants (stay on RaceSimulator, never move):**
AVOIDANCE_DISTANCE, AVOIDANCE_STRENGTH, COMMIT_DISTANCE, config_data, EDGE_MARGIN, events_enabled, FALLBACK_KART_WIDTH, FIXED_DT, kart_width_scale, karts, lap_length, MAX_STEPS_PER_FRAME, mistakes_enabled, overtaking_enabled, PASS_CLEARANCE_MARGIN, pit_box_offset, pit_lane_offset, pit_merge_distance, SETUP_ABORT_DISTANCE, slice_spacing, slices, time_scale

Not found in use outside the file: `_update_overtaking` etc. are only reached by diag_pass_stuck via direct calls (listed above).

### Name -> files
_active_mistake_type (string) -> diag_backwards.gd
_body_gap_ahead -> diag_pass_stuck.gd
_boost_risk_chance_per_sec (string) -> smoke_test.gd
_boost_risk_chance_per_sec -> Track.gd
_build_racing_line -> TrackSlice.gd
_cruise_target_v (string) -> diag_follow.gd
_cruise_target_v -> TrackDebugDrawer.gd
_desired_speed (string) -> smoke_test.gd
_distance_gap_ahead (string) -> diag_follow.gd
_distance_gap_ahead -> diag_pass_stuck.gd,TrackDebugDrawer.gd
_is_spinning -> diag_pass_stuck.gd
_kart_box_overlap -> diag_pass_stuck.gd
_kart_half_extents -> diag_pass_stuck.gd
_kart_width -> Track.gd
_lateral_target_slice (string) -> diag_follow.gd
_lookahead_slice (string) -> diag_follow.gd
_lookahead_slice -> TrackDebugDrawer.gd
_nearest_leader_ahead (string) -> diag_follow.gd
_nearest_local_slice -> diag_pass_stuck.gd
_pair_width -> diag_pass_stuck.gd
_pass_clearance -> diag_pass_stuck.gd
_pass_lane_bounds -> TrackSlice.gd
_pit_entry_lateral_at -> TrackDebugDrawer.gd
_pit_exit_lateral_at -> TrackDebugDrawer.gd
_process -> diag_pass_stuck.gd
_resolve_bumps -> diag_pass_stuck.gd
_slice_index_at_distance -> diag_pass_stuck.gd
_step_body -> diag_pass_stuck.gd
_step_guide -> diag_pass_stuck.gd
_update_overtaking -> diag_pass_stuck.gd
_world_pos_at -> diag_line_plot.gd,TrackDebugDrawer.gd
add_kart -> Track.gd
AVOIDANCE_DISTANCE -> diag_pass_stuck.gd
AVOIDANCE_STRENGTH -> diag_pass_stuck.gd
COMMIT_DISTANCE -> diag_pass_stuck.gd
config_data -> Track.gd
cruise_line_v (string) -> diag_follow.gd
cruise_line_v -> diag_line_plot.gd,Track.gd,TrackDebugDrawer.gd,VehicleClassData.gd
EDGE_MARGIN -> diag_pass_stuck.gd
events_enabled (string) -> smoke_test.gd
FALLBACK_KART_WIDTH -> Track.gd
FIXED_DT -> diag_pass_stuck.gd
get_guide_world_pos (string) -> diag_backwards.gd,diag_spawn.gd
get_kart_box_corners -> TrackDebugDrawer.gd
get_nearby_karts -> diag_pass_stuck.gd
get_slice_at_distance (string) -> diag_backwards.gd,diag_follow.gd,diag_spawn.gd
get_slice_at_distance -> diag_pass_stuck.gd,Track.gd,TrackDebugDrawer.gd
kart_width_scale (string) -> smoke_test.gd
kart_width_scale -> diag_pass_stuck.gd,Track.gd,VehicleClassData.gd
karts (string) -> art_style_check.gd,catalogue_playtest.gd,cinematic_check.gd,diag_backwards.gd,diag_follow.gd,diag_spawn.gd,diag_spin.gd,MainViewUi.gd,slip_baseline.gd,smoke_test.gd
karts -> catalogue_playtest.gd,CinematicCamera.gd,diag_pass_stuck.gd,Track.gd,TrackDebugDrawer.gd
lane_d -> TrackDebugDrawer.gd
lap_length (string) -> diag_backwards.gd,diag_follow.gd,diag_mugello_align.gd,smoke_test.gd
lap_length -> diag_line_plot.gd,diag_pass_stuck.gd,Track.gd,TrackDebugDrawer.gd
MAX_STEPS_PER_FRAME -> diag_pass_stuck.gd
mistakes_enabled (string) -> diag_follow.gd,diag_spin.gd,pass_pay_playtest.gd
mistakes_enabled -> diag_pass_stuck.gd,Track.gd
overtaking_enabled (string) -> diag_follow.gd,diag_spin.gd,pass_pay_playtest.gd
overtaking_enabled -> diag_pass_stuck.gd,Track.gd
PASS_CLEARANCE_MARGIN -> diag_pass_stuck.gd
pit_box_distance_along_track -> Track.gd,TrackDebugDrawer.gd
pit_box_offset -> Track.gd
pit_entry_ramp_start -> TrackDebugDrawer.gd
pit_lane_lateral -> TrackDebugDrawer.gd
pit_lane_length -> TrackDebugDrawer.gd
pit_lane_offset (string) -> Track.gd
pit_lane_offset -> TrackDebugDrawer.gd
pit_lane_start -> TrackDebugDrawer.gd
pit_merge_distance (string) -> Track.gd
pit_merge_ramp_start -> TrackDebugDrawer.gd
set_circuit -> Track.gd
set_events_enabled (string) -> diag_spin.gd
set_events_enabled -> diag_spin.gd
set_mistakes_enabled (string) -> diag_spawn.gd,diag_spin.gd,shot_pitlane.gd
set_mistakes_enabled -> diag_pass_stuck.gd,Track.gd
set_overtaking_enabled (string) -> diag_spawn.gd,diag_spin.gd
set_overtaking_enabled -> Track.gd
set_pit_geometry -> Track.gd
SETUP_ABORT_DISTANCE -> diag_pass_stuck.gd
slice_spacing (string) -> diag_follow.gd,diag_mugello_align.gd
slice_spacing -> diag_pass_stuck.gd,TrackDebugDrawer.gd
slices (string) -> art_style_check.gd,diag_follow.gd,diag_mugello_align.gd,smoke_test.gd,Track.gd
slices -> diag_line_plot.gd,diag_pass_stuck.gd,TrackDebugDrawer.gd
time_scale (string) -> art_style_check.gd,catalogue_playtest.gd,cinematic_check.gd,diag_backwards.gd,pass_pay_playtest.gd,smoke_test.gd
time_scale -> catalogue_playtest.gd,CinematicCamera.gd,diag_pass_stuck.gd,EffectPool.gd,Kart.gd,Track.gd

## 2. Diag baselines (headless, mistakes off)

Harness check: diag_pass_stuck calls `set_mistakes_enabled(false)` at start (overtaking on). diag_follow turns BOTH mistakes and overtaking off via F5/F6 (follow-only, 1 kart). Run time ~45 s each for pass_stuck.
**Runs are NOT deterministic** (same code, two runs differ), so compare after-split numbers against the spread below, not a single value.

### diag_pass_stuck (window no_mistakes, 150 sim-seconds, Mugello, 6 karts)
| metric | run 1 | run 2 |
|---|---|---|
| OvertakeCompleted | 20 | 20 |
| body_not_ahead / vs_spinning_kart | 0 / 0 | 0 / 0 |
| min_body_gap | 39.4 | 39.5 |
| reason_histogram | gap_abort 9 | gap_abort 6 |
| SETUP->COMMIT per kart (0..5) | 2,2,4,11,12,22 | 0,2,5,8,9,11 |
| COMMIT->REJOIN completed per kart | 0,0,1,6,6,7 | 0,0,1,4,5,10 |
| FOLLOW->SETUP per kart | 6,3,6,13,13,22 | 1,4,4,10,10,11 |
| BODY2 PASS_COMMIT alongside_frames / body_sep<pair_width | 3534 / 831 | 2462 / 437 |
| BODY2 PASS_SETUP alongside_frames | 446 | 330 |
| BODY2 FOLLOW alongside_frames | 15 | 22 |
Spread: stable = OvertakeCompleted 20, body_not_ahead 0, min_body_gap ~39.4-39.5. Noisy = per-kart transition counts (up to ~2x), reason_histogram (6-9), alongside frame counts (~30% apart).
Pass criteria after split: OvertakeCompleted ~20, body_not_ahead=0, vs_spinning_kart=0, min_body_gap ~39-40, counts within the ranges above.

### diag_follow (1 kart, mistakes+overtaking off; watchdog 180 s)
| track | metric | run 1 | run 2 |
|---|---|---|---|
| mugello (n=360) | mean_abs_alpha | 4.0 | 5.1 |
| | gain_lat_vs_alpha | 2.65 | 2.58 |
| | gain_lat_vs_look | 2.11 | 2.25 |
| | gain_body_vs_bodyalpha | 3.66 | 3.22 |
| | mean_abs_lat / body | 12.6 / 15.6 | 13.7 / 16.4 |
| | mean_lat_err | 10.2 | 10.3 |
| | mean_body_err_vs_bodyalpha | 12.2 | 12.1 |
| | states | {0:65, 3:295} | {0:65, 3:295} |
| generated-seed2 (n=360) | mean_abs_alpha | 6.6 | 8.9 |
| | gain_lat_vs_alpha | 0.96 | 0.95 |
| | gain_lat_vs_look | 0.80 | 0.83 |
| | gain_body_vs_bodyalpha | 1.04 | 0.98 |
| | mean_abs_lat / body | 6.7 / 7.0 | 8.9 / 8.8 |
| | mean_lat_err | 1.6 | 1.9 |
| | mean_body_err_vs_bodyalpha | 0.6 | 1.0 |
| | states | {3:360} | {3:360} |
Spread: lap lengths identical (mugello 3449.88, 345 slices; seed2 2043.0, 204 slices). Gains/errors/states are stable (within ~15%); mean_abs_* magnitudes vary more (mugello 4.0-5.1, seed2 6.6-8.9).

## 3. smoke_test
Tests/smoke_test.tscn: clean - ends with "SMOKE ALL DONE", no SCRIPT ERROR / Parse Error / FAIL lines. Only exit noise: "3 ObjectDB instances were leaked at exit" and "2 resources still in use at exit" (also appears in diag_follow; pre-existing, not a script error). PASSPAY lines show "skip: passed kart has 0 laps (pit reorder)".
## Session 2.1 note (2026-12-19)
Split version diag_pass_stuck OvertakeCompleted: 19, 18, 12 (min_body_gap 39.5-40.1). Unsplit HEAD version: 14 (40.1). The diag is NOT stable at 20 as recorded above (the Session 1.1 tree differed from HEAD, and runs vary a lot) - use body_not_ahead=0, vs_spinning_kart=0 and min_body_gap ~39.5-40.1 as the real pass criteria; treat OvertakeCompleted as roughly 12-20.

## Session 3.1 - after the split (2026-12-19)
RaceSimulator.gd: 2,358 -> 1,444 lines. Sim helpers: SimGeometry 252, SimPitstop 448, SimMistakes 150, SimOvertaking 410.
diag_pass_stuck OvertakeCompleted (4 runs after 2.4 / earlier): 24, 17, 14; body_not_ahead=0, vs_spinning_kart=0, min_body_gap 39.8-40.3 (unsplit HEAD: 14, 40.1).
diag_follow: generated-seed2 gain_lat_vs_alpha=0.94, gain_body_vs_bodyalpha=1.05-1.08 (before: 0.95 / 1.02); mugello gain_lat_vs_alpha 2.5-2.7 (2 runs).
smoke_test and headless editor scan: no script errors.

## Extra split (2026-12-19)
SimGuide (315) and SimBody (240) added; RaceSimulator.gd 1,444 -> 958 lines. Smoke, scan, pass x2 (18, 13; body_not_ahead=0, min_body_gap 39.4), follow (gain_lat_vs_alpha 0.95), shot_pitlane, diag_spin: no script errors. SimGeometry also contains the user's separate rounded-corner collision edit (_kart_corner_radius, get_kart_outline_points, new _kart_box_overlap), not part of the split.
