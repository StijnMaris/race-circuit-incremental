class_name RaceSimulator
extends Node2D

## Fixed-step hybrid rubber-leash race simulation (Design Sections 4, 5, 7.1).
##
## Step 1 - Guide (Sections 4.1/4.2): each kart has a 1D guide point at
## (distance_along_track, lateral_offset) on the track spine. The guide advances along distance_along_track, slowed by the
## elastic leash whenever the visible body falls too far behind it.
## Step 2 - Body (Sections 5.1/5.2): the visible Node2D kart steers toward
## a bounded pursuit point on its guide lane (see _step_body) with
## real momentum, which produces natural slip angle.
## Step 3 - Bumps (Section 5.3): pairs whose rotated collision boxes
## overlap are pushed apart, with an impulse and event on fresh contact only.
##
## IMPORTANT transform assumption: this node must sit at the origin with
## identity transform. Slice positions are world-space positions, and karts
## are children of this node, so kart.position only matches those world
## positions when this node's transform is identity. (Comment only in
## Session 3.1 - deliberately no assert and no _ready warning.)
##
## Sessions 4.1-4.3 extend this same file. Keep the _step_guide /
## _step_body split: neighbour, overtaking, bump and mistake passes will
## slot into those two steps without merging them.

# Fixed simulation step (Design Section 7.1): 60 Hz, independent of frame rate.
const FIXED_DT: float = 1.0 / 60.0
# Upper bound on sub-steps per _process call (see _process).
const MAX_STEPS_PER_FRAME: int = 12
# Grip stat the slice target_speed profile was built around (Section 4.2).
# CircuitBuilder uses REFERENCE_GRIP = 576 for sqrt(grip / curvature); the
# per-kart grip stat (Kart.grip, default 8.0) is a much smaller number, so
# corner scaling here is the ratio eff_grip / REFERENCE_GRIP_STAT.
const REFERENCE_GRIP_STAT: float = 8.0
# How fast the guide slides sideways toward target_v, in px/s.
const LATERAL_SPEED: float = 200.0

# --- Elastic leash (Design Section 4.1) ---
# Full speed while the body is within 70 px of its guide, ramping down to a
# full pause at 95 px (max_leash_length). 95 - 70 = 25 is the ramp length.
const LEASH_FULL_DISTANCE: float = 70.0
const LEASH_PAUSE_DISTANCE: float = 95.0
const LEASH_RAMP_LENGTH: float = 25.0

# --- Lookahead (Design Section 4.1) ---
# The guide aims a short distance ahead of the body:
# clamp(speed * 0.35, 35.0, 85.0). The 35 px floor matters at spawn, where
# guide_speed is 0 and there would otherwise be no lookahead at all.
# This braking/desired-speed lookahead is separate from the lateral
# lookahead below: braking keeps the full 0.35 factor, while the guide's
# lateral target samples only a shorter distance ahead. Tradeoff: a
# longer lateral lookahead gives the body more anticipation but
# phase-shifts the guide target past the line the guide is actually on
# (worse line following), while 0.0 gave the body too little
# anticipation; 0.18 (18.0-43.7 px) was the measured middle.
const LOOKAHEAD_TIME_FACTOR: float = 0.35
const LOOKAHEAD_MIN_DISTANCE: float = 35.0
const LOOKAHEAD_MAX_DISTANCE: float = 85.0
const LATERAL_LOOKAHEAD_TIME_FACTOR: float = 0.18
const LATERAL_LOOKAHEAD_MIN_DISTANCE: float = 18.0
const LATERAL_LOOKAHEAD_MAX_DISTANCE: float = 43.7

# --- Body pursuit steering ---
# The body steers at a point on its own lateral target a short,
# speed-based distance ahead of the BODY (not the guide, which can run
# up to ~95 px ahead and made the body cut across bends: measured
# 2026-12-19, body followed only ~30% of the line's sideways movement).
# When that point is more than PURSUIT_MAX_BEARING_ERROR rad off the
# nose, or the kart is below PURSUIT_MIN_SPEED while recovering from a
# spin/mistake, the body aims at the guide point instead.
const PURSUIT_TIME_FACTOR: float = 0.15
const PURSUIT_MIN_DISTANCE: float = 14.0
const PURSUIT_MAX_DISTANCE: float = 40.0
const PURSUIT_MIN_SPEED: float = 40.0
const PURSUIT_MAX_BEARING_ERROR: float = 1.2
# Nose more than this many rad off the track direction (~100 deg) =
# facing the wrong way: steer at the guide to turn back round.
const PURSUIT_WRONG_WAY_ANGLE: float = 1.75

# --- Shared racing line (_build_racing_line) ---
# Minimum-curvature line inside the cruise paths, solved once per
# circuit load: RACING_LINE_SWEEPS_PER_STRIDE passes at each
# neighbour spacing in RACING_LINE_STRIDES (slices), coarse to fine.
const RACING_LINE_STRIDES: Array[int] = [8, 4, 2, 1]
const RACING_LINE_SWEEPS_PER_STRIDE: int = 60

# Pit-exit merge tolerance (Section 2.3): close enough to the racing line.
const PIT_MERGE_TOLERANCE: float = 4.0
# Pit-exit merge slope: preferred sideways px per px travelled on the
# pit-exit ramp (0.25 = ~14 deg). The old instant slide at full
# LATERAL_SPEED crossed the ~60 px pit offset in ~0.3 s and swung the
# body ~90 deg off the track (measured 2026-12-19, Tests/diag_spawn.tscn).
const PIT_MERGE_SLOPE: float = 0.25
# Pit-lane geometry lives in "lane coordinates": lane_d(distance) is 0 at
# the lane start (pit_entry_distance px before the start line) and grows
# along the lane through the start line up to pit_lane_length() at the
# painted pit exit. The exit ramp ENDS at the lane end (exit distance
# after the start line) and may use at most PIT_MERGE_MAX_RAMP_FRACTION
# of the lane; the entry ramp is its mirror image (ends at the lane
# start, same length rule).
const PIT_MERGE_MAX_RAMP_FRACTION: float = 0.5
# Distance along the lane over which a kart slides from the pit lane into
# the pit box (and back out after the stop / spawn).
const PIT_BOX_SLIDE_DISTANCE: float = 30.0
# While a wheel-bump grip timer runs, lateral grip alignment is weakened.
const BUMP_GRIP_FACTOR: float = 0.4

# --- Wheel-to-wheel avoidance, hard bumps & runoff (Design 5.3/5.4) ---
# Soft avoidance: neighbors closer than AVOIDANCE_DISTANCE (26 px) bias
# steering away, scaled by the remaining gap and AVOIDANCE_STRENGTH.
const AVOIDANCE_DISTANCE: float = 26.0
const AVOIDANCE_STRENGTH: float = 1.2
# Hard bump: karts whose collision boxes overlap (rotated rectangles from
# VehicleClassData.body_length/body_width, see _kart_box_overlap) are
# pushed apart so sprites never overlap; fresh contact adds a BUMP_FORCE
# (110 px/s) velocity impulse along the contact normal and starts
# BUMP_GRIP_DURATION.
const BUMP_FORCE: float = 110.0
const BUMP_GRIP_DURATION: float = 0.25
# Local corridor: the body projects onto the nearest slice within this
# many slices either side of the Guide's current slice (never global).
const CORRIDOR_SEARCH_RADIUS: int = 5
# Edge margin (px inside each track edge) separating ASPHALT from KERB.
const EDGE_MARGIN: float = 4.0
# RUNOFF effects: lateral grip alignment is weakened and desired speed
# is capped; the two factors can stack with BUMP_GRIP_FACTOR.
const RUNOFF_GRIP_FACTOR: float = 0.55
const RUNOFF_SPEED_FACTOR: float = 0.65
# Hold-to-boost risk (the Scalextric rule): while boosted, _desired_speed
# scales corner speed by the boost multiplier, so a kart can be carried
# well over a corner's safe (unboosted) speed. Above BOOST_RISK_SPEED_RATIO
# times that safe speed, _boost_risk_chance_per_sec gives a per-second
# chance (growing with corner severity and excess speed, eased by driver
# consistency) of running wide, oversteering or spinning via
# _trigger_mistake. Straights are risk-free; lifting off before corners
# is the skill.
const BOOST_RISK_SPEED_RATIO: float = 1.15
const BOOST_RISK_RATE: float = 2.5
const BOOST_RISK_MIN_BOOST: float = 1.1
# Session 6.4 tune (baseline, 4 karts Mugello 25s pre-tune: median |slip|
# 4.5deg, p95 52.5deg, max 176deg spin, 16.5% over 18deg): aligns 2D
# velocity to heading 60% faster, halving sustained slip duration without
# touching top speeds. Applied to the assembled grip_factor in _step_body.
const GRIP_ALIGNMENT_MULTIPLIER: float = 1.6

# --- Mistakes, spins & chain reactions (Design Sections 6.1/6.2) ---
# Plan-tuned tuning: after a mistake ends, the same kart cannot roll
# another for MISTAKE_COOLDOWN_TIME. Durations are how long an active
# mistake lasts (the kart's mistake_timer); DEEP_ENTRY_DELAY is the
# early window where its braking drop is ignored, not its duration.
const MISTAKE_COOLDOWN_TIME: float = 4.0
const DEEP_ENTRY_DELAY: float = 0.3
const DEEP_ENTRY_DURATION: float = 0.9
const LOCKED_BRAKES_DURATION: float = 0.35
const OVERSTEER_DURATION: float = 1.1
const RUNNING_WIDE_DURATION: float = 1.0
const SPIN_DURATION: float = 1.2
# Spin: the nose rotates SPIN_ROTATION_SPEED rad/s (6.0 * 1.2 s is
# more than 360 degrees) while SPIN_DRAG (px/s) pulls velocity to zero.
const SPIN_ROTATION_SPEED: float = 6.0
const SPIN_DRAG: float = 220.0
# Chain reactions: base chance per fresh bump into a wreck, capped so
# one incident never involves more than MAX_SPIN_INCIDENT_SIZE karts.
const CHAIN_SPIN_CHANCE: float = 0.25
const MAX_SPIN_INCIDENT_SIZE: int = 3
const SPIN_AVOID_DISTANCE: float = 90.0

# --- Overtaking brain (Design Sections 4 and 4.3) ---
# Distances in px: 70 interaction (before the closing-speed margin in
# _update_overtaking), 55 FOLLOW -> PASS_SETUP and 110 FOLLOW abort /
# blocked-lane check are guide distance_along_track gaps. 100 PASS_SETUP
# abort and 12 PASS_SETUP -> PASS_COMMIT are BODY nose-to-tail gaps
# (_body_gap_ahead), because each guide runs a different distance ahead
# of its body.
const INTERACTION_DISTANCE: float = 70.0
const SETUP_DISTANCE: float = 55.0
const SETUP_ABORT_DISTANCE: float = 100.0
const FOLLOW_ABORT_DISTANCE: float = 110.0
const BLOCKED_LANE_DISTANCE: float = 110.0
const COMMIT_DISTANCE: float = 12.0
const LEADER_SEARCH_DISTANCE: float = 120.0
# Lateral: guide paths overlap within 1.5 kart widths (FOLLOW entry);
# LANE_WIDTH_FACTOR spaces wreck swerves and lane scoring. Pass lanes use
# the real no-touch clearance instead (_pass_clearance): both BODY half
# widths summed plus PASS_CLEARANCE_MARGIN, measured between the two
# body_lateral_offset values (half width of each kart + margin).
const LATERAL_OVERLAP_FACTOR: float = 1.5
const LANE_WIDTH_FACTOR: float = 1.0
const PASS_CLEARANCE_MARGIN: float = 1.0
# Pass lanes aim this many px past the clearance (edges permitting).
const PASS_LANE_SLACK: float = 1.0
# PASS_SETUP with no lane that gives the clearance: keep the chosen side
# and only switch when the other side offers this many px more room, so a
# leader wobbling near the centre does not flip the passer every tick.
const PASS_SIDE_SWITCH_HYSTERESIS: float = 2.0
# PASS_COMMIT completes 1.5 kart lengths ahead; kart length is ~2 * width.
const PASS_COMPLETE_LENGTHS: float = 1.5
const KART_LENGTH_WIDTH_FACTOR: float = 2.0
# Detection and lane-scoring tuning (Section 4.3).
const MIN_CLOSING_SPEED: float = 3.0
const CLOSING_SPEED_MARGIN_CAP: float = 60.0
const CLOSING_SPEED_MARGIN_FACTOR: float = 0.6
const REJOIN_TOLERANCE: float = 4.0
const CORNER_CURVATURE_EPSILON: float = 0.001
const LANE_SCORE_SLICE_OFFSET_DISTANCE: float = 60.0
const CORNER_SCORE_SLICE_OFFSET_DISTANCE: float = 150.0
const DEFENSE_SLICE_OFFSET_DISTANCE: float = 150.0
const DEFENSE_STRENGTH: float = 0.35
const MIN_KART_WIDTH: float = 8.0
const FALLBACK_KART_WIDTH: float = 16.0
# Collision box length for a kart without a vehicle class (before
# kart_width_scale), ~1.35x FALLBACK_KART_WIDTH like the kart sprites.
const FALLBACK_KART_LENGTH: float = 22.0
const UNREACHABLE_GAP: float = 1e9
# FOLLOW / PASS_SETUP desired-speed cap (Section 4.2), on the BODY
# nose-to-tail gap: match the leader's body speed at a 4 px gap, allow
# +0.6 px/s per extra px of gap (up to +45 px) and the same amount slower
# below it (so a kart that got too close drops back), off past the 70 px
# interaction distance. The minimum gap must stay below COMMIT_DISTANCE
# (12 px): closing speed is proportional to (gap - min_gap), so the gap
# decays toward min_gap and would never reach the commit threshold if
# min_gap were 25 px.
const FOLLOW_CAP_DISTANCE: float = 70.0
const FOLLOW_CAP_MIN_GAP: float = 4.0
const FOLLOW_CAP_MAX_EXTRA_GAP: float = 45.0
const FOLLOW_CAP_RATE: float = 0.6
# PASS_COMMIT abort/timeout (Session 3.1): no pair stays locked side by side
# for a full lap; after this many seconds in PASS_COMMIT the pass is aborted
# back to FOLLOW/REJOIN.
const PASS_COMMIT_TIMEOUT: float = 6.0

# --- Pitstop (Pitstop Session 4.1) ---
# Fuel percent below which desired speed scales toward the crawl floor
# (step 9 of Session 4.1).
const FUEL_SPEED_PENALTY_THRESHOLD: float = 30.0
# Lateral offset tolerance for "reached the pit lane" in PIT_ENTRY.
const PIT_LANE_REACH_TOLERANCE: float = 4.0
# Service bitmask values: bit 0 = fuel, bit 1 = tyres.
const PIT_SERVICE_FUEL: int = 1
const PIT_SERVICE_TYRES: int = 2
# Fallback pit tuning mirroring ConfigData.gd defaults, used only while
# config_data is null (Track._ready sets it in Session 5.1).
const DEFAULT_FUEL_TANK_LAPS_RENTAL: float = 18.0
const DEFAULT_FUEL_TANK_LAPS_SPORT: float = 11.0
const DEFAULT_FUEL_TRIGGER_THRESHOLD: float = 20.0
const DEFAULT_FUEL_SERVICE_TIME: float = 5.0
const DEFAULT_PIT_LANE_SPEED_FACTOR: float = 0.5
const DEFAULT_EMPTY_FUEL_CRAWL_FACTOR: float = 0.5
const DEFAULT_PASS_KERB_ALLOWANCE: float = 8.0
const DEFAULT_TYRE_LIFE_LAPS_RENTAL: float = 14.0
const DEFAULT_TYRE_LIFE_LAPS_SPORT: float = 9.5
const DEFAULT_TYRE_WEAR_TRIGGER: float = 80.0
const DEFAULT_TYRE_SERVICE_TIME: float = 6.5
const DEFAULT_PIT_MERGE_COOLDOWN: float = 3.0
const DEFAULT_SERVICE_MODE: int = 0
const DEFAULT_TOPUP_FLOOR: float = 50.0
const DEFAULT_PIT_ENTRY_CHECK_DISTANCE: float = 5.0

