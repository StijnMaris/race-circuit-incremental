class_name RaceSimulator
extends Node2D

## Fixed-step hybrid rubber-leash race simulation (Design Sections 4, 5, 7.1).
##
## Step 1 - Guide (Sections 4.1/4.2): each kart has a 1D guide point at
## (distance_along_track, lateral_offset) on the track spine. The guide advances along distance_along_track, slowed by the
## elastic leash whenever the visible body falls too far behind it.
## Step 2 - Body (Sections 5.1/5.2): the visible Node2D kart steers toward
## its guide point with real momentum, which produces natural slip angle.
## Step 3 - Bumps (Section 5.3): wheel-to-wheel pairs closer than 15 px
## are pushed apart, with an impulse and event on fresh contact only.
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
const LATERAL_SPEED: float = 140.0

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

# Pit-exit merge tolerance (Section 2.3): close enough to the racing line.
const PIT_MERGE_TOLERANCE: float = 4.0
# While a wheel-bump grip timer runs, lateral grip alignment is weakened.
const BUMP_GRIP_FACTOR: float = 0.4

# --- Wheel-to-wheel avoidance, hard bumps & runoff (Design 5.3/5.4) ---
# Soft avoidance: neighbors closer than AVOIDANCE_DISTANCE (26 px) bias
# steering away, scaled by the remaining gap and AVOIDANCE_STRENGTH.
const AVOIDANCE_DISTANCE: float = 26.0
const AVOIDANCE_STRENGTH: float = 1.2
# Hard bump: karts closer than BUMP_DISTANCE (15 px) are pushed apart so
# sprites never overlap; fresh contact adds a BUMP_FORCE (110 px/s)
# velocity impulse along the contact normal and starts BUMP_GRIP_DURATION.
const BUMP_DISTANCE: float = 15.0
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
# Distances are guide-distance_along_track gaps in px: 70 interaction (before the closing-speed
# margin in _update_overtaking), 55 FOLLOW -> PASS_SETUP, 100 PASS_SETUP
# abort, 110 FOLLOW abort / blocked-lane check, 12 alongside (PASS_COMMIT).
const INTERACTION_DISTANCE: float = 70.0
const SETUP_DISTANCE: float = 55.0
const SETUP_ABORT_DISTANCE: float = 100.0
const FOLLOW_ABORT_DISTANCE: float = 110.0
const BLOCKED_LANE_DISTANCE: float = 110.0
const COMMIT_DISTANCE: float = 12.0
const LEADER_SEARCH_DISTANCE: float = 120.0
# Lateral: paths overlap within 1.2 kart widths; a passing lane sits at
# 1.15 * max width from the leader centre and must keep 0.8 * max width of
# real separation after clamping to the slice usable bounds.
const LATERAL_OVERLAP_FACTOR: float = 1.2
const LANE_WIDTH_FACTOR: float = 1.15
const LANE_MIN_SEPARATION_FACTOR: float = 0.8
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
const UNREACHABLE_GAP: float = 1e9
# FOLLOW / PASS_SETUP desired-speed cap (Section 4.2): match the leader at
# a 10 px gap, then allow +0.35 px/s per extra px of gap (up to +45 px),
# fading out at the 70 px interaction distance. The minimum gap must stay
# below COMMIT_DISTANCE (12 px): closing speed is proportional to
# (gap - min_gap), so the gap decays exponentially toward min_gap and
# would never reach the commit threshold if min_gap were 25 px.
const FOLLOW_CAP_DISTANCE: float = 70.0
const FOLLOW_CAP_MIN_GAP: float = 10.0
const FOLLOW_CAP_MAX_EXTRA_GAP: float = 45.0
const FOLLOW_CAP_RATE: float = 0.35

