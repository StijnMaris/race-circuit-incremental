# Tuning notes

Why constants have their value, how they relate, and what was measured. Scripts hold no comments (see AGENTS.md), so this is where that reasoning lives. Grouped by script, then constant or function.

## Scripts/Track/RaceSimulator.gd

RaceSimulator keeps the state, the fixed-step loop (`_process`) and the public API. The logic lives in `Scripts/Track/Sim/*` (see the Sim sections below).

### Overview

- Each kart has a 1D guide point at (distance_along_track, lateral_offset) on the track spine. The guide advances along the track and holds a steady lead over the visible body (see Guide lead).
- The visible Node2D body steers toward a bounded pursuit point on its guide lane, with real momentum. That gives natural slip angle.
- Pairs whose rotated collision boxes overlap are pushed apart. The impulse and the event fire on fresh contact only.
- Keep the `_step_guide` / `_step_body` split: neighbour, overtaking, bump and mistake passes slot into those two steps without merging them.
- This node must sit at its parent's origin with an identity transform (the parent may be scaled, as `KartTrack` is). Slice positions are in the parent's space and karts are children of this node, so `kart.position` only matches them with an identity transform. There is deliberately no assert and no `_ready` warning.

### Loop and general constants

- **FIXED_DT**: 60 Hz fixed step, independent of frame rate.
- **MAX_STEPS_PER_FRAME**: upper bound on sub-steps per `_process` call. Excess whole steps are dropped instead of spiralling to catch up after a long stall; only the sub-step remainder is kept.
- **REFERENCE_GRIP_STAT** (8.0): grip stat the slice target_speed profile was built around. CircuitBuilder uses REFERENCE_GRIP = 576 for sqrt(grip / curvature). The per-kart grip stat is a much smaller number, so corner scaling here is the ratio eff_grip / REFERENCE_GRIP_STAT.
- **LATERAL_SPEED** (200): how fast the guide slides sideways toward target_v, in px/s.
- **time_scale**: with 1 step per frame at 1x, 2 at 2x and 4 at 4x, behaviour never changes with frame rate or time scale.

### Distance units (racing-logic branch, 2026-12-23)

- `distance_along_track`, `lap_length`, `slice_spacing` and all distance constants are world px. Before this they were authored curve units, about 1.69 px each, because the 5/3 track scale was applied to the slice points only. Every gap mixed those units with px car sizes and px/s speeds.
- Constants were converted so behaviour stayed close: distances x1.69, and body gaps as (old + 30) * 1.69 - 30, where 30 px is a typical sum of two half car lengths. **Older px numbers and measurements for distances elsewhere in this file are in the old units.** The scripts hold the current values.
- `TrackSlice.curvature` is still per authored unit on purpose: corner speeds, zones, wear and the racing line are tuned on it. For px geometry use `TrackSlice.lane_stretch(lateral)`.
- `authored_lap_length` keeps the old lap length, because `base_pay_rate_per_px` is balanced on it.
- Body distance is interpolated between slice borders (`SimGeometry.track_position_near`). The old projection jumped back up to 8 px at each border (108 times in 30 s). Check with `Tests/diag_track_scale.tscn`: backward_steps must be 0.
- Mugello, 300 s `diag_slowdowns`: box-overlap onsets 30 -> 2, cap toggles 140 -> 68, worst loss behind one car 673 -> 189 px. Lap times unchanged within run-to-run noise (about 2.5%). PASS_SETUP time rose 122 -> 166 s: karts leave their line while still far behind (open).

### Guide lead

- **GUIDE_LEAD_DISTANCE (93), GUIDE_LEAD_GAIN (2.0), GUIDE_CATCH_UP_SPEED (60)**: the guide moves at the body's own speed plus a correction towards a 93 px lead. 93 px is the average lead the old leash settled at, so braking points stay the same. The old leash held the guide back 94% of the time, which made `guide_speed` read about 40% low in every closing-speed estimate.
- **BOOST_RISK_SPEED_SHARE (0.5)**: `guide_speed` is now the real speed, so boost risk scales it down to keep the mistake rate near the old one. Expected mistakes per minute at 2x boost, summed over Junk, Sport, MX5, GT4, F4 and F1: old 9.1, now 7.2 (F1 used to be 0).

### Lookahead

- **LOOKAHEAD_***: the guide aims a short distance ahead of the body: clamp(speed * 0.35, 35, 85). The 35 px floor matters at spawn, where guide speed is 0.
- **LATERAL_LOOKAHEAD_***: braking and desired speed keep the full 0.35 factor, but the guide's lateral target samples a shorter distance (factor 0.18, 18.0-43.7 px). A longer lateral lookahead gives more anticipation but phase-shifts the target past the line the guide is on (worse line following). 0.0 gave too little anticipation; 0.18 was the measured middle.

### Body pursuit steering