@export var time_scale: float = 1.0
# Pitstop tuning resource; Track sets it in _ready (Session 5.1). Every
# read null-guards and falls back to the DEFAULT_* constants above.
var config_data: ConfigData
# Debug/testing toggles (F5/F6 in Track.gd), default on.
# mistakes_enabled (F5) covers mistake rolls, corner overspeed risk, bump
# impulses/grip loss/chain spins and the off-track/rejoin handling, so
# karts hold CRUISE on the racing line for follower-feel testing.
# overtaking_enabled (F6) covers the overtaking brain (_update_overtaking).
# events_enabled is kept as a combined read-only-ish flag for compatibility
# (true only when both sub-toggles are on).
var events_enabled: bool = true
var mistakes_enabled: bool = true
var overtaking_enabled: bool = true
# Multiplier on body_length / body_width, set by Track.gd per authored
# track so the simulated kart width matches the sprite size
# drawn on that track's artwork scale (1.0 = 1152x648 sizes).
var kart_width_scale: float = 1.0

var slices: Array[TrackSlice] = []
var lap_length: float = 0.0
var slice_spacing: float = 10.0
var pit_lane_offset: float = 54.0
# Pit-exit distance after the start line where the exit ramp ends (the
# circuit key is still named pit_merge_distance for compatibility).
var pit_merge_distance: float = 180.0
# Distance BEFORE the start line where the entry ramp ends / lane starts.
var pit_entry_distance: float = 0.0
# Distance along the lane from the lane start to the pit box (where
# karts stop for service and new karts spawn).
var pit_box_distance: float = 0.0
# Lateral offset of the pit box (karts slide off the lane into it over
# PIT_BOX_SLIDE_DISTANCE and back out after). Equal to pit_lane_offset
# when the track has no painted boxes.
var pit_box_offset: float = 54.0
# Fixed entry / exit ramp lengths in px; <= 0 = automatic (slope rule,
# see pit_ramp_length). Painted lanes often turn off much more steeply.
var pit_entry_ramp_length: float = 0.0
var pit_exit_ramp_length: float = 0.0
var karts: Array[Kart] = []



var _accumulator: float = 0.0
# Karts sorted by distance_along_track ascending, rebuilt once per fixed tick at the start of
# _step_guide (Section 4) and reused by the overtaking brain all tick.
var _sorted_karts: Array[Kart] = []
# Leader-defense sideways offsets for the current tick only, keyed by the
# defending kart ([Kart] -> float). Cleared at the start of each brain pass;
# the guide step consumes them the same tick (see _step_guide).
var _defense_offsets: Dictionary = {}
# Mistake bookkeeping (Section 6.1): Kart has no mistake-type field, so
# the active type and its total duration live here keyed by kart (Object
# keys work with Dictionary.get/has/erase). _last_corner_zones tracks the
# previous corner zone per kart for the ENTRY edge trigger, and spin
# incidents are counted per incident_id so pileups stay capped.
var _mistake_types: Dictionary = {}
var _mistake_durations: Dictionary = {}
var _last_corner_zones: Dictionary = {}
var _spin_incident_counts: Dictionary = {}
var _next_spin_incident_id: int = 1
# PASS_COMMIT elapsed time bookkeeping (Session 3.1), keyed by kart.
var _pass_commit_elapsed: Dictionary = {}
# Abstract pit stations (Pitstop Session 4.1): one single-server queue per
# service. Karts wait inside the queue arrays; the *_servicing fields hold
# the kart currently being worked on, and *_service_timer its remaining
# sim-seconds.
var _fuel_queue: Array[Kart] = []
var _tyre_queue: Array[Kart] = []
var _fuel_servicing: Kart = null
var _tyre_servicing: Kart = null
var _fuel_service_timer: float = 0.0
var _tyre_service_timer: float = 0.0
# Distance travelled (px) since each kart's last counted lap or spawn,
# keyed by kart. Lets a kart spawned just before the seam cross the start
# line without being credited a free lap.
var _lap_travel: Dictionary = {}


## Loads a circuit dictionary as returned by CircuitBuilder.build_from_curve.
## Expected keys: slices, lap_length, slice_spacing, pit_lane_offset,
## pit_merge_distance (exit distance after the start line),
## pit_entry_distance (before the start line, default 0) and
## pit_box_distance (along the lane from the lane start, default 0).
## Missing keys fall back to the variable defaults above.
func set_circuit(circuit: Dictionary) -> void:
	slices.clear()
	var raw_slices: Array = circuit.get("slices", [])
	for entry in raw_slices:
		if entry is TrackSlice:
			slices.append(entry as TrackSlice)
	lap_length = float(circuit.get("lap_length", 0.0))
	slice_spacing = float(circuit.get("slice_spacing", 10.0))
	pit_lane_offset = float(circuit.get("pit_lane_offset", 54.0))
	pit_merge_distance = maxf(0.0, float(circuit.get("pit_merge_distance", 180.0)))
	pit_entry_distance = maxf(0.0, float(circuit.get("pit_entry_distance", 0.0)))
	pit_box_distance = maxf(0.0, float(circuit.get("pit_box_distance", 0.0)))
	pit_box_offset = float(circuit.get("pit_box_offset", pit_lane_offset))
	pit_entry_ramp_length = float(circuit.get("pit_entry_ramp_length", 0.0))
	pit_exit_ramp_length = float(circuit.get("pit_exit_ramp_length", 0.0))
	_normalize_pit_geometry()
	_lap_travel.clear()
	_build_racing_line()


## Live pit-geometry update (Track's inspector tuning): re-pushes the
## per-track pit values (same keys as set_circuit) without rebuilding
## the circuit.
func set_pit_geometry(pit: Dictionary) -> void:
	pit_entry_distance = maxf(0.0, float(pit.get("pit_entry_distance", pit_entry_distance)))
	pit_lane_offset = float(pit.get("pit_lane_offset", pit_lane_offset))
	pit_merge_distance = maxf(0.0, float(pit.get("pit_merge_distance", pit_merge_distance)))
	pit_box_distance = maxf(0.0, float(pit.get("pit_box_distance", pit_box_distance)))
	pit_box_offset = float(pit.get("pit_box_offset", pit_lane_offset))
	pit_entry_ramp_length = float(pit.get("pit_entry_ramp_length", 0.0))
	pit_exit_ramp_length = float(pit.get("pit_exit_ramp_length", 0.0))
	_normalize_pit_geometry()


func _normalize_pit_geometry() -> void:
	# Keep the lane shorter than the lap it is measured on, and the box
	# on the lane (otherwise a PIT_ENTRY kart could never reach it).
	if lap_length > 0.0 and pit_entry_distance + pit_merge_distance > lap_length * 0.5:
		pit_entry_distance = minf(pit_entry_distance, lap_length * 0.5)
		pit_merge_distance = minf(pit_merge_distance, lap_length * 0.5 - pit_entry_distance)
	pit_box_distance = clampf(pit_box_distance, 0.0, pit_lane_length())


## Distance along the lap where the pit lane starts (the tangent point
## with the racing line, pit_entry_distance px before the start line).
func pit_lane_start() -> float:
	if lap_length <= 0.0:
		return 0.0
	return fposmod(-pit_entry_distance, lap_length)


## Length of the pit lane in px: pit_entry_distance before the start line
## plus pit_merge_distance after it.
func pit_lane_length() -> float:
	return maxf(0.0, pit_entry_distance + pit_merge_distance)


## Distance along the lap of the pit box / fresh-kart spawn point.
func pit_box_distance_along_track() -> float:
	if lap_length <= 0.0:
		return pit_box_distance
	return fposmod(pit_lane_start() + pit_box_distance, lap_length)


## Lane coordinate of a lap distance: 0 at the lane start, increasing
## along the lane to pit_lane_length() at the pit exit. Values near
## lap_length are just before the lane start (the entry-ramp side).
func lane_d(distance: float) -> float:
	if lap_length <= 0.0:
		return distance - pit_lane_start()
	return fposmod(distance - pit_lane_start(), lap_length)


## Length of the entry or exit ramp for a sideways gap (pit lane offset
## to racing line): gap / PIT_MERGE_SLOPE, clamped to at least 1 px and
## to PIT_MERGE_MAX_RAMP_FRACTION of its own part of the lane
## (part_length: pit_merge_distance for the exit, pit_entry_distance for
## the entry), so a long entry part cannot stretch the exit ramp.
func pit_ramp_length(gap: float, part_length: float) -> float:
	return clampf(gap / PIT_MERGE_SLOPE, 1.0, maxf(part_length * PIT_MERGE_MAX_RAMP_FRACTION, 1.0))


## Part length used to cap the entry ramp: the entry part of the lane, or
## the exit part when there is no entry part (generic tracks).
func _pit_entry_part_length() -> float:
	return pit_entry_distance if pit_entry_distance > 0.0 else pit_merge_distance


## Entry ramp length: the per-track fixed length when set, else the slope rule.
func _entry_ramp_length_for_gap(gap: float) -> float:
	if pit_entry_ramp_length > 0.0:
		return pit_entry_ramp_length
	return pit_ramp_length(gap, _pit_entry_part_length())


## Exit ramp length: the per-track fixed length (at most the exit part)
## when set, else the slope rule.
func _exit_ramp_length_for_gap(gap: float) -> float:
	if pit_exit_ramp_length > 0.0:
		return clampf(pit_exit_ramp_length, 1.0, maxf(pit_lane_length(), 1.0))
	return pit_ramp_length(gap, pit_merge_distance)


## Lateral offset along the lane (lane coordinate) without the ramps: the
## lane offset, blending into the pit box offset over PIT_BOX_SLIDE_DISTANCE
## before the box and back out over the same distance after it.
func pit_lane_lateral(lane: float) -> float:
	var box_t: float = clampf(1.0 - absf(lane - pit_box_distance) / PIT_BOX_SLIDE_DISTANCE, 0.0, 1.0)
	return lerpf(pit_lane_offset, pit_box_offset, box_t)


## Signed closest delta from one lap distance to another, in
## (-lap_length / 2, lap_length / 2]; for guide-vs-body comparisons
## where the two points can sit on opposite sides of the seam.
func _nearest_lap_delta(from_distance: float, to_distance: float) -> float:
	if lap_length <= 0.0:
		return to_distance - from_distance
	return fposmod(to_distance - from_distance + lap_length * 0.5, lap_length) - lap_length * 0.5


## Registers a kart with the simulator, adding it as a child node if it has
## no parent yet. Safe to call for an already-registered kart (no duplicate).
## Remember the class-level transform assumption: this simulator must sit
## at the origin with identity transform for kart positions to be correct.
func add_kart(kart: Kart) -> void:
	if kart == null:
		return
	if not karts.has(kart):
		karts.append(kart)
		_lap_travel[kart] = 0.0
	if kart.get_parent() == null:
		add_child(kart)


## Unregisters a kart so the steps skip it. Does not free the kart node.
func remove_kart(kart: Kart) -> void:
	if kart == null:
		return
	karts.erase(kart)
	_lap_travel.erase(kart)
	# Drop any pit station spots held by the removed kart so it cannot
	# block a queue or a service bay forever.
	_fuel_queue.erase(kart)
	_tyre_queue.erase(kart)
	if _fuel_servicing == kart:
		_fuel_servicing = null
		_fuel_service_timer = 0.0
	if _tyre_servicing == kart:
		_tyre_servicing = null
		_tyre_service_timer = 0.0


## Debug/testing toggle (F5 in Track.gd): when disabling, clean slate so
## no kart is stuck mid-event - mistake/spin/defense bookkeeping is
## cleared and every kart drops its pass and returns to CRUISE, except
## PIT_EXIT karts, which are left to merge normally. While off there are
## no mistake rolls, no overtaking brain and no bump impulses, grip loss
## or chain spins (positional separation only). When enabling, just
## set the flag (the brain and mistake rolls resume on the next tick).
func set_events_enabled(enabled: bool) -> void:
	# Master shortcut: flips both sub-toggles together and does a full
	# clean slate, kept for compatibility with older callers/tests.
	if enabled:
		set_mistakes_enabled(true)
		set_overtaking_enabled(true)
		return
	set_mistakes_enabled(false)
	set_overtaking_enabled(false)


func set_mistakes_enabled(enabled: bool) -> void:
	mistakes_enabled = enabled
	events_enabled = mistakes_enabled and overtaking_enabled
	if enabled:
		return
	# Turning mistakes off: drop any active mistake/spin state so no kart
	# is stuck mid-accident, but leave overtaking/pass state untouched.
	_mistake_types.clear()
	_mistake_durations.clear()
	_spin_incident_counts.clear()
	_next_spin_incident_id = 1
	for kart in karts:
		if kart == null:
			continue
		kart.spin_incident_id = -1
		if kart.state == GameEnums.GuideState.MISTAKE or kart.state == GameEnums.GuideState.SPIN_RECOVERY:
			kart.state = GameEnums.GuideState.CRUISE
			kart.pass_target = null
			kart.chosen_pass_side = 0.0


func set_overtaking_enabled(enabled: bool) -> void:
	overtaking_enabled = enabled
	events_enabled = mistakes_enabled and overtaking_enabled
	if enabled:
		return
	# Turning overtaking off: drop pass state so no pair stays locked.
	_defense_offsets.clear()
	_pass_commit_elapsed.clear()
	for kart in karts:
		if kart == null:
			continue
		kart.pass_target = null
		kart.chosen_pass_side = 0.0
		if kart.state == GameEnums.GuideState.FOLLOW or kart.state == GameEnums.GuideState.PASS_SETUP or kart.state == GameEnums.GuideState.PASS_COMMIT or kart.state == GameEnums.GuideState.REJOIN_LINE:
			kart.state = GameEnums.GuideState.CRUISE


## O(1) slice lookup by distance along the lap. Returns null when there is
## no usable circuit (empty slices, or a non-positive lap length/spacing).
func get_slice_at_distance(distance_along_track: float) -> TrackSlice:
	var slice_index: int = _slice_index_at_distance(distance_along_track)
	if slice_index < 0:
		return null
	return slices[slice_index]


## World position of a kart's guide point, cached on the kart for the
## debug overlay and the body step. Falls back to the kart's own position
## when there is no slice to sample.
func get_guide_world_pos(kart: Kart) -> Vector2:
	if kart == null:
		return Vector2.ZERO
	var slice: TrackSlice = get_slice_at_distance(kart.distance_along_track)
	if slice == null:
		kart.guide_world_pos = kart.position
		return kart.position
	var guide_position: Vector2 = slice.get_world_pos(kart.lateral_offset)
	kart.guide_world_pos = guide_position
	return guide_position


## Neighbors of a kart in the once-per-tick distance_along_track-sorted order (Section 4).
## Uses the _sorted_karts cache when it matches the registered karts
## (non-empty, same size), otherwise builds a sorted copy locally without
## touching the cache. KISS window: the `window` karts next ahead in sorted
## order plus the one immediately behind, wrapping around index 0. Self is
## excluded, duplicates are removed, and only karts on the same
## elevation_layer as `kart` are returned.
func get_nearby_karts(kart: Kart, window: int = 4) -> Array[Kart]:
	var neighbors: Array[Kart] = []
	if kart == null or window <= 0:
		return neighbors
	var ordered: Array[Kart] = []
	if not _sorted_karts.is_empty() and _sorted_karts.size() == karts.size():
		ordered.assign(_sorted_karts)
	else:
		ordered = _build_sorted_karts()
	var index: int = ordered.find(kart)
	if index < 0:
		return neighbors
	var count: int = ordered.size()
	for step in range(1, window + 1):
		_append_neighbor(neighbors, ordered[(index + step) % count], kart)
	_append_neighbor(neighbors, ordered[(index - 1 + count) % count], kart)
	return neighbors