@export var time_scale: float = 1.0
# Debug/testing toggle (F5 in Track.gd), default on: when off, no new
# mistakes roll, the overtaking brain does not run and bumps deal no
# impulses, grip loss or chain spins (positional separation only), so
# karts hold CRUISE on the racing line for follower-feel testing.
var events_enabled: bool = true
# Multiplier on body_radius widths, set by Track.gd per authored
# track so the simulated kart width matches the sprite size
# drawn on that track's artwork scale (1.0 = 1152x648 sizes).
var kart_width_scale: float = 1.0

var slices: Array[TrackSlice] = []
var lap_length: float = 0.0
var slice_spacing: float = 10.0
var pit_lane_offset: float = 54.0
var pit_merge_distance: float = 180.0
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


## Loads a circuit dictionary as returned by CircuitBuilder.build_from_curve.
## Expected keys: slices, lap_length, slice_spacing, pit_lane_offset, pit_merge_distance.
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
	pit_merge_distance = float(circuit.get("pit_merge_distance", 180.0))


## Registers a kart with the simulator, adding it as a child node if it has
## no parent yet. Safe to call for an already-registered kart (no duplicate).
## Remember the class-level transform assumption: this simulator must sit
## at the origin with identity transform for kart positions to be correct.
func add_kart(kart: Kart) -> void:
	if kart == null:
		return
	if not karts.has(kart):
		karts.append(kart)
	if kart.get_parent() == null:
		add_child(kart)


## Unregisters a kart so the steps skip it. Does not free the kart node.
func remove_kart(kart: Kart) -> void:
	if kart == null:
		return
	karts.erase(kart)


