class_name RaceSimulator
extends Node2D

## Fixed-step race simulation. This node must sit at its parent's origin with an identity
## transform: slice positions are in the parent's space and karts are its children, so
## kart.position only matches them when this node's own transform is identity.

const FIXED_DT: float = 1.0 / 60.0
const RACING_STATES: int = (1 << GameEnums.GuideState.CRUISE) | (1 << GameEnums.GuideState.FOLLOW) | (1 << GameEnums.GuideState.PASS_SETUP) | (1 << GameEnums.GuideState.PASS_COMMIT) | (1 << GameEnums.GuideState.REJOIN_LINE)
const SPORT_CLASS_IDS: Dictionary = {&"SportKart": true, &"SuperKart": true, &"MX5": true, &"S2000": true, &"GT4": true, &"GT3": true, &"Formula4": true, &"Formula2": true, &"MP4_4": true, &"Formula1": true, &"LMP2": true, &"Hypercar": true}
const MAX_STEPS_PER_FRAME: int = 12
const ALONGSIDE_THREAD_ORDER: int = -1
const CACHED_NEARBY_WINDOW: int = 5
const REFERENCE_GRIP_STAT: float = 8.0
const LATERAL_SPEED: float = 200.0
const PASS_SETUP_LATERAL_SPEED: float = 80.0
const PASS_SETUP_LATERAL_FAR_GAP: float = 122.0

const GUIDE_LEAD_DISTANCE: float = 93.0
const GUIDE_LEAD_GAIN: float = 2.0
const GUIDE_CATCH_UP_SPEED: float = 60.0

const LOOKAHEAD_TIME_FACTOR: float = 0.35
const LOOKAHEAD_MIN_DISTANCE: float = 59.0
const LOOKAHEAD_MAX_DISTANCE: float = 144.0
const LATERAL_LOOKAHEAD_TIME_FACTOR: float = 0.18
const LATERAL_LOOKAHEAD_MIN_DISTANCE: float = 30.0
const LATERAL_LOOKAHEAD_MAX_DISTANCE: float = 74.0

const PURSUIT_TIME_FACTOR: float = 0.25
const PURSUIT_MIN_DISTANCE: float = 24.0
const PURSUIT_MAX_DISTANCE: float = 68.0
const PURSUIT_MIN_SPEED: float = 40.0
const PURSUIT_MAX_BEARING_ERROR: float = 1.2
const PURSUIT_WRONG_WAY_ANGLE: float = 1.75

const RACING_LINE_STRIDES: Array[int] = [8, 4, 2, 1]
const RACING_LINE_SWEEPS_PER_STRIDE: int = 60
const RACING_LINE_SPEED_WEIGHT: float = 0.0
const RACING_LINE_OPTIMISE_TIME: bool = false
const RACING_LINE_CORNER_PINS: bool = true

const PIT_MERGE_TOLERANCE: float = 4.0
const PIT_QUEUE_SPACING: float = 57.0
const GENERIC_PIT_BOX_FRACTION: float = 0.6
const STINT_CORNER_SPEED_FRACTION: float = 1.0
const PIT_PARK_TOLERANCE: float = 6.0
const PIT_PARK_MAX_SPEED: float = 5.0
const PIT_MERGE_SLOPE: float = 0.25
const PIT_MERGE_MAX_RAMP_FRACTION: float = 0.5
const PIT_BOX_SLIDE_DISTANCE: float = 50.0
const BUMP_GRIP_FACTOR: float = 0.4

const AVOIDANCE_DISTANCE: float = 26.0
const AVOIDANCE_STRENGTH: float = 1.2
const SIDE_ROOM_REACH: float = 10.0
const SIDE_ROOM_MARGIN: float = 6.0
const BUMP_FORCE: float = 110.0
const BUMP_GRIP_DURATION: float = 0.25
const CORRIDOR_SEARCH_RADIUS: int = 5
const EDGE_MARGIN: float = 4.0
const RUNOFF_GRIP_FACTOR: float = 0.55
const RUNOFF_SPEED_FACTOR: float = 0.65
const BOOST_RISK_SPEED_RATIO: float = 1.15
const BOOST_RISK_SPEED_SHARE: float = 0.5
const BOOST_RISK_RATE: float = 2.5
const BOOST_RISK_MIN_BOOST: float = 1.1
const GRIP_ALIGNMENT_MULTIPLIER: float = 1.6