## Fresh copy of the registered karts sorted by distance_along_track ascending (null entries
## skipped so the sort lambda never dereferences one).
func _build_sorted_karts() -> Array[Kart]:
	var sorted_karts: Array[Kart] = []
	for kart in karts:
		if kart != null:
			sorted_karts.append(kart)
	sorted_karts.sort_custom(func(kart_a: Kart, kart_b: Kart) -> bool: return kart_a.distance_along_track < kart_b.distance_along_track)
	return sorted_karts


func _append_neighbor(neighbors: Array[Kart], other: Kart, kart: Kart) -> void:
	if other == null or other == kart:
		return
	if other.elevation_layer != kart.elevation_layer:
		return
	if neighbors.has(other):
		return
	neighbors.append(other)


func _process(delta: float) -> void:
	# Fixed Sub-Step Simulation (Design Section 7.1): accumulate real elapsed
	# time, then run whole FIXED_DT steps - 1 step per frame at 1x, 2 at 2x,
	# 4 at 4x - so behaviour never changes with frame rate or time scale.
	_accumulator += delta * time_scale
	var steps: int = 0
	while _accumulator >= FIXED_DT and steps < MAX_STEPS_PER_FRAME:
		_step_guide(FIXED_DT)
		_step_body(FIXED_DT)
		# Step 3: hard wheel bumps (Section 5.3) - positional separation
		# and impulses after every body has moved this tick.
		_resolve_bumps()
		_accumulator -= FIXED_DT
		steps += 1
	if steps >= MAX_STEPS_PER_FRAME and _accumulator >= FIXED_DT:
		# Drop the excess whole steps instead of spiralling (running more
		# and more steps every frame to catch up after a long stall).
		# Only the sub-step remainder is kept.
		_accumulator = fposmod(_accumulator, FIXED_DT)


# --- Step 1: Guide update (Design Sections 4.1 and 4.2) ---
# Advanced for every kart first, then Step 2 runs for every kart. Keeping
# the two steps separate matters for Sessions 4.1-4.3: neighbour sorting /
# overtaking decisions (guide) must settle before bodies move and bump.
func _step_guide(delta_time: float) -> void:
	if slices.is_empty() or lap_length <= 0.0:
		return
	# Pitstop queues can hold karts that were removed or reset out of a pit
	# state (e.g. a track switch), so drop stale entries first.
	_prune_pit_queues()
	# Step 1b pre-pass (Section 4.3): sort by distance_along_track once for this tick, then run
	# the overtaking brain. It only sets state / pass_target / target_v and
	# never moves distance_along_track or lateral_offset, so the per-kart advance below still sees settled
	# decisions (including leader-defense offsets stored in _defense_offsets).
	_sorted_karts = _build_sorted_karts()
	_update_overtaking()
	for kart in karts:
		if kart == null:
			continue
		# Mistake expiry (Section 6.2): check BEFORE this tick's decrement,
		# using the timer value left by last tick. A finished mistake or
		# spin recovers to CRUISE (pass cleared) and emits
		# VehicleRecovered; the post-mistake cooldown still has about
		# MISTAKE_COOLDOWN_TIME left by then.
		if _mistake_types.has(kart) and kart.mistake_timer <= 0.0:
			_mistake_types.erase(kart)
			_mistake_durations.erase(kart)
			kart.spin_incident_id = -1
			if kart.state == GameEnums.GuideState.MISTAKE or kart.state == GameEnums.GuideState.SPIN_RECOVERY:
				kart.state = GameEnums.GuideState.CRUISE
				kart.pass_target = null
				kart.chosen_pass_side = 0.0
			GameEvents.VehicleRecovered.emit(kart)
		# Timers tick down here. Their effects (bump grip loss in 4.2,
		# mistake modifiers in 4.3) are applied in _desired_speed and
		# _step_body while the timers run.
		kart.bump_grip_timer = maxf(0.0, kart.bump_grip_timer - delta_time)
		kart.mistake_timer = maxf(0.0, kart.mistake_timer - delta_time)
		kart.mistake_cooldown = maxf(0.0, kart.mistake_cooldown - delta_time)
		# Pass-pay pit cooldown (Pitstop Session 3.1) ticks for every kart.
		kart.pit_merge_timer = maxf(0.0, kart.pit_merge_timer - delta_time)

		var risk_slice: TrackSlice = get_slice_at_distance(kart.distance_along_track)

		# Pitstop wear + entry check (Pitstop Session 4.1): fuel and tyres
		# only drain while racing, and the threshold check runs once the
		# kart is just past the start/finish line (distance 0..check_width).
		# Placed before the risk rolls so a kart that just peeled into the
		# pits this tick cannot also roll a mistake.
		if _is_racing_state(kart.state):
			_deplete_wear(kart, risk_slice, delta_time)
			_check_pit_entry(kart)

		# Corner-entry risk roll (Section 6.1): the zone is tracked every
		# tick so ENTRY is a fresh-entry edge, but the roll itself only
		# happens in the listed race states, so a pit-exit merge landing
		# mid-corner cannot phantom-roll. Placed before target assignment
		# and advancing, so _desired_speed below sees a new mistake this
		# same tick. PIT_ENTRY / PIT_STOP are not racing states, so they
		# never roll.
		if risk_slice != null:
			var zone: int = risk_slice.corner_zone
			var prev_zone: int = int(_last_corner_zones.get(kart, GameEnums.CornerZone.STRAIGHT))
			_last_corner_zones[kart] = zone
			if mistakes_enabled and _is_racing_state(kart.state) and zone == GameEnums.CornerZone.ENTRY and prev_zone != GameEnums.CornerZone.ENTRY and kart.mistake_cooldown <= 0.0 and not _mistake_types.has(kart):
				var severity_n: float = clampf(risk_slice.corner_severity / 0.02, 0.0, 1.0)
				var pressure: float = 1.5 if (kart.state == GameEnums.GuideState.FOLLOW or kart.state == GameEnums.GuideState.PASS_COMMIT) else 1.0
				var mistake_chance: float = clampf((0.04 + 0.30 * severity_n) * (1.15 - kart.consistency) * pressure * kart.corner_confidence, 0.0, 0.35)
				if randf() < mistake_chance:
					var rolled_type: int = _roll_mistake_type(kart, risk_slice)
					_trigger_mistake(kart, rolled_type, zone, false, -1)

		# Hold-to-boost risk (continuous, unlike the ENTRY edge roll
		# above): while boosted, _desired_speed lets the kart carry
		# boost-scaled corner speed, well over the corner's safe speed.
		# Every tick spent too fast in a real corner rolls the chance from
		# _boost_risk_chance_per_sec; lifting off is safe again as soon as
		# the speed ratio drops under BOOST_RISK_SPEED_RATIO. Pit states
		# are not racing states, so PIT_ENTRY / PIT_STOP never roll.
		if mistakes_enabled and risk_slice != null and kart.boost_multiplier > BOOST_RISK_MIN_BOOST and kart.mistake_cooldown <= 0.0 and not _mistake_types.has(kart) and _is_racing_state(kart.state):
			var boost_chance_per_sec: float = _boost_risk_chance_per_sec(kart, risk_slice)
			if boost_chance_per_sec > 0.0 and randf() < boost_chance_per_sec * delta_time:
				_trigger_mistake(kart, _roll_boost_mistake_type(kart, risk_slice), risk_slice.corner_zone, false, -1)

		# Guide position BEFORE advancing (the body steers to this point).
		var guide_pos: Vector2 = get_guide_world_pos(kart)

		# Elastic leash (Section 4.1): full speed within 70 px of the guide,
		# easing to a full pause at 95 px, so the 2D body can always catch up.
		# Pitstop states (PIT_ENTRY / PIT_STOP) manage their own guide speed
		# below and must not be overridden by the elastic leash, otherwise
		# a kart whose body lags the guide decelerates to a stop on the
		# racing line instead of sliding into the pit lane.
		var is_pit_state: bool = kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP
		if not is_pit_state:
			var dist: float = kart.position.distance_to(guide_pos)
			var leash_factor: float = 1.0
			if dist > LEASH_FULL_DISTANCE:
				leash_factor = clampf((LEASH_PAUSE_DISTANCE - dist) / LEASH_RAMP_LENGTH, 0.0, 1.0)
			var desired_guide_speed: float = _desired_speed(kart) * leash_factor
			# Note for 3.1: even at leash_factor == 0 the guide speed ramps down
			# at the acceleration rate (about 1-2 s to a stop) rather than
			# freezing instantly. Acceptable here; revisit if a spun body in
			# Session 4.3 needs a hard pause.
			kart.guide_speed = move_toward(kart.guide_speed, desired_guide_speed, _eff_accel(kart) * delta_time)

		var lookahead_slice: TrackSlice = _lookahead_slice(kart)
		var lateral_slice: TrackSlice = _lateral_target_slice(kart)

		# Lateral target by guide state. The overtaking brain pre-pass has
		# already set the FOLLOW tuck-in target and the PASS_SETUP /
		# PASS_COMMIT passing-lane targets, so those states keep their
		# target_v here (except a pending leader-defense offset for a
		# FOLLOW leader, below). REJOIN_LINE simply blends back onto the
		# cruise path here, then turns CRUISE in the brain when close.
		# The cruise target is the kart's own racing line at the guide's
		# distance (cruise_line_v); the body anticipates with its own
		# pursuit point (_body_steer_target), not via the guide.
		if kart.state == GameEnums.GuideState.PIT_ENTRY:
			# Follow the entry ramp into the lane at pit lane speed, then
			# drive along the lane to the pit box; once lane_d reaches the
			# box distance stop (guide_speed 0) and either start the first
			# needed service or wait in PIT_STOP for its station to free up.
			kart.target_v = _pit_entry_lateral_at(kart, kart.distance_along_track)
			kart.guide_speed = move_toward(kart.guide_speed, _pit_lane_speed(kart), _eff_braking(kart) * delta_time)
			var entry_lane: float = lane_d(kart.distance_along_track)
			if entry_lane <= pit_lane_length() and entry_lane >= pit_box_distance:
				kart.target_v = pit_box_offset
				kart.guide_speed = 0.0
				kart.state = GameEnums.GuideState.PIT_STOP
				_try_start_next_pit_service(kart)
		elif kart.state == GameEnums.GuideState.PIT_STOP:
			# Parked at the pit box while the stations work through the
			# kart's services (Pitstop Session 4.1).
			kart.target_v = pit_box_offset
			kart.guide_speed = 0.0
			_update_pit_stop(kart, delta_time)
		elif kart.state == GameEnums.GuideState.PIT_EXIT:
			# Pit lane, then the merge ramp that ends at the pit-exit
			# distance (see _pit_exit_lateral_at); the target itself is
			# ramped, so the guide just follows it.
			kart.target_v = _pit_exit_lateral_at(kart, kart.distance_along_track)
			if lane_d(kart.distance_along_track) >= pit_lane_length():
				# Merge done once the guide is on the line AND the body's own
				# ramp point has reached it too; switching to CRUISE earlier
				# made the body's aim point jump sideways mid-merge.
				var body_d: float = kart.distance_along_track + _nearest_lap_delta(kart.distance_along_track, kart.body_distance_along_track)
				var body_ramp_gap: float = absf(_pit_exit_lateral_at(kart, body_d) - cruise_line_v(kart, body_d))
				if absf(kart.lateral_offset - kart.target_v) < PIT_MERGE_TOLERANCE and body_ramp_gap < PIT_MERGE_TOLERANCE:
					kart.state = GameEnums.GuideState.CRUISE
					GameEvents.VehicleMergedFromPit.emit(kart)
		elif kart.state == GameEnums.GuideState.CRUISE or kart.state == GameEnums.GuideState.REJOIN_LINE:
			if lateral_slice != null:
				kart.target_v = cruise_line_v(kart, kart.distance_along_track)
				if _defense_offsets.has(kart):
					# Leader defense (Section 4.3): the brain stored an
					# offset because this assignment would overwrite a
					# direct target_v change. Apply it to the fresh cruise
					# -path target, clamped to usable bounds. Recomputed
					# from the cruise path every tick, so it cannot pile up.
					kart.target_v = clampf(kart.target_v + float(_defense_offsets[kart]), lateral_slice.usable_min_v, lateral_slice.usable_max_v)
		elif kart.state == GameEnums.GuideState.FOLLOW:
			# target_v was set by the brain (tucked in behind the leader).
			# A FOLLOW leader that is defending against its own follower
			# gets its stored offset added here; the brain resets the
			# tuck-in target next tick before re-adding it, so this cannot
			# accumulate either.
			if lookahead_slice != null and _defense_offsets.has(kart):
				kart.target_v = clampf(kart.target_v + float(_defense_offsets[kart]), lookahead_slice.usable_min_v, lookahead_slice.usable_max_v)

		# Running wide (Section 6.1): after the state assignment above,
		# override the lateral target past the outside edge (opposite
		# the turn-inside sign, where inside is sign(curvature)) so the
		# body is carried into the runoff. MISTAKE itself has no target
		# branch above, so this applies regardless of state.
		# Running-wide target override only applies to racing states; pit
		# states manage their own target_v (pit lane) and must not be
		# overridden, otherwise a kart that entered the pits mid-mistake
		# gets carried off the racing line instead of into the pit lane.
		if _active_mistake_type(kart) == int(GameEnums.MistakeType.RUNNING_WIDE) and _is_racing_state(kart.state):
			var wide_slice: TrackSlice = get_slice_at_distance(kart.distance_along_track)
			if wide_slice != null:
				var out_sign: float = -signf(wide_slice.curvature) if absf(wide_slice.curvature) > 0.0005 else (1.0 if kart.lateral_offset >= 0.0 else -1.0)
				var outside_width: float = wide_slice.width_left if out_sign < 0.0 else wide_slice.width_right
				kart.target_v = out_sign * (outside_width + 18.0)

		# Advance along the lap, wrapping and counting laps at the seam.
		# A freshly spawned kart counts its first lap only after covering
		# a full lap: a kart spawned at the pit box (which can sit just
		# before the seam) still crosses the start line for free but is
		# not credited a lap until lap_travel reaches lap_length.
		var step: float = kart.guide_speed * delta_time
		kart.distance_along_track += step
		var lap_travel: float = float(_lap_travel.get(kart, 0.0)) + maxf(step, 0.0)
		if kart.distance_along_track >= lap_length:
			kart.distance_along_track = fposmod(kart.distance_along_track, lap_length)
			if lap_travel >= lap_length - 0.001:
				kart.laps_completed += 1
				GameEvents.LapCompleted.emit(kart)
				lap_travel = maxf(0.0, lap_travel - lap_length)
		_lap_travel[kart] = lap_travel

		# Slide sideways toward the target offset, and remember which
		# slice the guide is currently on (used by the body projection).
		kart.lateral_offset = move_toward(kart.lateral_offset, kart.target_v, LATERAL_SPEED * delta_time)
		kart.current_slice_index = _slice_index_at_distance(kart.distance_along_track)


# --- Step 1b: Overtaking brain (Section 4.3) ---
# Runs once per fixed tick at the start of _step_guide, after the distance_along_track-sort.
# It sets only guide state, pass_target / chosen_pass_side and target_v;
# it never moves distance_along_track or lateral_offset - the per-kart guide advance in _step_guide and
# the body step below do that. State flow: CRUISE / REJOIN_LINE ->
# FOLLOW -> PASS_SETUP (lane scored, -1 / +1 side) -> PASS_COMMIT (side
# locked) -> REJOIN_LINE (OvertakeCompleted emitted once) -> CRUISE.