## Debug/testing toggle (F5 in Track.gd): when disabling, clean slate so
## no kart is stuck mid-event - mistake/spin/defense bookkeeping is
## cleared and every kart drops its pass and returns to CRUISE, except
## PIT_EXIT karts, which are left to merge normally. While off there are
## no mistake rolls, no overtaking brain and no bump impulses, grip loss
## or chain spins (positional separation only). When enabling, just
## set the flag (the brain and mistake rolls resume on the next tick).
func set_events_enabled(enabled: bool) -> void:
	events_enabled = enabled
	if enabled:
		return
	_mistake_types.clear()
	_mistake_durations.clear()
	_defense_offsets.clear()
	_spin_incident_counts.clear()
	_next_spin_incident_id = 1
	for kart in karts:
		if kart == null:
			continue
		kart.pass_target = null
		kart.chosen_pass_side = 0.0
		kart.spin_incident_id = -1
		if kart.state != GameEnums.GuideState.PIT_EXIT:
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

		# Corner-entry risk roll (Section 6.1): the zone is tracked every
		# tick so ENTRY is a fresh-entry edge, but the roll itself only
		# happens in the listed race states, so a pit-exit merge landing
		# mid-corner cannot phantom-roll. Placed before target assignment
		# and advancing, so _desired_speed below sees a new mistake this
		# same tick.
		var risk_slice: TrackSlice = get_slice_at_distance(kart.distance_along_track)
		if risk_slice != null:
			var zone: int = risk_slice.corner_zone
			var prev_zone: int = int(_last_corner_zones.get(kart, GameEnums.CornerZone.STRAIGHT))
			_last_corner_zones[kart] = zone
			if events_enabled and (kart.state == GameEnums.GuideState.CRUISE or kart.state == GameEnums.GuideState.FOLLOW or kart.state == GameEnums.GuideState.PASS_SETUP or kart.state == GameEnums.GuideState.PASS_COMMIT or kart.state == GameEnums.GuideState.REJOIN_LINE) and zone == GameEnums.CornerZone.ENTRY and prev_zone != GameEnums.CornerZone.ENTRY and kart.mistake_cooldown <= 0.0 and not _mistake_types.has(kart):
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
		# the speed ratio drops under BOOST_RISK_SPEED_RATIO.
		if events_enabled and risk_slice != null and kart.boost_multiplier > BOOST_RISK_MIN_BOOST and kart.mistake_cooldown <= 0.0 and not _mistake_types.has(kart) and (kart.state == GameEnums.GuideState.CRUISE or kart.state == GameEnums.GuideState.FOLLOW or kart.state == GameEnums.GuideState.PASS_SETUP or kart.state == GameEnums.GuideState.PASS_COMMIT or kart.state == GameEnums.GuideState.REJOIN_LINE):
			var boost_chance_per_sec: float = _boost_risk_chance_per_sec(kart, risk_slice)
			if boost_chance_per_sec > 0.0 and randf() < boost_chance_per_sec * delta_time:
				_trigger_mistake(kart, _roll_boost_mistake_type(kart, risk_slice), risk_slice.corner_zone, false, -1)

		# Guide position BEFORE advancing (the body steers to this point).
		var guide_pos: Vector2 = get_guide_world_pos(kart)

		# Elastic leash (Section 4.1): full speed within 70 px of the guide,
		# easing to a full pause at 95 px, so the 2D body can always catch up.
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
		# racing line here, then turns CRUISE in the brain when close.
		# The racing-line target comes from the lateral lookahead slice
		# (0.18 factor, see LATERAL_LOOKAHEAD_* above), a shorter sample
		# ahead than the braking/desired-speed lookahead in
		# _lookahead_slice, which is unchanged.
		if kart.state == GameEnums.GuideState.PIT_EXIT:
			if kart.distance_along_track < pit_merge_distance:
				# Still in the pit lane, running parallel to the track.
				kart.target_v = pit_lane_offset
			else:
				if lateral_slice != null:
					kart.target_v = lateral_slice.racing_line_v
				if absf(kart.lateral_offset - kart.target_v) < PIT_MERGE_TOLERANCE:
					kart.state = GameEnums.GuideState.CRUISE
					GameEvents.VehicleMergedFromPit.emit(kart)
		elif kart.state == GameEnums.GuideState.CRUISE or kart.state == GameEnums.GuideState.REJOIN_LINE:
			if lateral_slice != null:
				kart.target_v = lateral_slice.racing_line_v
				if _defense_offsets.has(kart):
					# Leader defense (Section 4.3): the brain stored an
					# offset because this assignment would overwrite a
					# direct target_v change. Apply it to the fresh racing
					# -line target, clamped to usable bounds. Recomputed
					# from the racing line every tick, so it cannot pile up.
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
		if _active_mistake_type(kart) == int(GameEnums.MistakeType.RUNNING_WIDE):
			var wide_slice: TrackSlice = get_slice_at_distance(kart.distance_along_track)
			if wide_slice != null:
				var out_sign: float = -signf(wide_slice.curvature) if absf(wide_slice.curvature) > 0.0005 else (1.0 if kart.lateral_offset >= 0.0 else -1.0)
				var outside_width: float = wide_slice.width_left if out_sign < 0.0 else wide_slice.width_right
				kart.target_v = out_sign * (outside_width + 18.0)

		# Advance along the lap, wrapping and counting laps at the seam.
		# A kart spawning at distance_along_track = 0 in PIT_EXIT therefore only counts a lap
		# after travelling one full circuit from the start line.
		kart.distance_along_track += kart.guide_speed * delta_time
		if kart.distance_along_track >= lap_length:
			kart.distance_along_track = fposmod(kart.distance_along_track, lap_length)
			kart.laps_completed += 1
			GameEvents.LapCompleted.emit(kart)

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
	if not events_enabled:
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
		if kart.state == GameEnums.GuideState.PIT_EXIT or kart.state == GameEnums.GuideState.SPIN_RECOVERY or kart.state == GameEnums.GuideState.MISTAKE:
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
			# REJOIN_LINE finishes here: close enough to the racing line
			# becomes CRUISE, then this same tick may still detect a leader
			# below (REJOIN is otherwise treated exactly like CRUISE).
			if kart.state == GameEnums.GuideState.REJOIN_LINE:
				# Compare against the racing line at the lateral
				# target slice (see the lateral-target block in
				# _step_guide), the same slice the guide is steering toward.
				var line_slice: TrackSlice = _lateral_target_slice(kart)
				if line_slice != null and absf(kart.lateral_offset - line_slice.racing_line_v) < REJOIN_TOLERANCE:
					kart.state = GameEnums.GuideState.CRUISE
			if nearest_leader != null:
				var nearest_gap: float = _distance_gap_ahead(kart, nearest_leader)
				# Interaction distance grows with closing speed between classes.
				var interaction: float = INTERACTION_DISTANCE + clampf(kart.guide_speed - nearest_leader.guide_speed, 0.0, CLOSING_SPEED_MARGIN_CAP) * CLOSING_SPEED_MARGIN_FACTOR
				var overlaps: bool = absf(kart.lateral_offset - nearest_leader.lateral_offset) < _pair_width(kart, nearest_leader) * LATERAL_OVERLAP_FACTOR
				if nearest_gap < interaction and overlaps and kart.guide_speed > nearest_leader.guide_speed + MIN_CLOSING_SPEED:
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
				var gap: float = _distance_gap_ahead(kart, tracked_leader)
				if gap > SETUP_ABORT_DISTANCE:
					# Leader pulled away (or lapped traffic changed): abort
					# back to FOLLOW; the side is cleared and re-scored on
					# the next PASS_SETUP entry.
					kart.state = GameEnums.GuideState.FOLLOW
					kart.chosen_pass_side = 0.0
				else:
					var lane_slice: TrackSlice = get_slice_at_distance(tracked_leader.distance_along_track)
					if lane_slice == null:
						kart.state = GameEnums.GuideState.FOLLOW
						kart.chosen_pass_side = 0.0
					else:
						var pair_width: float = _pair_width(kart, tracked_leader)
						var lane_offset: float = pair_width * LANE_WIDTH_FACTOR
						# Spun wreck (Section 6.2): measure the lane from
						# its actual body offset, not its paused guide lateral_offset.
						var lane_base_setup: float = tracked_leader.body_lateral_offset if _is_spinning(tracked_leader) else tracked_leader.lateral_offset
						var lane_v: float = clampf(lane_base_setup + kart.chosen_pass_side * lane_offset, lane_slice.usable_min_v, lane_slice.usable_max_v)
						var lane_fits: bool = absf(lane_v - lane_base_setup) >= pair_width * LANE_MIN_SEPARATION_FACTOR
						if not lane_fits:
							# Chosen side clamped onto the leader (no room):
							# flip to the other side once if that lane fits,
							# otherwise abort to FOLLOW and re-score later.
							var flipped_side: float = -kart.chosen_pass_side
							var flipped_v: float = clampf(lane_base_setup + flipped_side * lane_offset, lane_slice.usable_min_v, lane_slice.usable_max_v)
							if flipped_side != 0.0 and absf(flipped_v - lane_base_setup) >= pair_width * LANE_MIN_SEPARATION_FACTOR:
								kart.chosen_pass_side = flipped_side
								lane_v = flipped_v
								lane_fits = true
						if lane_fits:
							kart.target_v = lane_v
							# Alongside now: commit and lock the side for the
							# rest of the pass. A gap past half the lap means
							# fposmod() wrapped, i.e. kart.distance_along_track has passed
							# leader.distance_along_track, which also counts as overlapping.
							if gap < COMMIT_DISTANCE or gap > lap_length * 0.5:
								kart.state = GameEnums.GuideState.PASS_COMMIT
						else:
							kart.state = GameEnums.GuideState.FOLLOW
							kart.chosen_pass_side = 0.0

		elif kart.state == GameEnums.GuideState.PASS_COMMIT:
			if tracked_leader == null:
				kart.pass_target = null
				kart.chosen_pass_side = 0.0
				kart.state = GameEnums.GuideState.REJOIN_LINE
			else:
				# Side locked: recompute the same lane every tick through
				# the corner, never re-choose or flip mid-pass.
				# Spun wreck (Section 6.2): lane and separation are
				# measured from its body offset while it spins.
				var lane_base_commit: float = tracked_leader.body_lateral_offset if _is_spinning(tracked_leader) else tracked_leader.lateral_offset
				var lane_slice: TrackSlice = get_slice_at_distance(tracked_leader.distance_along_track)
				if lane_slice != null:
					var lane_offset: float = _pair_width(kart, tracked_leader) * LANE_WIDTH_FACTOR
					kart.target_v = clampf(lane_base_commit + kart.chosen_pass_side * lane_offset, lane_slice.usable_min_v, lane_slice.usable_max_v)
				var ahead_gap: float = _distance_gap_ahead(tracked_leader, kart)
				var complete_gap: float = PASS_COMPLETE_LENGTHS * KART_LENGTH_WIDTH_FACTOR * _kart_width(kart)
				var lateral_separation: bool = absf(kart.lateral_offset - lane_base_commit) >= _pair_width(kart, tracked_leader) * LANE_MIN_SEPARATION_FACTOR
				# ahead_gap < half lap guard: fposmod() wraps to a huge
				# value while kart is still *behind* the leader, so a bare
				# "> complete_gap" test would fire a whole lap early. Only
				# a small positive ahead_gap means kart really is ahead.
				if ahead_gap > complete_gap and ahead_gap < lap_length * 0.5 and lateral_separation:
					GameEvents.OvertakeCompleted.emit(kart, tracked_leader)
					kart.pass_target = null
					kart.chosen_pass_side = 0.0
					kart.state = GameEnums.GuideState.REJOIN_LINE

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