const MISTAKE_COOLDOWN_TIME: float = 4.0
const DEEP_ENTRY_DELAY: float = 0.3
const DEEP_ENTRY_DURATION: float = 0.9
const LOCKED_BRAKES_DURATION: float = 0.35
const OVERSTEER_DURATION: float = 1.1
const RUNNING_WIDE_DURATION: float = 1.0
const SPIN_DURATION: float = 1.2
const SPIN_ROTATION_SPEED: float = 6.0
const SPIN_DRAG: float = 220.0
const CHAIN_SPIN_CHANCE: float = 0.25
const MAX_SPIN_INCIDENT_SIZE: int = 3
const SPIN_AVOID_DISTANCE: float = 150.0

const INTERACTION_DISTANCE: float = 118.0
const SETUP_DISTANCE: float = 80.0
const SETUP_TTC_SECONDS: float = 2.0
const MAX_SETUP_DISTANCE: float = 370.0
const SETUP_ABORT_DISTANCE: float = 359.0
const SETUP_ABORT_MARGIN: float = 40.0
const CORNER_WAIT_MAX_ADVANTAGE: float = 0.15
const CORNER_TUCK_MIN_GAP: float = 12.0
const CORNER_TUCK_TIME_FACTOR: float = 1.5
const FOLLOW_ABORT_DISTANCE: float = 390.0
const BLOCKED_LANE_DISTANCE: float = 185.0
const CHAIN_PASS_DISTANCE: float = 200.0
const CHAIN_PASS_CLOSING_SECONDS: float = 0.5
const COMMIT_DISTANCE: float = 41.0
const PIT_PASS_LOCKOUT_DISTANCE: float = 675.0
const LEADER_SEARCH_DISTANCE: float = 370.0
const LATERAL_OVERLAP_FACTOR: float = 1.5
const LANE_WIDTH_FACTOR: float = 1.0
const PASS_CLEARANCE_MARGIN: float = 1.0
const PASS_LANE_SLACK: float = 1.0
const PASS_LANE_AIM_MARGIN: float = 6.0
const PASS_SIDE_SWITCH_HYSTERESIS: float = 2.0
const PASS_COMPLETE_LENGTHS: float = 2.5
const KART_LENGTH_WIDTH_FACTOR: float = 2.0
const MIN_CLOSING_SPEED: float = 5.0
const CLOSING_SPEED_MARGIN_CAP: float = 100.0
const CLOSING_SPEED_MARGIN_FACTOR: float = 0.6
const REJOIN_TOLERANCE: float = 4.0
const CORNER_CURVATURE_EPSILON: float = 0.001
const LANE_SCORE_SLICE_OFFSET_DISTANCE: float = 100.0
const CORNER_SCORE_SLICE_OFFSET_DISTANCE: float = 250.0
const MIN_KART_WIDTH: float = 8.0
const FALLBACK_KART_WIDTH: float = 16.0
const FALLBACK_KART_LENGTH: float = 22.0
const UNREACHABLE_GAP: float = 1e9
const FOLLOW_CAP_DISTANCE: float = 139.0
const FOLLOW_CAP_MIN_GAP: float = 34.0
const FOLLOW_CAP_MAX_EXTRA_GAP: float = 76.0
const FOLLOW_CAP_RATE: float = 0.6
const FOLLOW_CAP_LANE_RATE: float = 1.07
const FOLLOW_CAP_RELEASE_HYSTERESIS: float = 0.0
const PASS_COMMIT_TIMEOUT: float = 6.0