func _update_overtaking() -> void:
	# Defense offsets live for one tick: the guide step consumes them
	# later in this same _step_guide call (see the lateral-target block).
	_defense_offsets.clear()
	if not overtaking_enabled:
		return
	if karts.is_empty() or lap_length <= 0.0:
		return
	var ordered: Array[Kart] = []
	if not _sorted_karts.is_empty() and _sorted_karts.size() == karts.size():
		ordered.assign(_sorted_karts)
	else:
		ordered = _build_sorted_karts()
	# Iterate a copy: kart states change during the loop (membership does
	# not), so this stays safe while FOLLOW / PASS_* transitions happen.
	var iteration: Array[Kart] = []
	iteration.assign(ordered)
	for kart in iteration:
		if kart == null:
			continue
		if kart.state == GameEnums.GuideState.PIT_EXIT or kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP or kart.state == GameEnums.GuideState.SPIN_RECOVERY or kart.state == GameEnums.GuideState.MISTAKE:
			continue
		# Spun obstacle swerve (Section 6.2): before any normal leader
		# logic, a CRUISE / FOLLOW / REJOIN_LINE kart (PASS_* keep their
		# lane) within SPIN_AVOID_DISTANCE behind the nearest wreck on
		# its elevation layer turns that wreck into its PASS_SETUP
		# target on the side away from the wreck's body_lateral_offset, then skips
		# the normal brain this tick. If the wreck recovers mid-pass,
		# _is_spinning is false and normal logic simply resumes.
		if kart.state == GameEnums.GuideState.CRUISE or kart.state == GameEnums.GuideState.FOLLOW or kart.state == GameEnums.GuideState.REJOIN_LINE:
			var wreck: Kart = null
			var best_wreck_gap: float = SPIN_AVOID_DISTANCE
			for other in _sorted_karts:
				if other == null or other == kart:
					continue
				if not _is_spinning(other):
					continue
				if other.elevation_layer != kart.elevation_layer:
					continue
				var wreck_gap: float = _distance_gap_ahead(kart, other)
				if wreck_gap < best_wreck_gap and wreck_gap < lap_length * 0.5:
					wreck = other
					best_wreck_gap = wreck_gap
			if wreck != null:
				var wreck_slice: TrackSlice = get_slice_at_distance(wreck.distance_along_track)
				if wreck_slice != null:
					var swerve_lane_offset: float = _pair_width(kart, wreck) * LANE_WIDTH_FACTOR
					var side_away: float = -1.0 if wreck.body_lateral_offset >= kart.lateral_offset else 1.0
					kart.pass_target = wreck
					kart.state = GameEnums.GuideState.PASS_SETUP
					kart.chosen_pass_side = side_away
					kart.target_v = clampf(wreck.body_lateral_offset + side_away * swerve_lane_offset, wreck_slice.usable_min_v, wreck_slice.usable_max_v)
					continue
		var nearest_leader: Kart = _nearest_leader_ahead(kart)
		var tracked_leader: Kart = null
		if kart.pass_target != null and is_instance_valid(kart.pass_target):
			tracked_leader = kart.pass_target

		if kart.state == GameEnums.GuideState.CRUISE or kart.state == GameEnums.GuideState.REJOIN_LINE:
			# REJOIN_LINE finishes here: close enough to the cruise path
			# becomes CRUISE, then this same tick may still detect a leader
			# below (REJOIN is otherwise treated exactly like CRUISE).
			if kart.state == GameEnums.GuideState.REJOIN_LINE:
				# Compare against the cruise path at the lateral
				# target slice (see the lateral-target block in
				# _step_guide), the same slice the guide is steering toward.
				if absf(kart.lateral_offset - cruise_line_v(kart, kart.distance_along_track)) < REJOIN_TOLERANCE:
					kart.state = GameEnums.GuideState.CRUISE
			if nearest_leader != null:
				var nearest_gap: float = _distance_gap_ahead(kart, nearest_leader)
				# Interaction distance grows with closing speed between classes.
				var interaction: float = INTERACTION_DISTANCE + clampf(kart.guide_speed - nearest_leader.guide_speed, 0.0, CLOSING_SPEED_MARGIN_CAP) * CLOSING_SPEED_MARGIN_FACTOR
				var overlaps: bool = absf(kart.lateral_offset - nearest_leader.lateral_offset) < _pair_width(kart, nearest_leader) * LATERAL_OVERLAP_FACTOR
				# Body guard: guides run different distances ahead of their
				# bodies, so a kart whose BODY we are already fully ahead of
				# can still look "ahead" by guide; never follow it (stops a
				# PASS_SETUP body-ahead reset from re-entering FOLLOW).
				var body_already_ahead: bool = _body_gap_ahead(nearest_leader, kart) >= 0.0
				if nearest_gap < interaction and overlaps and kart.guide_speed > nearest_leader.guide_speed + MIN_CLOSING_SPEED and not body_already_ahead:
					kart.state = GameEnums.GuideState.FOLLOW
					kart.pass_target = nearest_leader

		elif kart.state == GameEnums.GuideState.FOLLOW:
			if tracked_leader == null:
				_reset_pass_to_line(kart)
			else:
				var gap: float = _distance_gap_ahead(kart, tracked_leader)
				# Validation: the pass target is still usable while it is a
				# live kart within the FOLLOW abort gap. A nearer third kart
				# inserting itself is handled as a blocked lane when scoring
				# the pass (and by wheel bumps in Session 4.2), not by
				# retargeting mid-follow.
				if gap > FOLLOW_ABORT_DISTANCE:
					_reset_pass_to_line(kart)
				else:
					# Tuck in directly behind the leader so the lateral paths
					# truly overlap when PASS_SETUP starts scoring lanes.
					var follow_slice: TrackSlice = _lookahead_slice(kart)
					if follow_slice != null:
						kart.target_v = clampf(tracked_leader.lateral_offset, follow_slice.usable_min_v, follow_slice.usable_max_v)
					else:
						kart.target_v = tracked_leader.lateral_offset
					var overlaps: bool = absf(kart.lateral_offset - tracked_leader.lateral_offset) < _pair_width(kart, tracked_leader) * LATERAL_OVERLAP_FACTOR
					if gap < SETUP_DISTANCE and overlaps:
						kart.chosen_pass_side = _choose_pass_side(kart, tracked_leader)
						kart.state = GameEnums.GuideState.PASS_SETUP

		elif kart.state == GameEnums.GuideState.PASS_SETUP:
			if tracked_leader == null:
				_reset_pass_to_line(kart)
			else:
				# All PASS_SETUP decisions use BODY positions: each guide
				# runs a different distance ahead of its body, so guide
				# gaps said 20-32 px while the bodies were nose to tail.
				var body_gap: float = _body_gap_ahead(kart, tracked_leader)
				# Reverse body gap (leader nose to passer tail), seam-safe:
				# >= 0 means the passer's body is already fully ahead of
				# the leader's body without ever committing (it got past
				# while not sideways clear). No proper pass happened, so
				# no OvertakeCompleted: just go back to the line.
				if _body_gap_ahead(tracked_leader, kart) >= 0.0:
					_reset_pass_to_line(kart)
				elif body_gap > SETUP_ABORT_DISTANCE:
					# Leader pulled away (or lapped traffic changed): abort
					# back to FOLLOW; the side is cleared and re-scored on
					# the next PASS_SETUP entry.
					kart.state = GameEnums.GuideState.FOLLOW
					kart.chosen_pass_side = 0.0
				else:
					var lane_slice: TrackSlice = get_slice_at_distance(tracked_leader.body_distance_along_track)
					if lane_slice == null:
						kart.state = GameEnums.GuideState.FOLLOW
						kart.chosen_pass_side = 0.0
					else:
						# Lanes sit beside the leader's BODY (also right for
						# a spun wreck, whose guide is paused), clamped to the
						# passer's own lane bounds. The leader never moves
						# over, so a lane only "fits" when the road beside
						# the leader's body really gives the clearance.
						var clearance: float = _pass_clearance(kart, tracked_leader)
						var side: float = kart.chosen_pass_side
						if side == 0.0:
							side = _choose_pass_side(kart, tracked_leader)
						var lane_v: float = _pass_lane_v(kart, tracked_leader, lane_slice, side)
						var room: float = absf(lane_v - tracked_leader.body_lateral_offset)
						if room < clearance:
							# Chosen side has no room: take the other side if
							# it fits, or (no lane fits, leader near the
							# centre) if it offers clearly more room. Either
							# way stay in PASS_SETUP behind the follow cap
							# instead of dropping to FOLLOW every tick.
							var other_v: float = _pass_lane_v(kart, tracked_leader, lane_slice, -side)
							var other_room: float = absf(other_v - tracked_leader.body_lateral_offset)
							if other_room >= clearance or other_room > room + PASS_SIDE_SWITCH_HYSTERESIS:
								side = -side
								lane_v = other_v
								room = other_room
						kart.chosen_pass_side = side
						kart.target_v = lane_v
						# Commit only with real room: the lane fits, the
						# passer's body is already sideways clear of the
						# leader's body, and it is close behind (or
						# already alongside, negative gap).
						if room >= clearance and _is_body_side_clear(kart, tracked_leader) and body_gap < COMMIT_DISTANCE:
							_pass_commit_elapsed.erase(kart)
							kart.state = GameEnums.GuideState.PASS_COMMIT

		elif kart.state == GameEnums.GuideState.PASS_COMMIT:
			if tracked_leader == null:
				_pass_commit_elapsed.erase(kart)
				kart.pass_target = null
				kart.chosen_pass_side = 0.0
				kart.state = GameEnums.GuideState.REJOIN_LINE
			else:
				# Tick the PASS_COMMIT timer (fixed step).
				if not _pass_commit_elapsed.has(kart):
					_pass_commit_elapsed[kart] = 0.0
				_pass_commit_elapsed[kart] = float(_pass_commit_elapsed[kart]) + FIXED_DT
				var commit_elapsed: float = float(_pass_commit_elapsed[kart])
				# Side locked: recompute the same lane every tick through
				# the corner, never re-choose or flip mid-pass. Lane,
				# separation and gaps all use BODY positions (as in
				# PASS_SETUP; also right for a spun wreck).
				var lane_slice: TrackSlice = get_slice_at_distance(tracked_leader.body_distance_along_track)
				if lane_slice != null:
					kart.target_v = _pass_lane_v(kart, tracked_leader, lane_slice, kart.chosen_pass_side)
				# Signed, seam-safe body centre delta: positive = the
				# passer's body is ahead of the leader's body.
				var ahead_gap: float = _nearest_lap_delta(tracked_leader.body_distance_along_track, kart.body_distance_along_track)
				var complete_gap: float = PASS_COMPLETE_LENGTHS * KART_LENGTH_WIDTH_FACTOR * _kart_width(kart)
				# Ahead by complete_gap is a finished pass on its own; no
				# sideways-clear check (the passer may already be easing
				# back toward the line in front of the leader).
				if ahead_gap > complete_gap:
					GameEvents.OvertakeCompleted.emit(kart, tracked_leader)
					_pass_commit_elapsed.erase(kart)
					kart.pass_target = null
					kart.chosen_pass_side = 0.0
					kart.state = GameEnums.GuideState.REJOIN_LINE
				elif commit_elapsed >= PASS_COMMIT_TIMEOUT:
					# Timeout: abort so no pair stays locked side by side.
					_pass_commit_elapsed.erase(kart)
					kart.pass_target = null
					kart.chosen_pass_side = 0.0
					kart.state = GameEnums.GuideState.REJOIN_LINE
				else:
					# Fell-behind branch: if the passer's body has dropped
					# fully behind the leader's body (open road between
					# them) while committed, drop back to FOLLOW, which
					# restores the follow cap, to re-attempt the pass.
					var fell_behind_gap: float = _body_gap_ahead(kart, tracked_leader)
					if commit_elapsed >= 1.0 and fell_behind_gap > 0.0:
						_pass_commit_elapsed.erase(kart)
						kart.pass_target = tracked_leader
						kart.chosen_pass_side = 0.0
						kart.state = GameEnums.GuideState.FOLLOW

	# Leader defense (Section 4.3), second pass over the settled states:
	# a same-class leader in CRUISE or FOLLOW, with a follower already in
	# FOLLOW / PASS_SETUP within interaction distance and a corner coming,
	# shifts modestly toward the inside line by defensive_tendency. The
	# shift is stored as an offset because _step_guide reassigns CRUISE
	# target_v from the racing line right after this brain pass; different
	# classes (a slower class being lapped) never defend and hold their line.
	for follower in iteration:
		if follower == null:
			continue
		if follower.state != GameEnums.GuideState.FOLLOW and follower.state != GameEnums.GuideState.PASS_SETUP:
			continue
		var leader: Kart = null
		if follower.pass_target != null and is_instance_valid(follower.pass_target):
			leader = follower.pass_target
		# One follower is enough to trigger a leader's defense.
		if leader == null or _defense_offsets.has(leader):
			continue
		if leader.vehicle_class == null or follower.vehicle_class == null:
			continue
		if leader.vehicle_class.class_id == &"" or leader.vehicle_class.class_id != follower.vehicle_class.class_id:
			continue
		if leader.state != GameEnums.GuideState.CRUISE and leader.state != GameEnums.GuideState.FOLLOW:
			continue
		if _distance_gap_ahead(follower, leader) >= INTERACTION_DISTANCE:
			continue
		var upcoming: TrackSlice = _slice_at_offset(leader, DEFENSE_SLICE_OFFSET_DISTANCE)
		if upcoming == null or absf(upcoming.curvature) <= CORNER_CURVATURE_EPSILON:
			continue
		# Inside is the sign(curvature) side of the road (CircuitBuilder:
		# positive curvature puts the turn centre on the +normal side).
		# bound is that inside bound's magnitude (usable edges are already
		# compressed on the inside of tight bends).
		var inside_sign: float = signf(upcoming.curvature)
		var bound: float = upcoming.usable_max_v if inside_sign > 0.0 else absf(upcoming.usable_min_v)
		_defense_offsets[leader] = inside_sign * bound * DEFENSE_STRENGTH * leader.defensive_tendency


## Drops a pass and heads back toward the cruise path: REJOIN_LINE when
## still far from the path, CRUISE when already close to it. Clears the
## pass target and chosen side (callers that emit events do so before this).
func _reset_pass_to_line(kart: Kart) -> void:
	if kart == null:
		return
	_pass_commit_elapsed.erase(kart)
	kart.pass_target = null
	kart.chosen_pass_side = 0.0
	# Same target the guide steers toward in _step_guide.
	if not slices.is_empty() and absf(kart.lateral_offset - cruise_line_v(kart, kart.distance_along_track)) >= REJOIN_TOLERANCE:
		kart.state = GameEnums.GuideState.REJOIN_LINE
	else:
		kart.state = GameEnums.GuideState.CRUISE


## Nearest same-layer kart ahead of `kart` within LEADER_SEARCH_DISTANCE,
## or null. Gaps past half the lap are karts behind us seen through the
## fposmod() wrap, never leaders.
func _nearest_leader_ahead(kart: Kart) -> Kart:
	if kart == null or lap_length <= 0.0:
		return null
	var best: Kart = null
	var best_gap: float = LEADER_SEARCH_DISTANCE
	for other in get_nearby_karts(kart, 5):
		var gap: float = _distance_gap_ahead(kart, other)
		if gap >= lap_length * 0.5:
			continue
		if gap < best_gap:
			best_gap = gap
			best = other
	return best


