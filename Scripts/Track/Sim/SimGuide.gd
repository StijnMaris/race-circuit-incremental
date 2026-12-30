class_name SimGuide
extends RefCounted

const CornerZone = GameEnums.CornerZone
const GuideState = GameEnums.GuideState
const MistakeType = GameEnums.MistakeType
const SurfaceType = GameEnums.SurfaceType

const EARLY_RELEASE_TTC_FRACTION: float = 0.5
const SLIPSTREAM_SEARCH_MARGIN: float = 60.0

var sim: RaceSimulator
var early_cap_release: bool = true
var _body_distances := PackedFloat64Array()
var _body_order := PackedFloat64Array()
var _is_body_order_usable: bool = false


func _init(owner: RaceSimulator) -> void:
	sim = owner


func refresh_step_cache(kart: Kart) -> void:
	if kart.half_extents_scale != sim.kart_width_scale or kart.half_extents_class != kart.vehicle_class:
		sim._geometry._kart_half_extents(kart)
	var weight: float = kart.weight_factor()
	kart.step_top_speed = kart.top_speed * kart.speed_multiplier * kart.driver_top_speed_factor(weight)
	kart.step_acceleration = kart.acceleration * kart.acceleration_multiplier * kart.throttle_skill * weight
	kart.step_grip_scale = sqrt(clampf(kart.grip * kart.grip_multiplier / RaceSimulator.REFERENCE_GRIP_STAT, 0.5, 2.0))
	refresh_condition(kart)


func refresh_condition(kart: Kart) -> void:
	var config: ConfigData = sim.config_data
	if config == null or kart.fuel <= 0.0:
		kart.step_fuel_factor = _fuel_speed_factor(kart)
		kart.step_tyre_factor = _tyre_speed_factor(kart)
		return
	kart.step_fuel_factor = 1.0 + config.light_fuel_speed_bonus * (1.0 - kart.fuel / 100.0)
	kart.step_tyre_factor = 1.0 - config.worn_tyre_speed_penalty * (1.0 - kart.tyre_condition / 100.0)