const DEFAULT_LIGHT_FUEL_SPEED_BONUS: float = 0.03
const DEFAULT_WORN_TYRE_SPEED_PENALTY: float = 0.12
const DEFAULT_BLOWN_TYRE_CRAWL_FACTOR: float = 0.35
const PIT_LANE_REACH_TOLERANCE: float = 4.0
const PIT_SERVICE_FUEL: int = 1
const PIT_SERVICE_TYRES: int = 2
const DEFAULT_FUEL_TANK_LAPS_RENTAL: float = 18.0
const DEFAULT_FUEL_TANK_LAPS_SPORT: float = 11.0
const DEFAULT_FUEL_TRIGGER_THRESHOLD: float = 20.0
const DEFAULT_FUEL_SERVICE_TIME: float = 5.0
const DEFAULT_PIT_TAP_ENABLED: bool = true
const DEFAULT_PIT_TAP_RING_TIME: float = 1.75
const DEFAULT_PIT_TAP_WINDOW: float = 0.15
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
var config_data: ConfigData
var events_enabled: bool = true
var mistakes_enabled: bool = true
var overtaking_enabled: bool = true
var kart_width_scale: float = 1.0:
	set(value):
		kart_width_scale = value
		for kart in karts:
			_geometry._kart_half_extents(kart)

var slices: Array[TrackSlice] = []
var lap_length: float = 0.0
var authored_lap_length: float = 0.0
var lap_pay_multiplier: float = 1.0
var slice_spacing: float = 10.0
var pit_lane_offset: float = 54.0
var pit_merge_distance: float = 180.0
var pit_entry_distance: float = 0.0
var pit_box_distance: float = 0.0
var pit_box_offset: float = 54.0
var pit_entry_ramp_length: float = 0.0
var pit_exit_ramp_length: float = 0.0
var karts: Array[Kart] = []

var _accumulator: float = 0.0
var _sorted_karts: Array[Kart] = []
var _sorted_source: Array[Kart] = []
var _nearby_cache: Dictionary = {}
var _defense_offsets: Dictionary = {}
var _mistake_types: Dictionary = {}
var _mistake_durations: Dictionary = {}
var _last_corner_zones: Dictionary = {}
var _spin_incident_counts: Dictionary = {}
var _next_spin_incident_id: int = 1
var _pass_commit_elapsed: Dictionary = {}
var _cap_released: Dictionary = {}
var pit_boxes_per_service: int = 3
var _pit_jobs: Dictionary = {}
var _pit_order: Array[Kart] = []
var _pit_slot_of: Dictionary = {}
var _pit_bay_count: Dictionary = {PIT_SERVICE_FUEL: 1, PIT_SERVICE_TYRES: 1}
var _multi_bay_count: int = 0
var _pit_service_time_mult: Dictionary = {PIT_SERVICE_FUEL: 1.0, PIT_SERVICE_TYRES: 1.0}
var _pit_tap_kart: Kart = null
var _pit_tap_elapsed: float = 0.0
var _pit_tap_open: bool = false
var reference_line: PackedFloat32Array = PackedFloat32Array()
var _geometry := SimGeometry.new(self)
var _pit := SimPitstop.new(self)
var _mistakes := SimMistakes.new(self)
var training := DriverTraining.new()
var random := SimRandom.new()
var _waiting_events: Array[Array] = []
var _overtaking := SimOvertaking.new(self)
var _defense := SimDefense.new(self)
var _lane_plan := SimLanePlan.new(self)
var _guide := SimGuide.new(self)
var _body := SimBody.new(self)