## Scores the two lanes beside the leader (side +1 / -1, one pass
## clearance from leader.body_lateral_offset):
## +2 for a lane inside the passer's lane bounds 60 px ahead (-3 per 10 px of
## overshoot otherwise); inside of an upcoming corner (curvature at
## +150 px) earns (1.5 + corner_severity * 40) * (0.5 + aggression);
## -4 for a third nearby kart already blocking that lane within 110 px.
## Higher score wins; ties go to the lane with more open room (distance
## to the nearest usable bound), then to +1.
func _choose_pass_side(kart: Kart, leader: Kart) -> float:
	if kart == null or leader == null:
		return 1.0
	var lane_offset: float = _pass_clearance(kart, leader) + PASS_LANE_SLACK
	var slice_ahead: TrackSlice = _slice_at_offset(leader, LANE_SCORE_SLICE_OFFSET_DISTANCE)
	var corner_slice: TrackSlice = _slice_at_offset(leader, CORNER_SCORE_SLICE_OFFSET_DISTANCE)
	var has_corner: bool = false
	var inside_sign: float = 0.0
	if corner_slice != null and absf(corner_slice.curvature) > CORNER_CURVATURE_EPSILON:
		has_corner = true
		inside_sign = signf(corner_slice.curvature)
	var best_side: float = 1.0
	var best_score: float = -UNREACHABLE_GAP
	var best_room: float = -UNREACHABLE_GAP
	for side in [1.0, -1.0]:
		var candidate_v: float = leader.body_lateral_offset + float(side) * lane_offset
		var score: float = 0.0
		var room: float = 0.0
		if slice_ahead != null:
			# Negative when outside a bound (room = -overshoot on that side).
			var bounds: Vector2 = _pass_lane_bounds(slice_ahead, kart)
			room = minf(candidate_v - bounds.x, bounds.y - candidate_v)
			if candidate_v >= bounds.x and candidate_v <= bounds.y:
				score += 2.0
			else:
				score -= 3.0 * (-room / 10.0)
		if has_corner and corner_slice != null and float(side) == inside_sign:
			score += (1.5 + corner_slice.corner_severity * 40.0) * (0.5 + kart.aggression)
		for other in get_nearby_karts(kart, 5):
			if other == leader:
				continue
			if absf(other.lateral_offset - candidate_v) < _kart_width(kart) and _distance_gap_ahead(kart, other) < BLOCKED_LANE_DISTANCE:
				score -= 4.0
		if score > best_score or (is_equal_approx(score, best_score) and room > best_room):
			best_score = score
			best_room = room
			best_side = float(side)
	return best_side


## Forward distance_along_track distance from one kart to another, wrapping at the lap seam.
## UNREACHABLE_GAP when there is no lap to measure on.
func _distance_gap_ahead(from_kart: Kart, to_kart: Kart) -> float:
	if from_kart == null or to_kart == null or lap_length <= 0.0:
		return UNREACHABLE_GAP
	return fposmod(to_kart.distance_along_track - from_kart.distance_along_track, lap_length)


## Signed BODY nose-to-tail gap from `from_kart` to `to_kart` (the kart
## ahead): the seam-safe body_distance_along_track delta minus both half
## lengths. Positive = open road between them, negative = the boxes
## overlap along the track (alongside) or `to_kart` is already behind.
## Example: two 22 px long karts 30 px apart centre to centre give 8.
func _body_gap_ahead(from_kart: Kart, to_kart: Kart) -> float:
	if from_kart == null or to_kart == null or lap_length <= 0.0:
		return UNREACHABLE_GAP
	var centre_delta: float = _nearest_lap_delta(from_kart.body_distance_along_track, to_kart.body_distance_along_track)
	return centre_delta - _kart_half_extents(from_kart).x - _kart_half_extents(to_kart).x


## Sideways distance between the two BODY centres that keeps the
## collision boxes apart: both half widths plus PASS_CLEARANCE_MARGIN.
## So it follows the current kart widths; nothing here is hardcoded.
func _pass_clearance(kart: Kart, leader: Kart) -> float:
	return _kart_half_extents(kart).y + _kart_half_extents(leader).y + PASS_CLEARANCE_MARGIN


## True when the passer's body is sideways clear of the leader's body
## (body_lateral_offset separation >= _pass_clearance).
func _is_body_side_clear(kart: Kart, leader: Kart) -> bool:
	return absf(kart.body_lateral_offset - leader.body_lateral_offset) >= _pass_clearance(kart, leader)


## Lateral bounds (x = min_v, y = max_v) for a pass lane of `kart` on
## `slice`: the painted side edge minus the passer's OWN half width,
## intersected with the inside-bend compression. slice.usable_* subtract
## the widest car instead, so a passer narrower than the widest car gets
## a wider lane here than usable_* would give it. Passes may also
## use the kerb: the painted limit is widened by pass_kerb_allowance
## (ConfigData), passes only - cruise still uses usable_*. Tracks without
## a painted edge fall back to usable_min_v / usable_max_v.
func _pass_lane_bounds(slice: TrackSlice, kart: Kart) -> Vector2:
	var bounds := Vector2(slice.usable_min_v, slice.usable_max_v)
	if slice.painted_edge_left < 0.0 and slice.painted_edge_right < 0.0:
		return bounds
	var half_width: float = _kart_half_extents(kart).y
	var kerb: float = _cfg_pass_kerb_allowance()
	var bend: Vector2 = CircuitBuilder.inside_bend_bounds(slice.curvature)
	if slice.painted_edge_left >= 0.0:
		bounds.x = maxf(bend.x, -(slice.painted_edge_left - half_width + kerb))
	if slice.painted_edge_right >= 0.0:
		bounds.y = minf(bend.y, slice.painted_edge_right - half_width + kerb)
	return bounds


## Pass lane for `kart` beside `leader` on `side` (+1 / -1): the
## leader's body_lateral_offset plus the clearance plus PASS_LANE_SLACK
## (so the body, which only approaches its guide, still ends up past the
## clearance), clamped to the passer's lane bounds on `slice`.
func _pass_lane_v(kart: Kart, leader: Kart, slice: TrackSlice, side: float) -> float:
	var bounds: Vector2 = _pass_lane_bounds(slice, kart)
	return clampf(leader.body_lateral_offset + side * (_pass_clearance(kart, leader) + PASS_LANE_SLACK), bounds.x, bounds.y)


## Body width: the full sideways size of the collision box (see
## _kart_half_extents), so lane spacing and bumps use the same width.
func _kart_width(kart: Kart) -> float:
	return 2.0 * _kart_half_extents(kart).y


## Half size of a kart's collision box in world px: x = half length
## (along the heading), y = half width (sideways). From the vehicle
## class body_length / body_width scaled by kart_width_scale, floored
## at MIN_KART_WIDTH so a zero-size test class still takes up space.
## Karts without a class use FALLBACK_KART_LENGTH / FALLBACK_KART_WIDTH.
func _kart_half_extents(kart: Kart) -> Vector2:
	var length: float = FALLBACK_KART_LENGTH
	var width: float = FALLBACK_KART_WIDTH
	if kart != null and kart.vehicle_class != null:
		length = kart.vehicle_class.body_length
		width = kart.vehicle_class.body_width
	return Vector2(maxf(length * kart_width_scale, MIN_KART_WIDTH), maxf(width * kart_width_scale, MIN_KART_WIDTH)) * 0.5


## World-space corners of a kart's collision box (front-left,
## front-right, back-right, back-left), rotated by kart.heading. The
## one shape both _resolve_bumps and the F1 debug drawer use.
func get_kart_box_corners(kart: Kart) -> PackedVector2Array:
	var corners := PackedVector2Array()
	if kart == null:
		return corners
	var half: Vector2 = _kart_half_extents(kart)
	var forward: Vector2 = Vector2.from_angle(kart.heading) * half.x
	var side: Vector2 = Vector2.from_angle(kart.heading + PI / 2.0) * half.y
	corners.append(kart.position + forward - side)
	corners.append(kart.position + forward + side)
	corners.append(kart.position - forward + side)
	corners.append(kart.position - forward - side)
	return corners


## Rotated-box overlap test (separating axis test on each box's
## forward and sideways axes). Returns {overlap: bool, normal: Vector2,
## depth: float}: normal points from kart_b towards kart_a along the
## axis with the smallest overlap, depth is how far they overlap on it.
## Example: two karts side by side 4 px closer than their summed
## half-widths give normal = kart_a's side axis and depth = 4.
func _kart_box_overlap(kart_a: Kart, kart_b: Kart) -> Dictionary:
	var result: Dictionary = {"overlap": false, "normal": Vector2.ZERO, "depth": 0.0}
	var half_a: Vector2 = _kart_half_extents(kart_a)
	var half_b: Vector2 = _kart_half_extents(kart_b)
	var delta: Vector2 = kart_a.position - kart_b.position
	# Cheap early-out: farther apart than the two half-diagonals.
	var reach: float = half_a.length() + half_b.length()
	if delta.length_squared() >= reach * reach:
		return result
	var forward_a: Vector2 = Vector2.from_angle(kart_a.heading)
	var side_a: Vector2 = Vector2(-forward_a.y, forward_a.x)
	var forward_b: Vector2 = Vector2.from_angle(kart_b.heading)
	var side_b: Vector2 = Vector2(-forward_b.y, forward_b.x)
	var best_depth: float = INF
	var best_normal: Vector2 = side_a
	var axes: Array[Vector2] = [forward_a, side_a, forward_b, side_b]
	for axis: Vector2 in axes:
		var radius_a: float = half_a.x * absf(forward_a.dot(axis)) + half_a.y * absf(side_a.dot(axis))
		var radius_b: float = half_b.x * absf(forward_b.dot(axis)) + half_b.y * absf(side_b.dot(axis))
		var centre_distance: float = delta.dot(axis)
		var depth: float = radius_a + radius_b - absf(centre_distance)
		if depth <= 0.0:
			return result
		if depth < best_depth:
			best_depth = depth
			best_normal = axis if centre_distance >= 0.0 else -axis
	result["overlap"] = true
	result["normal"] = best_normal
	result["depth"] = best_depth
	return result


## Wider of two karts' widths: the scale every lane offset is built from.
func _pair_width(kart_a: Kart, kart_b: Kart) -> float:
	return maxf(_kart_width(kart_a), _kart_width(kart_b))


## Slice at a kart's distance_along_track plus an extra forward offset (lane scoring, defense).
func _slice_at_offset(kart: Kart, extra: float) -> TrackSlice:
	if kart == null:
		return null
	return get_slice_at_distance(kart.distance_along_track + extra)


# --- Mistake helpers (Design Sections 6.1/6.2) ---

## Active mistake type for a kart, or NONE. Kart has no such field, so
## the simulator keeps the books in _mistake_types keyed by kart.
func _active_mistake_type(kart: Kart) -> int:
	if kart == null:
		return int(GameEnums.MistakeType.NONE)
	return int(_mistake_types.get(kart, GameEnums.MistakeType.NONE))


## True while a kart is spinning in SPIN_RECOVERY (a wreck to swerve
## around and a possible chain-reaction source).
func _is_spinning(kart: Kart) -> bool:
	return kart != null and kart.state == GameEnums.GuideState.SPIN_RECOVERY


## Weighted mistake pick for a corner ENTRY (Section 6.1 table): deep
## entries and locked brakes are the common entries, oversteer grows
## with severity, and a spinout is only possible on sharp corners.
func _roll_mistake_type(kart: Kart, slice: TrackSlice) -> int:
	if kart == null or slice == null:
		return int(GameEnums.MistakeType.NONE)
	var severity_n: float = clampf(slice.corner_severity / 0.02, 0.0, 1.0)
	var weight_deep_entry: float = 3.0
	var weight_locked_brakes: float = 2.0
	var weight_oversteer: float = 2.0 + severity_n * 2.0
	var weight_running_wide: float = 1.5
	var weight_spinout: float = 0.0 if severity_n < 0.55 else 0.8 + severity_n * 1.5
	var total_weight: float = weight_deep_entry + weight_locked_brakes + weight_oversteer + weight_running_wide + weight_spinout
	var remaining: float = randf_range(0.0, total_weight)
	if remaining < weight_deep_entry:
		return int(GameEnums.MistakeType.DEEP_ENTRY)
	remaining -= weight_deep_entry
	if remaining < weight_locked_brakes:
		return int(GameEnums.MistakeType.LOCKED_BRAKES)
	remaining -= weight_locked_brakes
	if remaining < weight_oversteer:
		return int(GameEnums.MistakeType.OVERSTEER_DRIFT)
	remaining -= weight_oversteer
	if remaining < weight_running_wide:
		return int(GameEnums.MistakeType.RUNNING_WIDE)
	remaining -= weight_running_wide
	if remaining < weight_spinout:
		return int(GameEnums.MistakeType.SPINOUT)
	# Roll landed on the very top of the range: fall back to running wide.
	return int(GameEnums.MistakeType.RUNNING_WIDE)


## Guide speed relative to a slice's safe (unboosted) corner speed: the
## same safe-speed formula _desired_speed uses before boost scaling
## (target_speed * grip scale * corner_confidence). 1.0 = at the limit.
func _boost_speed_ratio(kart: Kart, slice: TrackSlice) -> float:
	if kart == null or slice == null:
		return 0.0
	var grip_scale: float = sqrt(clampf(_eff_grip(kart) / REFERENCE_GRIP_STAT, 0.5, 2.0))
	var safe_speed: float = slice.target_speed * grip_scale * kart.corner_confidence
	if safe_speed <= 0.0:
		return 0.0
	return kart.guide_speed / safe_speed


## Per-second chance that holding boost through this corner throws the
## kart wide or spinning: zero on straights and at/below
## BOOST_RISK_SPEED_RATIO, growing with corner severity, excess speed
## over the safe speed, and a wobbly driver (low consistency).
func _boost_risk_chance_per_sec(kart: Kart, slice: TrackSlice) -> float:
	if kart == null or slice == null:
		return 0.0
	var severity_n: float = clampf(slice.corner_severity / 0.02, 0.0, 1.0)
	if severity_n <= 0.0:
		return 0.0
	var excess: float = _boost_speed_ratio(kart, slice) - BOOST_RISK_SPEED_RATIO
	if excess <= 0.0:
		return 0.0
	return clampf(excess * severity_n * BOOST_RISK_RATE * (1.15 - kart.consistency), 0.0, 4.0)


## Weighted mistake pick for a boost overspeed: running wide is the
## common outcome, oversteer grows with severity, and a full spinout
## needs a sharp corner taken well over the safe speed.
func _roll_boost_mistake_type(kart: Kart, slice: TrackSlice) -> int:
	if kart == null or slice == null:
		return int(GameEnums.MistakeType.RUNNING_WIDE)
	var severity_n: float = clampf(slice.corner_severity / 0.02, 0.0, 1.0)
	var speed_ratio: float = _boost_speed_ratio(kart, slice)
	var weight_wide: float = 2.0
	var weight_oversteer: float = 1.0 + severity_n * 1.5
	var weight_spinout: float = severity_n * severity_n * maxf(speed_ratio - 1.2, 0.0) * 4.0
	var total_weight: float = weight_wide + weight_oversteer + weight_spinout
	var remaining: float = randf_range(0.0, total_weight)
	if remaining < weight_wide:
		return int(GameEnums.MistakeType.RUNNING_WIDE)
	remaining -= weight_wide
	if remaining < weight_oversteer:
		return int(GameEnums.MistakeType.OVERSTEER_DRIFT)
	return int(GameEnums.MistakeType.SPINOUT)