## Drops a pass and heads back toward the racing line: REJOIN_LINE when
## still far from the line, CRUISE when already close to it. Clears the
## pass target and chosen side (callers that emit events do so before this).
func _reset_pass_to_line(kart: Kart) -> void:
	if kart == null:
		return
	kart.pass_target = null
	kart.chosen_pass_side = 0.0
	# Racing line at the lateral target slice, the same slice the
	# guide steers toward in _step_guide.
	var line_slice: TrackSlice = _lateral_target_slice(kart)
	if line_slice != null and absf(kart.lateral_offset - line_slice.racing_line_v) >= REJOIN_TOLERANCE:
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


## Scores the two lanes beside the leader (side +1 / -1 from leader.lateral_offset):
## +2 for a lane inside the usable bounds 60 px ahead (-3 per 10 px of
## overshoot otherwise); inside of an upcoming corner (curvature at
## +150 px) earns (1.5 + corner_severity * 40) * (0.5 + aggression);
## -4 for a third nearby kart already blocking that lane within 110 px.
## Higher score wins; ties go to the lane with more open room (distance
## to the nearest usable bound), then to +1.
func _choose_pass_side(kart: Kart, leader: Kart) -> float:
	if kart == null or leader == null:
		return 1.0
	var lane_offset: float = _pair_width(kart, leader) * LANE_WIDTH_FACTOR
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
		var candidate_v: float = leader.lateral_offset + float(side) * lane_offset
		var score: float = 0.0
		var room: float = 0.0
		if slice_ahead != null:
			# Negative when outside a bound (room = -overshoot on that side).
			room = minf(candidate_v - slice_ahead.usable_min_v, slice_ahead.usable_max_v - candidate_v)
			if candidate_v >= slice_ahead.usable_min_v and candidate_v <= slice_ahead.usable_max_v:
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