func _step_guide(delta_time: float) -> void:
	if sim.slices.is_empty() or sim.lap_length <= 0.0:
		return
	sim._prune_pit_queues()
	sim._refresh_sorted_karts()
	for kart in sim.karts:
		if kart != null:
			refresh_step_cache(kart)
	sim._update_overtaking()
	_collect_body_distances()
	for kart in sim.karts:
		if kart == null:
			continue
		if kart.mistake_timer <= 0.0 and sim._mistake_types.has(kart):
			sim._mistake_types.erase(kart)
			sim._mistake_durations.erase(kart)
			kart.spin_incident_id = -1
			if kart.state == GuideState.MISTAKE or kart.state == GuideState.SPIN_RECOVERY:
				kart.state = GuideState.CRUISE
				kart.pass_target = null
				kart.chosen_pass_side = 0.0
			sim.announce(GameEvents.VehicleRecovered, [kart])
		if kart.bump_grip_timer > 0.0:
			kart.bump_grip_timer = maxf(0.0, kart.bump_grip_timer - delta_time)
		if kart.mistake_timer > 0.0:
			kart.mistake_timer = maxf(0.0, kart.mistake_timer - delta_time)
		if kart.mistake_cooldown > 0.0:
			kart.mistake_cooldown = maxf(0.0, kart.mistake_cooldown - delta_time)
		if kart.pit_merge_timer > 0.0:
			kart.pit_merge_timer = maxf(0.0, kart.pit_merge_timer - delta_time)

		var risk_slice: TrackSlice = sim.get_slice_at_distance(kart.distance_along_track)

		if sim._is_racing_state(kart.state):
			sim._pit._deplete_wear(kart, risk_slice, delta_time)
			refresh_condition(kart)
			_record_stint_speeds(kart, risk_slice)
			sim._pit._check_pit_entry(kart)

		if risk_slice != null:
			var zone: int = risk_slice.corner_zone
			var prev_zone: int = int(sim._last_corner_zones.get(kart, CornerZone.STRAIGHT))
			sim._last_corner_zones[kart] = zone
			if sim.mistakes_enabled and zone == CornerZone.ENTRY and prev_zone != CornerZone.ENTRY and sim._is_racing_state(kart.state) and kart.mistake_cooldown <= 0.0 and not sim._mistake_types.has(kart):
				var severity_n: float = clampf(risk_slice.corner_severity / 0.02, 0.0, 1.0)
				var pressure: float = 1.5 if (kart.state == GuideState.FOLLOW or kart.state == GuideState.PASS_COMMIT) else 1.0
				var mistake_chance: float = clampf((0.04 + 0.30 * severity_n) * (1.15 - kart.consistency) * pressure * kart.corner_confidence, 0.0, 0.35)
				if sim.random.unit() < mistake_chance:
					var rolled_type: int = sim._roll_mistake_type(kart, risk_slice)
					sim._trigger_mistake(kart, rolled_type, zone, false, -1)

		if sim.mistakes_enabled and risk_slice != null and kart.boost_multiplier > RaceSimulator.BOOST_RISK_MIN_BOOST and kart.mistake_cooldown <= 0.0 and not sim._mistake_types.has(kart) and sim._is_racing_state(kart.state):
			var boost_chance_per_sec: float = sim._boost_risk_chance_per_sec(kart, risk_slice)
			if boost_chance_per_sec > 0.0 and sim.random.unit() < boost_chance_per_sec * delta_time:
				sim._trigger_mistake(kart, sim._roll_boost_mistake_type(kart, risk_slice), risk_slice.corner_zone, false, -1)

		_update_slipstream(kart, delta_time)
		_update_form(kart, delta_time)

		var state: int = kart.state
		if state != GuideState.PIT_ENTRY and state != GuideState.PIT_STOP:
			kart.guide_speed = _guide_speed_holding_lead(kart)

		if state == GuideState.PIT_ENTRY:
			kart.target_v = sim._pit_entry_lateral_at(kart, kart.distance_along_track)
			kart.guide_speed = move_toward(kart.guide_speed, sim._pit.pit_approach_speed(kart, sim.lane_d(kart.distance_along_track), sim._pit.pit_stop_lane(kart)), _eff_braking(kart) * delta_time)
			kart.guide_speed = minf(kart.guide_speed, sim._pit.guide_speed_limit(kart, delta_time))
			if sim._pit.is_parked_at_stop(kart):
				kart.guide_speed = 0.0
				kart.state = GuideState.PIT_STOP
				sim._try_start_next_pit_service(kart)
		elif state == GuideState.PIT_STOP:
			kart.target_v = sim._pit_entry_lateral_at(kart, kart.distance_along_track)
			kart.guide_speed = move_toward(kart.guide_speed, sim._pit.pit_approach_speed(kart, sim.lane_d(kart.distance_along_track), sim._pit.pit_stop_lane(kart)), _eff_braking(kart) * delta_time)
			kart.guide_speed = minf(kart.guide_speed, sim._pit.guide_speed_limit(kart, delta_time))
			sim._update_pit_stop(kart, delta_time)
		elif state == GuideState.PIT_EXIT:
			kart.target_v = sim._pit_exit_lateral_at(kart, kart.distance_along_track)
			if sim.lane_d(kart.distance_along_track) >= sim.pit_lane_length():
				var body_d: float = kart.distance_along_track + sim._nearest_lap_delta(kart.distance_along_track, kart.body_distance_along_track)
				var body_ramp_gap: float = absf(sim._pit_exit_lateral_at(kart, body_d) - sim.cruise_line_v(kart, body_d))
				if absf(kart.lateral_offset - kart.target_v) < RaceSimulator.PIT_MERGE_TOLERANCE and body_ramp_gap < RaceSimulator.PIT_MERGE_TOLERANCE:
					kart.state = GuideState.CRUISE
					sim.announce(GameEvents.VehicleMergedFromPit, [kart])
		elif state == GuideState.CRUISE or state == GuideState.REJOIN_LINE:
			kart.target_v = sim._geometry.cruise_line_v(kart, kart.distance_along_track)
			if sim._defense_offsets.has(kart):
				var lateral_slice: TrackSlice = sim._geometry._lateral_target_slice(kart)
				kart.target_v = clampf(kart.target_v + float(sim._defense_offsets[kart]), lateral_slice.usable_min_v, lateral_slice.usable_max_v)
		elif state == GuideState.FOLLOW:
			if sim._defense_offsets.has(kart):
				var lookahead_slice: TrackSlice = sim._geometry._lookahead_slice(kart)
				kart.target_v = clampf(kart.target_v + float(sim._defense_offsets[kart]), lookahead_slice.usable_min_v, lookahead_slice.usable_max_v)

		if not sim._mistake_types.is_empty() and sim._mistakes._active_mistake_type(kart) == int(MistakeType.RUNNING_WIDE) and sim._is_racing_state(kart.state):
			var wide_slice: TrackSlice = sim.get_slice_at_distance(kart.distance_along_track)
			if wide_slice != null:
				var out_sign: float = -signf(wide_slice.curvature) if absf(wide_slice.curvature) > 0.0005 else (1.0 if kart.lateral_offset >= 0.0 else -1.0)
				var outside_width: float = wide_slice.width_left if out_sign < 0.0 else wide_slice.width_right
				kart.target_v = out_sign * (outside_width + 18.0)

		var step: float = kart.guide_speed * delta_time
		var distance: float = kart.distance_along_track + step
		kart.distance_along_track = distance
		if distance >= sim.lap_length:
			distance = fposmod(distance, sim.lap_length)
			kart.distance_along_track = distance
			kart.laps_completed += 1
			kart.unpaid_laps += 1
			kart.finish_lap_speeds()

		var lateral_speed: float = RaceSimulator.LATERAL_SPEED
		if kart.state == GuideState.PASS_SETUP and kart.pass_target != null and is_instance_valid(kart.pass_target) and not sim._is_spinning(kart.pass_target):
			var urgency: float = clampf((RaceSimulator.PASS_SETUP_LATERAL_FAR_GAP - sim._overtaking._body_gap_ahead(kart, kart.pass_target)) / (RaceSimulator.PASS_SETUP_LATERAL_FAR_GAP - RaceSimulator.COMMIT_DISTANCE), 0.0, 1.0)
			lateral_speed = lerpf(RaceSimulator.PASS_SETUP_LATERAL_SPEED, RaceSimulator.LATERAL_SPEED, urgency)
		kart.lateral_offset = move_toward(kart.lateral_offset, kart.target_v, lateral_speed * delta_time)
		kart.current_slice_index = int(fposmod(distance, sim.lap_length) / sim.slice_spacing) % sim.slices.size()