## Starts a mistake (or a spin) for a kart: records the type and total
## duration here, sets mistake_timer/cooldown on the kart, switches the
## guide state and drops any pass in progress (a mistaking or spinning
## kart is no longer passing anyone; expiry returns it to CRUISE). A
## fresh spin (incident_id < 0) gets the next incident id with a count
## of 1; a chained spin joins the wreck's incident and the caller has
## already incremented its count. Emits VehicleSpun for spins (with
## is_chain) and MistakeOccurred for every type.
func _trigger_mistake(kart: Kart, mistake_type: int, zone: int, is_chain: bool, incident_id: int) -> void:
	if kart == null or mistake_type == int(GameEnums.MistakeType.NONE):
		return
	var duration: float = DEEP_ENTRY_DURATION
	match mistake_type:
		GameEnums.MistakeType.DEEP_ENTRY:
			duration = DEEP_ENTRY_DURATION
		GameEnums.MistakeType.LOCKED_BRAKES:
			duration = LOCKED_BRAKES_DURATION
		GameEnums.MistakeType.OVERSTEER_DRIFT:
			duration = OVERSTEER_DURATION
		GameEnums.MistakeType.RUNNING_WIDE:
			duration = RUNNING_WIDE_DURATION
		GameEnums.MistakeType.SPINOUT:
			duration = SPIN_DURATION
	_mistake_types[kart] = mistake_type
	_mistake_durations[kart] = duration
	kart.mistake_timer = duration
	kart.mistake_cooldown = duration + MISTAKE_COOLDOWN_TIME
	if mistake_type == int(GameEnums.MistakeType.SPINOUT):
		kart.state = GameEnums.GuideState.SPIN_RECOVERY
		var resolved_incident_id: int = incident_id
		if resolved_incident_id < 0:
			resolved_incident_id = _next_spin_incident_id
			_next_spin_incident_id += 1
			_spin_incident_counts[resolved_incident_id] = 1
		kart.spin_incident_id = resolved_incident_id
		kart.pass_target = null
		kart.chosen_pass_side = 0.0
		GameEvents.VehicleSpun.emit(kart, is_chain)
	else:
		kart.state = GameEnums.GuideState.MISTAKE
		kart.pass_target = null
		kart.chosen_pass_side = 0.0
	GameEvents.MistakeOccurred.emit(kart, mistake_type, zone)


# --- Step 2: Body update (Design Sections 5.1 and 5.2) ---
func _step_body(delta_time: float) -> void:
	if slices.is_empty() or lap_length <= 0.0:
		return
	for kart in karts:
		if kart == null:
			continue
		var guide_pos: Vector2 = get_guide_world_pos(kart)
		var mistake_type_body: int = _active_mistake_type(kart)

		# Spin (Section 6.1): steering is locked for SPIN_DURATION - the
		# nose rotates past a full turn in the direction of the bend
		# while heavy drag bleeds velocity toward zero. Only the
		# steering/velocity computation differs; position integration,
		# slip angle and the corridor projection below are shared.
		if mistake_type_body == int(GameEnums.MistakeType.SPINOUT):
			var spin_slice: TrackSlice = _nearest_local_slice(kart)
			var spin_dir: float = signf(spin_slice.curvature) if spin_slice != null and absf(spin_slice.curvature) > 0.0005 else 1.0
			kart.heading += SPIN_ROTATION_SPEED * spin_dir * delta_time
			kart.velocity = kart.velocity.move_toward(Vector2.ZERO, SPIN_DRAG * delta_time)
		else:
			# Mistake handling factors (Section 6.1 table): locked
			# brakes cut both turn rate and grip to 40%, oversteer cuts
			# lateral grip to 55% (speed kept up, so slip spikes) and
			# running wide cuts grip to 60% (target_v is pushed out in
			# _step_guide). These stack with the bump/runoff factors.
			var turn_factor: float = 1.0
			var mistake_grip_factor: float = 1.0
			match mistake_type_body:
				GameEnums.MistakeType.LOCKED_BRAKES:
					turn_factor = 0.4
					mistake_grip_factor *= 0.4
				GameEnums.MistakeType.OVERSTEER_DRIFT:
					mistake_grip_factor *= 0.55
				GameEnums.MistakeType.RUNNING_WIDE:
					mistake_grip_factor *= 0.6
				_:
					pass

			# Steering toward the Guide (Section 5.1): rotate the nose toward
			# the guide point, capped by turn_rate. Soft wheel-to-wheel
			# avoidance (Section 5.3) biases the steer target away from any
			# same-layer neighbor closer than AVOIDANCE_DISTANCE, so
			# side-by-side karts leave each other racing room.
			# Pursuit point on the kart's own line ahead of the body
			# (see PURSUIT_* constants and _body_steer_target).
			var steer_target: Vector2 = _body_steer_target(kart, guide_pos)
			kart.steer_target_pos = steer_target
			for other in get_nearby_karts(kart, 5):
				if other == null or other == kart or other.elevation_layer != kart.elevation_layer:
					continue
				var neighbor_dist: float = kart.position.distance_to(other.position)
				if neighbor_dist >= AVOIDANCE_DISTANCE:
					continue
				var away: Vector2 = Vector2.from_angle(kart.heading + PI / 2.0) if neighbor_dist <= 0.01 else (kart.position - other.position) / neighbor_dist
				steer_target += away * (AVOIDANCE_DISTANCE - neighbor_dist) * AVOIDANCE_STRENGTH
			if steer_target.distance_squared_to(kart.position) > 1.0:
				var desired_angle: float = (steer_target - kart.position).angle()
				var diff: float = wrapf(desired_angle - kart.heading, -PI, PI)
				var max_turn: float = _eff_turn_rate(kart) * turn_factor * delta_time
				kart.heading += clampf(diff, -max_turn, max_turn)

			var desired_speed: float = _desired_speed(kart)

			# Momentum blend (Section 5.2), decomposed into forward + lateral
			# parts so throttle/braking and grip stay separate: the forward
			# component chases desired_speed at accel/braking rate, while the
			# sideways component of velocity decays toward the heading
			# direction at effective grip - that leftover sideways velocity
			# is exactly what shows up as slip angle (drift) in corners.
			var forward_direction: Vector2 = Vector2.from_angle(kart.heading)
			var forward_speed: float = kart.velocity.dot(forward_direction)
			var rate: float = _eff_accel(kart) if desired_speed > forward_speed else _eff_braking(kart)
			forward_speed = move_toward(forward_speed, desired_speed, rate * delta_time)
			var lateral_velocity: Vector2 = kart.velocity - forward_direction * kart.velocity.dot(forward_direction)
			var grip_factor: float = clampf(_eff_grip(kart) * delta_time, 0.0, 1.0)
			if kart.bump_grip_timer > 0.0:
				# Hard wheel bump (Section 5.3): grip alignment is weakened
				# while the bump timer runs; can stack with runoff below.
				grip_factor *= BUMP_GRIP_FACTOR
			if kart.surface == GameEnums.SurfaceType.RUNOFF:
				# Off-track (Section 5.4): runoff grip is weakened further.
				grip_factor *= RUNOFF_GRIP_FACTOR
			# Mistake grip loss (above) stacks on top of bump/runoff.
			grip_factor *= mistake_grip_factor
			# Session 6.4: heading alignment 60% faster (see const above).
			# Re-clamped to a [0, 1] lerp weight: the clamp on the initial
			# grip_factor assignment ran before the stacked factors above.
			grip_factor = clampf(grip_factor * GRIP_ALIGNMENT_MULTIPLIER, 0.0, 1.0)
			lateral_velocity = lateral_velocity.lerp(Vector2.ZERO, grip_factor)
			kart.velocity = forward_direction * forward_speed + lateral_velocity

		kart.position += kart.velocity * delta_time
		kart.rotation = kart.heading
		kart.slip_angle = wrapf(kart.velocity.angle() - kart.heading, -PI, PI) if kart.velocity.length() > 1.0 else 0.0

		# Local corridor check (Section 5.4): project the body onto the
		# nearest slice within CORRIDOR_SEARCH_RADIUS slices of the
		# body's own last slice, then classify the surface from body_lateral_offset.
		# current_slice_index stays the Guide's index (set in _step_guide);
		# it is not overwritten here.
		var local_slice: TrackSlice = _nearest_local_slice(kart)
		if local_slice != null:
			var relative_position: Vector2 = kart.position - local_slice.center_pos
			kart.body_lateral_offset = relative_position.dot(local_slice.normal)
			kart.body_distance_along_track = fposmod(local_slice.distance_along_track + relative_position.dot(local_slice.forward), lap_length) if lap_length > 0.0 else local_slice.distance_along_track + relative_position.dot(local_slice.forward)
			var previous_surface: GameEnums.SurfaceType = kart.surface
			var new_surface: GameEnums.SurfaceType = GameEnums.SurfaceType.RUNOFF
			var on_pit_lane: bool = kart.state == GameEnums.GuideState.PIT_EXIT or kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP
			if on_pit_lane and kart.body_lateral_offset > local_slice.width_right - EDGE_MARGIN:
				# Pit lane is paved: only the right/outside edge is
				# exempted while entering, stopped in or merging out of
				# the pit lane.
				new_surface = GameEnums.SurfaceType.ASPHALT
			elif kart.body_lateral_offset >= -local_slice.width_left + EDGE_MARGIN and kart.body_lateral_offset <= local_slice.width_right - EDGE_MARGIN:
				new_surface = GameEnums.SurfaceType.ASPHALT
			elif kart.body_lateral_offset >= -local_slice.width_left and kart.body_lateral_offset <= local_slice.width_right:
				# Within EDGE_MARGIN of either edge: kerb (visual only).
				new_surface = GameEnums.SurfaceType.KERB
			else:
				new_surface = GameEnums.SurfaceType.RUNOFF
			kart.surface = new_surface
			if new_surface == GameEnums.SurfaceType.RUNOFF and previous_surface != GameEnums.SurfaceType.RUNOFF:
				GameEvents.VehicleWentOffTrack.emit(kart)


# --- Step 3: Hard wheel bumps (Design Section 5.3) ---
# Runs after _step_body for every kart in the same fixed step, so the
# _sorted_karts cache built in the guide step is still valid. Each pair
# is processed once (only when the neighbor's index in karts is greater).
# Positional separation always applies when the collision boxes overlap,
# but the impulse, grip timers and VehicleBumped event only fire on
# fresh contact (both timers expired), so rubbing karts cannot machine
# -gun events. SPIN_RECOVERY karts are included as normal bodies.
func _resolve_bumps() -> void:
	for kart_a_index in range(karts.size()):
		var kart_a: Kart = karts[kart_a_index]
		if kart_a == null:
			continue
		for other in get_nearby_karts(kart_a, 5):
			if other == null:
				continue
			var kart_b_index: int = karts.find(other)
			if kart_b_index <= kart_a_index:
				continue
			if other.elevation_layer != kart_a.elevation_layer:
				continue
			var kart_b: Kart = other
			var contact: Dictionary = _kart_box_overlap(kart_a, kart_b)
			if not bool(contact["overlap"]):
				continue
			var normal: Vector2 = contact["normal"]
			var overlap: float = float(contact["depth"])
			kart_a.position += normal * overlap * 0.5
			kart_b.position -= normal * overlap * 0.5
			if mistakes_enabled and kart_a.bump_grip_timer <= 0.0 and kart_b.bump_grip_timer <= 0.0:
				kart_a.velocity += normal * BUMP_FORCE
				kart_b.velocity -= normal * BUMP_FORCE
				kart_a.bump_grip_timer = BUMP_GRIP_DURATION
				kart_b.bump_grip_timer = BUMP_GRIP_DURATION
				GameEvents.VehicleBumped.emit(kart_a, kart_b)
				# Chain reaction (Section 6.2): clipping a spinning
				# wreck on fresh contact can spin the other kart into
				# the same incident, capped at MAX_SPIN_INCIDENT_SIZE
				# vehicles. Only the non-spinning kart rolls; two
				# spinning karts never re-trigger each other.
				var spinning_a: bool = _is_spinning(kart_a)
				var spinning_b: bool = _is_spinning(kart_b)
				if spinning_a != spinning_b:
					var wreck_kart: Kart = kart_a if spinning_a else kart_b
					var other_kart: Kart = kart_b if spinning_a else kart_a
					var chain_chance: float = clampf(CHAIN_SPIN_CHANCE * (1.2 - other_kart.consistency) * clampf(other_kart.velocity.length() / 200.0, 0.4, 1.6), 0.05, 0.45)
					if randf() < chain_chance:
						var chain_incident_id: int = wreck_kart.spin_incident_id
						var chain_count: int = int(_spin_incident_counts.get(chain_incident_id, 1))
						if chain_count < MAX_SPIN_INCIDENT_SIZE:
							_spin_incident_counts[chain_incident_id] = chain_count + 1
							var other_slice: TrackSlice = get_slice_at_distance(other_kart.distance_along_track)
							var other_zone: int = other_slice.corner_zone if other_slice != null else int(GameEnums.CornerZone.STRAIGHT)
							_trigger_mistake(other_kart, int(GameEnums.MistakeType.SPINOUT), other_zone, true, chain_incident_id)


## Nearest slice to the kart body within CORRIDOR_SEARCH_RADIUS slices
## of the body's own last projected slice (Section 5.4). Never searches
## globally, so a nearby parallel track section cannot confuse it.
## Anchored on the body, not the guide: a body knocked more than ~50 px
## behind its guide used to project onto a far slice, and the resulting
## bad body_distance_along_track put the pursuit point behind the kart,
## which then drove a whole lap backwards chasing it (measured
## 2026-12-19, Tests/diag_backwards.tscn). The body moves well under one
## slice per tick, so tracking its own slice never loses it.
func _nearest_local_slice(kart: Kart) -> TrackSlice:
	if kart == null or slices.is_empty():
		return null
	var center_idx: int = _slice_index_at_distance(kart.body_distance_along_track)
	if center_idx < 0 or center_idx >= slices.size():
		center_idx = kart.current_slice_index
	if center_idx < 0 or center_idx >= slices.size():
		center_idx = _slice_index_at_distance(kart.distance_along_track)
	if center_idx < 0 or center_idx >= slices.size():
		return null
	var best: TrackSlice = null
	var best_dist_sq: float = 0.0
	for offset in range(-CORRIDOR_SEARCH_RADIUS, CORRIDOR_SEARCH_RADIUS + 1):
		var candidate: TrackSlice = slices[int(posmod(center_idx + offset, slices.size()))]
		var dist_sq: float = (kart.position - candidate.center_pos).length_squared()
		if best == null or dist_sq < best_dist_sq:
			best = candidate
			best_dist_sq = dist_sq
	return best


# --- Slice indexing ---

func _slice_index_at_distance(distance_along_track: float) -> int:
	if slices.is_empty() or lap_length <= 0.0 or slice_spacing <= 0.0:
		return -1
	# The trailing % size() guards the distance_along_track == lap_length edge, where the
	# division can land exactly on slices.size().
	return int(fposmod(distance_along_track, lap_length) / slice_spacing) % slices.size()


func _lookahead_slice(kart: Kart) -> TrackSlice:
	if kart == null:
		return null
	var offset: float = clampf(kart.guide_speed * LOOKAHEAD_TIME_FACTOR, LOOKAHEAD_MIN_DISTANCE, LOOKAHEAD_MAX_DISTANCE)
	return get_slice_at_distance(kart.distance_along_track + offset)


func _lateral_target_slice(kart: Kart) -> TrackSlice:
	if kart == null:
		return null
	var offset: float = clampf(kart.guide_speed * LATERAL_LOOKAHEAD_TIME_FACTOR, LATERAL_LOOKAHEAD_MIN_DISTANCE, LATERAL_LOOKAHEAD_MAX_DISTANCE)
	return get_slice_at_distance(kart.distance_along_track + offset)