## Loads a circuit dictionary as returned by CircuitBuilder.build_from_curve.
## All distances are world px, except authored_lap_length: the curve length
## before the track scale, which lap pay is balanced on.
## Expected keys: slices, lap_length, authored_lap_length, slice_spacing, pit_lane_offset,
## pit_merge_distance (exit distance after the start line),
## pit_entry_distance (before the start line, default 0) and
## pit_box_distance (along the lane from the lane start, default 0) and
## reference_line (optional PackedFloat32Array of racing-line fractions
## -1..1, evenly spaced over the lap from the start line; only diagnostics
## read it, as a real-world comparison - the line solver ignores it).
## Missing keys fall back to the variable defaults above.
func set_circuit(circuit: Dictionary) -> void:
	slices.clear()
	var raw_slices: Array = circuit.get("slices", [])
	for entry in raw_slices:
		if entry is TrackSlice:
			slices.append(entry as TrackSlice)
	lap_length = float(circuit.get("lap_length", 0.0))
	authored_lap_length = float(circuit.get("authored_lap_length", lap_length))
	slice_spacing = float(circuit.get("slice_spacing", 10.0))
	pit_lane_offset = float(circuit.get("pit_lane_offset", 54.0))
	pit_merge_distance = maxf(0.0, float(circuit.get("pit_merge_distance", 180.0)))
	pit_entry_distance = maxf(0.0, float(circuit.get("pit_entry_distance", 0.0)))
	pit_box_distance = maxf(0.0, float(circuit.get("pit_box_distance", 0.0)))
	pit_box_offset = float(circuit.get("pit_box_offset", pit_lane_offset))
	pit_entry_ramp_length = float(circuit.get("pit_entry_ramp_length", 0.0))
	pit_exit_ramp_length = float(circuit.get("pit_exit_ramp_length", 0.0))
	_normalize_pit_geometry()
	_overtaking.clear_pass_tracking()
	_defense.clear()
	reference_line = circuit.get("reference_line", PackedFloat32Array())
	_build_racing_line()
	_lane_plan.cache_track()
	_overtaking.cache_corners()
	_defense.cache_track()
	_geometry.cache_track()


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
	if lap_length > 0.0 and pit_entry_distance + pit_merge_distance > lap_length * 0.5:
		pit_entry_distance = minf(pit_entry_distance, lap_length * 0.5)
		pit_merge_distance = minf(pit_merge_distance, lap_length * 0.5 - pit_entry_distance)
	if pit_box_distance <= 0.0:
		pit_box_distance = pit_lane_length() * GENERIC_PIT_BOX_FRACTION
	pit_box_distance = clampf(pit_box_distance, 0.0, pit_lane_length())


func pit_lane_start() -> float:
	return _pit.pit_lane_start()


func pit_lane_length() -> float:
	return _pit.pit_lane_length()


func pit_box_distance_along_track() -> float:
	return _pit.pit_box_distance_along_track()


func lane_d(distance: float) -> float:
	return _pit.lane_d(distance)






func pit_lane_lateral(lane: float, stop_lane: float) -> float:
	return _pit.pit_lane_lateral(lane, stop_lane)


func _nearest_lap_delta(from_distance: float, to_distance: float) -> float:
	if lap_length <= 0.0:
		return to_distance - from_distance
	return fposmod(to_distance - from_distance + lap_length * 0.5, lap_length) - lap_length * 0.5


func add_kart(kart: Kart) -> void:
	if kart == null:
		return
	if not karts.has(kart):
		karts.append(kart)
		_nearby_cache.clear()
	if kart.get_parent() == null:
		add_child(kart)
	_guide.refresh_step_cache(kart)


func remove_kart(kart: Kart) -> void:
	if kart == null:
		return
	karts.erase(kart)
	_nearby_cache.clear()
	_overtaking.forget_kart(kart)
	_pit_order.erase(kart)
	_pit_jobs.erase(kart)
	_pit_slot_of.erase(kart)
	_mistake_types.erase(kart)
	_mistake_durations.erase(kart)
	_last_corner_zones.erase(kart)
	_pass_commit_elapsed.erase(kart)
	_cap_released.erase(kart)
	_defense.forget_kart(kart)
	for other in karts:
		if other == null or other.pass_target != kart:
			continue
		if other.state == GameEnums.GuideState.FOLLOW or other.state == GameEnums.GuideState.PASS_SETUP or other.state == GameEnums.GuideState.PASS_COMMIT:
			_overtaking._reset_pass_to_line(other)
		else:
			other.pass_target = null
			other.chosen_pass_side = 0.0


func set_events_enabled(enabled: bool) -> void:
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
	_defense.clear()
	_pass_commit_elapsed.clear()
	_overtaking.clear_pass_tracking()
	for kart in karts:
		if kart == null:
			continue
		kart.pass_target = null
		kart.chosen_pass_side = 0.0
		if kart.state == GameEnums.GuideState.FOLLOW or kart.state == GameEnums.GuideState.PASS_SETUP or kart.state == GameEnums.GuideState.PASS_COMMIT or kart.state == GameEnums.GuideState.REJOIN_LINE:
			kart.state = GameEnums.GuideState.CRUISE