func _guide_speed_holding_lead(kart: Kart) -> float:
	var body_distance: float = kart.body_distance_along_track
	var lap_length: float = sim.lap_length
	var half_lap: float = lap_length * 0.5
	var slice: TrackSlice = sim.get_slice_at_distance(body_distance)
	var stretch: float = slice.lane_stretch(kart.body_lateral_offset) if slice != null else 1.0
	var lead: float = fposmod(kart.distance_along_track - body_distance + half_lap, lap_length) - half_lap
	var catch_up: float = clampf((RaceSimulator.GUIDE_LEAD_DISTANCE - lead) * RaceSimulator.GUIDE_LEAD_GAIN, -RaceSimulator.GUIDE_CATCH_UP_SPEED, RaceSimulator.GUIDE_CATCH_UP_SPEED)
	return maxf(kart.velocity.length() / stretch + catch_up, 0.0)


func _cruise_target_v(kart: Kart, target_slice: TrackSlice) -> float:
	if kart == null:
		return 0.0
	if target_slice == null:
		return kart.target_v
	return sim.cruise_line_v(kart, target_slice.distance_along_track)


func _desired_speed(kart: Kart) -> float:
	if kart == null:
		return 0.0
	var mistake_type: int = MistakeType.NONE if sim._mistake_types.is_empty() else sim._mistakes._active_mistake_type(kart)
	if mistake_type == int(MistakeType.SPINOUT):
		return 0.0
	var state: int = kart.state
	if state == GuideState.PIT_STOP or state == GuideState.PIT_ENTRY:
		return sim._pit.pit_body_approach_speed(kart)
	var config: ConfigData = sim.config_data
	var top_speed: float = kart.step_top_speed * kart.form_factor * kart.boost_multiplier
	var desired: float = top_speed
	var is_deep_entry_early: bool = mistake_type == int(MistakeType.DEEP_ENTRY) and kart.mistake_timer > float(sim._mistake_durations.get(kart, 0.0)) - RaceSimulator.DEEP_ENTRY_DELAY
	var lookahead_slice: TrackSlice = sim._geometry._lookahead_slice(kart)
	var braking_limit: float = _braking_speed_limit(kart, lookahead_slice) if lookahead_slice != null else INF
	if is_deep_entry_early:
		desired = top_speed * 0.97
	elif lookahead_slice != null:
		desired = minf(desired, braking_limit)
	if kart.slipstream > 0.0 and config != null:
		desired = _slipstreamed_speed(kart, desired, top_speed, lookahead_slice, braking_limit)
	if (state == GuideState.FOLLOW or state == GuideState.PASS_SETUP or state == GuideState.PASS_COMMIT) and kart.pass_target != null and is_instance_valid(kart.pass_target):
		var leader: Kart = kart.pass_target
		if _follow_cap_applies(kart, leader):
			var overtaking: SimOvertaking = sim._overtaking
			var body_gap: float = overtaking._body_gap_ahead(kart, leader)
			var cap_rate: float = RaceSimulator.FOLLOW_CAP_RATE
			if state != GuideState.FOLLOW and absf(kart.lateral_offset - leader.body_lateral_offset) >= overtaking._pass_clearance(kart, leader):
				cap_rate = RaceSimulator.FOLLOW_CAP_LANE_RATE
			var cap: float = leader.velocity.length() + clampf(body_gap - RaceSimulator.FOLLOW_CAP_MIN_GAP, -RaceSimulator.FOLLOW_CAP_MAX_EXTRA_GAP, RaceSimulator.FOLLOW_CAP_MAX_EXTRA_GAP) * cap_rate
			desired = minf(desired, maxf(cap, 0.0))
	if kart.surface == SurfaceType.RUNOFF:
		desired *= RaceSimulator.RUNOFF_SPEED_FACTOR
	refresh_condition(kart)
	desired *= kart.step_fuel_factor * kart.step_tyre_factor
	if kart.tyre_condition <= 0.0:
		desired *= config.blown_tyre_crawl_factor if config != null else RaceSimulator.DEFAULT_BLOWN_TYRE_CRAWL_FACTOR
	return desired