## Builds the shared racing line (TrackSlice.racing_line_n): the
## smoothest path that stays between each slice's outer cruise paths
## (path 0 .. path 2), i.e. a minimum-curvature line - wide on entry,
## inside at the apex, wide on exit, flowing through esses. Each pass
## moves every point sideways to the offset that best straightens the
## bend through it and its neighbours (exact 1D minimum of the summed
## squared second differences), then clamps it to the paths. Passes
## run coarse-to-fine (RACING_LINE_STRIDES neighbour spacing) so long
## bends settle in few passes. Stored normalised (-1 = path 0,
## 0 = path 1, +1 = path 2) so karts can scale it by commitment.
func _build_racing_line() -> void:
	var count: int = slices.size()
	if count < 5:
		for slice in slices:
			slice.racing_line_n = 0.0
		return
	var offsets: PackedFloat32Array = PackedFloat32Array()
	offsets.resize(count)
	for slice_index in range(count):
		offsets[slice_index] = slices[slice_index].path_v[1]
	for stride in RACING_LINE_STRIDES:
		if stride * 4 >= count:
			continue
		for _sweep in range(RACING_LINE_SWEEPS_PER_STRIDE):
			for slice_index in range(count):
				var slice: TrackSlice = slices[slice_index]
				var p_m2: Vector2 = _line_point(posmod(slice_index - 2 * stride, count), offsets)
				var p_m1: Vector2 = _line_point(posmod(slice_index - stride, count), offsets)
				var p_p1: Vector2 = _line_point((slice_index + stride) % count, offsets)
				var p_p2: Vector2 = _line_point((slice_index + 2 * stride) % count, offsets)
				# Second differences around this point with it on the
				# centre (offset 0): a0 = at i-1, b0 = at i, c0 = at i+1.
				var a0: Vector2 = p_m2 - 2.0 * p_m1 + slice.center_pos
				var b0: Vector2 = p_m1 - 2.0 * slice.center_pos + p_p1
				var c0: Vector2 = slice.center_pos - 2.0 * p_p1 + p_p2
				var best_offset: float = -slice.normal.dot(a0 - 2.0 * b0 + c0) / 6.0
				offsets[slice_index] = clampf(best_offset, minf(slice.path_v[0], slice.path_v[2]), maxf(slice.path_v[0], slice.path_v[2]))
	for slice_index in range(count):
		var slice: TrackSlice = slices[slice_index]
		var offset: float = offsets[slice_index]
		var centre: float = slice.path_v[1]
		var line_n: float = 0.0
		if offset > centre and slice.path_v[2] > centre:
			line_n = (offset - centre) / (slice.path_v[2] - centre)
		elif offset < centre and slice.path_v[0] < centre:
			line_n = -(offset - centre) / (slice.path_v[0] - centre)
		slice.racing_line_n = clampf(line_n, -1.0, 1.0)


func _line_point(slice_index: int, offsets: PackedFloat32Array) -> Vector2:
	var slice: TrackSlice = slices[slice_index]
	return slice.center_pos + slice.normal * offsets[slice_index]


## A kart's own racing line offset at a distance along the lap: the
## shared line read Kart.line_apex_shift() px ahead, scaled by
## Kart.line_commitment(), plus Kart.line_straight_bias() where the
## shared line sits near the centre. Interpolated between slices so
## the target never steps.
func cruise_line_v(kart: Kart, distance_along_track: float) -> float:
	if kart == null or slices.is_empty() or lap_length <= 0.0 or slice_spacing <= 0.0:
		return 0.0
	var shared_n: float = _racing_line_n_at(distance_along_track + kart.line_apex_shift())
	var straight_weight: float = 1.0 - absf(shared_n)
	var kart_n: float = clampf(kart.line_commitment() * shared_n + kart.line_straight_bias() * straight_weight, -1.0, 1.0)
	var position: float = fposmod(distance_along_track, lap_length) / slice_spacing
	var index_a: int = int(position) % slices.size()
	var index_b: int = (index_a + 1) % slices.size()
	var blend: float = position - floorf(position)
	return lerpf(slices[index_a].get_line_v(kart_n), slices[index_b].get_line_v(kart_n), blend)


## Shared racing line value (-1..1) at a distance, interpolated.
func _racing_line_n_at(distance_along_track: float) -> float:
	var position: float = fposmod(distance_along_track, lap_length) / slice_spacing
	var index_a: int = int(position) % slices.size()
	var index_b: int = (index_a + 1) % slices.size()
	return lerpf(slices[index_a].racing_line_n, slices[index_b].racing_line_n, position - floorf(position))


## World point at a distance and lateral offset, interpolated between
## slices (a raw slice lookup would jump 10 px at a time and make the
## steering twitch).
func _world_pos_at(distance_along_track: float, lateral_offset: float) -> Vector2:
	var position: float = fposmod(distance_along_track, lap_length) / slice_spacing
	var index_a: int = int(position) % slices.size()
	var index_b: int = (index_a + 1) % slices.size()
	var blend: float = position - floorf(position)
	return slices[index_a].get_world_pos(lateral_offset).lerp(slices[index_b].get_world_pos(lateral_offset), blend)


## Where the body steers this tick. CRUISE: the kart's own racing line
## (plus any defense offset) at the pursuit point ahead of the body.
## Other states (passing, following, rejoin, pit, mistakes): the
## guide's current lateral offset at that point, so the body follows
## the guide's sideways moves. Falls back to the guide point when badly
## misaligned, or when slow while recovering from a spin/mistake (see
## PURSUIT_* constants).
func _body_steer_target(kart: Kart, guide_pos: Vector2) -> Vector2:
	if slices.is_empty() or lap_length <= 0.0 or slice_spacing <= 0.0:
		return guide_pos
	var body_speed: float = kart.velocity.length()
	# Slow karts recovering from a spin or mistake still home in on the
	# guide. Any other slow kart (spawn, pit exit) aims PURSUIT_MIN_DISTANCE
	# ahead on its own line instead: at spawn the guide sits on or just
	# behind the body, and steering at it swung the nose up to ~120 deg
	# off the track (measured 2026-12-19, Tests/diag_spawn.tscn).
	var recovering: bool = kart.state == GameEnums.GuideState.SPIN_RECOVERY or kart.state == GameEnums.GuideState.MISTAKE
	if body_speed < PURSUIT_MIN_SPEED and recovering:
		return guide_pos
	# Wrong-way safety net: a kart turned round (e.g. knocked by a bump)
	# homes in on its guide, which is always ahead along the lap, so it
	# turns back instead of chasing a pursuit point the wrong way.
	var body_slice: TrackSlice = get_slice_at_distance(kart.body_distance_along_track)
	if body_slice != null and absf(wrapf(kart.heading - body_slice.forward.angle(), -PI, PI)) > PURSUIT_WRONG_WAY_ANGLE:
		return guide_pos
	var pursuit_distance: float = kart.body_distance_along_track + clampf(body_speed * PURSUIT_TIME_FACTOR, PURSUIT_MIN_DISTANCE, PURSUIT_MAX_DISTANCE)
	var lateral: float = kart.lateral_offset
	if kart.state == GameEnums.GuideState.PIT_EXIT:
		# The guide runs well ahead and is already partway across, so its
		# current offset would be a sudden sideways step here. Sample the
		# same pit-lane-then-ramp path at the pursuit point instead.
		lateral = _pit_exit_lateral_at(kart, pursuit_distance)
	elif kart.state == GameEnums.GuideState.PIT_ENTRY:
		# Mirror of PIT_EXIT: sample the entry ramp / pit lane at the
		# pursuit point so the body eases onto the lane instead of
		# snapping toward the guide's blended offset.
		lateral = _pit_entry_lateral_at(kart, pursuit_distance)
	elif kart.state == GameEnums.GuideState.CRUISE:
		lateral = cruise_line_v(kart, pursuit_distance)
		if _defense_offsets.has(kart):
			var pursuit_slice: TrackSlice = get_slice_at_distance(pursuit_distance)
			lateral = clampf(lateral + float(_defense_offsets[kart]), pursuit_slice.usable_min_v, pursuit_slice.usable_max_v)
	var pursuit_pos: Vector2 = _world_pos_at(pursuit_distance, lateral)
	var bearing_error: float = absf(wrapf((pursuit_pos - kart.position).angle() - kart.heading, -PI, PI))
	if bearing_error > PURSUIT_MAX_BEARING_ERROR:
		return guide_pos
	return pursuit_pos


## Pit-entry path at a lap distance: the racing line until the entry ramp
## starts (gap / PIT_MERGE_SLOPE before the lane start), blending to the
## pit lane offset at the lane start (the ramp ENDS there), then the pit
## lane offset along the lane; past the pit exit it is the racing line.
func _pit_entry_lateral_at(kart: Kart, distance: float) -> float:
	var lane: float = lane_d(distance)
	if lane <= pit_lane_length():
		return pit_lane_lateral(lane)
	var line_v: float = cruise_line_v(kart, distance)
	if lap_length <= 0.0:
		return line_v
	var ramp_length: float = _pit_entry_ramp_length(kart)
	var ramp_start_lane: float = lap_length - ramp_length
	if lane <= ramp_start_lane:
		return line_v
	var ramp_t: float = clampf((lane - ramp_start_lane) / maxf(ramp_length, 1.0), 0.0, 1.0)
	return lerpf(line_v, pit_lane_offset, ramp_t)


## Entry-ramp length for a kart: the sideways gap between the pit lane
## and its racing line at the lane start, by the shared pit_ramp_length
## rule (mirror of the exit ramp).
func _pit_entry_ramp_length(kart: Kart) -> float:
	if kart == null or lap_length <= 0.0:
		return 1.0
	var line_at_start: float = cruise_line_v(kart, pit_lane_start())
	return _entry_ramp_length_for_gap(absf(pit_lane_offset - line_at_start))


## Pit-exit path at a lap distance: the pit lane until the exit ramp,
## then a straight ramp (PIT_MERGE_SLOPE) onto the kart's racing line
## ending at the lane end (pit exit). Past the lane end it returns the
## racing line (and, wrapped just before the lane start, the entry ramp,
## so the seam at the lane start is continuous).
func _pit_exit_lateral_at(kart: Kart, distance: float) -> float:
	var lane: float = lane_d(distance)
	var lane_length: float = pit_lane_length()
	if lane > lane_length:
		return _pit_entry_lateral_at(kart, distance)
	var line_v: float = cruise_line_v(kart, distance)
	var ramp_length: float = _exit_ramp_length_for_gap(absf(pit_lane_offset - line_v))
	var ramp_start_lane: float = lane_length - ramp_length
	if lane <= ramp_start_lane:
		return pit_lane_lateral(lane)
	var ramp_t: float = clampf((lane - ramp_start_lane) / maxf(ramp_length, 1.0), 0.0, 1.0)
	return lerpf(pit_lane_offset, line_v, ramp_t)


## Lap distance where the pit-exit ramp starts for a given sideways gap
## (pit lane to racing line). The ramp ENDS at the lane end (pit exit,
## pit_merge_distance px after the start line); it is gap /
## PIT_MERGE_SLOPE long but never more than PIT_MERGE_MAX_RAMP_FRACTION
## of the pit lane, so short pit lanes get a steeper ramp instead of an
## overrun. Wrapped into [0, lap_length).
func pit_merge_ramp_start(gap: float) -> float:
	var ramp_start_lane: float = pit_lane_length() - _exit_ramp_length_for_gap(gap)
	if lap_length <= 0.0:
		return ramp_start_lane
	return fposmod(pit_lane_start() + ramp_start_lane, lap_length)


## Lap distance where the pit-entry ramp starts for a given sideways gap
## (mirror of pit_merge_ramp_start: the ramp ENDS at the lane start).
## Wrapped into [0, lap_length).
func pit_entry_ramp_start(gap: float) -> float:
	var ramp_length: float = _entry_ramp_length_for_gap(gap)
	if lap_length <= 0.0:
		return pit_lane_start() - ramp_length
	return fposmod(pit_lane_start() - ramp_length, lap_length)


## Kept for debug/test callers: the kart's racing line at a slice.
func _cruise_target_v(kart: Kart, target_slice: TrackSlice) -> float:
	if kart == null:
		return 0.0
	if target_slice == null:
		return kart.target_v
	return cruise_line_v(kart, target_slice.distance_along_track)


# --- Effective stats and desired speed (Design Section 4.2) ---
# Each runtime stat is multiplied by its global upgrade multiplier (1.0 =
# no upgrade), kept separate on Kart.gd so upgrades never need a re-apply.

func _desired_speed(kart: Kart) -> float:
	# Section 4.2: lowest of top speed and the lookahead slice's
	# target_speed scaled by grip ratio and driver corner_confidence,
	# then the FOLLOW following cap and the RUNOFF cap below. Mistake
	# modifiers (Section 6.1, shared by guide and body) slot in first:
	# a spinout holds the guide at 0, and an early deep entry ignores
	# the corner profile so the kart carries ~top speed in too hot.
	if kart == null:
		return 0.0
	var mistake_type_speed: int = _active_mistake_type(kart)
	if mistake_type_speed == int(GameEnums.MistakeType.SPINOUT):
		return 0.0
	# Pitstop states (Session 4.1): a parked kart wants no speed at all,
	# and a pit-entry kart eases along the pit lane at pit lane speed.
	if kart.state == GameEnums.GuideState.PIT_STOP:
		return 0.0
	if kart.state == GameEnums.GuideState.PIT_ENTRY:
		return _pit_lane_speed(kart)
	var desired: float = _eff_top_speed(kart)
	var is_deep_entry_early: bool = mistake_type_speed == int(GameEnums.MistakeType.DEEP_ENTRY) and kart.mistake_timer > float(_mistake_durations.get(kart, 0.0)) - DEEP_ENTRY_DELAY
	var lookahead_slice: TrackSlice = _lookahead_slice(kart)
	if is_deep_entry_early:
		desired = _eff_top_speed(kart) * 0.97
	elif lookahead_slice != null:
		var grip_scale: float = sqrt(clampf(_eff_grip(kart) / REFERENCE_GRIP_STAT, 0.5, 2.0))
		# Boosted karts may carry boost-scaled speed through corners; the
		# overspeed risk roll in _step_guide punishes staying over the
		# corner's safe (unboosted) speed while boosted.
		var corner_speed: float = lookahead_slice.target_speed * grip_scale * kart.corner_confidence * kart.boost_multiplier
		desired = minf(desired, corner_speed)
	# No artificial pass pace bonus (the old 1.12 PASS_COMMIT_PACE_MULTIPLIER
	# was removed 2026-12-19): a passer only gains through its real speed
	# advantage. Per-class corner speeds are a TODO (see TODO.md).
	# Following cap (Session 4.1): in FOLLOW / PASS_SETUP, never ram the
	# leader - match its BODY speed at the minimum BODY nose-to-tail gap
	# and only gain slowly with extra gap. "Only match speed if we can't
	# commit": the cap applies while the passer's body sits behind the
	# leader's body and is NOT sideways clear of it; once the body is clear
	# there is nothing to ram, so it may close up and go alongside.
	# PASS_COMMIT uses the same rule: committing only locks the side, it
	# does not lift the cap while the body is still behind and not clear
	# (that caused rear hits at commit start). Once alongside and clear the
	# cap is off, so the passer is free to pull ahead and finish.
	if (kart.state == GameEnums.GuideState.FOLLOW or kart.state == GameEnums.GuideState.PASS_SETUP or kart.state == GameEnums.GuideState.PASS_COMMIT) and kart.pass_target != null and is_instance_valid(kart.pass_target):
		var leader: Kart = kart.pass_target
		var body_gap: float = _body_gap_ahead(kart, leader)
		var body_behind: bool = _nearest_lap_delta(kart.body_distance_along_track, leader.body_distance_along_track) > 0.0
		if body_gap < FOLLOW_CAP_DISTANCE and body_behind and not _is_body_side_clear(kart, leader):
			# Match the leader's BODY speed (the gap is a body gap too);
			# its guide_speed is held down by the elastic leash whenever
			# the guide runs > 70 px ahead (measured 95 vs 150 px/s), which
			# left followers stuck 70+ px back.
			var cap: float = leader.velocity.length() + clampf(body_gap - FOLLOW_CAP_MIN_GAP, -FOLLOW_CAP_MAX_EXTRA_GAP, FOLLOW_CAP_MAX_EXTRA_GAP) * FOLLOW_CAP_RATE
			desired = minf(desired, maxf(cap, 0.0))
	# Runoff cap (Section 5.4): off-track karts are slowed by the runoff
	# speed factor, on top of any following cap above.
	if kart.surface == GameEnums.SurfaceType.RUNOFF:
		desired *= RUNOFF_SPEED_FACTOR
	# Fuel speed factor (Pitstop Session 4.1): below 30% fuel the kart
	# fades down, flooring at empty_fuel_crawl_factor so an empty kart
	# still crawls to the pits instead of dead-stopping on track.
	if kart.fuel < FUEL_SPEED_PENALTY_THRESHOLD:
		desired *= clampf(kart.fuel / FUEL_SPEED_PENALTY_THRESHOLD, _cfg_empty_fuel_crawl_factor(), 1.0)
	return desired