func get_slice_at_distance(distance_along_track: float) -> TrackSlice:
	if slices.is_empty() or lap_length <= 0.0 or slice_spacing <= 0.0:
		return null
	return slices[int(fposmod(distance_along_track, lap_length) / slice_spacing) % slices.size()]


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


## The returned array is shared until the next step: callers must not change it.
func get_nearby_karts(kart: Kart, window: int = 4) -> Array[Kart]:
	if window == CACHED_NEARBY_WINDOW:
		var cached: Variant = _nearby_cache.get(kart)
		if cached != null:
			return cached
	var neighbors: Array[Kart] = []
	if kart == null or window <= 0:
		return neighbors
	var is_sorted: bool = not _sorted_karts.is_empty() and _sorted_karts.size() == karts.size()
	var ordered: Array[Kart] = _sorted_karts if is_sorted else _build_sorted_karts()
	var index: int = ordered.find(kart)
	if index < 0:
		return neighbors
	var count: int = ordered.size()
	for step in range(1, window + 1):
		_append_neighbor(neighbors, ordered[(index + step) % count], kart)
	_append_neighbor(neighbors, ordered[(index - 1 + count) % count], kart)
	if is_sorted and window == CACHED_NEARBY_WINDOW:
		_nearby_cache[kart] = neighbors
	return neighbors


func _build_sorted_karts() -> Array[Kart]:
	var sorted_karts: Array[Kart] = []
	for kart in karts:
		if kart != null:
			sorted_karts.append(kart)
	sorted_karts.sort_custom(func(kart_a: Kart, kart_b: Kart) -> bool: return kart_a.distance_along_track < kart_b.distance_along_track)
	return sorted_karts


func _refresh_sorted_karts() -> void:
	if _is_order_current():
		return
	_sorted_karts = _build_sorted_karts()
	_sorted_source = karts.duplicate()
	_nearby_cache.clear()


func _is_order_current() -> bool:
	if _sorted_source != karts:
		return false
	var previous: float = -INF
	for kart in _sorted_karts:
		var distance: float = kart.distance_along_track
		if distance <= previous:
			return false
		previous = distance
	return true


func _append_neighbor(neighbors: Array[Kart], other: Kart, kart: Kart) -> void:
	if other == null or other == kart:
		return
	if other.elevation_layer != kart.elevation_layer:
		return
	if neighbors.has(other):
		return
	neighbors.append(other)


## Steps this simulator and its karts on a worker thread, before the main thread runs its own _process functions.
## The owner must call send_waiting_events() every frame.
## Two threads that run the same line of script for the very first time can crash Godot, so give each simulator its own
## `turn` (they then step one after another) until that code has run, and only then call run_alongside_others().
func run_on_own_thread(turn: int) -> void:
	random.use_own_generator()
	process_thread_group = Node.PROCESS_THREAD_GROUP_SUB_THREAD
	process_thread_group_order = ALONGSIDE_THREAD_ORDER - turn


func run_alongside_others() -> void:
	process_thread_group_order = ALONGSIDE_THREAD_ORDER


## Listeners change the money, sounds and UI, so on a worker thread the event waits for the main thread.
func announce(event: Signal, arguments: Array) -> void:
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		event.emit.callv(arguments)
	else:
		_waiting_events.append([event, arguments])


func send_waiting_events() -> void:
	if _waiting_events.is_empty():
		return
	var events: Array[Array] = _waiting_events
	_waiting_events = []
	for event in events:
		(event[0] as Signal).emit.callv(event[1])


func _process(delta: float) -> void:
	_accumulator += delta * time_scale
	var steps: int = 0
	while _accumulator >= FIXED_DT and steps < MAX_STEPS_PER_FRAME:
		_step_guide(FIXED_DT)
		_step_body(FIXED_DT)
		_resolve_bumps()
		_accumulator -= FIXED_DT
		steps += 1
	if steps >= MAX_STEPS_PER_FRAME and _accumulator >= FIXED_DT:
		_accumulator = fposmod(_accumulator, FIXED_DT)