func _slipstreamed_speed(kart: Kart, desired: float, top_speed: float, lookahead_slice: TrackSlice, braking_limit: float) -> float:
	var boosted: float = desired + top_speed * sim.config_data.slipstream_speed_bonus * sim.training.tow_gain * kart.slipstream
	if lookahead_slice != null:
		var allowance: float = sim.config_data.slipstream_straight_allowance * kart.slipstream * _straightness(lookahead_slice)
		boosted = minf(boosted, braking_limit * (1.0 + allowance))
	return maxf(desired, boosted)


func _straightness(slice: TrackSlice) -> float:
	return 1.0 - clampf(slice.corner_severity / SimDefense.CORNER_SEVERITY_MIN, 0.0, 1.0)


func _slipstream_accel_factor(kart: Kart) -> float:
	if sim.config_data == null:
		return 1.0
	return 1.0 + sim.config_data.slipstream_accel_bonus * kart.slipstream


func is_accelerating(kart: Kart) -> bool:
	return kart.velocity.length() < _desired_speed(kart) - 1.0


func current_top_speed(kart: Kart) -> float:
	return _eff_top_speed(kart) * _fuel_speed_factor(kart) * _tyre_speed_factor(kart)


func slipstream_speed_gain(kart: Kart) -> float:
	if kart.slipstream <= 0.0:
		return 0.0
	var strength: float = kart.slipstream
	var cap_released: Dictionary = sim._cap_released.duplicate()
	var towed_speed: float = _desired_speed(kart)
	kart.slipstream = 0.0
	var solo_speed: float = _desired_speed(kart)
	kart.slipstream = strength
	sim._cap_released = cap_released
	return towed_speed - solo_speed


func _update_slipstream(kart: Kart, delta_time: float) -> void:
	var config: ConfigData = sim.config_data
	if config == null or not sim._is_racing_state(kart.state):
		kart.slipstream = 0.0
		return
	var wake: float = minf(_wake_strength(kart, config) * kart.slipstream_skill, 1.0)
	var fade_time: float = config.slipstream_build_time if wake > kart.slipstream else config.slipstream_fade_time
	kart.slipstream = move_toward(kart.slipstream, wake, delta_time / maxf(fade_time, 0.01))