func _eff_top_speed(kart: Kart) -> float:
	return kart.top_speed * kart.speed_multiplier * kart.boost_multiplier


func _eff_accel(kart: Kart) -> float:
	# Boost scales acceleration too, so the surge builds while held (and
	# the guide settles back quickly when released). The body still uses
	# _eff_braking to shed speed for corners.
	return kart.acceleration * kart.acceleration_multiplier * kart.boost_multiplier


func _eff_braking(kart: Kart) -> float:
	return kart.braking * kart.braking_multiplier


func _eff_grip(kart: Kart) -> float:
	return kart.grip * kart.grip_multiplier


func _eff_turn_rate(kart: Kart) -> float:
	return kart.turn_rate * kart.turn_rate_multiplier


# --- Pitstop: wear, entry, stations (Pitstop Session 4.1) ---
# Appendix note for 5.1: Track._ready sets config_data from its configData
# export. Every tuning read goes through the _cfg_* helpers below, which
# fall back to the DEFAULT_* constants matching ConfigData.gd.

## True for the on-track racing states (CRUISE, FOLLOW, PASS_SETUP,
## PASS_COMMIT, REJOIN_LINE). Pit and mistake/spin states are not racing:
## they skip wear depletion, mistake rolls, boost-risk rolls and the pit
## entry check.
func _is_racing_state(state: int) -> bool:
	match state:
		GameEnums.GuideState.CRUISE, GameEnums.GuideState.FOLLOW, GameEnums.GuideState.PASS_SETUP, GameEnums.GuideState.PASS_COMMIT, GameEnums.GuideState.REJOIN_LINE:
			return true
		_:
			return false


## Higher-than-rental classes use the sport tank/tyre life values; rental,
## junk and unknown classes fall back to the rental values.
func _is_sport_class(kart: Kart) -> bool:
	if kart == null or kart.vehicle_class == null:
		return false
	match kart.vehicle_class.class_id:
		&"SportKart", &"SuperKart", &"GTCar", &"FormulaCar", &"MP4_4":
			return true
		_:
			return false


## Drains fuel and tyre condition for a racing kart per tick: a lap's
## worth of tank/tyre life is spread over tank_laps/tyre_laps laps, with
## cornering wearing tyres faster (1 + |curvature| * 10).
func _deplete_wear(kart: Kart, slice: TrackSlice, delta_time: float) -> void:
	if kart == null or lap_length <= 0.0:
		return
	var travelled: float = maxf(kart.guide_speed, 0.0) * delta_time
	var tank_laps: float = _fuel_tank_laps_for(kart)
	var tyre_laps: float = _tyre_life_laps_for(kart)
	var fuel_span: float = maxf(tank_laps * lap_length, 0.001)
	kart.fuel = clampf(kart.fuel - (100.0 / fuel_span) * travelled, 0.0, 100.0)
	var curvature: float = absf(slice.curvature) if slice != null else 0.0
	var tyre_span: float = maxf(tyre_laps * lap_length, 0.001)
	var tyre_wear: float = (100.0 / tyre_span) * travelled * (1.0 + curvature * 10.0)
	kart.tyre_condition = clampf(kart.tyre_condition - tyre_wear, 0.0, 100.0)


## Pit entry check: in a small window just before the kart's entry ramp
## starts (pit_entry_check_distance px wide plus one tick of travel), a
## racing kart whose fuel or tyres are at/below their trigger thresholds
## gets a service bitmask, enters PIT_ENTRY and joins each needed
## station's queue.
func _check_pit_entry(kart: Kart) -> void:
	if _in_pit_entry_window(kart):
		_enter_pit_lane(kart)


## True when a racing kart is in the check window just before its entry
## ramp start. Uses the same entry-ramp rule as _pit_entry_lateral_at.
func _in_pit_entry_window(kart: Kart) -> bool:
	if kart == null or lap_length <= 0.0:
		return false
	var check_width: float = maxf(_cfg_pit_entry_check_distance(), 0.0)
	# One fixed tick of guide travel so a fast kart cannot jump over the
	# window between ticks (boosted top speeds exceed 5 px per tick).
	var step_margin: float = (maxf(kart.guide_speed, _eff_top_speed(kart)) + _eff_accel(kart) * FIXED_DT) * FIXED_DT
	var window: float = check_width + step_margin
	if window <= 0.0:
		return false
	var ramp_start_d: float = pit_entry_ramp_start(absf(pit_lane_offset - cruise_line_v(kart, pit_lane_start())))
	var window_start_d: float = fposmod(ramp_start_d - window, lap_length)
	return fposmod(kart.distance_along_track - window_start_d, lap_length) <= window


func _enter_pit_lane(kart: Kart) -> void:
	if kart == null:
		return
	var needs_fuel: bool = kart.fuel <= _cfg_fuel_trigger_threshold()
	var needs_tyres: bool = kart.tyre_condition <= (100.0 - _cfg_tyre_wear_trigger())
	if not needs_fuel and not needs_tyres:
		return
	var needed: int = 0
	if needs_fuel:
		needed = needed | PIT_SERVICE_FUEL
	if needs_tyres:
		needed = needed | PIT_SERVICE_TYRES
	kart.pit_services_needed = needed
	kart.pit_services_done = 0
	kart.pass_target = null
	kart.chosen_pass_side = 0.0
	_pass_commit_elapsed.erase(kart)
	# Clear any active mistake so the pit-entry target (pit lane) is not
	# overridden by a running-wide/mistake target override.
	if _mistake_types.has(kart):
		_mistake_types.erase(kart)
		_mistake_durations.erase(kart)
		kart.mistake_timer = 0.0
		kart.mistake_cooldown = 0.0
	kart.state = GameEnums.GuideState.PIT_ENTRY
	if needs_fuel and not _fuel_queue.has(kart):
		_fuel_queue.append(kart)
	if needs_tyres and not _tyre_queue.has(kart):
		_tyre_queue.append(kart)


## Target speed while on the pit lane: racing top speed (upgrades
## included, boost excluded) scaled by ConfigData.pit_lane_speed_factor.
func _pit_lane_speed(kart: Kart) -> float:
	if kart == null:
		return 0.0
	return maxf(kart.top_speed * kart.speed_multiplier, 0.0) * _cfg_pit_lane_speed_factor()


## PIT_STOP tick: runs the active station timer(s) for this kart, then
## either starts its next needed service, keeps waiting in the queue, or
## finishes the stop and hands back to PIT_EXIT.
func _update_pit_stop(kart: Kart, delta_time: float) -> void:
	if kart == null:
		return
	if _fuel_servicing == kart:
		_fuel_service_timer = maxf(0.0, _fuel_service_timer - delta_time)
		if _fuel_service_timer <= 0.0:
			_complete_pit_service(kart, PIT_SERVICE_FUEL)
	if _tyre_servicing == kart:
		_tyre_service_timer = maxf(0.0, _tyre_service_timer - delta_time)
		if _tyre_service_timer <= 0.0:
			_complete_pit_service(kart, PIT_SERVICE_TYRES)
	# Still being worked on by a station: keep waiting.
	if _fuel_servicing == kart or _tyre_servicing == kart:
		return
	# No active service: either another needed service is waiting (start
	# it if its station is free; otherwise stay queued in PIT_STOP), or
	# every needed service is done.
	if _remaining_pit_services(kart) == 0:
		_finish_pit_stop(kart)
		return
	_try_start_next_pit_service(kart)


## Marks one service done for a kart and frees the station bay.
func _complete_pit_service(kart: Kart, service_bit: int) -> void:
	if kart == null:
		return
	kart.pit_services_done = kart.pit_services_done | service_bit
	if service_bit == PIT_SERVICE_FUEL:
		if _fuel_servicing == kart:
			_fuel_servicing = null
		_fuel_service_timer = 0.0
	else:
		if _tyre_servicing == kart:
			_tyre_servicing = null
		_tyre_service_timer = 0.0


## Ends a pit stop once every needed service is done: applies the serviced
## top-ups, clears the bitmasks, starts the merge cooldown and sends the
## kart back out into the existing PIT_EXIT merge.
func _finish_pit_stop(kart: Kart) -> void:
	if kart == null:
		return
	var serviced: int = kart.pit_services_done
	if (serviced & PIT_SERVICE_FUEL) != 0:
		kart.fuel = 100.0
	if (serviced & PIT_SERVICE_TYRES) != 0:
		kart.tyre_condition = 100.0
	kart.pit_services_needed = 0
	kart.pit_services_done = 0
	kart.pit_merge_timer = maxf(0.0, _cfg_pit_merge_cooldown())
	kart.guide_speed = 0.0
	kart.state = GameEnums.GuideState.PIT_EXIT


## Bitmask of services this kart still needs (needed but not done).
func _remaining_pit_services(kart: Kart) -> int:
	if kart == null:
		return 0
	return kart.pit_services_needed & ~kart.pit_services_done


## Tries to start the kart's next needed service (fuel station first,
## then tyres). Returns true when a service actually started.
func _try_start_next_pit_service(kart: Kart) -> bool:
	if kart == null:
		return false
	if _fuel_servicing == kart or _tyre_servicing == kart:
		return true
	var remaining: int = _remaining_pit_services(kart)
	if (remaining & PIT_SERVICE_FUEL) != 0 and _station_available(_fuel_queue, _fuel_servicing, kart):
		_start_pit_service(kart, PIT_SERVICE_FUEL)
		return true
	if (remaining & PIT_SERVICE_TYRES) != 0 and _station_available(_tyre_queue, _tyre_servicing, kart):
		_start_pit_service(kart, PIT_SERVICE_TYRES)
		return true
	return false


## A single-server station is available to `kart` when no other kart is
## being serviced there and `kart` is at the front of its queue.
func _station_available(queue: Array[Kart], servicing: Kart, kart: Kart) -> bool:
	if servicing != null and servicing != kart:
		return false
	if queue.is_empty():
		return true
	return queue[0] == kart


## Occupies a station bay for a kart: removes it from that queue, sets the
## timer from ConfigData, and applies the top-up rule when service_mode is 1.
func _start_pit_service(kart: Kart, service_bit: int) -> void:
	if kart == null:
		return
	if service_bit == PIT_SERVICE_FUEL:
		_fuel_queue.erase(kart)
		_fuel_servicing = kart
		_fuel_service_timer = maxf(0.0, _cfg_fuel_service_time())
	else:
		_tyre_queue.erase(kart)
		_tyre_servicing = kart
		_tyre_service_timer = maxf(0.0, _cfg_tyre_service_time())
	_apply_topup_extra(kart, service_bit)


## Top-up mode (service_mode == 1): while one system is serviced, the
## other one is added to the stop too if it is at/below topup_floor.
func _apply_topup_extra(kart: Kart, service_bit: int) -> void:
	if kart == null or _cfg_service_mode() != 1:
		return
	var floor_value: float = _cfg_topup_floor()
	if service_bit == PIT_SERVICE_FUEL:
		if kart.tyre_condition <= floor_value and (kart.pit_services_needed & PIT_SERVICE_TYRES) == 0:
			kart.pit_services_needed = kart.pit_services_needed | PIT_SERVICE_TYRES
			if not _tyre_queue.has(kart) and _tyre_servicing != kart:
				_tyre_queue.append(kart)
	else:
		if kart.fuel <= floor_value and (kart.pit_services_needed & PIT_SERVICE_FUEL) == 0:
			kart.pit_services_needed = kart.pit_services_needed | PIT_SERVICE_FUEL
			if not _fuel_queue.has(kart) and _fuel_servicing != kart:
				_fuel_queue.append(kart)


## Drops karts that are no longer valid or no longer in a pit state from
## the station queues and bays (e.g. a track switch resetting them).
func _prune_pit_queues() -> void:
	for index in range(_fuel_queue.size() - 1, -1, -1):
		var fuel_kart: Kart = _fuel_queue[index]
		if not _is_waiting_for_station(fuel_kart):
			_fuel_queue.remove_at(index)
	for index in range(_tyre_queue.size() - 1, -1, -1):
		var tyre_kart: Kart = _tyre_queue[index]
		if not _is_waiting_for_station(tyre_kart):
			_tyre_queue.remove_at(index)
	if _fuel_servicing != null and (not is_instance_valid(_fuel_servicing) or _fuel_servicing.state != GameEnums.GuideState.PIT_STOP):
		_fuel_servicing = null
		_fuel_service_timer = 0.0
	if _tyre_servicing != null and (not is_instance_valid(_tyre_servicing) or _tyre_servicing.state != GameEnums.GuideState.PIT_STOP):
		_tyre_servicing = null
		_tyre_service_timer = 0.0


func _is_waiting_for_station(kart: Kart) -> bool:
	if kart == null or not is_instance_valid(kart) or not karts.has(kart):
		return false
	return kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP


# --- ConfigData readers with null-guarded defaults ---

func _fuel_tank_laps_for(kart: Kart) -> float:
	if config_data != null:
		return config_data.fuel_tank_laps_sport if _is_sport_class(kart) else config_data.fuel_tank_laps_rental
	return DEFAULT_FUEL_TANK_LAPS_SPORT if _is_sport_class(kart) else DEFAULT_FUEL_TANK_LAPS_RENTAL


func _tyre_life_laps_for(kart: Kart) -> float:
	if config_data != null:
		return config_data.tyre_life_laps_sport if _is_sport_class(kart) else config_data.tyre_life_laps_rental
	return DEFAULT_TYRE_LIFE_LAPS_SPORT if _is_sport_class(kart) else DEFAULT_TYRE_LIFE_LAPS_RENTAL


func _cfg_fuel_trigger_threshold() -> float:
	return config_data.fuel_trigger_threshold if config_data != null else DEFAULT_FUEL_TRIGGER_THRESHOLD


func _cfg_fuel_service_time() -> float:
	return config_data.fuel_service_time if config_data != null else DEFAULT_FUEL_SERVICE_TIME


func _cfg_pit_lane_speed_factor() -> float:
	return config_data.pit_lane_speed_factor if config_data != null else DEFAULT_PIT_LANE_SPEED_FACTOR


func _cfg_pass_kerb_allowance() -> float:
	return maxf(0.0, config_data.pass_kerb_allowance) if config_data != null else DEFAULT_PASS_KERB_ALLOWANCE


func _cfg_empty_fuel_crawl_factor() -> float:
	return config_data.empty_fuel_crawl_factor if config_data != null else DEFAULT_EMPTY_FUEL_CRAWL_FACTOR


func _cfg_tyre_wear_trigger() -> float:
	return config_data.tyre_wear_trigger if config_data != null else DEFAULT_TYRE_WEAR_TRIGGER


func _cfg_tyre_service_time() -> float:
	return config_data.tyre_service_time if config_data != null else DEFAULT_TYRE_SERVICE_TIME


func _cfg_pit_merge_cooldown() -> float:
	return config_data.pit_merge_cooldown if config_data != null else DEFAULT_PIT_MERGE_COOLDOWN


func _cfg_service_mode() -> int:
	return config_data.service_mode if config_data != null else DEFAULT_SERVICE_MODE


func _cfg_topup_floor() -> float:
	return config_data.topup_floor if config_data != null else DEFAULT_TOPUP_FLOOR


func _cfg_pit_entry_check_distance() -> float:
	return config_data.pit_entry_check_distance if config_data != null else DEFAULT_PIT_ENTRY_CHECK_DISTANCE