func _step_guide(delta_time: float) -> void:
	_guide._step_guide(delta_time)


func _update_overtaking() -> void:
	_overtaking._update_overtaking()



func _nearest_leader_ahead(kart: Kart) -> Kart:
	return _overtaking._nearest_leader_ahead(kart)



func _distance_gap_ahead(from_kart: Kart, to_kart: Kart) -> float:
	return _overtaking._distance_gap_ahead(from_kart, to_kart)


func _body_gap_ahead(from_kart: Kart, to_kart: Kart) -> float:
	return _overtaking._body_gap_ahead(from_kart, to_kart)


func _pass_clearance(kart: Kart, leader: Kart) -> float:
	return _overtaking._pass_clearance(kart, leader)



func _pass_lane_bounds(slice: TrackSlice, kart: Kart) -> Vector2:
	return _overtaking._pass_lane_bounds(slice, kart)


func _pass_lane_v(kart: Kart, leader: Kart, slice: TrackSlice, side: float) -> float:
	return _overtaking._pass_lane_v(kart, leader, slice, side)


func _kart_width(kart: Kart) -> float:
	return _geometry._kart_width(kart)


func _kart_half_extents(kart: Kart) -> Vector2:
	return _geometry._kart_half_extents(kart)


func get_kart_box_corners(kart: Kart) -> PackedVector2Array:
	return _geometry.get_kart_box_corners(kart)


func _kart_box_overlap(kart_a: Kart, kart_b: Kart) -> Dictionary:
	return _geometry._kart_box_overlap(kart_a, kart_b)


func get_kart_outline_points(kart: Kart) -> PackedVector2Array:
	return _geometry.get_kart_outline_points(kart)


func _pair_width(kart_a: Kart, kart_b: Kart) -> float:
	return _geometry._pair_width(kart_a, kart_b)


func _slice_at_offset(kart: Kart, extra: float) -> TrackSlice:
	return _geometry._slice_at_offset(kart, extra)


func _active_mistake_type(kart: Kart) -> int:
	return _mistakes._active_mistake_type(kart)


func _is_spinning(kart: Kart) -> bool:
	return _mistakes._is_spinning(kart)


func _roll_mistake_type(kart: Kart, slice: TrackSlice) -> int:
	return _mistakes._roll_mistake_type(kart, slice)



func _boost_risk_chance_per_sec(kart: Kart, slice: TrackSlice) -> float:
	return _mistakes._boost_risk_chance_per_sec(kart, slice)


func _roll_boost_mistake_type(kart: Kart, slice: TrackSlice) -> int:
	return _mistakes._roll_boost_mistake_type(kart, slice)


func _trigger_mistake(kart: Kart, mistake_type: int, zone: int, is_chain: bool, incident_id: int) -> void:
	_mistakes._trigger_mistake(kart, mistake_type, zone, is_chain, incident_id)


func _step_body(delta_time: float) -> void:
	_body._step_body(delta_time)


func _resolve_bumps() -> void:
	_body._resolve_bumps()


func _nearest_local_slice(kart: Kart) -> TrackSlice:
	return _geometry._nearest_local_slice(kart)


func _slice_index_at_distance(distance_along_track: float) -> int:
	return _geometry._slice_index_at_distance(distance_along_track)


func _lookahead_slice(kart: Kart) -> TrackSlice:
	return _geometry._lookahead_slice(kart)


func _lateral_target_slice(kart: Kart) -> TrackSlice:
	return _geometry._lateral_target_slice(kart)


func _build_racing_line(speed_weight: float = RACING_LINE_SPEED_WEIGHT, optimise_time: bool = RACING_LINE_OPTIMISE_TIME, corner_pins: bool = RACING_LINE_CORNER_PINS) -> void:
	_geometry._build_racing_line(speed_weight, optimise_time, corner_pins)



func cruise_line_v(kart: Kart, distance_along_track: float) -> float:
	return _geometry.cruise_line_v(kart, distance_along_track)