func _update_form(kart: Kart, delta_time: float) -> void:
	var config: ConfigData = sim.config_data
	if config == null or config.driver_form_spread <= 0.0:
		kart.form_factor = 1.0
		return
	kart.form_timer -= delta_time
	if kart.form_timer <= 0.0:
		kart.form_timer = sim.random.between(config.driver_form_min_time, config.driver_form_max_time)
		kart.form_target = sim.random.between(-1.0, 1.0)
		kart.form_rate = absf(kart.form_target - kart.form) / maxf(kart.form_timer, 0.01)
	kart.form = move_toward(kart.form, kart.form_target, kart.form_rate * delta_time)
	kart.form_factor = 1.0 + kart.form * config.driver_form_spread * (1.5 - kart.consistency)


func _collect_body_distances() -> void:
	var karts: Array[Kart] = sim.karts
	var count: int = karts.size()
	var lap_length: float = sim.lap_length
	_body_distances.resize(count)
	_is_body_order_usable = true
	for index in range(count):
		var distance: float = karts[index].body_distance_along_track if karts[index] != null else NAN
		_body_distances[index] = distance
		if not (distance >= 0.0 and distance <= lap_length):
			_is_body_order_usable = false
	_body_order = _body_distances.duplicate()
	if _is_body_order_usable:
		_body_order.sort()


## Karts ahead come first in _body_order, so the search stops at the first one out of range.
func _wake_strength(kart: Kart, config: ConfigData) -> float:
	var karts: Array[Kart] = sim.karts
	var count: int = karts.size()
	if _body_distances.size() != count:
		_collect_body_distances()
	var strongest: float = 0.0
	var lap_length: float = sim.lap_length
	var half_lap: float = lap_length * 0.5
	var own_distance: float = kart.body_distance_along_track
	var search_length: float = config.slipstream_length + SLIPSTREAM_SEARCH_MARGIN
	var start: int = _body_order.bsearch(own_distance, false) if _is_body_order_usable else 0
	var previous_index: int = -1
	var previous_distance: float = NAN
	for offset in range(count):
		var distance: float = _body_order[(start + offset) % count]
		var centre_delta: float = fposmod(distance - own_distance + half_lap, lap_length) - half_lap
		if not (centre_delta > 0.0 and centre_delta <= search_length):
			if _is_body_order_usable and centre_delta != 0.0:
				break
			continue
		var index: int = offset
		if _is_body_order_usable:
			index = _body_distances.find(distance, previous_index + 1 if distance == previous_distance else 0)
			previous_index = index
			previous_distance = distance
		var other: Kart = karts[index]
		if other == kart or absf(kart.body_lateral_offset - other.body_lateral_offset) > config.slipstream_width:
			continue
		if not sim._is_racing_state(other.state):
			continue
		var gap: float = sim._overtaking._body_gap_ahead(kart, other)
		strongest = maxf(strongest, clampf(1.0 - gap / config.slipstream_length, 0.0, 1.0))
	return strongest


func predicted_speed(kart: Kart, seconds: float) -> float:
	var current: float = kart.guide_speed
	var ahead: TrackSlice = sim.get_slice_at_distance(kart.distance_along_track + current * seconds)
	if ahead == null:
		return current
	return minf(current, _corner_speed_limit(kart, ahead))


func _follow_cap_applies(kart: Kart, leader: Kart) -> bool:
	var body_gap: float = sim._overtaking._body_gap_ahead(kart, leader)
	var body_behind: bool = sim._nearest_lap_delta(kart.body_distance_along_track, leader.body_distance_along_track) > 0.0
	if body_gap >= RaceSimulator.FOLLOW_CAP_DISTANCE or not body_behind:
		sim._cap_released.erase(kart)
		return false
	var separation: float = absf(kart.body_lateral_offset - leader.body_lateral_offset)
	var clearance: float = sim._overtaking._pass_clearance(kart, leader)
	var released: bool = bool(sim._cap_released.get(kart, false))
	if separation >= clearance:
		released = true
	elif separation < clearance - RaceSimulator.FOLLOW_CAP_RELEASE_HYSTERESIS:
		released = false
	sim._cap_released[kart] = released
	if not released and _lane_reachable_before_contact(kart, leader, body_gap, separation, clearance):
		return false
	return not released