## Body width from the vehicle class (2 * body_radius), floored so a
## zero-radius test class still takes up sensible road space.
func _kart_width(kart: Kart) -> float:
	if kart == null or kart.vehicle_class == null:
		return FALLBACK_KART_WIDTH * kart_width_scale
	return maxf(2.0 * kart.vehicle_class.body_radius * kart_width_scale, MIN_KART_WIDTH)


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
			var steer_target: Vector2 = guide_pos
			for other in get_nearby_karts(kart, 5):
				if other == null or other == kart or other.elevation_layer != kart.elevation_layer:
					continue
				var neighbor_dist: float = kart.position.distance_to(other.position)
				if neighbor_dist >= AVOIDANCE_DISTANCE:
					continue
				var away: Vector2 = Vector2.from_angle(kart.heading + PI / 2.0) if neighbor_dist <= 0.01 else (kart.position - other.position) / neighbor_dist
				steer_target += away * (AVOIDANCE_DISTANCE - neighbor_dist) * AVOIDANCE_STRENGTH
			if guide_pos.distance_squared_to(kart.position) > 1.0:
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
		# Guide's current slice, then classify the surface from body_lateral_offset.
		# current_slice_index stays the Guide's index (set in _step_guide)
		# and anchors this search each tick; it is not overwritten here.
		var local_slice: TrackSlice = _nearest_local_slice(kart)
		if local_slice != null:
			var relative_position: Vector2 = kart.position - local_slice.center_pos
			kart.body_lateral_offset = relative_position.dot(local_slice.normal)
			kart.body_distance_along_track = fposmod(local_slice.distance_along_track + relative_position.dot(local_slice.forward), lap_length) if lap_length > 0.0 else local_slice.distance_along_track + relative_position.dot(local_slice.forward)
			var previous_surface: GameEnums.SurfaceType = kart.surface
			var new_surface: GameEnums.SurfaceType = GameEnums.SurfaceType.RUNOFF
			var on_pit_lane: bool = kart.state == GameEnums.GuideState.PIT_EXIT
			if on_pit_lane and kart.body_lateral_offset > local_slice.width_right - EDGE_MARGIN:
				# Pit lane is paved: only the right/outside edge is
				# exempted while merging out of PIT_EXIT.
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
# Positional separation always applies when closer than BUMP_DISTANCE,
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
			var distance_between: float = kart_a.position.distance_to(kart_b.position)
			if distance_between >= BUMP_DISTANCE:
				continue
			var normal: Vector2 = Vector2.from_angle(kart_a.heading + PI / 2.0) if distance_between <= 0.01 else (kart_a.position - kart_b.position) / distance_between
			var overlap: float = BUMP_DISTANCE - distance_between
			kart_a.position += normal * overlap * 0.5
			kart_b.position -= normal * overlap * 0.5
			if events_enabled and kart_a.bump_grip_timer <= 0.0 and kart_b.bump_grip_timer <= 0.0:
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
## of the Guide's current slice index (Section 5.4). Never searches
## globally, so a nearby parallel track section cannot confuse it.
func _nearest_local_slice(kart: Kart) -> TrackSlice:
	if kart == null or slices.is_empty():
		return null
	var center_idx: int = kart.current_slice_index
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
	# Following cap (Session 4.1): in FOLLOW / PASS_SETUP, never ram the
	# leader - match its guide speed at the minimum gap and only gain
	# slowly with extra gap. PASS_COMMIT has no cap: the karts are side
	# by side, so the passer must be free to pull ahead and finish.
	if (kart.state == GameEnums.GuideState.FOLLOW or kart.state == GameEnums.GuideState.PASS_SETUP) and kart.pass_target != null and is_instance_valid(kart.pass_target):
		var gap: float = _distance_gap_ahead(kart, kart.pass_target)
		if gap < FOLLOW_CAP_DISTANCE:
			var cap: float = kart.pass_target.guide_speed + clampf(gap - FOLLOW_CAP_MIN_GAP, 0.0, FOLLOW_CAP_MAX_EXTRA_GAP) * FOLLOW_CAP_RATE
			desired = minf(desired, cap)
	# Runoff cap (Section 5.4): off-track karts are slowed by the runoff
	# speed factor, on top of any following cap above.
	if kart.surface == GameEnums.SurfaceType.RUNOFF:
		desired *= RUNOFF_SPEED_FACTOR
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