func _world_pos_at(distance_along_track: float, lateral_offset: float) -> Vector2:
	return _geometry._world_pos_at(distance_along_track, lateral_offset)



func _pit_entry_lateral_at(kart: Kart, distance: float) -> float:
	return _pit._pit_entry_lateral_at(kart, distance)



func _pit_exit_lateral_at(kart: Kart, distance: float) -> float:
	return _pit._pit_exit_lateral_at(kart, distance)


func pit_merge_ramp_start(gap: float) -> float:
	return _pit.pit_merge_ramp_start(gap)


func pit_entry_ramp_start(gap: float) -> float:
	return _pit.pit_entry_ramp_start(gap)


func _cruise_target_v(kart: Kart, target_slice: TrackSlice) -> float:
	return _guide._cruise_target_v(kart, target_slice)


func _desired_speed(kart: Kart) -> float:
	return _guide._desired_speed(kart)


func _follow_cap_applies(kart: Kart, leader: Kart) -> bool:
	return _guide._follow_cap_applies(kart, leader)


func _eff_top_speed(kart: Kart) -> float:
	return _guide._eff_top_speed(kart)


func _eff_accel(kart: Kart) -> float:
	return _guide._eff_accel(kart)


func _eff_braking(kart: Kart) -> float:
	return _guide._eff_braking(kart)


func _eff_grip(kart: Kart) -> float:
	return _guide._eff_grip(kart)


func _eff_turn_rate(kart: Kart) -> float:
	return _guide._eff_turn_rate(kart)


func _is_racing_state(state: int) -> bool:
	return (RACING_STATES >> state) & 1 == 1


func _is_sport_class(kart: Kart) -> bool:
	if kart == null or kart.vehicle_class == null:
		return false
	return SPORT_CLASS_IDS.has(kart.vehicle_class.class_id)


func _deplete_wear(kart: Kart, slice: TrackSlice, delta_time: float) -> void:
	_pit._deplete_wear(kart, slice, delta_time)


func _check_pit_entry(kart: Kart) -> void:
	_pit._check_pit_entry(kart)





func _update_pit_stop(kart: Kart, delta_time: float) -> void:
	_pit._update_pit_stop(kart, delta_time)





func _try_start_next_pit_service(kart: Kart) -> bool:
	return _pit._try_start_next_pit_service(kart)





func _prune_pit_queues() -> void:
	_pit._prune_pit_queues()










func get_pit_tap_kart() -> Kart:
	return _pit.get_pit_tap_kart()


func get_pit_tap_progress() -> float:
	return _pit.get_pit_tap_progress()


func get_pit_tap_window_fraction() -> float:
	return _pit.get_pit_tap_window_fraction()


func try_pit_tap() -> bool:
	return _pit.try_pit_tap()


func add_pit_bays(service_bit: int, delta: int) -> void:
	_pit.add_pit_bays(service_bit, delta)


func get_pit_bay_count(service_bit: int) -> int:
	return _pit.get_pit_bay_count(service_bit)


func add_multi_bays(delta: int) -> void:
	_pit.add_multi_bays(delta)


func get_multi_bay_count() -> int:
	return _pit.get_multi_bay_count()


func multiply_pit_service_time(service_bit: int, factor: float) -> void:
	_pit.multiply_pit_service_time(service_bit, factor)


func is_pit_service_active(kart: Kart, service_bit: int) -> bool:
	return _pit.is_pit_service_active(kart, service_bit)


func get_pit_service_remaining(kart: Kart, service_bit: int) -> float:
	return _pit.get_pit_service_remaining(kart, service_bit)


func get_pit_service_progress(kart: Kart, service_bit: int) -> float:
	return _pit.get_pit_service_progress(kart, service_bit)



func _cfg_pass_kerb_allowance() -> float:
	return _pit._cfg_pass_kerb_allowance()


func _cfg_empty_fuel_crawl_factor() -> float:
	return _pit._cfg_empty_fuel_crawl_factor()








func _will_pit_soon(kart: Kart, lookahead: float) -> bool:
	return _pit._will_pit_soon(kart, lookahead)