func _lane_reachable_before_contact(kart: Kart, leader: Kart, body_gap: float, separation: float, clearance: float) -> bool:
	if not early_cap_release or kart.state == GuideState.FOLLOW:
		return false
	var closing: float = kart.velocity.length() - leader.velocity.length()
	if closing <= 0.0:
		return false
	if absf(kart.target_v - leader.body_lateral_offset) < clearance:
		return false
	if sim._overtaking._is_lane_blocked(kart, leader, kart.target_v, false):
		return false
	var lateral_time: float = maxf(clearance - separation, 0.0) / RaceSimulator.PASS_SETUP_LATERAL_SPEED
	return lateral_time <= body_gap / closing * EARLY_RELEASE_TTC_FRACTION


func corner_grip_scale(kart: Kart) -> float:
	return sqrt(clampf(_eff_grip(kart) / RaceSimulator.REFERENCE_GRIP_STAT, 0.5, 2.0))


func _corner_speed_limit(kart: Kart, slice: TrackSlice) -> float:
	return slice.target_speed * kart.step_grip_scale * kart.corner_speed_factor * kart.corner_confidence * kart.form_factor * kart.boost_multiplier


func _braking_speed_limit(kart: Kart, lookahead_slice: TrackSlice) -> float:
	var driver_factor: float = kart.corner_speed_factor
	var grip_scale: float = kart.step_grip_scale
	var confidence: float = kart.corner_confidence
	var form: float = kart.form_factor
	var boost: float = kart.boost_multiplier
	var limit: float = lookahead_slice.target_speed * grip_scale * driver_factor * confidence * form * boost
	var braking_point: float = kart.braking_point
	if is_equal_approx(braking_point, 1.0):
		return limit
	var braking_slice: TrackSlice = sim._geometry._lookahead_slice(kart, braking_point)
	if braking_slice == null:
		return limit
	var braking_limit: float = braking_slice.target_speed * grip_scale * driver_factor * confidence * form * boost
	return maxf(limit, braking_limit) if braking_point < 1.0 else minf(limit, braking_limit)


func _record_stint_speeds(kart: Kart, _slice: TrackSlice) -> void:
	if kart.boost_multiplier > 1.0:
		return
	var lookahead_slice: TrackSlice = sim._geometry._lookahead_slice(kart)
	if lookahead_slice == null:
		return
	var top_speed: float = kart.step_top_speed * kart.form_factor * kart.boost_multiplier
	var in_corner: bool = _corner_speed_limit(kart, lookahead_slice) * kart.step_tyre_factor < top_speed * RaceSimulator.STINT_CORNER_SPEED_FRACTION
	kart.record_speed_sample(kart.velocity.length(), in_corner)


func _fuel_speed_factor(kart: Kart) -> float:
	if kart.fuel <= 0.0:
		return sim._cfg_empty_fuel_crawl_factor()
	var bonus: float = sim.config_data.light_fuel_speed_bonus if sim.config_data != null else RaceSimulator.DEFAULT_LIGHT_FUEL_SPEED_BONUS
	return 1.0 + bonus * (1.0 - kart.fuel / 100.0)


func _tyre_speed_factor(kart: Kart) -> float:
	var penalty: float = sim.config_data.worn_tyre_speed_penalty if sim.config_data != null else RaceSimulator.DEFAULT_WORN_TYRE_SPEED_PENALTY
	return 1.0 - penalty * (1.0 - kart.tyre_condition / 100.0)


func _eff_top_speed(kart: Kart) -> float:
	return kart.top_speed * kart.speed_multiplier * kart.driver_top_speed_factor() * kart.form_factor * kart.boost_multiplier


func _eff_accel(kart: Kart) -> float:
	return kart.acceleration * kart.acceleration_multiplier * kart.throttle_skill * kart.weight_factor() * _slipstream_accel_factor(kart) * kart.boost_multiplier * _tyre_speed_factor(kart)


func _eff_braking(kart: Kart) -> float:
	return kart.braking * kart.braking_multiplier


func _eff_grip(kart: Kart) -> float:
	return kart.grip * kart.grip_multiplier


func _eff_turn_rate(kart: Kart) -> float:
	return kart.turn_rate * kart.turn_rate_multiplier