- **PURSUIT_TIME_FACTOR, PURSUIT_MIN_DISTANCE, PURSUIT_MAX_DISTANCE, PURSUIT_MIN_SPEED, PURSUIT_MAX_BEARING_ERROR**: the body steers at a point on its own lateral target a short, speed-based distance ahead of the BODY, not the guide. The guide can run up to ~95 px ahead, which made the body cut across bends (it followed only ~30% of the line's sideways movement). If that point is more than PURSUIT_MAX_BEARING_ERROR rad off the nose, or the kart is below PURSUIT_MIN_SPEED while recovering from a spin or mistake, the body aims at the guide point instead.
- **PURSUIT_WRONG_WAY_ANGLE** (1.75 rad, ~100 deg): nose further off than this = facing the wrong way, so steer at the guide to turn back round.

### Shared racing line (_build_racing_line)

- **RACING_LINE_STRIDES, RACING_LINE_SWEEPS_PER_STRIDE**: minimum-curvature line inside the cruise paths, solved once per circuit load. 60 passes at each neighbour spacing in RACING_LINE_STRIDES (slices), coarse to fine.
- **RACING_LINE_CORNER_PINS**: on = the solver is pinned at each corner's turn-in, apex and exit by SimLineRules (from the track shape only, so it works on any circuit). Off = plain minimum-curvature line. The plain line looked timid: our road is ~5x wider than a real one relative to lap length (Mugello: 47 px drivable span on a 3708 px lap; the real road would be ~10 px at that scale), so the smoothest line straight-lines most corner sequences. Copying the real line (Mugello SVG -> `Resources/ReferenceLines/Mugello.json`) onto the wider road made it zig-zag (4.5x the bending), so that reference is only a comparison in `Tests/diag_line_time.gd`. Measured on Mugello, off -> on: mean |racing_line_n| 0.56 -> 0.66, total bending 0.0155 -> 0.0165, proxy lap time 20.14 -> 20.03, diag_follow body error 4.1 -> 3.5 px, guide error 3.1 -> 3.5 px.

### Pit constants

- **PIT_MERGE_TOLERANCE**: pit-exit merge tolerance, close enough to the racing line.
- **PIT_MERGE_SLOPE** (0.25 = ~14 deg): preferred sideways px per px travelled on the pit-exit ramp. An instant slide at full LATERAL_SPEED crossed the ~60 px pit offset in ~0.3 s and swung the body ~90 deg off the track (Tests/diag_spawn.tscn).
- **PIT_MERGE_MAX_RAMP_FRACTION**: pit-lane geometry uses "lane coordinates": lane_d is 0 at the lane start (pit_entry_distance px before the start line) and grows along the lane through the start line up to `pit_lane_length()` at the painted pit exit. The exit ramp ends at the lane end and may use at most this fraction of the lane. The entry ramp is the mirror image (ends at the lane start, same length rule).
- **PIT_BOX_SLIDE_DISTANCE**: distance along the lane over which a kart slides from the lane into the pit box (and back out after the stop or spawn).
- **PIT_QUEUE_SPACING** (34): px between karts waiting in the pit lane. With the box distance it sets the lane capacity (box / spacing + 1). A kart that finds the lane full skips the stop and tries again next lap.
- **GENERIC_PIT_BOX_FRACTION** (0.6): a track with no box distance gets its box at 60% of the lane, so there is room to queue karts (box at 0 allowed only one).
- **PIT_PASS_LOCKOUT_DISTANCE** (400): a kart that needs fuel or tyres cannot start a pass (FOLLOW -> PASS_SETUP, PASS_SETUP -> PASS_COMMIT) within this many px before its entry ramp, because `_enter_pit_lane` drops its pass target and it swerves across the kart beside it. Only the passer is blocked; other karts pass freely. One seed on Mugello (diag_pit_pass, forced pit every 12 s, mistakes off): 260 px left 5 pass contacts near the entry, 400 and 600 px left 0. 600 blocked more normal passes (48 vs 81 `CRUISE/PASS_COMMIT` contacts elsewhere), so 400. A pass already committed is not cancelled.
- **PIT_LANE_REACH_TOLERANCE**: lateral offset tolerance for "reached the pit lane" in PIT_ENTRY.
- **PIT_SERVICE_FUEL, PIT_SERVICE_TYRES**: service bitmask values: bit 0 = fuel, bit 1 = tyres.
- **DEFAULT_*** (fuel, tyre, pit-tap, service mode and similar): fallback pit tuning that mirrors the ConfigData.gd defaults. Used only while `config_data` is null. Track._ready sets `config_data`, and every tuning read goes through the `_cfg_*` helpers, which fall back to these.
- **light_fuel_speed_bonus** (0.03): speed gain of an almost empty tank over a full one, linear in fuel. Only an empty tank (fuel <= 0) crawls, at empty_fuel_crawl_factor.
- **blown_tyre_crawl_factor** (0.35): speed multiplier once tyre condition reaches 0 (puncture); the kart limps to the pits.
- **worn_tyre_speed_penalty** (0.12): speed lost with fully worn tyres, linear in wear. One multiplier on the final target speed (straights and corners alike) plus acceleration, so every class loses the same share (`SimGuide._tyre_speed_factor`).

### Bumps, avoidance and runoff

- **BUMP_GRIP_FACTOR** (0.4): lateral grip alignment is weakened while a wheel-bump grip timer runs.
- **AVOIDANCE_DISTANCE, AVOIDANCE_STRENGTH**: soft avoidance. Neighbours closer than 26 px bias steering away, scaled by the remaining gap and the strength.
- **BUMP_FORCE, BUMP_GRIP_DURATION**: hard bump. Karts whose rotated collision boxes (from VehicleClassData.body_length / body_width) overlap are pushed apart so sprites never overlap. Fresh contact adds a 110 px/s velocity impulse along the contact normal and starts the grip timer.
- **CORRIDOR_SEARCH_RADIUS** (5): the body projects onto the nearest slice within this many slices either side of its current slice (never global).
- **EDGE_MARGIN** (4): px inside each track edge that separate ASPHALT from KERB.
- **RUNOFF_GRIP_FACTOR, RUNOFF_SPEED_FACTOR**: on runoff, lateral grip alignment is weakened and desired speed is capped. These can stack with BUMP_GRIP_FACTOR.
- **BOOST_RISK_SPEED_RATIO, BOOST_RISK_RATE, BOOST_RISK_MIN_BOOST**: hold-to-boost risk. While boosted, `_desired_speed` scales corner speed by the boost multiplier, so a kart can be carried well over a corner's safe speed. Above BOOST_RISK_SPEED_RATIO times that safe speed, `_boost_risk_chance_per_sec` gives a per-second chance (growing with corner severity and excess speed, eased by driver consistency) of running wide, oversteering or spinning via `_trigger_mistake`. Straights are risk-free; lifting off before corners is the skill.
- **GRIP_ALIGNMENT_MULTIPLIER** (1.6): aligns 2D velocity to heading 60% faster, which halves sustained slip duration without touching top speeds. Applied to the assembled grip_factor in `_step_body`. Baseline before the change (4 karts, Mugello, 25 s): median |slip| 4.5 deg, p95 52.5 deg, max 176 deg spin, 16.5% of the time over 18 deg.

### Mistakes, spins and chain reactions

- **MISTAKE_COOLDOWN_TIME and the *_DURATION constants**: after a mistake ends, the same kart cannot roll another for MISTAKE_COOLDOWN_TIME. Durations are how long an active mistake lasts (the kart's mistake_timer). DEEP_ENTRY_DELAY is the early window where its braking drop is ignored, not its duration.
- **SPIN_ROTATION_SPEED, SPIN_DRAG**: the nose rotates 6.0 rad/s (6.0 * 1.2 s is more than 360 degrees) while SPIN_DRAG (px/s) pulls velocity to zero.
- **CHAIN_SPIN_CHANCE, MAX_SPIN_INCIDENT_SIZE**: base chance per fresh bump into a wreck, capped so one incident never involves more than 3 karts.
- **SPIN_AVOID_DISTANCE**: see the wreck swerve under SimOvertaking.

### Overtaking constants

- **INTERACTION_DISTANCE (118), SETUP_DISTANCE (80), FOLLOW_ABORT_DISTANCE (390), SETUP_ABORT_DISTANCE (359), BLOCKED_LANE_DISTANCE (185), COMMIT_DISTANCE (41), LEADER_SEARCH_DISTANCE (370)**: px. Interaction, FOLLOW abort, blocked-lane check and leader search are guide distance_along_track gaps. SETUP_DISTANCE (FOLLOW -> PASS_SETUP), SETUP_ABORT_DISTANCE (PASS_SETUP abort) and COMMIT_DISTANCE (PASS_SETUP -> PASS_COMMIT) are BODY nose-to-tail gaps (`_body_gap_ahead`), because each guide runs a different distance ahead of its body. SETUP_DISTANCE is the smallest pull-out gap; see "Tow, then pull out" in the Slipstream section.
- **LATERAL_OVERLAP_FACTOR, LANE_WIDTH_FACTOR, PASS_CLEARANCE_MARGIN**: guide paths overlap within 1.5 kart widths (FOLLOW entry). LANE_WIDTH_FACTOR spaces wreck swerves and lane scoring. Pass lanes use the real no-touch clearance (`_pass_clearance`): both BODY half widths plus PASS_CLEARANCE_MARGIN, measured between the two body_lateral_offset values.
- **PASS_LANE_SLACK**: pass lanes aim this many px past the clearance (edges permitting).
- **PASS_SIDE_SWITCH_HYSTERESIS**: in PASS_SETUP with no lane that gives the clearance, keep the chosen side and only switch when the other side offers this many px more room, so a leader wobbling near the centre does not flip the passer every tick.
- **PASS_COMPLETE_LENGTHS, KART_LENGTH_WIDTH_FACTOR**: PASS_COMMIT completes 1.5 kart lengths ahead. Kart length is taken as ~2 * width.
- **FALLBACK_KART_LENGTH, FALLBACK_KART_WIDTH**: collision box for a kart without a vehicle class (before kart_width_scale). Length is ~1.35x width like the kart sprites.
- **CHAIN_PASS_DISTANCE / CHAIN_PASS_CLOSING_SECONDS**: reach for lining up a second car right after a pass completes (and for widening the pass lane around a third kart): 120 px plus 0.5 s of closing speed. At 180 px/s closing (Formula4 vs JunkKart) that is about 210 px, so a car 60 px behind the first slow car is still seen before the passer steers back to the racing line.
- **FOLLOW_CAP_DISTANCE, FOLLOW_CAP_MIN_GAP, FOLLOW_CAP_MAX_EXTRA_GAP, FOLLOW_CAP_RATE**: FOLLOW / PASS_SETUP / PASS_COMMIT desired-speed cap on the BODY nose-to-tail gap. Match the leader's body speed at a 34 px gap, allow +0.6 px/s per extra px of gap (up to +76 px) and the same amount slower below it (so a kart that got too close drops back). Off past FOLLOW_CAP_DISTANCE (139 px). The minimum gap must stay below COMMIT_DISTANCE (41 px): closing speed is proportional to (gap - min_gap), so the gap decays toward min_gap and would never reach a commit threshold below it. History in the old, smaller px scale: min gap raised from 4 to 8 on 2026-12-22: at 4 the cap held karts 4 px apart while the rounded boxes plus corner yaw clipped at the rear (A4 diag_pass_stuck, Mugello, 150 s, mistakes off: 0.1-0.2 px rear rubs; at 8 PASS_COMMIT contacts fell 12 starts -> 5, all side, OvertakeCompleted stayed 24).
- **SETUP_TTC_SECONDS (2.0), MAX_SETUP_DISTANCE (370)**: the FOLLOW entry distance and FOLLOW -> PASS_SETUP distance are the larger of the base value and closing speed x SETUP_TTC_SECONDS, capped at MAX_SETUP_DISTANCE. A fast car then starts its sideways move about 2 s before contact. The abort and search distances were raised together so the earlier start does not bounce back to FOLLOW. 300 s diag_slowdowns runs (speed ratio = body speed / free speed over the whole episode), Formula4>Rental, Formula4>Junk, GT4>Rental, GT4>Junk: TTC 0 -> 0.80, 0.80, 0.85, 0.91; TTC 2 -> 0.89, 0.95, 0.92, 0.95; TTC 3 -> 0.89, 0.97, 0.85, 0.90; TTC 4 -> 0.90, 0.94, 0.84, 0.90. Side flips rise with lead time (25 / 38 / 48 / 56) and 3-4 s also raised setup -> FOLLOW restarts, so 2.0 is kept. Single runs: a few percent is noise.
- **PASS_SETUP_LATERAL_SPEED (80)**: sideways speed limit (px/s) of the guide in PASS_SETUP only. Every other state keeps LATERAL_SPEED (200), so a started pass still finishes fast. At 200 the setup guide hit the limit on ~1% of frames: that is the visible snap into the lane. 300 s diag_slowdowns runs: 200 -> mean 3.8 s, 28 commit aborts, 35 box-overlap onsets; 80 -> 3.0 s, 12 aborts, 26 onsets; 45 -> 4.7 and 4.1 s, 30 and 18 aborts, 49 and 40 onsets, worse p90. 80 is smoother with no cost; 45 starts to slow passes.
- **PASS_SETUP_LATERAL_FAR_GAP (60)**: body gap (px) at and beyond which PASS_SETUP uses PASS_SETUP_LATERAL_SPEED. It rises linearly to LATERAL_SPEED as the gap shrinks to COMMIT_DISTANCE, so a close leader still gets a fast move. A spinning pass target (wreck swerve) always gets the full LATERAL_SPEED. Two 300 s runs: mean 3.3 and 3.5 s, 79 and 105 px lost, 13 and 5 aborts, 24 and 27 onsets; the flat 80 limit gave 3.0 s, 78 px, 12 aborts, 26 onsets. Equal within noise. diag_slowdowns does not exercise the wreck path (mistakes off).
- **PASS_LANE_AIM_MARGIN (6)**: extra px on the pass lane the passer AIMS for (`_pass_lane_v` and the side scoring in `_choose_pass_side`), on top of PASS_CLEARANCE_MARGIN + PASS_LANE_SLACK. The "is it clear" tests (`_is_body_side_clear`, commit, follow-cap release) use the plain clearance, so the body overshoots the clear point and a small leader move no longer undoes the pass. 300 s diag_slowdowns runs: 0 -> 42 of 77 commits fell back to FOLLOW, 79 side flips, mean 260 px lost, mean/median 7.1 / 5.0 s, 112 onsets; 6 -> 21 of 70 and 7 of 53 fell back, 26 and 12 flips, 69 and 58 px, 59 and 15 onsets; 12 -> 12 of 58, 21 flips, 64 px, 23 onsets. 6 and 12 are not clearly different; 6 is kept. Near an edge the lane bounds still clamp the target.
- **FOLLOW_CAP_LANE_RATE (1.8)**: replaces FOLLOW_CAP_RATE (0.6) in PASS_SETUP / PASS_COMMIT once the guide sits a full pass clearance from the leader's body, so the kart closes faster while its body is still moving over. The cap still shrinks with the gap and equals the leader's speed at FOLLOW_CAP_MIN_GAP, so it cannot drive through the leader. 300 s diag_slowdowns (mean px lost, box-overlap onsets): 0.6 -> 347 px, 70; 1.8 -> 191 and 243 px, 81 and 116; 3.0 -> 272 px, 104, with commit aborts and side flips doubling. Box overlaps rise somewhat; recheck them after changing it.
- **PASS_COMMIT_TIMEOUT** (6 s): no pair stays locked side by side for a full lap. After this long in PASS_COMMIT the pass is aborted back to FOLLOW / REJOIN.
- **MIN_CLOSING_SPEED, CLOSING_SPEED_MARGIN_*, REJOIN_TOLERANCE, *_SLICE_OFFSET_DISTANCE, MIN_KART_WIDTH**: detection and lane-scoring tuning.

### State and debug toggles

- **events_enabled, mistakes_enabled, overtaking_enabled**: debug toggles (F5 / F6 in Track.gd), default on. mistakes_enabled (F5) covers mistake rolls, corner overspeed risk, bump impulses, grip loss, chain spins and the off-track / rejoin handling, so karts hold CRUISE on the racing line for follower-feel testing. overtaking_enabled (F6) covers `_update_overtaking`. events_enabled is a combined flag for older callers (true only when both are on).
- **kart_width_scale**: multiplier on body_length / body_width, set by Track.gd per authored track so the simulated kart width matches the sprite size on that track's artwork scale (1.0 = 1152x648 sizes).
- **pit_merge_distance**: pit-exit distance after the start line where the exit ramp ends (the circuit key keeps this name for compatibility).
- **pit_entry_distance**: distance BEFORE the start line where the entry ramp ends and the lane starts.
- **pit_box_distance**: distance along the lane from the lane start to the pit box (where karts stop for service and new karts spawn).
- **pit_box_offset**: lateral offset of the pit box (karts slide off the lane into it over PIT_BOX_SLIDE_DISTANCE and back out). Equal to pit_lane_offset when the track has no painted boxes. Each kart slides off at its own slot (pit_box_distance - slot * PIT_QUEUE_SPACING), so the lane stays clear for karts driving past. The front `2 x pit_boxes_per_service` slots are boxes with fixed jobs: tyres in front, fuel behind (Kart 1 each, Club 2, Mugello 3). Boxes open from the middle outwards. The multi-service bay turns the front-most open tyre box into one that does both. Karts only drive forward, so a kart needing both fuels first. Karts with no free box wait in the lane behind the last open fuel box, first come first served.
- **EXTRA_CREW_TIME_FACTOR** (0.75): each fuel rig or tyre crew beyond the track's box limit multiplies that service time by this instead of opening a box.
- **Mugello pit box offset and building**: `trackPitBoxOffset[0]` = 92.7 is the generic lane offset (60.7) plus 32, so parked karts clear the lane. The lane is lengthened backwards with `trackPitEntryDistance[0]` = 228, and `trackPitBoxDistance[0]` = 449 (221 + 228) keeps the front box where it was, with room for six boxes and two waiting spots. All boxes must sit between lane 0 and the merge start (228 + 431 - 160 = 499). `UpgradesButton` in `main_view_ui.tscn` still shows the old four-box `pitbuilding.png`; `PitBoxMarkers` draws over it until new pit art exists. Its z_index -9 (effective 1) keeps karts (z 2) drawn over it. In follow cam `MainViewUi` moves and scales it with `world_root` and makes it ignore the mouse.
- **pit_entry_ramp_length, pit_exit_ramp_length**: fixed ramp lengths in px; <= 0 = automatic (slope rule, see `pit_ramp_length`). Painted lanes often turn off much more steeply.
- **_sorted_karts**: karts sorted by distance_along_track ascending, rebuilt once per fixed tick at the start of `_step_guide` and reused by the overtaking brain all tick.
- **_defense_offsets**: leader-defense sideways offsets, keyed by the defending kart. Owned by SimDefense, kept between ticks so the shift can ramp smoothly, and erased when the duel ends.
- **_mistake_types, _mistake_durations, _last_corner_zones, _spin_incident_counts, _next_spin_incident_id**: mistake bookkeeping. Kart has no mistake-type field, so the active type and total duration live here keyed by kart. _last_corner_zones holds the previous corner zone per kart for the ENTRY edge trigger. Spin incidents are counted per incident_id so pileups stay capped.
- **_pit_order, _pit_slot_of, _pit_jobs**: karts in the pit in arrival order, the box or waiting spot each one is heading to, and the remaining sim seconds of the services being done on it.
- **_lap_travel**: distance travelled (px) since each kart's last counted lap or spawn. A kart spawned just before the seam crosses the start line without being credited a free lap.

### Functions

- **_normalize_pit_geometry**: keeps the lane shorter than the lap it is measured on, and the box on the lane (otherwise a PIT_ENTRY kart could never reach it).
- **add_kart / remove_kart**: add_kart is safe to call twice (no duplicate) and adds the node as a child if it has no parent. remove_kart does not free the node, and drops any pit station spot the kart held so it cannot block a queue or bay forever. remove_kart also erases the removed kart's `_pass_commit_elapsed`, `_cap_released` and `_defense_offsets` entries, and any other kart whose `pass_target` is the removed kart drops the pass (`_reset_pass_to_line` in FOLLOW / PASS_SETUP / PASS_COMMIT, otherwise just clears target and side), because the node stays valid so `is_instance_valid` would never catch it.
- **set_events_enabled**: clean slate on disable, so no kart is stuck mid-event: mistake, spin and defense bookkeeping is cleared and every kart drops its pass and returns to CRUISE, except PIT_EXIT karts, which merge normally. While off there are no mistake rolls, no overtaking brain and no bump impulses, grip loss or chain spins (positional separation only). It flips both sub-toggles together. set_mistakes_enabled(false) drops active mistake and spin state only; set_overtaking_enabled(false) drops pass state only.
- **get_guide_world_pos**: cached on the kart for the debug overlay and the body step. Falls back to the kart's own position when there is no slice to sample.
- **get_nearby_karts**: uses the `_sorted_karts` cache when it matches the registered karts, otherwise sorts a local copy. Window: the `window` karts next ahead in sorted order plus the one immediately behind, wrapping around index 0. Self and duplicates are excluded; only karts on the same elevation_layer count.
- **_build_sorted_karts**: skips null entries so the sort lambda never dereferences one.
- **_is_racing_state**: true for CRUISE, FOLLOW, PASS_SETUP, PASS_COMMIT and REJOIN_LINE. Pit, mistake and spin states are not racing: they skip wear, mistake rolls, boost-risk rolls and the pit entry check.
- **_is_sport_class**: higher-than-rental classes use the sport tank and tyre life values; rental, junk and unknown classes use the rental values.
- **Overtaking brain flow**: runs once per fixed tick at the start of `_step_guide`, after the distance sort. It sets only guide state (pass_target, chosen_pass_side, target_v); it never moves distance_along_track or lateral_offset. State flow: CRUISE / REJOIN_LINE -> FOLLOW -> PASS_SETUP (lane scored, -1 / +1 side) -> PASS_COMMIT (side locked) -> REJOIN_LINE (OvertakeCompleted emitted once) -> CRUISE.
- **Effective stats**: each runtime stat is multiplied by its global upgrade multiplier (1.0 = no upgrade), kept separate on Kart so upgrades never need a re-apply.

## Scripts/Track/Sim/

### SimGeometry

- **_nearest_local_slice**: anchored on the body's own last slice, never the guide. A body knocked ~50 px behind its guide once projected onto a far slice, the pursuit point ended behind the kart and it drove a lap backwards (Tests/diag_backwards.tscn). The body moves well under one slice per tick, so it never loses its own slice.
- **_slice_index_at_distance**: the trailing `% size()` guards `distance == lap_length` landing on `slices.size()`.
- **Rounded collision box**: a kart is the inner rectangle grown by a corner radius (BODY_CORNER_FRACTION). Side by side it acts like a plain box; nose-to-tail corner clips slide off the round corner.

### SimBody

- **Momentum**: forward speed chases desired_speed at the accel / braking rate. The sideways part of velocity decays toward the heading at effective grip; the leftover is the slip angle seen in corners. Spin locks steering and rotates the nose past a full turn while drag bleeds velocity.
- **Mistake grip factors**: locked brakes 0.4 (turn rate too), oversteer 0.55, running wide 0.6. They stack with the bump and runoff factors, so `grip_factor` is re-clamped to a [0, 1] lerp weight after they are applied.
- **Corridor and pit lane**: the pit lane is paved, so only the right (outside) edge is exempt from runoff while entering, stopped in or merging out of it. Within EDGE_MARGIN of an edge = kerb (visual only).
- **Bumps**: positional separation always applies. The impulse, grip timers and VehicleBumped fire on fresh contact only (both timers expired), so rubbing karts do not spam events. Each pair is processed once. Spinning karts count as normal bodies.
- **_body_steer_target**: a slow kart that is not recovering aims PURSUIT_MIN_DISTANCE ahead on its own line. Steering at the guide at spawn swung the nose ~120 deg off the track (Tests/diag_spawn.tscn). PIT_EXIT and PIT_ENTRY sample the ramp / lane path at the pursuit point instead of the guide's offset, which is already partway across. The entry sample never looks past the kart's stop spot.

### SimGuide

- **Order inside one tick**: mistake expiry (checked before the timer decrement, using last tick's value) -> timers -> pass-pay cooldown -> pit wear and entry check -> corner-entry roll (racing states only, so a pit-exit merge landing mid-corner cannot roll) -> boost risk roll -> target assignment -> guide advance. Wear and the pit check come before the rolls so a kart that just entered the pits cannot also roll a mistake. The mistake roll runs before target assignment so `_desired_speed` sees a new mistake this tick. The guide position is captured BEFORE advancing, because the body steers to it. A finished mistake or spin goes back to CRUISE and emits VehicleRecovered; the cooldown still has about MISTAKE_COOLDOWN_TIME left.
- **Guide lead**: `_guide_speed_holding_lead` replaces the elastic leash. Pit states skip it and manage their own guide speed.
- **Lateral target by state**: the overtaking brain sets the FOLLOW tuck-in and PASS_SETUP / PASS_COMMIT lane targets. REJOIN_LINE blends back onto the cruise path (the brain turns it CRUISE when close). CRUISE aims at the kart's own racing line at the guide distance. PIT_EXIT is done only when the guide is on the line AND the body's own ramp point reached it; switching earlier made the aim point jump sideways. Running wide pushes the target past the outside edge (opposite the turn-inside sign) in racing states only; pit states keep their own target_v.
- **First lap credit**: every start-line crossing counts as a lap and pays, including a new kart's first one out of the pits, even though it has driven less than a full lap. A silent first crossing read as a payment bug.
- **Follow cap**: applies while the passer's body is behind the leader's body and not sideways clear. PASS_COMMIT uses the same rule (committing only locks the side). Once alongside and clear the cap is off. It matches the leader's BODY speed, not its guide speed: the leash holds the leader's guide down (measured 95 vs 150 px/s), which left followers stuck 70+ px back.
- **Boost**: scales corner speed (the overspeed risk roll punishes staying over the safe speed) and acceleration (the surge builds while held and settles back quickly on release). The body still brakes at `_eff_braking`.
- **predicted_speed**: the slower of current guide speed and the corner limit of the slice reached in the given seconds. Only braking is forecast; a leader accelerating out of a bend and the pit entry are not yet. Used for the setup distance in SimOvertaking.

### SimOvertaking

- **_update_overtaking**: iterates a copy because kart states change during the loop. Never follows a kart whose body the follower is already fully ahead of (guides run ahead of bodies). In PASS_SETUP, being fully ahead without committing means no OvertakeCompleted, just rejoin. The inside of a corner is the `sign(curvature)` side: positive curvature puts the turn centre on the +normal side.
- **State details**: REJOIN_LINE becomes CRUISE when close to the cruise path and the same tick may still detect a leader. FOLLOW stays valid while the target is a live kart inside the FOLLOW abort gap. All PASS_SETUP decisions use BODY positions (guide gaps said 20-32 px while bodies were nose to tail). PASS_SETUP commits only when the lane fits and is free of third karts, the body is already sideways clear, and it is close behind or alongside. In PASS_COMMIT the side stays locked and the lane is recomputed each tick; a pass completes when the body is ahead by the complete gap (no sideways-clear check, the passer may already be easing back); a timeout aborts; a third kart pulling into the lane demotes to PASS_SETUP only when the lane planner has no feasible plan for the passer (`_planned_lane` is NaN) and `_is_lane_blocked(..., stricter ahead)` says the lane is blocked; a body that fell behind by more than COMMIT_DISTANCE after at least 1 s of commit drops to FOLLOW to retry (A4 change: was `> 0.0`, which made every momentarily tight or cap-held commit abort; with the lane_blocked/planned-lane guards the SportKart 22-bounce churn at line 196 disappeared and OvertakeCompleted went 19 -> 23 on the A4 baseline run).
- **_body_gap_ahead**: nose-to-tail gap in px. The centre-line gap is multiplied by `lane_stretch` at the pair's average lateral offset, because an inside lane is shorter than the centre line (about 0.84x at 15 px inside on Mugello bends). The earlier `1 + curvature * lateral` had the wrong sign.
- **_is_lane_blocked / _lane_clear_of_others**: only block the lane or widen around a third kart ahead when the passer actually closes on it (`closing = kart.guide_speed - other.guide_speed > 0`); a kart alongside/overlapping in the lane still blocks (`gap <= 0`). Without the closing guard, a faster third kart ahead (e.g. F4/GT4 crossing the lane) made SportKart demote from PASS_COMMIT to PASS_SETUP every time its body was ahead of its target body, and lane widening pushed the passer away from karts it would never catch. A4 run (reverting the `_lane_clear_of_others` half only): OvertakeCompleted 24 -> 21, PASS_COMMIT contacts 5 -> 13, FOLLOW contacts 0 -> 6.
- **Side scoring (_choose_pass_side)**: +2 for a lane inside the passer's bounds 60 px ahead (-3 per 10 px of overshoot otherwise). The inside of an upcoming corner (curvature at +150 px) earns (1.5 + corner_severity * 40) * (0.5 + aggression). -4 for a third kart blocking that lane within 110 px. Higher score wins; ties go to the lane with more room, then to +1. With no lane that fits, the other side is taken only if it fits or offers clearly more room, staying in PASS_SETUP behind the follow cap. `room` is negative when outside a bound (`room = -overshoot`).
- **Lane bounds (_pass_lane_bounds)**: the painted edge minus the passer's OWN half width, intersected with the inside-bend compression. `slice.usable_*` subtract the widest car instead, so a narrower passer gets a wider lane here. Passes may use the kerb: the painted limit widens by pass_kerb_allowance (passes only; cruise still uses usable_*). Tracks without a painted edge fall back to usable_min_v / usable_max_v.
- **Leader defense (SimDefense)**: a leader in CRUISE or FOLLOW makes one move to cover the side an attacker in PASS_SETUP has chosen, then holds that side for up to defense_hold_distance (350 px, a distance because the old 4 s was about 16% of a Mugello lap for an S2000 but 5% for a Rental) and eases back, or earlier once it has left the corner. A corner is a run of slices with corner_severity >= 0.008 (CORNER_SEVERITY_MIN: finds 15 corners on Mugello, 12 on Spa, 12 on Silverstone; the old 0.001 check also fired on straights). The approach is defense_corner_lead_seconds (0.9) of driving, clamped to 60-220 px, and a leader already in a corner does not start. It never switches side during a duel. Starts only 30-200 px ahead of the attacker (START_MIN_GAP, START_MAX_GAP) and only on the approach to a real corner, when a roll against defensive_tendency succeeds; win or lose, that roll starts defense_cooldown. Speed band: the attacker may be at most defense_max_speed_advantage (0.15) faster, and no more than 5% slower. This replaced the old same-class rule, so similar classes also defend. The advantage is the larger of the closing speed and the estimated time over the next 500 px without the follow cap (a stuck attacker is capped to the leader speed, so closing speed alone reads about 0). Measured attacks: same class 0-0.18, Rental on Junk 0.27+, Sport on Rental about 0.5. A move starts only if the shift needed to close the lane is between 0.4 car widths (MIN_SHIFT_WIDTHS, smaller is not visible) and defense_max_shift (20 px), and the attacker still fits on the other side. Once started the shift may grow up to defense_max_shift but does not shrink while holding, except to stay inside the track limits; it drops to zero if the attacker would no longer fit. Without that commitment the leader gave up whenever the racing line drifted, and fast-class moves lasted about 0.3 s and 3 px. The offset is frozen while the attacker is alongside or a third kart is in the way. _predicted_lateral and _predicted_lane_room include the offset, so attackers see the closed lane. Tests/diag_defense (3 seeds x 240 s, off -> on): Rental/Sport overtakes 84 -> 82, contacts 20 -> 27, stuck 111 -> 136 s, 14 moves; S2000/GT4 overtakes 111 -> 112, contacts 40 -> 45, stuck 113 -> 106 s, 22 moves; S2000/SuperKart/GT4 overtakes 167 -> 167, contacts 76 -> 52, stuck 132 -> 148 s, 29 moves. All moves started 16-168 px before a corner.
- **Wreck swerve (SPIN_AVOID_DISTANCE, 90 px)**: a CRUISE / FOLLOW / REJOIN_LINE kart (PASS_* keep their lane) within that distance behind the nearest wreck on its elevation layer takes the wreck as its PASS_SETUP target on the side away from the wreck's body_lateral_offset, and skips the normal brain that tick. If the wreck recovers mid-pass the normal logic resumes.
- **Predicted closing and lane room**: the setup distance uses the mean of current and forecast speed for both karts over SETUP_TTC_SECONDS. _predicted_lane_room moves the leader along its cruise line (or its target_v when not in CRUISE) for the time to contact, only when the passer closes faster than MIN_CLOSING_SPEED and reaches the leader within LANE_PREDICT_MAX_SECONDS (3 s); otherwise it is the current room. A side with less room than the clearance loses PREDICTED_LANE_CLOSE_WEIGHT (0.8) per unit of shortfall in _choose_pass_side, PASS_SETUP switches sides on the lower of current and forecast room, and PASS_COMMIT switches while the passer is still behind the leader (_switch_closing_side). Measured with Tests/diag_held_open_lane (3 junk karts + 2 MP4_4, 300 s, 3 seeds, prediction on vs off via prediction_enabled): a faster kart held behind the leader with the other lane open is rare (under 2 s per run); side switches rise with prediction (about 45-82 off, 53-135 on), mostly a leader whose line crosses the track in corners. No switch cooldown: it looks fine in play.

### SimMistakes

- **Weights**: at corner ENTRY, deep entries and locked brakes are the common outcomes, oversteer grows with severity, and a spinout is only possible on sharp corners. For a boost overspeed pick, running wide is the common outcome, oversteer grows with severity, and a full spin needs a sharp corner taken well over the safe speed.
- **_trigger_mistake**: drops any pass in progress. Expiry returns the kart to CRUISE.

### SimPitstop

- **Wear**: a lap's worth of tank / tyre life is spread over tank_laps / tyre_laps laps. Cornering wears tyres faster (1 + |curvature| * 10).
- **Entry check**: a window just before the kart's entry ramp start (pit_entry_check_distance px plus one tick of guide travel, so a boosted kart cannot jump the window). A racing kart whose fuel or tyres are at or below their trigger thresholds gets a service bitmask, enters PIT_ENTRY and takes a box or waiting spot; with neither free it drives past.
- **_enter_pit_lane**: clears the mistake first, or its target override beats the pit lane target.
- **Multi-service bay top-up**: when the multi bay is free, a kart stopping for one service also gets the other if that is at or below `topup_floor` (50), whatever `service_mode` is. It is decided when the service starts, so a kart never waits for a top-up: with the multi bay busy it uses a normal bay for only what it needs. Without this, fuel and tyres wear out of step and natural stops almost never need both.
- **is_parked_pit_pair**: two pit-lane karts do not push each other while one is parked. The lane is single file, so karts heading for P1 or leaving drive through the parked ones; pushing moved serviced karts out of their boxes.
- **service_mode 1 (top-up)**: while one system is serviced the other is added to the stop too if it is at or below topup_floor. A tyre top-up can follow fuel, never the other way round, because karts cannot reverse to a fuel box. When the stop ends, the top-ups apply, the bitmasks clear, the merge cooldown starts and the kart goes to PIT_EXIT.
- **Geometry**: lane_d coordinates and the ramp rule are under PIT_MERGE_MAX_RAMP_FRACTION above. The entry-ramp length cap uses the exit part when a track has no entry part (generic tracks), so a long entry part cannot stretch the exit ramp. The entry path follows the racing line until the entry ramp starts, ends the ramp at the lane start, then runs along the lane. The exit path is the lane, then a PIT_MERGE_SLOPE ramp ending at the lane end. Wrapped just before the lane start, the exit path returns the entry ramp so the seam is continuous.

### SimLineRules (corner pins)

Corner pins for the shared racing line, found from the centre-line shape alone (works on any circuit).

- **BEND_SMOOTHING, BEND_SMOOTHING_RADIUS, BEND_RATE_MIN_DEG**: heading change per slice is Gaussian-smoothed (sigma 1.5 slices, +/-4). A slice is "bending" above 1.2 deg per slice. Tuned for 10 px slices; a different spacing needs BEND_RATE_MIN_DEG scaled with it.
- **STRAIGHT_SEARCH**: corners are scanned from the start of the longest bend-free 30-slice window, so no corner is split across the lap wrap.
- **CORNER_ANGLE_MIN_DEG, CORNER_MERGE_GAP**: bends turning less than 40 deg in total are kinks and get no pins (pinning them made the line weave across the road, e.g. Mugello Biondetti). Same-direction bending separated by up to 3 straight slices counts as one corner.
- **SECOND_APEX_DIP, SECOND_APEX_SPACING, PEAK_RADIUS**: a corner gets two apexes (Mugello Arrabbiata 1 and 2, Silverstone's long double-apex bends) when two bend peaks are at least 8 slices apart and the bend between them drops below 55% of the weaker peak.
- **LATE_APEX_BASE, LATE_APEX_STRAIGHT, STRAIGHT_FULL**: a single apex sits at the bend-weighted middle of the corner, moved later by 8% of the corner length, plus up to 12% more when a straight of 40+ slices follows (earlier throttle onto straights).
- **TURN_IN_LEAD, TURN_IN_LEAD_SHARE, EXIT_LAG, EXIT_LAG_SHARE**: outside pins sit 3 slices + 25% of the corner length before the bend starts, and 4 slices + 40% after it ends.
- **LINK_GAP, SPLIT_EXIT_MIN**: when the next corner's turn-in is less than 10 slices after this corner's exit, both outside pins are dropped (opposite directions: the line crosses once, apex to apex). For two same-direction corners with apexes 12+ slices apart, one outside pin goes halfway between them instead.
- **PIN_PULL, PIN_NEIGHBOUR_SHARE**: pin strength against the curvature term (denominator 6 with unit weights). 30 holds the pin at the path edge; neighbours get 40% so the pin does not kink the line.

## Scripts/Track.gd

- **PIT_SPAWN_CLEAR_DISTANCE / _pit_exit_clear**: spawning on top of a kart still pulling away bumped it sideways off the start (Tests/diag_backwards.tscn), so queued spawns wait until no kart is within this distance of the pit spawn point.
- **TRACK_WORLD_SCALE** (5/3): the internal viewport is 1920x1080 but authored track curves and images were made for 1152x648, so the track world scales by 5/3 (via the Path2D transform and these widths). Each artwork's road is a different pixel width, so kart sprite size is per track (`trackCarScales`) to keep car-vs-road proportions similar.
- **trackPathFollow2D**: legacy wiring used only to find the Path2D; the node is freed in `_ready`.
- **world_track_image**: the authored track photo is the first child of `world_root` (below Path2D, renderer and karts) so it zooms and moves with the follow camera. It uses linear filtering so the upscaled photo looks soft instead of blocky when zoomed (user choice).
- **simulator.config_data**: pitstop tuning comes from ConfigData; RaceSimulator falls back to its DEFAULT_* constants when null.
- **_spawn_kart(true)**: the starting kart rolls out of the pit lane like every bought kart.
- **_process caveat**: if the upgrades menu stays open a long time, a bought kart is silently delayed until it closes. A "kart waiting in pits" indicator or a max-delay spawn is a noted TBD; do not add UI here.
- **_sync_pit_geometry**: live tuning (inspector edits with F1 debug on). A cheap equality check per frame re-pushes pit values to the simulator and redraws the debug overlay only when one changed. Procedural circuits always use the generic values.
- **_update_boost**: the multiplier spools up to `ConfigData.boost_max_multiplier` over `boost_spool_time`, then releases back to 1.0 over `boost_release_time`. It is assigned absolutely to every kart each frame, never multiplied or divided, so karts spawned mid-boost join at the current level and release can never leave a kart stuck below 1.0. One click on the track starts a burst (`boost_burst_time`, 4 s) when the charge is full; the charge then refills over `boost_recharge_time` (20 s). Holding boost all the time raised income by about 93% on the kart track and 64% on the club track, so it was the best way to play; the burst is at most about 15%. A burst cannot start while the cinematic camera is active.
- **Full tracks (_try_spawn_on, _retire_slower_kart)**: the best waiting car goes first. On a full track it takes the place of the slowest-earning car, which fades out and waits until there is room. Cars in the pits, spinning or making a mistake are not replaced until they race again. Loading a save uses the same rule, so the best cars race. `would_race` tells the shop whether one more car would get a place; the shop blocks further levels of a car that would only wait, but always sells the first one because it may unlock others.
- **_input camera picking**: the full-screen boost button always sits under the cursor but must not block camera picking on the track beneath it (hence the `hovered != _track_background` guard).
- **_place_kart_at_guide**: the simulator sits under WorldRoot, which is identity while building and placing, so local coords match slice world positions. The body starts exactly on the guide so its own track position matches on the first tick.
- **_build_current_authored_circuit**: all three authored curves are centre lines traced from their background images (Mugello's was re-traced from the paint after the old hand-authored racing line sat off the road centre), so `trackCurveIsRacingLine` stays false. The builder's racing-line centre derivation remains available for a future authored racing-line curve. The simulator road (22 px half-width) is deliberately wider than the paint, so the painted half-width is passed separately as the lane edge: outer cruise lanes stay inset from the painted edge by at least half the biggest car's width (see `CircuitBuilder._compute_paths`).
- **_apply_circuit**: the background button stays visible-but-transparent (modulate alpha 0) so it still receives boost holds over the procedural renderer, which has no GUI input. For authored tracks the photo is drawn by `world_track_image` and the button stays transparent.
- **_apply_new_procedural_circuit**: no painted edge on generated circuits (pass -1 = slice widths); the biggest-car inset still applies against the simulator edge.
- **_largest_vehicle_half_width**: largest class `body_width / 2` scaled to this track's car size, matching `simulator.kart_width_scale`. Computed from the track scale directly because circuits are built in `_ready` before `kart_width_scale` is assigned. Falls back to 8 (`FALLBACK_KART_WIDTH / 2`) before classes load.
- **_class_speed_multipliers (and accel / braking / grip)**: `StringName classId -> float` (1.0 = stock), set by class upgrade signals and written onto each kart's own `*_multiplier` fields so RaceSimulator's `_eff_*` helpers read them (via `_apply_class_pace_to`, the only place class multipliers need to land).

## Scripts/Track/InnerTrack.gd, Scenes/KartTrack.tscn and Scenes/ClubTrack.tscn

- `club track cutout.png` is `club track.png` turned a quarter clockwise, keeping only pixels within about 56 image px of the driving line. The line was traced from the picture and is stored at 1.4 x image px, the same as the sprite scale. If the original changes, both must be remade.
- **Club root (1292.4, 616.7), rotation -2.810 (-161 degrees), scale 0.271**: the largest size that fits Mugello's infield without touching its pit lane or building art, found by trying every angle. The club pit building is tilted 49 degrees to stay beside its pits; keeping it level costs about a quarter of the size. The kart root and `ClubUpgradesButton` sit inside it, and `KartUpgradesButton` sits on the kart track: moving a track means moving these too.
- **Club pit building**: its painted boxes (texture x 162-895, y 600, 244 apart) sit on the four pit slots, so button scale = root scale when PIT_QUEUE_SPACING is 57. `pit_box_distance` must stay at least 3 x 57 or there are fewer than four slots.
- Anything drawn inside a track node that must stay upright (service bars, spin badge) has to undo the node's rotation.
- PitLane must come after TrackImage in `ClubTrack.tscn`: the cutout is opaque beside the road and would hide the lane.
- **painted_half_width** (club 38, kart 46) is the outer edge of the kerbs, not the white line (club 25, kart 34 track px), so karts may drive on the kerbs. The simulator road is widened to at least this value.

- The driving line was traced from `kart track.png` (road centre, 44 image px to the white line). `kart track cutout.png` is the same picture with the ground made transparent; if the original changes, the cutout must be remade.
- **TrackImage scale 0.77** makes the road 34 px to each side, the same as Mugello, so the simulator's distances fit both tracks. **TrackPath scale 1.7** is close to Mugello's curve scale, so corner speeds are worked out the same way; the curve is stored at image px x 0.77 / 1.7.
- **Kart root (1086.9, 334.9), rotation 0.279 (16 degrees), scale 0.174** (the largest fit of every whole degree) places the kart track in the club track's infield.
- **Pit distances** are in the kart track's own px: entry before the start line, exit after it, box measured from the lane start. The drawn pit lane follows these values.
- **inner_view_margin** (ConfigData) 1.18: free space around the kart track when zoomed in; keeps the hint panel off the track.

## Scripts/Track/TrackSlice.gd

- **path_v**: index 0 = -normal side, 1 = centre, 2 = +normal side.
- **racing_line_n**: shared racing line, normalised (-1 = path 0, 0 = path 1, +1 = path 2). Built by `RaceSimulator._build_racing_line`; each kart scales and shifts it.
- **painted_edge_left / painted_edge_right**: how far a car's SIDE may reach on each side: the painted road half-width minus `CircuitBuilder.PATH_PAINTED_EDGE_MARGIN`, or -1 when the track has no painted edge (generated circuits). usable_min_v / usable_max_v already subtract the widest car's half width for every kart; pass lanes subtract the passer's own half width from these instead.

## Scripts/Track/ProceduralTrackRenderer.gd

- **z_index / z_as_relative**: z_index 0 with z_as_relative false keeps the renderer under the karts (z_index 2) and the debug drawer (z_index 100).
- **Data source**: renders purely from TrackSlice data, no Curve2D knowledge. Runoff, asphalt, kerbs, pit strip and start/finish checker all derive from slice edge and frame values.
- **Skid scars**: a ring buffer of {from, to, age}, oldest first (segments get the same starting age and age at the same rate). Scars are removed after SKID_SCAR_MAX_AGE seconds and the buffer holds at most MAX_SKID_SEGMENTS (oldest dropped when full). `add_skid_segment` queues a redraw right away. The track is otherwise static, so scar aging is the only thing that asks for redraws: age every frame, redraw at most every SKID_REDRAW_INTERVAL seconds. `set_circuit_data` clears scars because they belong to the old circuit's world coordinates.
- **_draw, ribbons**: drawn as thick per-segment lines, NOT one polygon. On a tight bend the inner edge points can fold back, making a self-intersecting polygon that `draw_colored_polygon` rejects ("triangulation failed"). Line endpoints are offset by (width_right - width_left) / 2 along the normal so a centred thick line spans exactly [-width_left, +width_right] when the half-widths differ. Widths are snapped to the 2 px unit so stroke edges land on pixel pairs; the circle radius comes from the snapped width.
- **_draw, pit strip**: also a thick line instead of a quad, because in a tight bend adjacent normals converge and a quad can fold into a bowtie. It covers distance_along_track 0 to pit_merge_distance on the right side. A segment is drawn only while its starting slice is within the merge zone, so the wrap segment from the last slice back to slice 0 is never drawn while the 0 -> 1 segment is.
- **_draw, kerbs**: colours alternate every 3 slices. In GDScript 4 int / int is int division, so `(slice_index / 3) % 2` picks the colour.
- **_draw, checker and order**: the start/finish checker across slice[0] has 8 columns across the track width and 2 strips along the forward offset from -6 to +6. Draw order: runoff, asphalt, skid scars, kerbs, pit strip, checker.

## Scripts/Track/CircuitGenerator.gd

- **Method**: a parametric closed loop guarantees closure, smoothness and viewport bounds by construction (stitching free-form local pieces can fail to join up). 36 control points at uniform theta steps around an ellipse centred on the viewport. The angle range is split into 4-7 contiguous "corner complex" sectors with jittered boundaries; each sector type has a radius-multiplier profile (`_complex_profile`): hairpins pull in deep, sweepers only dip gently. A low-order harmonic wobble makes the loop organic. The final multiplier is clamped to MAX_RADIUS_MULTIPLIER and points are joined with a closed Catmull-Rom spline. Depends only on CircuitBuilder (for validation slices) and TrackSlice.
- **Viewport bounds**: viewport 1152x648 with margins. Worst case x: 576 +/- 450 * 1.05 = 103.5 .. 1048.5. Worst case y: 324 +/- 210 * 1.05 = 103.5 .. 544.5.
- **MIN_RADIUS_MULTIPLIER** (0.35): the lowest multiplier the profiles can produce is about 0.85 (global) * 0.72 (hairpin) * 0.94 (harmonic) = 0.58, so 0.35 only guards against degenerate values and keeps points on the positive-radius side of the centre.
- **MAX_HARMONIC_AMPLITUDE** (0.03): small cap so the wobble adds less curvature noise to the resampled centreline (sharper wobble made karts weave).
- **Sector weights**: weights are jittered in [MIN_SECTOR_WEIGHT, MAX_SECTOR_WEIGHT] and normalised into contiguous arcs tiling [0, TAU). The last boundary is pinned to TAU so float drift cannot leave a gap. `_profile_at` does a linear scan; at most 7 sectors per point.
- **MIN_LAP_LENGTH** (800): a loop around the viewport (base radii 450x210, global scale 0.85-1.0, profiles averaging around 0.9) has a perimeter of roughly 1600-2100 px, so 800 is a generous floor that still rejects collapsed loops.
- **VALIDATION_BOUNDS**: generation already keeps control points inside roughly (104, 104) .. (1048, 544); this rect only fails points well outside the viewport.
- **SELF_OVERLAP_MIN_INDEX_GAP / MIN_CENTER_SEPARATION**: slice pairs farther apart along the loop than 12 slices whose centres come within 52 px count as corridor self-overlap. Half-widths are 28-34 px, so centres 52 px apart on the same elevation layer mean the asphalt ribbons overlap. Pairs on different elevation layers are skipped so a future bridge crossover is not rejected. O(n^2) over ~180-210 slices is ~20k pairs, trivial.
- **MAX_ABS_CURVATURE** (0.035): rejects any slice bending tighter than this (radius < ~28 px = a spline overshoot spike rather than a real corner).
- **Harmonics**: orders 2 and 3, amplitudes seeded in [0, MAX_HARMONIC_AMPLITUDE]. Both are whole numbers of cycles over [0, TAU), so the wobble is continuous across the theta = 0 seam.
- **_build_closed_curve**: closed Catmull-Rom. For uniformly spaced points the equivalent cubic Bezier handles are +/- (next - prev) / 6, with wrapped indices so the last point tangents into the first. A duplicate of points[0] with zero handles is appended to close the loop, matching Scenes/track.tscn. The seam arrives with a zero end-tangent; CircuitBuilder wraps its sampling with `posmod(lap_length)`, so no tail slice is created there.
- **_complex_profile**: every profile returns 1.0 at both ends, so neighbouring sectors join with a continuous value (only slope can differ at a boundary, and the spline smooths that).
  - FAST_ESSES: 1.5 sine periods across the sector, 0.07 amplitude.
  - STRAIGHT_CHICANE: long 1.02 plateau (fast straight), then a quick dip to 0.86 centred near progress 0.65, recovering before the sector ends.
  - HAIRPIN_COMPLEX: deep dip to 0.72 centred at 0.5, smoothstepped in over [0.25, 0.50] and out over [0.50, 0.75].
  - DOUBLE_APEX_CAROUSEL: broad dip to 0.85 centred at 0.5 with wide gentle shoulders (in over [0.15, 0.45], out over [0.55, 0.85]).
  - SWEEPER_BEND: gentle dip to 0.92, wide and smooth (in over [0.10, 0.40], out over [0.60, 0.90]); a medium-speed linking bend.
- **_validate**: builds real slices via CircuitBuilder and rejects on any failed check: non-empty slices, sane lap length, finite in-bounds centres, no curvature spike above MAX_ABS_CURVATURE, non-inverted usable bounds, no corridor self-overlap on the same elevation layer. CircuitBuilder keeps usable bounds straddling 0, but they are verified anyway in case that changes.

## Scripts/Track/CircuitBuilder.gd

- **STRAIGHT_SEVERITY_THRESHOLD** (0.0012): severity below this is a straight; 1 / 0.0012 = radius of about 833 px.
- **CENTER_SMOOTHING_RADIUS** (1): one wrapped 3-point pass over sampled centres, into a separate buffer, before any frame, edge or curvature math reads `points`. It widens single-slice cusps like Mugello's 14 px hairpin (distance_along_track ~469) to a sane radius. Collinear straight points average to themselves.
- **CURVATURE_SMOOTHING_RADIUS** (4): wrapped moving average over +/-4 slices (9 slices), stored back into slice.curvature before corner-zone classification, inside-bend compression, cruise paths and the speed profile. Single-point angle spikes can no longer flip a zone or wobble a target speed.
- **SHAPE_* (Mugello authored-line centre derivation)**: the typical offset profile comes from the curvature bump's second derivative. Curvature rises on entry, peaks at the apex, falls on exit; its second derivative is positive -> negative -> positive for a right bend, matching an ideal line going outside -> inside -> outside; offset = -gain * kappa''. Every sign flips for a left bend and still gives outside -> inside -> outside. On straights kappa'' ~ 0, so offset ~ 0. SHAPE_GAIN converts the smoothed second derivative into px; the clamp keeps the line SHAPE_EDGE_MARGIN inside each track edge. SHAPE_FINAL_SMOOTHING_RADIUS (6) is a final pass that is re-clamped so the derived centre does not wiggle slice to slice (a wider radius keeps centre / edge steps small at the cost of a few px of apex offset).
- **PATH_FRACTION / PATH_EDGE_MARGIN / PATH_PAINTED_EDGE_MARGIN**: each slice carries 3 lateral paths (-normal side, centre, +normal side). On width-edge tracks (generated, no painted edge) the side paths sit at PATH_FRACTION of the corridor bound, tightened by PATH_EDGE_MARGIN from each track edge and by half the biggest vehicle's width. On authored tracks (painted edge supplied) the painted edge is the visible asphalt limit, so the lane centre is painted edge minus car half width minus PATH_PAINTED_EDGE_MARGIN (no extra PATH_FRACTION), which avoids stacking three margins into ~8 px on Mugello.
- **PATH_V_SMOOTHING_ENABLED / RADIUS**: optional one-pass wrapped moving average over path_v (window 3) to soften kinks where inside-bend compression engages or disengages. Smoothed values are re-clamped to each slice's raw path bounds.
- **REFERENCE_GRIP (576), MIN / MAX_REFERENCE_SPEED (80 / 320)**: the speed profile is arcade-tuned toward 300 px/s straights. Worked examples of sqrt(576 / curvature): radius 100 px bend (0.01) = 240 px/s; radius 40 px hairpin (0.025) = ~152 px/s; straight floor (0.0005) = ~1073 px/s, clamped to 320.
- **build_from_curve**:
  - Resampling tiles the closed loop evenly; the actual step is lap_length / slice_count so slices wrap seamlessly with no short tail slice. Downstream code does O(1) lookup as `int(posmod(distance, lap_length) / slice_spacing)`, so the returned spacing must be the actual step, not the requested one.
  - Sample distance is wrapped with posmod so the duplicated closing point of a closed curve never creates a zero-length tail slice.
  - Forward comes from world-space neighbours (next - prev, wrapped), which respects rotation and scale in world_transform unlike transforming a local tangent. A degenerate central difference falls back to the one-sided segments, then the curve tangent mapped through world_transform, then Vector2.RIGHT.
  - Widths are the defaults; the usable bounds are what get clamped, not widths.
  - Curvature is the signed angle from incoming to outgoing segment divided by the step. Positive = right bend, negative = left bend.
  - The pit lane runs outside the right edge (default_width_right + PIT_LANE_OFFSET_FROM_EDGE) and merges back by pit_merge_distance along the lap.
- **_classify_corner_zones**: corner_severity is abs(curvature) directly. The +/-4 slice curvature smoothing already removed single-point spikes, so there is no extra severity smoothing (double smoothing would only blur real corner boundaries). Zone rules, wrapped around the loop: severity < STRAIGHT_SEVERITY_THRESHOLD = STRAIGHT; severity >= 0.9 * max severity in a +/-5 slice window = APEX; severity 5 slices ahead clearly higher = ENTRY; 5 slices behind clearly higher = EXIT; fallback for shoulders and plateaus: ENTRY if ahead >= behind, else EXIT.
- **_is_clearly_higher**: needs both a ratio (ZONE_RISE_RATIO) and an absolute rise (ZONE_RISE_MIN_DELTA), so a wobble just above the straight threshold cannot flip a zone.
- **_apply_inside_bend_compression**: sign convention (heading east): forward = RIGHT, normal = Vector2(-forward.y, forward.x) = DOWN. A right-hand turn in Godot's y-down space turns east toward DOWN, which has positive angle_to, hence positive curvature, and the turn centre lies on +normal. So the inside side is the sign(curvature) side. Formula per slice: radius = 1 / max(abs(curvature), CURVATURE_EPSILON); inside_limit = clamp(radius * 0.45, 8, 26). Only tight bends tighten (radius < 120 px; the 26 px clamp means no visible tightening until radius < ~58 px). The outside bound is never touched here.
- **_clamp_usable_to_painted_edge**: authored tracks pass the painted road half-width as lane edge, so usable bounds (pass lanes, defence offsets, wreck swerves, FOLLOW tuck-in) are clamped to painted edge minus kart half width minus PATH_PAINTED_EDGE_MARGIN. Without this, usable bounds stay at +/-26 px and passing karts aim at grass on Mugello (painted half-width 18 px). Generated tracks pass a negative edge, so the corridor stays at +/-26 px. It runs after `_apply_inside_bend_compression` so the two intersect. Each slice also keeps the car-free side limit (painted edge minus margin, -1 = none) so pass lanes can subtract the passer's own half width.
- **_compute_paths**:
  - Corridor per slice = usable bounds tightened by PATH_EDGE_MARGIN from each slice edge and by half the biggest vehicle's width from the lane edge line (painted road edge on authored tracks, else the slice width).
  - A non-positive inset limit (edge narrower than the car) is ignored on that side. If the corridor collapses (bound_min >= 0 or bound_max <= 0) it falls back to the usable bounds.
  - Painted-edge sides use the corridor directly (fraction 1.0), so Mugello lands at ~10.9 px half offset instead of ~8 px from stacking PATH_FRACTION. Width-edge sides keep PATH_FRACTION times the corridor.
  - Inside / outside equalisation: where inside-bend compression pulls the inside bound below the outside bound, the outside bound is pulled in to match, so the inside path is never shallower than the outside path in tight corners.
  - Path 1 is the centre clamped into the corridor. With smoothing on, paths 0 and 2 get one wrapped moving-average pass, re-clamped to the raw per-slice path bounds.
- **_derive_centre_from_authored_line**: the sampled curve is the authored desired line, used only to derive centre and edges. The authored offset is estimated from the curvature bump shape, then each sampled point is shifted by -normal * authored_racing_line_v and both edges are rebuilt from the shifted centre with the same width rule as the frames pass, so derived_centre + normal * authored_racing_line_v lands back on the authored line station by station.
- **_compute_speed_profile**: three passes, repeated twice so the wrapped braking / acceleration limits converge around the loop seam. Pass 1 reads the smoothed slice.curvature: sqrt(REFERENCE_GRIP / max(abs(curvature), eps)), clamped to [MIN, MAX]_REFERENCE_SPEED. Passes 2-3 use per-slice centre spacing seg[i] = |center_pos[i+1] - center_pos[i]| (wrapped) instead of a constant step, so distances are measured along the centre line in world space; a zero-length seg is harmless. Pass 2 (backward braking): allowed = sqrt(next^2 + 2 * REFERENCE_BRAKING * seg[i]). Pass 3 (forward acceleration): allowed = sqrt(prev^2 + 2 * REFERENCE_ACCEL * seg[prev]).

## Scripts/Track/TrackDebugDrawer.gd

- **Speed labels (F1)**: "current / own top speed" in px/s (driver, upgrades, fuel and tyres included). "TOW strength% +gain" appears in a slipstream; gain is the target speed the tow adds after the corner limit and follow cap. Green = higher target speed or still accelerating (the tow adds acceleration), orange = in the tow but gaining nothing.

- **KART_LINE_PREVIEW_LENGTH**: how far ahead of each kart its own racing line is drawn (px).
- **visual_half_width**: > 0 draws the white edge lines at this half-width instead of the slice widths. Track.gd sets it for authored tracks so the lines follow the painted road (the simulator road is deliberately wider than the paint). 0 = slice widths (the procedural renderer draws at slice widths, so they agree).
- **Centre cruise path**: reads `get_path_v(1)`, not 0. Path 1 is the centre clamped into the usable corridor, so it is not 0 where the corridor is asymmetric (Mugello car inset).

## Scripts/Track/EffectPool.gd

- **Budget**: one MultiMeshInstance2D draws every soft smoke / dirt / spin puff from a single 32x32 code-painted round texture; a second small one draws dithered wear puffs; a third shows the spin "!" badge. At most MAX_PARTICLES_PER_KART (8) live particles per kart (soft and wear combined), every lifetime <= MAX_LIFETIME (1 s), and MAX_PARTICLES (320) instances in the soft / wear layers (8 per kart x 40 karts). Lifetimes are divided by the simulator's time_scale so effects do not stretch 4x in world distance at 2x / 4x.
- **get_or_create**: karts call this with their parent (the RaceSimulator), so the whole field shares one pool in the simulator's coordinate space (`kart.position` works directly). Godot blocks `add_child()` on a node that is still walking its children during scene setup, so the host can refuse the child right now.
- **Textures**: puff = 32x32 soft round, alpha linear from 1 at the centre to 0 at the edge. Wear = 4x4 checkerboard dither (scaled to 2-4 px). Badge = 8x12, a 2 px wide "!" glyph (6 px bar + 2x2 dot) with a 1 px near-black outline matching KartArt's outline colour.

## Scripts/Kart/Kart.gd

- **Role**: Kart holds only state; RaceSimulator owns the movement logic. Runtime stats are copied from `vehicle_class` by `apply_vehicle_class()`. `*_multiplier` values are global upgrade multipliers kept separate from the copied base stats; the simulator applies them when computing effective stats, so changing a multiplier never needs a re-apply.
- **KART_ACCENT_INDEX**: indexes KartArt accent ids: 0 Rental amber, 1 Sport teal, 2 GT off-white, 3 Formula graphite + amber stripe. Unknown classes fall back to 0.
- **SMOKE_* / DIRT_***: effects route through the shared EffectPool, which caps each kart at 8 live particles and every lifetime at 1 s. Emission intervals are in sim seconds, so live trail count is about base_lifetime / interval: smoke 0.65 / 0.25 = 2.6, dirt 0.55 / 0.20 = 2.75. That leaves room for the 6-puff spin ring burst (the pool trims anything over the cap). The SmokeParticles / DirtParticles nodes in Kart.tscn stay switched off and unused.
- **SPAWN_GAUGE_VARIANCE** (8.0): percent of fuel / tyre a fresh kart can spawn without. Kart holds no ConfigData reference, so it mirrors `ConfigData.spawn_gauge_variance`; keep the two in step.
- **DEGRADED_TYRE_THRESHOLD** (30): tyres at or below this percent count as degraded and drive the wear puffs. Low fuel has no visual because RaceSimulator turns it into a speed factor.
- **LINE_COMMITMENT_SPREAD / LINE_APEX_SHIFT_SPREAD / LINE_STRAIGHT_SIDE_SPREAD**: largest per-driver racing line differences at `line_variation` 1.0. The `_line_roll_*` values are rolled once per driver in [-1, 1]; the class (`VehicleClassData.line_*`) sets the base line style and these rolls, scaled by `line_variation`, make each driver differ. line_straight_bias is only used where the shared line is near the centre.
- **THROTTLE_SPREAD / BRAKING_POINT_SPREAD / TYRE_CARE_SPREAD**: largest per-driver difference either side of 1.0, rolled once per kart in `roll_driver_traits`. `throttle_skill` scales acceleration and, by THROTTLE_TOP_SPEED_SHARE (0.4, so at most 6%), top speed; without that share Junk, Rental and Sport drivers would lap identically because those karts are top-speed-bound. `tyre_care` divides tyre wear (higher = longer stints and less worn-tyre speed loss). `braking_point` scales the corner lookahead distance for braking only (below 1.0 = brakes later); `SimGuide._braking_speed_limit` takes the higher limit for late brakers and the lower one for early brakers, so corner exit is unchanged. Braking force is not a trait because a kart that brakes harder from the same point only slows down sooner. `SimLanePlan` predictions ignore `braking_point`. `Tests/diag_driver_variation` measures what each trait is worth in lap time.
- **SLIPSTREAM_SKILL_SPREAD** (0.4): `slipstream_skill` scales the wake strength a driver gets, capped at full tow, so the tow's speed, acceleration and pass planning all follow it.
- **AVERAGE_DRIVER_WEIGHT / DRIVER_WEIGHT_SPREAD** (75 +/- 20 kg): `weight_factor()` is average total weight / this kart's total weight, using `VehicleClassData.vehicle_weight` (approximate real kg). It scales acceleration, and top speed by WEIGHT_TOP_SPEED_SHARE (0.2). Solo lap, light / heavy: Rental -1.9% / +1.7%, Formula 1 -0.2% / +0.4%, GT4 under 0.1%.
- **form** (`SimGuide._update_form`, `ConfigData.driver_form_*`): pace drifts in a straight line to a new random level every 45-90 s and scales top speed and corner speed. Largest swing is driver_form_spread (0.04) x (1.5 - consistency), so 2% for the steadiest drivers and 4% for the least steady. Set driver_form_spread to 0 to switch it off; lap-time harnesses do. Time-based rather than per lap because a Rental lap is 83 s and a Formula 1 lap 17 s. Fixed traits sort the field and passing dries up; same 6 drivers for 15 min, 3 seeds, mistakes off, overtakes per 5-minute block, form off -> on: Rental 9/0/2 -> 12/3/4, GT4 16/11/8 -> 19/14/16.
- **boost_multiplier**: temporary hold-to-boost multiplier (1.0 = off), set absolutely by Track every frame while boosting. Kept separate from `speed_multiplier` so boost on / off never multiplies or divides a permanent upgrade value.
- **pending_skid_segments**: consumed and cleared by the skid-scar renderer after drawing. `_update_pending_skid_segments` restarts the trail on gaps above MAX_SKID_SEGMENT_LENGTH px (teleports, track resets).
- **_process / _uses_kart_art**: `Track._apply_car_scale()` still writes the legacy placeholder scale onto `sprite.scale` on spawn and track switches. KartArt sprites are 64x64 px at 1 art px = 1 world px, so that scale is undone every frame.
- **_update_effects**: emission cadence follows simulator speed; the pool scales lifetimes by 1/time_scale so a trail spans the same world distance at 1x / 2x / 4x. The small square overlay is where the body is steering this tick (`steer_target_pos`).
- **apply_vehicle_class**: safe to call before the kart enters the tree (the sprite is null until `_ready()`, which applies it). A spawn roll knocks a little fuel off so races start with slightly different ranges.
- **_apply_kart_art**: KartArt paints the kart 64 wide x 64 long with the nose in the top row; the sprite is rotated a quarter turn clockwise so the nose points along +X (heading 0). Class colours are baked into the sprite, so it is left untinted; the placeholder fallback keeps the per-class modulate tint.

## Scripts/Kart/KartSteering.gd and Resources/Karts/Steering/

- **Role**: visual only; the simulator never reads it. The front wheels and steering wheel are turned by `steering.gdshader`, using the existing car PNG. A class without a `<class_id>.tres` there (GT3, GT4) is drawn unchanged.
- **Angle source**: heading change per distance driven, so it does not depend on frame rate or time scale. The sign flips during a spin (the driver counter-steers) and when the sprite has `flip_h`.
- **EXAGGERATION 2.0 / MAX_ANGLE 22 deg**: true angles are too small to see at track zoom. Measured in `Tests/steering_race_check.tscn` (6 karts, 25 s): median about 8 deg, p99 at the limit. The limit is the average of both wheels: at 22 deg the inside wheel is at about 25 deg and the outside one at about 20 deg.
- **ART_WHEELBASE 440**: rough front-to-rear axle distance in the 1024 px art.
- **Material areas** are art pixels (centre x, centre y, half width, half height) measured from each PNG; re-measure them when a car's PNG changes. LMP2 and Hypercar also have `*_opening` areas and a dark `gap_colour`, because their tyres turn inside a hole in the bodywork.
- **left_pivot / right_pivot**: the steering axis (kingpin) in art pixels. Race cars: inside the rim, about 0.28 tyre widths inboard of the tyre centre (published Formula Student cars: 4-60 mm offset). Karts: the bolt in the bracket well inside the tyre, so the tyre swings visibly forward or back.
- **ackermann 0.35**: half the kingpin spacing divided by the wheelbase. The inside wheel turns more than the outside one: cot(outer) - cot(inner) = spacing / wheelbase.
- **knuckle / yoke / rod** (karts): the stub axle and steering arm turn with the wheel, the bracket stays still, and the tie rod stretches to follow the arm. **arm_column** (formula cars): extends the suspension arms into the space the tyre leaves, so they stay attached.
- **Rolling tread**: thin V-shaped grooves move toward the nose on every tyre inside `left/right_wheel` and `left/right_rear_wheel`. They are spaced by angle around the tyre (**GROOVE_SPACING** radians), so they bunch up at the ends like on a cylinder. Only dark grey pixels in the middle of the tyre (**TREAD_REACH**) are shaded. **TREAD_BLOCK 4** matches the art's pixel size. Flat wide bands were tried and looked bad.
- **ROLL_PHASE_PER_ART_PIXEL 0.002 / MAX_ROLL_STEP 0.12**: the grooves move far slower than a real tyre and at most an eighth of a gap per frame, so they do not jitter.
- **ARM_FADE_RADIUS**: the steering wheel rotation fades out just past the rim, so hands and arms bend along instead of being cut.
- **Checks**: `Tests/steering_check.tscn` (direction checks plus pictures of every car at both locks).

## Resources/Vehicles and VehicleClassData

- **LMP2, Hypercar**: GP track branch off the GT3 (GT3 -> LMP2 -> Hypercar), beside the Formula chain. Prices: LMP2 700, Hypercar 1200, kits 1.5x. Stats are set so lap order follows real Spa times (F2, Hypercar, LMP2, GT3). Solo Mugello lap with neutral driver, no kits: F2 20.7 s, Hypercar 21.7 s, LMP2 22.3 s, GT3 24.4 s. As at Spa, F2 is about 5% quicker than the Hypercar and LMP2 about 9% quicker than GT3; F2 was sped up to open its gap.

### VehicleClassData fields

- **grip**: controls both cornering speed multiplier and how fast 2D velocity aligns with heading.
- **turn_rate**: cap on nose rotation, rad/s.
- **body_radius**: old round body size; no longer used for collision or lane spacing, kept for older code and saved data.
- **body_length / body_width**: collision box in world px before the per-track car scale (`kart_width_scale`). Length runs along the heading, width sideways. Used for car-car bumps, lane spacing (width) and the F1 debug outline.
- **line_commitment** (0..1): how much of the track width the racing line uses (1.0 = full outside-inside-outside, 0.5 = half way to the centre).
- **line_apex_shift**: px the line is shifted along the track; positive turns in and apexes earlier, negative later.
- **line_variation** (0..1): how much drivers of this class differ from the base values; 0 = every driver drives the same line.
- **visual_scale**: sprite size multiplier on top of the per-track car scale (`Track._apply_car_scale`). Every kart image is ~750 px long, so real size differences (kart ~2 m, road cars ~4 m) are set per class. Visual only.

### Class stats (real-world alignment)

- **top_speed**: real top-speed ratios, 1 km/h = 1.09 px/s (MP4/4 330 km/h = 360). Real km/h used: Junk 55, Rental 70, Sport 105, Super (250cc superkart) 250, MX5 210, GT4 260, Formula 4 220, GT3 290, MP4/4 330.
- **grip**: about 3 x real cornering g (Junk 1.3g ... MP4/4 4.0g). Corner speed uses sqrt(grip / REFERENCE_GRIP_STAT) clamped 0.5..2.0, so grip must stay within 4..16.
- **top_speed (Junk, Rental, Sport)**: raised 2026-12-25 from 60 / 76 / 115 to 80 / 102 / 135 to speed up the start, now that these classes race only on the kart track. Solo kart-track laps went from about 41 / 30 / 20 s to 27 / 23 / 17 s (runs vary by about 1 s). The Mugello ladder ratios below no longer hold for these three classes.
- **corner_speed_factor**: per-class multiplier on corner speed, on top of the grip scale (corner speed = target_speed x grip scale x factor x corner_confidence). Tuned 2026-12-22 against a solo lap-time ladder on Mugello (Formula 1 = 1.00; ratios in `Tests/diag_corner_speed.gd` `TARGET_LAP_RATIO`): Formula 1 1.2, MP4/4 1.17, Formula 2 1.30, GT3 1.05, Super Kart 1.0, Formula 4 0.95, GT4 0.95, S2000 0.92, MX5 0.9, Sport 0.85, Rental 0.75, Junk 0.7. Target ratios: Formula 1 1.00, MP4/4 1.11, Formula 2 1.29, GT3 1.47, Super Kart 1.59, Formula 4 1.68, GT4 1.86, S2000 2.03, MX5 2.25, Sport Kart 3.14, Rental Kart 4.80, Junk Kart 5.99. Verified run: all 12 classes within 2.4% of target, order Formula1, MP4_4, Formula2, GT3, SuperKart, Formula4, GT4, S2000, MX5, SportKart, RentalKart, JunkKart. Junk, Rental and Sport Kart are top-speed-bound (their corner speed never drops to the track target), so their factor does not move their lap time; the Sport -> MX5 (40%) and Rental (53%) steps come from `top_speed`. Needed because slow karts never reached the track's 80 px/s minimum corner target, so they never braked for corners.
- **acceleration / braking**: real 0-100 km/h and braking-g ratios, scaled so MP4/4 keeps 210 / 330.
- **Collision boxes** are sized from the sprite: at the usual track scale the 1.0 kart sprite is ~26 px long with a 34 px box, so scaled classes keep that ratio (MX5 visual 1.4 -> 52 x 28; 1.5 classes -> 56-58 x 30).
- **Lap-time order** (real, same circuit): Junk, Rental, Sport, MX5, GT4, Formula 4, Super Kart, GT3, MP4/4. Formula 4 is slow in a straight line but quick in corners and braking (more acceleration and grip than the GT classes, less top speed). Upgrade tree: Sport Kart branches into MX5, Formula 4 and Super Kart; MX5 -> GT4 -> GT3 is the GT line and Formula 4 -> MP4/4 is the formula line.
- **Buy costs** follow lap time: MX5 125, GT4 200, Formula 4 250, Super Kart 275, GT3 300, MP4/4 900. Power / Corner kit cost is 1.5x the class buy cost (GT4 300, GT3 450, Formula 4 375, MP4/4 1350).

## Resources/ConfigData.gd

- **pass_bonus_amount**: money paid per on-track overtake. Lowered from 2 to 1 when the per-lap cap was removed (2026-12-23), to limit the pass share of income.
- **pass_kerb_allowance**: px a passing kart's centre may go past the painted-edge limit (onto the kerb); passes only.
- **Pitstop, fuel**: `fuel_tank_laps_rental` / `_sport` (laps a tank holds), `fuel_trigger_threshold` (percent left that sends a kart to the pits), `fuel_service_time` (sim seconds), `pit_lane_speed_factor`, `empty_fuel_crawl_factor`, `spawn_gauge_variance` (percent +/- fuel and tyre randomisation at spawn), `light_fuel_speed_bonus`.
- **Pitstop, pit tap**: `pit_tap_enabled` (timing click on or off), `pit_tap_ring_time` (sim seconds from ring start to the meet), `pit_tap_window` (sim seconds either side of the meet that count as perfect).
- **Pitstop, tyres**: `tyre_life_laps_rental` / `_sport`, `tyre_wear_trigger` (percent wear that sends a kart to the pits), `tyre_service_time`, `blown_tyre_crawl_factor`, `worn_tyre_speed_penalty`.
- **Pitstop, logic**: `pit_merge_cooldown` (sim seconds after merging before passes pay), `service_mode` (0 = strict, service only what is below the trigger; 1 = top-up), `topup_floor` (percent floor for top-up mode and for the multi-service bay), `pit_entry_check_distance` (distance past start/finish to check pit thresholds).
- **cinematic_***: zoom, enter / exit / smoothing times, lookahead factor and max, pick radius, dead zone.

## Scripts/Economy.gd

- **OnOvertakeCompleted guardrails**:
  - Pit reordering: `SimOvertaking._detect_completed_passes` drops a kart from pass tracking while it is in a pit state, so position changes through the pits never count.
  - Pit adjacent: skip when either kart is inside the pit merge cooldown (pit_merge_timer > 0); it is not a clean on-track pass.
  - No cap per lap and no first-lap rule (both removed 2026-12-23): unpaid overtakes looked random to the player.
- **income_per_minute** (race screen): money really earned in the last 60 seconds of racing, without cheats. In the first minute it divides by the time raced so far, with at least 15 seconds so the first lap does not show a spike.
- **Economy branch (2026-12-27)**: 12 upgrades with saveID prefix `Eco`, all growing from Sponsor Stickers.
  - Lap pay bonuses add up (+300% in total, so 4x) and multiply the Better Base Pay tier.
  - Pit stop pay is a share (21% in total) of the lap pay that car earned since its last stop, never a fixed fee, so longer stints do not lower income. The Perfect Stop prize is a flat extra.
  - `UpgradeData.cost_at(level)` = baseCost x costGrowth ^ level. Every upgrade with more than one level must cost more each time (user, 2026-12-30): cars grow 1.3 per level, Junk Karts 1.5 because 1.3 rounds two levels to the same price. Cars stop at 5 levels.
  - Measured per minute with only lap pay tier 1, mistakes off (`Tests/diag_income_mix.tscn`): 6 karts $13, 3 passes, 1 stop; 24 cars on three tracks $172, 16 passes, 13 stops; 43 cars $344, 128 passes, 20 stops.
  - Prices of all GP track cars and kits were doubled to make up for the extra income. Estimated minutes (`Tests/diag_price_pacing.tscn`, always buys the cheapest upgrade, ignores pace gains and pit queues), before -> after: first Formula 1 198 -> 188 and whole tree 225 -> 266 with one car per type; 99 -> 81 and 112 -> 105 with six per type.

- **Overtake Bonus price (2026-12-31)**: 60 then 180 -> 120 then 480. `Tests/diag_income_mix.tscn` (mistakes off, 3 seeds) just after Club Track opens: 13.5 passes and $30 of base lap pay per minute, so with both levels passes were 35-40% of income. The second level now costs about as much as filling the club track, where passes are about 16% of income. In `diag_price_pacing` (always buys the cheapest) the share at Club Track goes from 29% to 21%; the target is 10-25%.

## Scripts/CinematicCamera.gd

- **_process smoothing**: position uses exponential smoothing with a time constant scaled by sim time_scale. Zoom ramps with the enter time when zooming in and the exit time when zooming out. When inactive, position eases to screen centre and zoom to 1 over the exit time; the world_root transform is reset to identity only when fully inactive. The ring follows the target with the class tint colour.

## Scripts/UpgradeManager.gd and UpgradeEffect.gd

- **CAR_SPEED (non-targeted)**: PERCENT_ADD / MULTIPLIER scale the car speed by the per-level value.
- **_effect_fraction**: Track applies it as `multiplier *= (1.0 + amount)` (also a doc contract in the script).
- **UpgradeEffect.targetClassId**: empty applies to every kart; otherwise only karts whose `VehicleClassData.class_id` matches (also a doc contract in the script).

## Scripts/GameEvents.gd

- **UpgradesMenuVisibilityChanged(is_open)**: raised when the garage overlay opens or closes, so HUD layers can hide while the garage covers them.

## Scripts/UpgradeTreeLayout.gd

- Pure logic with no stored state: positions derive from the upgrade list, reveal tiers from an explicit owned set.
- **GROUP_PROGRESSION**: column order. Starter car first, then the classes you unlock, then shared Global tiers. Unknown groups sort alphabetically after the known ones; "Global" is always last.
- **TREE_ROW_PITCH (350)**, **TREE_COLUMN_PITCH (260)**, **BLOCK_PITCH (192)**, **COLUMN_PITCH (288)**: row/column spacing for the layered tree; BLOCK_PITCH and COLUMN_PITCH are the fallback per-group grid when BasePayStep is absent. Row pitch is larger than one tile so diagonal parent-child lines clear neighbouring 176 px tiles; column pitch leaves room for the level/cost labels that overhang a tile's top-left edge.
- **compute()**: trunk / root is BasePayStep if present; otherwise it falls back to the old per-group column layout. With a root, BFS depth picks each node's row and a shared prerequisite target attaches to its shallowest parent (saveID breaks ties). Children are ordered with leaf upgrades flanking branched children so the progression chain stays centred. Each row starts evenly spaced around the tree centre; 240 relax passes pull each node toward its parent/children average and then project every row back onto minimum column spacing (PAVA on x[i] - i * pitch). Current 47-node map: 2469.8 x 2752.0, min pairwise distance 260.0, 0 tile overlaps, 0 edge crossings, 0 edge-through-tile hits, label readability 50.2 px at minimum zoom.
- **rings()**: BFS ring index (depth) per upgrade, mirroring compute()'s internal depth logic (same root, children and attachment rules).

## Scripts/UpgradeButton.gd

- **RevealTier**: driven by distance from the buyable frontier (see UpgradesMenu). AVAILABLE = prerequisites owned, can be bought (or maxed out). VISIBLE_LOCKED and MARKED = drawn as an unknown card (`???`, question mark). HIDDEN = not drawn.
- **Palette**: INK..SHADOW is the "kart livery" palette from the UI style spec (chunky bodywork, INK outlines, hard shadow). PALETTE_* is the shared garage palette and the single source for upgrade-tree colours; values mirror `Resources/UI/RaceTheme.tres` (graphite surface, off-white text, marshal yellow, rental amber, sport teal). UpgradesMenu.gd reads these too.
- **cluster_owned / SetClusterOwned()**: set by UpgradesMenu. When false, locked nodes use the MARKED render tier. Both locked tiers currently look the same; the stored `tier` keeps the menu's value.
- **_previous_tier**: used by UpdateVisuals to fire the reveal flare on hidden / marked -> visible transitions.
- **kartIcon**: shown instead of the SVG part icon on kart purchases (CAR_AMOUNT). Assigned by UpgradesMenu when the tile is spawned; stays null when the local sprite file is missing, keeping the SVG icon.
- **_on_pressed**: only the AVAILABLE tier is buyable; other tiers just select the node, and the detail panel explains what has to be bought first.
- **_apply_style**: maxed cards are dimmed (DONE_TINT), sit on a smaller shadow and ignore hover, so they never draw the eye.
- **_make_card_style**: INK outline 3 (6 on the base), 4 px stepped corners, crisp edges (anti-aliasing off), hard 4x4 offset shadow. Children are absolutely positioned in the scene, so the thicker base border does not move them.
- **_apply_icon_plate_style**: dark inset plate = deep asphalt recess with a thin INK outline, stepped corners, no shadow.
- **TriggerRevealFlare**: scale pulse (1 -> 1.12 in 0.12 s, back to 1 in 0.18 s); triggered from UpdateVisuals on reveal. The menu may also call it directly.

## Scripts/UpgradesMenu.gd

- **Reveal tiers**: AVAILABLE = prerequisites owned, buyable now (teal tint when affordable). MARKED = one step ahead, "?" placeholder, identity hidden until it can be bought, also when another upgrade in its group is owned. VISIBLE_LOCKED (full greyed-out preview) is no longer assigned. HIDDEN = two or more steps ahead, not drawn, so there is only ever one row of "?" (2026-12-28: two rows read as clutter after the first purchase).
- **Colours**: RACING_RED / LIVERY_WHITE / STRIPE_YELLOW / AFFORD_GREEN / CANNOT_AFFORD_RED are the livery palette from the UI style spec (same values as RaceTheme.tres), used for the chequer strip and the detail panel status and cost text. Other colours come from the shared palette in UpgradeButton.gd.
- **Chequer strip**: 8 px squares alternating livery white / racing red (same motif as the HUD strip), pinned to the top bar's top edge, y 0..8 (the title starts at y 12, so nothing is covered).
- **EMBLEM_PATH / HAZARD_STRIP_PATH / KERB_STRIP_PATHS**: chrome-art nodes added in the scene; textures and styles come from MenuArt, only the node paths live here. Panel, plate and button styling comes from RaceTheme.tres (TitlePlate, PrimaryButton, Panel). `_apply_menu_art` is presentation only.
- **KART_SPRITE_PATH**: the shared kart sprite lives in local, git-ignored Content/Temp, so a missing file just leaves tiles on their SVG icons. Per-class kart tiles prefer `Resources/Karts/{class_id}.png` and fall back to the shared f1_pixel.png sprite. `_kart_icon_resource` loads the shared sprite once for all tiles.
- **_layout_positions**: cached `UpgradeTreeLayout.compute()` positions keyed by UpgradeData; recomputed when the upgrade database changes. `_min_zoom` comes from the computed layout bounds (fits 896x720, halved, clamped 0.1..1.0).
- **_fit_title_label**: shrinks the title label rect to the measured width of "Garage" in the themed HeadingLabel font, so the red TitlePlate behind it hugs the text (the 12 px padding comes from the plate's own offsets in the scene).
- **_is_kart_purchase**: a CAR_AMOUNT effect adds a kart to the field; everything else is a part fitted to the fleet (drives "Hire kart" vs "Fit part").
- **GenerateConnections**: track lines are red / white kerbs when the child node cannot be afforded, green / white when it can; an under-construction texture for marked / unrevealed connections; purple when child and prerequisite are both maxed. Prerequisite-less upgrades other than BasePayStep also draw a virtual line to BasePayStep, matching the layout. Every line is fully opaque, and state is encoded by width: 16 marked, 20 visible-locked, 22 buyable, 26 for the lit frontier overlay.
- **Lit path overlay**: thicker white lines from the owned chain out to the buyable frontier.
- **ZoomToNext**: prefers affordable buyable (non-maxed) visible nodes, then any buyable, then any visible; picks the candidate nearest the view centre. The free-area target is the centre left of the detail panel and below the top bar: ((viewport.x - PANEL_WIDTH) * 0.5, (TOP_BAR_HEIGHT + viewport.y) * 0.5). `_compute_reset_pan` centres the tree in the same area.
- **_format_effects MULTIPLIER**: Track applies the value as x(1 + value), so the displayed value * 100 reads as +20% for 0.2.
- **_format_effects FIELD_CAPACITY**: displays "+4 field capacity per level" so capacity tiles do not fall back to the default "Speed" label.
- **_cluster_summary_text**: lists every revealed part in the selected node's group with its level and status, so the detail panel reads as a type summary.

## Resources/UI/KartArt.gd

- Runtime-painted kart sprites from a real kart silhouette (2:3 ratio), pixel by pixel from a measured silhouette profile, with wheels, cockpit, steering wheel, accent colours and shading; no external files. The nose is in the top row and the sprite is rotated +90 deg at runtime (an orientation contract kept as a doc comment in the script).
- **Silhouette data**: 20 bands as fractions of width / height; each entry is (height_pct, left_pct, right_pct), the body outline at that height. The base comes from a reference image of a kart (509x764). Variants modify widths: Sport has a narrower waist and pointed nose, GT wider fenders and a shorter body, Formula a narrow body throughout plus wings.
- **Chassis ids**: Rental 0, Sport 1, GT 2, Formula 3. Shapes: roll bar (Rental only), front / rear wings (Formula only), rear spoiler (Sport only). Accent colours per class.
- **Mask codes**: 0 empty, 1 body, 2 wheel, 3 cockpit, 4 steering wheel, 5 roll bar, 6 wing, 7 spoiler.
- **COCKPIT_SHADE** (0.3): darken factor for the cockpit colour.

## Resources/UI/MenuArt.gd

- Runtime-generated pixel chrome for the garage menu, same pattern as Kart.gd's particle puff texture: paint an Image pixel by pixel, then wrap it in an ImageTexture. No new image files.
- **Palette**: shared colours come from UpgradeNode; only the track-sampled accents live here: KERB_RED #D93333, PIT_YELLOW #F2CC33, NEAR_BLACK #141619. OFF_WHITE / SIGN_YELLOW / GRAPHITE alias the UpgradeNode palette (#e8e6df, #f2c94c, #1a1d22).
- **PIT_SPRITE_PATH / pit_building_region**: When the sprite is missing or not imported, `pit_building_region()` returns null and the menu skips the emblem. PIT_CROP is an AtlasTexture crop of the roof and first bays of the left end of the 1152x864 `Content/Art/pitbuilding.png` (opaque bbox (54,200)-(1098,662)). Aspect 6:5 reads as ~77x64 px inside the 84 px top bar.
- **kerb_dash_texture**: 16x8, red left half, off-white right half, crisp pixels; tiled along a strip it reads as a kerb.
- **track_line_texture**: 16x16, an 8 px asphalt strip down the middle (rows 4-11, no centre line) with 4 px red / off-white kerbs on the top and bottom edges. Red / off-white alternate along x (left 8 px kerb_color, right 8 px OFF_WHITE). The kerb red is brighter than KERB_RED and the asphalt near-black, so kerbs stay readable now that every connection line is fully opaque.
- **track_under_construction_texture**: dark asphalt with grey edges and diagonal yellow hazard stripes, for connections to not-yet-revealed upgrades.
- **hazard_tile**: 32x32, 8 px yellow / 8 px near-black 45-degree bands. The band index repeats every 16 px, which divides the tile, so it wraps cleanly on both axes.
- **sign_plate_style**: marshal-yellow fill, 2 px near-black border, square corners, the same hard 2 px offset shadow as RaceTheme panels. Pass a different bg_color for hover / pressed variants.
- **focus_outline_style**: hollow near-black outline so keyboard focus is visible on the yellow board.
- **hint_plate_style**: a duplicate of the theme's Panel style with a graphite fill at 85% alpha, so the shared theme resource is never edited in place.

## Scripts/MainMenu.gd and SettingsMenu.gd

- **MainMenu**: main menu and in-game Esc pause menu. It boots visible with the scene tree paused; "Play" hides it and unpauses. Esc in-game reopens it ("Resume"), Esc again resumes. Esc is ignored while the garage or the settings panel is open so their own handlers close them first.
- **_on_settings_pressed**: switching the SettingsMenu panel root to PROCESS_MODE_ALWAYS is enough because children use INHERIT, so the whole settings UI (sliders, dropdowns, close button, Esc) works while the tree is paused behind it. If the settings panel could not run while paused, the player would be stuck on a dead screen.
- **_on_settings_menu_visibility_changed**: restores SettingsMenu's previous process_mode, so a hidden SettingsMenu never keeps PROCESS_MODE_ALWAYS and can never eat input after it is closed.
- **SettingsMenu**: display mode, window size, vsync and Master / Music / SFX volumes. Every change is applied to DisplayServer / AudioServer straight away and saved to `user://settings.cfg`; `_ready()` re-applies the saved file. The race keeps running behind this panel (no pause). The MODE_* constants are the OptionButton index order of the display mode dropdown.
- **MASTER_BUS / MUSIC_BUS / SFX_BUS**: the buses live in `default_bus_layout.tres`; `_ensure_audio_buses` only recreates Music and SFX if that file is missing.
- **_is_loading**: sets the UI without saving the loaded values straight back to disk.
- **_on_display_mode_selected**: leaving fullscreen re-applies the chosen windowed resolution.

## Scripts/AudioManager.gd

- **Swapping a sound**: open `Scenes/AudioManager.tscn`, select the root and change the `stream` of a cue in the Inspector. Volume, pitch variation and minimum time between repeats sit on the same cue (`Resources/SoundCue.gd`).
- **Generated files**: `Content/Audio/*.wav` come from `Tools/GenerateSounds.gd` (run Godot with `--headless --path . -s res://Tools/GenerateSounds.gd`, then `--import`). Running it overwrites the sound effects, so give hand-picked replacements a different name.
- **Sound style**: soft and minimal (sine tones, muffled noise, slow fade-ins). A first 8-bit set with square waves was rejected as "a bit much". Keep new sounds free of square waves and bright noise.
- **Music**: synthwave / electronic is the chosen direction. Source and licence are in `Content/Audio/SOURCES.md`. The player volume puts the track at about -33 dB average, so match that when swapping (a louder file needs a lower `volume_db`).
- **Music loop**: a replacement track needs its loop option turned on in the Import tab for a gapless loop. The `finished` signal restarts it either way, with a small gap.
- **min_interval**: keeps a 20-car field from stacking sounds. The lap payout is the quietest cue with a long interval because it is by far the most common event.
- **Garage open**: race cues are silent because the garage covers the track; lap payout and UI cues still play.
- **Missed pit tap**: silent on purpose (`Design/PitTapExecutionPlan.md`). The same signal also fires when the player never tapped.
- **silent_ui group**: buttons in it get no hover or click sound. Used by the full-screen boost button in `Scenes/track.tscn`.
- **Test**: `Tests/audio_check.tscn` compares race events with cues played, with 20 karts at 4x speed.

## Scripts/MainViewUi.gd

- **INK / LIVERY_WHITE / RACING_RED / STRIPE_YELLOW**: RaceTheme palette (UI style spec).
- **Chequer strip**: a racing-red / white strip across the top edge of TopLeftPanel, built as a sibling overlay (not a PanelContainer child, which would be stretched into the content rect) and offset from the panel's position. Presentation only. It sits inside the panel's 2 px border, flush under the top border, 2 px clear of the side borders (4 px inset), 2 px above the content rect; 44 blocks x 8 px = 352 px inside the 360 px panel.
- **OnUpgradesMenuVisibilityChanged**: the garage covers the whole screen, so the HUD panels are hidden while it is open and restored when it closes.
- **_unhandled_input**: debug-only dev key list (F1..F5), hidden by default. It toggles independently of Track.gd's F1 debug drawer without consuming the key event.
- **_update_boost_meter**: the gauge shows the boost charge from `Track.get_boost_charge()`; the tab reads READY, the multiplier during a burst, or the charge in percent.
- **_update_hint**: while a kart is in the pits the hint explains the pit tap, until the first perfect tap of the session.
- **GoalPanel**: shows the next unbought step on the way to the first unowned goal in `GOAL_IDS`.

## Garage look (UpgradeButton, UpgradesMenu, GarageRopes, wall.gdshader)

- **CARD_SIZE** (216 x 244): big enough for two-line names at 22 px and a 42 px price band; with today's tree spacing no cards overlap and no rope crosses a card (`Tests/tree_layout_test.gd`).
- **ROPE_WIDTH / PATH_WIDTH_SCALE / MIN_SCREEN_WIDTH**: 12 px matches the rope picture's height; the selected path is half as wide again so it stands out without relying on colour; the screen minimum keeps ropes visible on the fully zoomed-out tree.
- **FAR_ZOOM** (0.45): below this, names and prices are unreadable, so cards switch to one large symbol.
- **darken** (0.5): the raw pegboard competed with the cards.
- **Mipmaps** (all garage PNGs): without them the pixel art shimmers when zoomed out.

## Tests

Context moved out of the harness comments in `Tests/*.gd`. Output lines are short summaries; every harness must quit on a watchdog timer.

- **art_style_check**: boots the real main scene, dismisses the main menu, switches to a generated circuit (F3), runs at 4x for 5 s, prints one `ARTSTYLE` line (`draw_calls`, `karts`, `kerb_width_variance_px`, `kerb_max_channel`). Targets: draw calls <= 150, kerb width variance <= 1 px, kerb max channel <= 0.65. Draw calls are sampled every 0.25 s and the peak is kept (headless reports 0). The kerb check parses `kerb_red` / `kerb_white` and the stroke width from `ProceduralTrackRenderer.gd`; both edges of every slice use one constant width, so per-slice drift shows up as variance. The visual review frame is skipped in headless.
- **catalogue_playtest**: one run, no scene reload (earlier upgrades stay applied): three 60 real-second windows at 4x = 240 sim seconds each. A = all-Rental plain, B = Rental +10% pace, C = one Sport kart joins +10% pace. Pace "purchases" are `GameEvents` signal emits (the four per-class pace signals, one 10% step = one Power Kit + one Corner Kit), never shop buys, so `money_delta` per window is pure income (`Economy` adds `currentIncomePerLap` per completed lap). Passes are `OvertakeCompleted` events; rates are per SIM minute (`sim_seconds = window seconds * time_scale`). Prints one `PLAYTEST` line per window plus one snapshot per kart; ends with `PLAYTEST ALL DONE`. Two baseline Rentals are added before window A, because an overtake needs a leader ahead and `Track._spawn_kart` picks class by kart count. 4x goes through the F2 path with a direct-set fallback.
- **cinematic_check**: prints `CINEMATIC PASS` / `FAIL` lines, `CINEMATIC RESULT fails=<n>`, then `CINEMATIC ALL DONE`; exit code 1 on failure. Mouse clicks call `track._input` directly: in headless the window is not 1920x1080 and the `canvas_items` stretch rescales mouse positions sent through the pipeline, so they would miss the karts. Tab and Esc are non-positional and use the real pipeline. The retarget check picks a kart farther than 2x the pick radius from the current target; the empty-space click is >= 200 px from every kart.
- **diag_backwards**: 8 karts, mistakes and overtaking on, 300 sim s at 4x; logs episodes where a body moves against the track direction at speed < -10 for more than 0.5 s. A forced wrong-way test at 60 s turns kart 3 fully round to check the safety net in `_body_steer_target`, then follows it 4 more sim seconds to see if it loops.
- **diag_corner_speed**: solo laps per vehicle class (all 12), mistakes and overtaking off. Each class runs twice: configured `corner_speed_factor` and factor x1.25 (the probe gives a slope even for classes at 1.0); 8x, run cap 400 s, stats from the second lap (lap 1 is a standing start). Prints per-class ratio vs fastest measured, the target from `TARGET_LAP_RATIO`, and the factor that should hit it (solved from T(f) = A + B/f). `factor_bound=true` marks classes whose corner speed does not move because they are top-speed-bound.
- **diag_export_slices**: dumps each authored track to JSON (centre, normal, widths, paths, shared line) for offline fitting.
- **diag_follow**: checks whether the kart guide tracks the cruise path target or stays near the centre. Events are turned off through the game's own F5 + F6 toggles. Samples kart 0 on Mugello, then generated seed index 2 (4242 + 2*104729). Prints `FOLLOW` lines and one `FOLLOWLAP` trace per kart per lap (guide distance and lateral offset, resolved cruise lane, `_cruise_target_v`, gap to the nearest kart ahead).
- **diag_driver_variation**: solo lap-time effect of each driver trait at its low and high end, per class; `-- race=GT4 seeds=3` also races 6 equal karts for 240 s with and without the newer traits, and `confidence=0.33` narrows corner_confidence. Mugello, low / high end: throttle_skill +6.4% / -5.6% (Rental), about 0.8% / -0.6% (MX5, GT4), +3.2% / -2.3% (Formula 1); braking_point about 1% either way, 0 for karts that never brake; tyre_care up to 0.3% (pit timing not included); corner_confidence +16% / -11% (MX5, GT4). Narrowing corner_confidence to a third gave 0 overtakes in 6 equal-kart races, so its wide range is what makes equal cars pass.
- **diag_line_plot**: draws each circuit's road edges, shared racing line (green) and one sample driver per class to `<output_dir>/line_<label>.png`; prints how often the shared line is inside at APEX slices. Mugello plus seeds 0, 2, 5 (4242 + seed*104729). Needs no rendering.
- **diag_line_time**: racing-line quality with and without corner pins: proxy lap time of the shared line, line length, width used, match with the real-world reference line.
- **diag_mugello_align**: dumps built slices, the Path2D world transform and the raw authored curve points to `res://Tests/mugello_slices.csv` to measure the overlay against the background texture.
- **diag_multicar_pass**: measurement only. One fast Formula4 behind two slow karts on a straight in fixed layouts (two_in_row, alongside, pull_out, decoy_side, decoy_side_far, pin_cross, pin_cross_tight, pin_same_line, pin_second_in_lane, staggered), each on 3 straights, mistakes off, overtaking on, 30 s per scenario at 4x.
- **diag_overtakes**: overtake count on the current Mugello layout: 8 karts, mistakes off, overtaking on, counts `OvertakeCompleted` per kart-lap; 480 sim s at 8x.
- **diag_passpay_pit**: fires `OvertakeCompleted` for pairs of real karts and counts `PassBonusPaid`. Expected: the control pays, the pit cases (for example passing in merge cooldown) do not.
- **diag_pass_stuck**: measurement only. Boots the real main scene (Mugello), mistakes off from the start (they only add noise), overtaking on, spawns a mixed field (slow classes first). Drives the simulator's fixed steps itself (`simulator.set_process(false)`, then the same loop as `_process`) and snapshots every kart BEFORE each step, so the PASS_SETUP reason recompute uses exactly the values the brain saw. Only approximation: a third kart earlier in the brain's iteration order could have changed its own state in the same tick. Repeatable only with `--fixed-fps 60` (Track's spawn cooldown reads real frame delta). Prints `PASSDIAG` lines; ends with `PASSDIAG ALL DONE`. Measures, per state: frames, contact frames, contact starts, guide / body separation and lag, "guide in lane but body not" frames. Body-vs-leader is measured BEFORE `_resolve_bumps`, so contact is seen as the collision code sees it. Also reports the PASS_SETUP time in state and minimum gap, a window-end snapshot of karts that still have a pass target, a track profile (usable width vs the width a pass lane needs, painted road vs the widest class box), the body aim vs guide lateral, and frames where bodies are alongside but closer sideways than the pair width.
- **diag_pitqueue**: forces several karts to need fuel at once (4 karts, 230 s run) and reports how far the body is from the box when service starts, the closest two pit karts ever get, and how many stops finish. Watchdog 150 s.
- **diag_slowdowns**: measurement only. One episode = a kart has a pass target and is in FOLLOW / PASS_SETUP / PASS_COMMIT, no duration filter. Mistakes off, overtaking on, 300 sim s at 4x. Per episode: time per state, time the follow cap is active, distance lost against free speed (straight vs corner), and the reason each frame was not yet clear to pass.
- **diag_spawn**: samples a freshly spawned kart every physics frame for its first 5 s and prints how far its nose points away from the track direction, plus where the guide sits relative to the body.
- **diag_spin**: with events disabled, checks whether the body pirouettes (heading accumulates full turns) while its guide state stays CRUISE. Samples kart 0 on Mugello, then generated seed index 2.
- **pass_pay_playtest**: boots the real main scene, turns events off via F5 + F6, grows a mixed field, and measures two 60 real-second windows at 4x: pass pay OFF then ON. With events off no pass can complete (`OvertakeCompleted` comes only from the overtaking brain), so the windows measure base income only; see `Baselines/PassPayBaselines.md`. Prints `PASSPAY` lines; ends with `PASSPAY ALL DONE`.
- **shot_pitlane / shot_ui**: windowed screenshots (NOT headless, they need a renderer). shot_pitlane takes `<out_png_path>` and saves the full viewport once the first kart has left the pit lane with the F1 overlay on. shot_ui takes `<out_dir>` and saves the main menu, race HUD and upgrades menu.
- **slip_baseline**: handling-feel baseline. Boots the real game with 4 karts, samples `|slip_angle|` for ~25 s (about one Mugello lap), prints median / p95 / max and threshold shares. Run before and after a handling tune to compare.
- **smoke_test**: permanent runtime smoke harness: generator validity (5 seeds, no curvature spikes), kart movement, pit spawns, F1 / F2 / F4 keys, money lap bridge plumbing, F3 switch. Prints `SMOKE` lines; ends with `SMOKE ALL DONE`. Extend it instead of writing throwaway harnesses.
  - Esc goes through the real input pipeline so MainMenu / UpgradesMenu `_input` handlers run, then two frames pass for queued synthetic input and visibility / pause side effects to settle. Layering: the garage opens the way the game opens it (HUD button emits `UpgradesMenuButtonPressed`) without pausing the tree; Esc closes only the garage, the next Esc opens the pause menu, the third resumes. Settings opened from the paused menu must force SettingsMenu to `PROCESS_MODE_ALWAYS` (3) while open and restore INHERIT (0) on close. Signals skip process_mode input gating, so this proves wiring, visibility and the enum, not real mouse clicks while paused.
  - The settings button is read off MainMenu's exported reference, so re-laying out the menu scene cannot silently break the step.
  - Authored lanes must stay inside the painted edge (debug drawer's `visual_half_width`), inset by half the biggest car. Mugello boots first, so `visual_half_width` is Mugello's here.
  - Keys: F1 drawer, F2 speed cycle, F5 events toggle, F4 cheat (F2 must not pay via main). Pit spawns stay delayed while the upgrades menu is open.
  - Catalogue: a class-targeted purchase adds exactly one kart of that class, and class pace upgrades land only on karts of that class. Signals are synchronous, so multipliers are set before the print runs.
  - The track switch button cycles Mugello -> Spa -> Silverstone -> Mugello and leaves procedural mode (F3) for the authored circuit.
  - Hold-to-boost: spool while held, release fades back to 1.0, a kart spawned mid-boost joins at the current level (regression: an old multiply / divide left such a kart stuck at 0.2). Prints boosted vs plain desired speed and the corner risk roll: positive over the sharpest slice, zero on the straightest. The boost value is set and sampled in the same synchronous block so `Track._process` cannot overwrite it in between.
- **tree_layout_test**: loads `UpgradeDatabase.tres`, computes positions, prints a measurement table, `worst_min_zoom` and `label_readability_px`. Per-node output is sorted by saveID for determinism. Also checks min pairwise distance, ring counts, crossing count (prerequisite edges plus virtual root -> other-roots when BasePayStep is present, skipping pairs that share an endpoint), bounds, global overlap count (pairs closer than 192.0), visual overlap count (the 242 x 210 footprint including the overhanging level/cost labels), determinism, and a synthetic 20-node test.

### SimLanePlan clearance

- **COMFORT_MARGIN (8), COMFORT_COST (2.0)**: the planner prefers 8 px more side room than the hard clearance when the lane allows it. Without it the planner took the nearest lane that just fits (1 px spare) and corner yaw caused rubs. `diag_pit_pass` side rubs between a cruising and a committed kart: 12 incidents without, 6 at 4 px, 4 at 8 px (3 before the px change).

### Simulation speed (2026-12-24)

- Everything runs once per 60 Hz step, so 4x speed runs it 4 times a frame. When a step costs more than about 4 ms, 4x cannot keep up and `MAX_STEPS_PER_FRAME` (12) lets the backlog triple the frame's work. That is the sudden fps drop.
- i7-7700HQ, GTX 1060, 1080p, V-Sync off, editor build, average ms per frame, before -> after: 8 cars 2x 4.1 -> 2.8, 8 cars 4x 41 -> 3.3, 16 cars 2x 118 -> 4.3, 16 cars 4x 117 -> 35 (still too slow). Rendering is about 1.6 ms of that.
- What paid: skip predictions for karts that cannot be reached or are already behind, work out the reactive passing lane only when the planner has none, test `_needs_pit_service` before the pit window, share one `get_nearby_karts` list per step, cache half extents on the kart.
- `SimLanePlan.cache_track` copies slice target speeds: call it again if `target_speed` is ever changed after `set_circuit`.
- Check any change here with `Tests/diag_state_hash.tscn` (`--fixed-fps 60`; hashes must match the old build when behaviour should not change) and `Tests/diag_perf.tscn` (windowed).
- **Second pass (2026-12-25)**, same machine, average ms per frame, two alternated runs, before -> after: 8 cars 1x 3.0 -> 2.4, 2x 3.6 -> 2.6, 4x 6.2 -> 3.0; 16 cars 1x 5.0 -> 2.7, 2x 12.9 -> 3.6, 4x 84 -> 6.7. The step itself (`Tests/diag_step_cost.tscn`, 8/16/24 cars on 3 tracks) is 2.07 to 2.30 times faster with identical positions, states and events.
- **Floor**: an empty scene costs about 1.8 ms a frame here and the game with the simulation off about 1.96 ms (`Tests/diag_frame_floor.tscn`), so 1x frames cannot get twice as fast by changing game code.
- `Kart.step_*` and `half_extents` are worked out once per kart at the start of `_step_guide`. Fuel and tyre factors are refreshed again after wear and in `_desired_speed`.
- `SimDefense.pace_advantage` is remembered per attacker and leader only while `_update_overtaking` runs, because its inputs do not change there.
- `SimOvertaking._detect_completed_passes` skips a kart's row until its karts could have moved far enough to cross a limit.
- The sorted kart list and the nearby lists are kept until the order or the field changes. They do not watch `elevation_layer`: clear `_nearby_cache` if that ever changes during a race.
- `UpgradesMenu.OnMoneyChanged` does not refresh the tree while the menu is closed; opening it refreshes. Before, every lap and overtake payout rebuilt the whole tree.
- Keep the order of multiplications in these functions: regrouping changes the last bits and the state hashes stop matching.
- Tests without their own `seed()` differ from run to run, and `diag_pit_visits` measures for a fixed real time, so compare builds only with a forced seed and a fixed tick count.
- **Third pass (2026-12-30), full save**: 59 karts, 20 per track on all three tracks. Real time, windowed, same i7-7700HQ / GTX 1060 with another program using the whole processor, average ms per frame, two paired runs: 222 and 226 -> 13.3 and 12.2. Loading the save 5.1 s -> 3.3 s. Before, one step of all three tracks cost more than 16.7 ms, so every frame ran the full `MAX_STEPS_PER_FRAME`.
- **Each track steps on its own thread** (`RaceSimulator.run_on_own_thread`, only used when `Track.gd` builds the nested tracks). It runs before the main thread's `_process` functions, so the camera and UI see this frame's positions.
- Code in `Scripts/Track/Sim/`, `Kart.gd` and `EffectPool.gd` runs on that thread. It must not touch nodes outside its own simulator. Use `sim.announce(GameEvents.X, [...])` instead of `emit`, and `sim.random` instead of `randf()`.
- `Track._process` calls `send_waiting_events()`, so money, sounds and popups still run on the main thread in the same frame.
- Tracks have their own random generators, so a seeded nested race differs from older builds. Mistakes / bumps / overtakes over 3 long races: 247 / 49 / 130 -> 240 / 51 / 123.
- `GameEnums.GuideState.X` is looked up through the autoload each time (2 to 4 times the cost of a constant). The Sim files use `const GuideState = GameEnums.GuideState`.
- `SimOvertaking.cache_corners`, `SimDefense.cache_track`, `SimGeometry.cache_track` and `SimLanePlan.cache_track` copy slice data: `set_circuit` calls them, call them again if slices ever change after it.
- Check with `Tests/diag_full_step.tscn` (cost and hash, headless), `Tests/diag_threads.tscn` (`threads=1` and `threads=0` must give the same hash, `--fixed-fps 60`) and `Tests/diag_full_game.tscn` (windowed). They need a copy of a save slot in `user://perf`.

## Slipstream (ConfigData.slipstream_*, SimGuide)

- `slipstream_speed_bonus` 0.08: share of top speed added right behind the kart ahead, fading to 0 at `slipstream_length` px. Capped by the corner limit plus `slipstream_straight_allowance`.
- `slipstream_accel_bonus` 0.25: extra acceleration at full tow. `slipstream_straight_allowance` 0.08: how far the tow may exceed the slice speed limit at full strength on a straight, fading to 0 at SimDefense.CORNER_SEVERITY_MIN, so real corners get nothing.
- `diag_slipstream`, 12 runs (Rental x6, GT4 x6, S2000/GT4 x3, MP4_4/Formula1 x3; 3 seeds), before -> with those two -> also THROTTLE_TOP_SPEED_SHARE 0.4: similar-pace overtakes 46 -> 59 -> 72 (Rental 5 -> 10 -> 25); contacts 186 -> 173 -> 149; laps 541.6 -> 543.4 -> 545.2. GT4 tow gain 0 -> mean +1.9, max +18 px/s.
- Why the allowance exists: without it the tow only raises top speed and does nothing where the corner limit is lower. On Mugello the highest corner limit is below top speed for the whole lap for MX5 (209 vs 229 px/s), S2000 (230 vs 250) and GT4 (250 vs 284): 6 GT4s gained 0 px/s in 120 s. Same run: Rental mean +1.9, max +6 px/s; Formula 1 mean +2.5, max +26 px/s, with a gain in 24% of tow time. For the same reason extra top speed is worth nothing to those three classes there.
- `slipstream_fade_time` is slower than `slipstream_build_time` so a kart keeps some tow while pulling out to pass.
- `slipstream_length` 220: at 120 the tow was under half strength at the 60-140 px gaps karts really follow at.
- **Tow, then pull out**: FOLLOW drives the leader's path at the follower's own track position (`_tow_lane_v`), so it stays in the wake without cutting corners early. PASS_SETUP starts at a BODY gap of `_pull_out_distance`: closing speed x SETUP_TTC_SECONDS, at least SETUP_DISTANCE (80). Closing speed is limited by `pace_advantage`, because a leader braking first looks like a big closing speed. PASS_SETUP tucks back into FOLLOW past that gap + SETUP_ABORT_MARGIN (40); a hampered target (`_is_hampered`: spinning, any mistake, on the runoff, blown tyres or no fuel) keeps the full SETUP_ABORT_DISTANCE and the uncapped closing speed.
- The tow is applied before the follow cap, so it cannot push a kart into the leader. FOLLOW_CAP_RATE is 0.6 so the cap does not eat the tow.
- `diag_slipstream` (4 fields x 3 seeds x 240 s, mistakes off, similar-pace pairs), old -> new: chase time in the tow 8-47% -> 58-77%; time over 60 px back, off line and without tow 25-63% -> 11-29%; overtakes 581 -> 579; contacts 319 -> 300. Laps: Rental/Sport +0.9%, Junk/F4 +0.1%, F1/MP4_4 -0.3%, S2000/GT4 -0.8% (its contacts 45 -> 61).
- S2000/GT4, 6 seeds, mean laps / contacts: old 42.86 / 13.0; SETUP_DISTANCE 55 42.39 / 21.3; 80 42.56 / 17.7; 80 with margin 80 42.64 / 14.8 but less time in the tow (54% against 61%).
- **No pull-out before a corner** (`_reaches_leader_before_corner`): a kart may only pull out if it can close the body gap before the next corner (severity >= SimDefense.CORNER_SEVERITY_MIN). It uses the top-speed difference plus tow, not the current closing speed, because the leader braking first looks like closing. Top speeds include fuel and tyre condition. Attackers more than CORNER_WAIT_MAX_ADVANTAGE (0.15) faster, and any attack on a hampered leader, skip the check. Karts already pulled out tuck back in when they would need more than CORNER_TUCK_TIME_FACTOR (1.5) times the time left and are still more than CORNER_TUCK_MIN_GAP (12) px behind.
- `diag_slipstream` before -> after the corner check (12 runs): similar-pace pull-outs within 1.5 s of a corner 487 -> 110 (only 15 of the 487 were ahead 4 s later); overtakes 579 -> 576; laps -0.4%; contacts 300 -> 333. Using current closing speed as well: 134 and 361 contacts. No tuck from PASS_COMMIT: 144 and 343. Tuck gap 30: 114 and 404.
- **Leaving room for a car alongside** (`SimBody._leave_side_room`): a CRUISE body steers straight at its racing line, so it used to turn into a car beside it. Every racing state now clamps its steer target to a car width plus SIDE_ROOM_MARGIN (6 px) from any kart whose body is within SIDE_ROOM_REACH (10 px) nose to tail. A kart directly ahead or behind is ignored; with karts on both sides it aims for the middle.
- `diag_slipstream`, 12 runs, off -> on: contacts 333 -> 185; side contacts where the CRUISE kart moved into a PASS_COMMIT kart 77 -> 19, the reverse 53 -> 32; overtakes 576 -> 585; laps 492.3 -> 494.8. Margin 3: 226 contacts. Reach 25 with margin 3: 276 contacts, but 628 overtakes. After the condition and hampered checks: 193 contacts, 586 overtakes, 495.0 laps. Cost with 16 karts: body step 1.1 -> 1.5 ms (`diag_perf`); the centre-distance test comes first to keep it there.
- `SLIPSTREAM_SEARCH_MARGIN`: centre-distance prefilter slack over the body gap, so the costlier gap check only runs for nearby karts.

## Scripts/Kart/VehicleClassData.gd

### paid_px_per_sec

Paid lap length (authored_lap_length x lap_pay_multiplier) divided by a solo lap time: 6 drivers, mistakes off, no kits or driver training. Re-measure with `Tests/diag_class_earnings.tscn` after changing class stats, track shapes or lap_pay_multiplier.

### pay_multiplier

Extra lap pay for one class, so dearer cars are worth their price without changing lap times. GP cars: GT3 1.5, Formula 2 2.0, LMP2 2.4, MP4/4 2.5, Hypercar 3.6, Formula 1 3.4. The first car of a type then pays its price back in 17 to 25 minutes at base pay (before this it was 25 minutes for a GT3 and 86 for a Formula 1). `earning()` (paid_px_per_sec x pay_multiplier) also decides which cars race on a full track, so keep it in the same order as the prices.

### parts_pace_share

Pace gained per unit of average stat gain (speed, acceleration, braking, grip) with every car part at tier 3. A full track uses it to rank cars with their parts included, without measuring a lap. Re-measure with `Tests/diag_part_pace.tscn` after changing class stats or parts (class names after `--` split it into parallel runs; a car and its next car must be in the same run). Runs repeat exactly; before the simulators were seeded, shares moved by up to 0.1 between runs.

Measured 2026-12-31, pace in paid px per second. The target is the next car's stock pace, or the fixed gain in `CarPartsDesign.md`:

  - Formula1 stock=413.6 maxed=449.2 gain=8.6% target=455.0 off=-1.3% share=0.57
  - Formula2 stock=339.8 maxed=382.6 gain=12.6% target=378.5 off=+1.1% share=0.84
  - Formula4 stock=243.7 maxed=267.4 gain=9.7% target=265.6 off=+0.7% share=0.72
  - GT3 stock=281.4 maxed=310.0 gain=10.2% target=309.8 off=+0.1% share=0.57
  - GT4 stock=228.9 maxed=263.7 gain=15.2% target=265.6 off=-0.7% share=0.51
  - Hypercar stock=318.2 maxed=354.0 gain=11.3% target=350.0 off=+1.1% share=0.63
  - JunkKart stock=50.7 maxed=64.1 gain=26.5% target=63.9 off=+0.4% share=0.88
  - LMP2 stock=309.8 maxed=334.7 gain=8.0% target=334.6 off=+0.0% share=0.59
  - MP4_4 stock=378.5 maxed=416.3 gain=10.0% target=413.6 off=+0.7% share=0.67
  - MX5 stock=188.4 maxed=212.7 gain=12.9% target=211.0 off=+0.8% share=0.54
  - RentalKart stock=63.9 maxed=83.5 gain=30.8% target=84.6 off=-1.2% share=0.79
  - S2000 stock=211.0 maxed=228.8 gain=8.4% target=228.9 off=-0.0% share=0.56
  - SportKart stock=84.6 maxed=94.4 gain=11.7% target=94.7 off=-0.3% share=0.78
  - SuperKart stock=265.6 maxed=293.7 gain=10.6% target=292.2 off=+0.5% share=0.70

### Car part prices

Rule: tier 1 = 0.95 x car price x pace target, at least $2, and each tier doubles. Estimated minutes with `Tests/diag_price_pacing.tscn` (always buys the cheapest upgrade and ignores the pace that parts give, so it overstates the slowdown), kits -> parts: whole tree 219 -> 247 with one car per type and 104 -> 120 with six; first Sport Kart 11 -> 18 and 7 -> 12, because the cheap Junk and Rental parts are bought first.

## Scripts/BuyAdvisor.gd and GoalPanel.gd

The NEXT panel names the next unlock, unless a cheaper upgrade earns itself back before the unlock would be reached: cost / income + unlock cost / (income + gain) < unlock cost / income. Of those it shows the one with the shortest payback. Income is estimated from lap pay only (cars that fit on each track, car parts, lap pay and pit stop pay); pass pay, driver training and pit speed are left out, so it never recommends those before the last goal.

Bots in `Tests/diag_price_pacing.tscn` (estimated minutes, 2026-12-31), buying only the next unlock -> following the panel: Club Track 13 -> 8, GP Track 28 -> 18, Formula 1 63 -> 41, Title Sponsor 88 -> 56, everything 117 -> 84. The kart track is full (8 karts) when Club Track is bought; before it had 4.

`BETTER_CAR_WAIT_MINUTES` (1.0): a car is not suggested while a better-paying car for the same track costs less than this many minutes of income. Payback alone kept suggesting Junk Karts after the first Rental Kart, although Junk Karts lose their place first once the track is full. In `diag_price_pacing` Club Track goes from 8 to 9 min, GP Track (18) and Formula 1 (41) stay the same.

`BuyNextJunk` has 4 levels, not 5: the game starts with one Junk Kart, so this also makes 5.

## Driver training and pit prices

`Tests/diag_upgrade_worth.tscn`, 2026-12-31: gain in lap pay per minute on a busy track (12 karts on the kart track, 16 on Club Track, 20 on GP), 240 s after a 60 s warm-up, mistakes on. Pass pay is not counted.

| Group | Cost then | Kart | Club | GP |
| --- | --- | --- | --- | --- |
| Pit crew (all 7), 2 seeds, GP 1 | 1090 | +4.4% | +20.2% | +20.3% |
| Driver pace (4) | 1250 | +3.5% | +4.2% | +4.6% |
| Driver pits (3) | 620 | +1.8% | +1.2% | +0.8% |
| Driver passing (3) | 950 | -0.1% | +0.3% | +0.1% |
| Driver safety (6) | 2830 | -0.2% | +0.3% | -0.1% |

The driver rows are 3 seeds on top of a full pit crew (`with_pits`); without it, karts queue for the pit boxes and faster drivers gain almost nothing. Differences under about 2% are within the spread between seeds.

Income following the NEXT panel is about $640 per minute at the first Formula 1, so pit crew pays back in about 9 minutes there and driver pace took about 43. Pit prices stay; driver training went from 5650 to 2640 in total, which brings driver pace to about 23 minutes. Passing and safety still earn next to nothing at any price: they only change what you see (fewer spins). In `diag_price_pacing` the panel follower is unchanged (84 min); the bot that always buys the cheapest reaches Club Track at 44 min instead of 38, because it now buys driver training earlier.
