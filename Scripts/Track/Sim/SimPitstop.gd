class_name SimPitstop
extends RefCounted

var sim: RaceSimulator


func _init(owner: RaceSimulator) -> void:
	sim = owner


func pit_lane_start() -> float:
	if sim.lap_length <= 0.0:
		return 0.0
	return fposmod(-sim.pit_entry_distance, sim.lap_length)


func pit_lane_length() -> float:
	return maxf(0.0, sim.pit_entry_distance + sim.pit_merge_distance)


func pit_box_distance_along_track() -> float:
	if sim.lap_length <= 0.0:
		return sim.pit_box_distance
	return fposmod(pit_lane_start() + sim.pit_box_distance, sim.lap_length)


func lane_d(distance: float) -> float:
	if sim.lap_length <= 0.0:
		return distance - pit_lane_start()
	return fposmod(distance - pit_lane_start(), sim.lap_length)


func pit_ramp_length(gap: float, part_length: float) -> float:
	return clampf(gap / RaceSimulator.PIT_MERGE_SLOPE, 1.0, maxf(part_length * RaceSimulator.PIT_MERGE_MAX_RAMP_FRACTION, 1.0))


func _pit_entry_part_length() -> float:
	return sim.pit_entry_distance if sim.pit_entry_distance > 0.0 else sim.pit_merge_distance


func _entry_ramp_length_for_gap(gap: float) -> float:
	if sim.pit_entry_ramp_length > 0.0:
		return sim.pit_entry_ramp_length
	return pit_ramp_length(gap, _pit_entry_part_length())


func _exit_ramp_length_for_gap(gap: float) -> float:
	if sim.pit_exit_ramp_length > 0.0:
		return clampf(sim.pit_exit_ramp_length, 1.0, maxf(pit_lane_length(), 1.0))
	return pit_ramp_length(gap, sim.pit_merge_distance)


func pit_lane_lateral(lane: float) -> float:
	var box_t: float = clampf(1.0 - absf(lane - sim.pit_box_distance) / RaceSimulator.PIT_BOX_SLIDE_DISTANCE, 0.0, 1.0)
	return lerpf(sim.pit_lane_offset, sim.pit_box_offset, box_t)


func _nearest_lap_delta(from_distance: float, to_distance: float) -> float:
	if sim.lap_length <= 0.0:
		return to_distance - from_distance
	return fposmod(to_distance - from_distance + sim.lap_length * 0.5, sim.lap_length) - sim.lap_length * 0.5


func _pit_entry_lateral_at(kart: Kart, distance: float) -> float:
	var lane: float = lane_d(distance)
	if lane <= pit_lane_length():
		return pit_lane_lateral(lane)
	var line_v: float = sim.cruise_line_v(kart, distance)
	if sim.lap_length <= 0.0:
		return line_v
	var ramp_length: float = _pit_entry_ramp_length(kart)
	var ramp_start_lane: float = sim.lap_length - ramp_length
	if lane <= ramp_start_lane:
		return line_v
	var ramp_t: float = clampf((lane - ramp_start_lane) / maxf(ramp_length, 1.0), 0.0, 1.0)
	return lerpf(line_v, sim.pit_lane_offset, ramp_t)


func _pit_entry_ramp_length(kart: Kart) -> float:
	if kart == null or sim.lap_length <= 0.0:
		return 1.0
	var line_at_start: float = sim.cruise_line_v(kart, pit_lane_start())
	return _entry_ramp_length_for_gap(absf(sim.pit_lane_offset - line_at_start))


func _pit_exit_lateral_at(kart: Kart, distance: float) -> float:
	var lane: float = lane_d(distance)
	var lane_length: float = pit_lane_length()
	if lane > lane_length:
		return _pit_entry_lateral_at(kart, distance)
	var line_v: float = sim.cruise_line_v(kart, distance)
	var ramp_length: float = _exit_ramp_length_for_gap(absf(sim.pit_lane_offset - line_v))
	var ramp_start_lane: float = lane_length - ramp_length
	if lane <= ramp_start_lane:
		return pit_lane_lateral(lane)
	var ramp_t: float = clampf((lane - ramp_start_lane) / maxf(ramp_length, 1.0), 0.0, 1.0)
	return lerpf(sim.pit_lane_offset, line_v, ramp_t)


func pit_merge_ramp_start(gap: float) -> float:
	var ramp_start_lane: float = pit_lane_length() - _exit_ramp_length_for_gap(gap)
	if sim.lap_length <= 0.0:
		return ramp_start_lane
	return fposmod(pit_lane_start() + ramp_start_lane, sim.lap_length)


func pit_entry_ramp_start(gap: float) -> float:
	var ramp_length: float = _entry_ramp_length_for_gap(gap)
	if sim.lap_length <= 0.0:
		return pit_lane_start() - ramp_length
	return fposmod(pit_lane_start() - ramp_length, sim.lap_length)


func _deplete_wear(kart: Kart, slice: TrackSlice, delta_time: float) -> void:
	if kart == null or sim.lap_length <= 0.0:
		return
	var travelled: float = maxf(kart.guide_speed, 0.0) * delta_time
	var tank_laps: float = _fuel_tank_laps_for(kart)
	var tyre_laps: float = _tyre_life_laps_for(kart)
	var fuel_span: float = maxf(tank_laps * sim.lap_length, 0.001)
	kart.fuel = clampf(kart.fuel - (100.0 / fuel_span) * travelled, 0.0, 100.0)
	var curvature: float = absf(slice.curvature) if slice != null else 0.0
	var tyre_span: float = maxf(tyre_laps * sim.lap_length, 0.001)
	var tyre_wear: float = (100.0 / tyre_span) * travelled * (1.0 + curvature * 10.0)
	kart.tyre_condition = clampf(kart.tyre_condition - tyre_wear, 0.0, 100.0)


func _check_pit_entry(kart: Kart) -> void:
	if _in_pit_entry_window(kart):
		_enter_pit_lane(kart)


func _in_pit_entry_window(kart: Kart) -> bool:
	if kart == null or sim.lap_length <= 0.0:
		return false
	var check_width: float = maxf(_cfg_pit_entry_check_distance(), 0.0)
	var step_margin: float = (maxf(kart.guide_speed, sim._eff_top_speed(kart)) + sim._eff_accel(kart) * RaceSimulator.FIXED_DT) * RaceSimulator.FIXED_DT
	var window: float = check_width + step_margin
	if window <= 0.0:
		return false
	var ramp_start_d: float = pit_entry_ramp_start(absf(sim.pit_lane_offset - sim.cruise_line_v(kart, pit_lane_start())))
	var window_start_d: float = fposmod(ramp_start_d - window, sim.lap_length)
	return fposmod(kart.distance_along_track - window_start_d, sim.lap_length) <= window


func _needs_pit_service(kart: Kart) -> bool:
	if kart == null:
		return false
	return kart.fuel <= _cfg_fuel_trigger_threshold() or kart.tyre_condition <= (100.0 - _cfg_tyre_wear_trigger())


func _will_pit_soon(kart: Kart, lookahead: float) -> bool:
	if kart == null or sim.lap_length <= 0.0:
		return false
	if kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP:
		return true
	if not _needs_pit_service(kart) or sim._pit_order.size() >= pit_capacity():
		return false
	if _in_pit_entry_window(kart):
		return true
	var ramp_start_d: float = pit_entry_ramp_start(absf(sim.pit_lane_offset - sim.cruise_line_v(kart, pit_lane_start())))
	return fposmod(ramp_start_d - kart.distance_along_track, sim.lap_length) <= lookahead


func pit_capacity() -> int:
	return int(floorf(sim.pit_box_distance / RaceSimulator.PIT_QUEUE_SPACING)) + 1


func _pit_slot(kart: Kart) -> int:
	return maxi(sim._pit_order.find(kart), 0)


func pit_stop_lane(kart: Kart) -> float:
	return sim.pit_box_distance - float(_pit_slot(kart)) * RaceSimulator.PIT_QUEUE_SPACING


func pit_approach_speed(kart: Kart, lane: float, stop_lane: float) -> float:
	var lane_speed: float = _pit_lane_speed(kart)
	if lane > pit_lane_length():
		return lane_speed
	var remaining: float = stop_lane - lane
	if remaining <= 0.0:
		return 0.0
	return minf(lane_speed, sqrt(2.0 * sim._eff_braking(kart) * remaining))


func pit_body_approach_speed(kart: Kart) -> float:
	return pit_approach_speed(kart, lane_d(kart.body_distance_along_track), pit_stop_lane(kart))


func is_parked_at_stop(kart: Kart) -> bool:
	var stop_lane: float = pit_stop_lane(kart)
	var guide_lane: float = lane_d(kart.distance_along_track)
	var body_lane: float = lane_d(kart.body_distance_along_track)
	if guide_lane > pit_lane_length() or body_lane > pit_lane_length():
		return false
	return stop_lane - guide_lane <= 0.5 and stop_lane - body_lane <= RaceSimulator.PIT_PARK_TOLERANCE and kart.velocity.length() <= RaceSimulator.PIT_PARK_MAX_SPEED


func _enter_pit_lane(kart: Kart) -> void:
	if kart == null:
		return
	var needs_fuel: bool = kart.fuel <= _cfg_fuel_trigger_threshold()
	var needs_tyres: bool = kart.tyre_condition <= (100.0 - _cfg_tyre_wear_trigger())
	if not needs_fuel and not needs_tyres:
		return
	if sim._pit_order.size() >= pit_capacity():
		return
	sim._pit_order.append(kart)
	var needed: int = 0
	if needs_fuel:
		needed = needed | RaceSimulator.PIT_SERVICE_FUEL
	if needs_tyres:
		needed = needed | RaceSimulator.PIT_SERVICE_TYRES
	kart.pit_services_needed = needed
	kart.pit_services_done = 0
	kart.pass_target = null
	kart.chosen_pass_side = 0.0
	sim._pass_commit_elapsed.erase(kart)
	if sim._mistake_types.has(kart):
		sim._mistake_types.erase(kart)
		sim._mistake_durations.erase(kart)
		kart.mistake_timer = 0.0
		kart.mistake_cooldown = 0.0
	kart.state = GameEnums.GuideState.PIT_ENTRY
	if needs_fuel and not sim._fuel_queue.has(kart):
		sim._fuel_queue.append(kart)
	if needs_tyres and not sim._tyre_queue.has(kart):
		sim._tyre_queue.append(kart)


func _pit_lane_speed(kart: Kart) -> float:
	if kart == null:
		return 0.0
	return maxf(kart.top_speed * kart.speed_multiplier, 0.0) * _cfg_pit_lane_speed_factor()


func _update_pit_stop(kart: Kart, delta_time: float) -> void:
	if kart == null:
		return
	if sim._pit_tap_open and sim._pit_tap_kart == kart:
		sim._pit_tap_elapsed += delta_time
		if sim._pit_tap_elapsed > _cfg_pit_tap_ring_time() + _cfg_pit_tap_window():
			sim._pit_tap_open = false
			GameEvents.PitTapResolved.emit(kart, false)
	if sim._fuel_servicing == kart:
		sim._fuel_service_timer = maxf(0.0, sim._fuel_service_timer - delta_time)
		if sim._fuel_service_timer <= 0.0:
			_complete_pit_service(kart, RaceSimulator.PIT_SERVICE_FUEL)
	if sim._tyre_servicing == kart:
		sim._tyre_service_timer = maxf(0.0, sim._tyre_service_timer - delta_time)
		if sim._tyre_service_timer <= 0.0:
			_complete_pit_service(kart, RaceSimulator.PIT_SERVICE_TYRES)
	if sim._fuel_servicing == kart or sim._tyre_servicing == kart:
		return
	if _remaining_pit_services(kart) == 0:
		_finish_pit_stop(kart)
		return
	_try_start_next_pit_service(kart)


func _complete_pit_service(kart: Kart, service_bit: int) -> void:
	if kart == null:
		return
	kart.pit_services_done = kart.pit_services_done | service_bit
	if service_bit == RaceSimulator.PIT_SERVICE_FUEL:
		if sim._fuel_servicing == kart:
			sim._fuel_servicing = null
		sim._fuel_service_timer = 0.0
	else:
		if sim._tyre_servicing == kart:
			sim._tyre_servicing = null
		sim._tyre_service_timer = 0.0


func _finish_pit_stop(kart: Kart) -> void:
	if kart == null:
		return
	var serviced: int = kart.pit_services_done
	if (serviced & RaceSimulator.PIT_SERVICE_FUEL) != 0:
		kart.fuel = 100.0
	if (serviced & RaceSimulator.PIT_SERVICE_TYRES) != 0:
		kart.tyre_condition = 100.0
	kart.pit_services_needed = 0
	kart.pit_services_done = 0
	kart.pit_merge_timer = maxf(0.0, _cfg_pit_merge_cooldown())
	sim._pit_order.erase(kart)
	_clear_pit_tap_for(kart)
	kart.start_new_stint()
	kart.guide_speed = 0.0
	kart.state = GameEnums.GuideState.PIT_EXIT


func _remaining_pit_services(kart: Kart) -> int:
	if kart == null:
		return 0
	return kart.pit_services_needed & ~kart.pit_services_done


func _try_start_next_pit_service(kart: Kart) -> bool:
	if kart == null:
		return false
	if sim._fuel_servicing == kart or sim._tyre_servicing == kart:
		return true
	if _pit_slot(kart) != 0 or not is_parked_at_stop(kart):
		return false
	var remaining: int = _remaining_pit_services(kart)
	if (remaining & RaceSimulator.PIT_SERVICE_FUEL) != 0 and _station_available(sim._fuel_queue, sim._fuel_servicing, kart):
		_start_pit_service(kart, RaceSimulator.PIT_SERVICE_FUEL)
		return true
	if (remaining & RaceSimulator.PIT_SERVICE_TYRES) != 0 and _station_available(sim._tyre_queue, sim._tyre_servicing, kart):
		_start_pit_service(kart, RaceSimulator.PIT_SERVICE_TYRES)
		return true
	return false


func _station_available(queue: Array[Kart], servicing: Kart, kart: Kart) -> bool:
	if servicing != null and servicing != kart:
		return false
	if queue.is_empty():
		return true
	return queue[0] == kart


func _start_pit_service(kart: Kart, service_bit: int) -> void:
	if kart == null:
		return
	if service_bit == RaceSimulator.PIT_SERVICE_FUEL:
		sim._fuel_queue.erase(kart)
		sim._fuel_servicing = kart
		sim._fuel_service_timer = maxf(0.0, _cfg_fuel_service_time())
	else:
		sim._tyre_queue.erase(kart)
		sim._tyre_servicing = kart
		sim._tyre_service_timer = maxf(0.0, _cfg_tyre_service_time())
	if _cfg_pit_tap_enabled() and sim._pit_tap_kart != kart:
		sim._pit_tap_kart = kart
		sim._pit_tap_elapsed = 0.0
		sim._pit_tap_open = true
	_apply_topup_extra(kart, service_bit)


func _apply_topup_extra(kart: Kart, service_bit: int) -> void:
	if kart == null or _cfg_service_mode() != 1:
		return
	var floor_value: float = _cfg_topup_floor()
	if service_bit == RaceSimulator.PIT_SERVICE_FUEL:
		if kart.tyre_condition <= floor_value and (kart.pit_services_needed & RaceSimulator.PIT_SERVICE_TYRES) == 0:
			kart.pit_services_needed = kart.pit_services_needed | RaceSimulator.PIT_SERVICE_TYRES
			if not sim._tyre_queue.has(kart) and sim._tyre_servicing != kart:
				sim._tyre_queue.append(kart)
	else:
		if kart.fuel <= floor_value and (kart.pit_services_needed & RaceSimulator.PIT_SERVICE_FUEL) == 0:
			kart.pit_services_needed = kart.pit_services_needed | RaceSimulator.PIT_SERVICE_FUEL
			if not sim._fuel_queue.has(kart) and sim._fuel_servicing != kart:
				sim._fuel_queue.append(kart)


func _prune_pit_queues() -> void:
	for order_index in range(sim._pit_order.size() - 1, -1, -1):
		if not _is_waiting_for_station(sim._pit_order[order_index]):
			sim._pit_order.remove_at(order_index)
	for index in range(sim._fuel_queue.size() - 1, -1, -1):
		var fuel_kart: Kart = sim._fuel_queue[index]
		if not _is_waiting_for_station(fuel_kart):
			sim._fuel_queue.remove_at(index)
	for index in range(sim._tyre_queue.size() - 1, -1, -1):
		var tyre_kart: Kart = sim._tyre_queue[index]
		if not _is_waiting_for_station(tyre_kart):
			sim._tyre_queue.remove_at(index)
	if sim._fuel_servicing != null and (not is_instance_valid(sim._fuel_servicing) or sim._fuel_servicing.state != GameEnums.GuideState.PIT_STOP):
		sim._fuel_servicing = null
		sim._fuel_service_timer = 0.0
	if sim._tyre_servicing != null and (not is_instance_valid(sim._tyre_servicing) or sim._tyre_servicing.state != GameEnums.GuideState.PIT_STOP):
		sim._tyre_servicing = null
		sim._tyre_service_timer = 0.0
	var tap_kart: Kart = sim._pit_tap_kart
	if tap_kart != null and (not is_instance_valid(tap_kart) or tap_kart.state != GameEnums.GuideState.PIT_STOP):
		sim._pit_tap_kart = null
		sim._pit_tap_open = false


func _is_waiting_for_station(kart: Kart) -> bool:
	if kart == null or not is_instance_valid(kart) or not sim.karts.has(kart):
		return false
	return kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP


func _fuel_tank_laps_for(kart: Kart) -> float:
	if sim.config_data != null:
		return sim.config_data.fuel_tank_laps_sport if sim._is_sport_class(kart) else sim.config_data.fuel_tank_laps_rental
	return RaceSimulator.DEFAULT_FUEL_TANK_LAPS_SPORT if sim._is_sport_class(kart) else RaceSimulator.DEFAULT_FUEL_TANK_LAPS_RENTAL


func _tyre_life_laps_for(kart: Kart) -> float:
	if sim.config_data != null:
		return sim.config_data.tyre_life_laps_sport if sim._is_sport_class(kart) else sim.config_data.tyre_life_laps_rental
	return RaceSimulator.DEFAULT_TYRE_LIFE_LAPS_SPORT if sim._is_sport_class(kart) else RaceSimulator.DEFAULT_TYRE_LIFE_LAPS_RENTAL


func _cfg_fuel_trigger_threshold() -> float:
	return sim.config_data.fuel_trigger_threshold if sim.config_data != null else RaceSimulator.DEFAULT_FUEL_TRIGGER_THRESHOLD


func _cfg_fuel_service_time() -> float:
	return sim.config_data.fuel_service_time if sim.config_data != null else RaceSimulator.DEFAULT_FUEL_SERVICE_TIME


func _cfg_pit_tap_enabled() -> bool:
	return sim.config_data.pit_tap_enabled if sim.config_data != null else RaceSimulator.DEFAULT_PIT_TAP_ENABLED


func _cfg_pit_tap_ring_time() -> float:
	return sim.config_data.pit_tap_ring_time if sim.config_data != null else RaceSimulator.DEFAULT_PIT_TAP_RING_TIME


func _cfg_pit_tap_window() -> float:
	return sim.config_data.pit_tap_window if sim.config_data != null else RaceSimulator.DEFAULT_PIT_TAP_WINDOW


func get_pit_tap_kart() -> Kart:
	if not sim._pit_tap_open or sim._pit_tap_kart == null or not is_instance_valid(sim._pit_tap_kart):
		return null
	return sim._pit_tap_kart


func get_pit_tap_progress() -> float:
	var ring_time: float = _cfg_pit_tap_ring_time()
	if ring_time <= 0.0:
		return 0.0
	return sim._pit_tap_elapsed / ring_time


func get_pit_tap_window_fraction() -> float:
	var ring_time: float = _cfg_pit_tap_ring_time()
	if ring_time <= 0.0:
		return 0.0
	return _cfg_pit_tap_window() / ring_time


func try_pit_tap() -> bool:
	var kart: Kart = get_pit_tap_kart()
	if kart == null or kart.state != GameEnums.GuideState.PIT_STOP:
		return false
	sim._pit_tap_open = false
	if absf(sim._pit_tap_elapsed - _cfg_pit_tap_ring_time()) > _cfg_pit_tap_window():
		GameEvents.PitTapResolved.emit(kart, false)
		return false
	var remaining: int = _remaining_pit_services(kart)
	if (remaining & RaceSimulator.PIT_SERVICE_FUEL) != 0:
		sim._fuel_queue.erase(kart)
		if sim._fuel_servicing == kart:
			sim._fuel_servicing = null
		sim._fuel_service_timer = 0.0
		kart.pit_services_done = kart.pit_services_done | RaceSimulator.PIT_SERVICE_FUEL
	if (remaining & RaceSimulator.PIT_SERVICE_TYRES) != 0:
		sim._tyre_queue.erase(kart)
		if sim._tyre_servicing == kart:
			sim._tyre_servicing = null
		sim._tyre_service_timer = 0.0
		kart.pit_services_done = kart.pit_services_done | RaceSimulator.PIT_SERVICE_TYRES
	_finish_pit_stop(kart)
	GameEvents.PitTapResolved.emit(kart, true)
	return true


func _clear_pit_tap_for(kart: Kart) -> void:
	if sim._pit_tap_kart == null:
		return
	if kart == null or sim._pit_tap_kart == kart or not is_instance_valid(sim._pit_tap_kart):
		sim._pit_tap_kart = null
		sim._pit_tap_open = false


func _cfg_pit_lane_speed_factor() -> float:
	return sim.config_data.pit_lane_speed_factor if sim.config_data != null else RaceSimulator.DEFAULT_PIT_LANE_SPEED_FACTOR


func _cfg_pass_kerb_allowance() -> float:
	return maxf(0.0, sim.config_data.pass_kerb_allowance) if sim.config_data != null else RaceSimulator.DEFAULT_PASS_KERB_ALLOWANCE


func _cfg_empty_fuel_crawl_factor() -> float:
	return sim.config_data.empty_fuel_crawl_factor if sim.config_data != null else RaceSimulator.DEFAULT_EMPTY_FUEL_CRAWL_FACTOR


func _cfg_tyre_wear_trigger() -> float:
	return sim.config_data.tyre_wear_trigger if sim.config_data != null else RaceSimulator.DEFAULT_TYRE_WEAR_TRIGGER


func _cfg_tyre_service_time() -> float:
	return sim.config_data.tyre_service_time if sim.config_data != null else RaceSimulator.DEFAULT_TYRE_SERVICE_TIME


func _cfg_pit_merge_cooldown() -> float:
	return sim.config_data.pit_merge_cooldown if sim.config_data != null else RaceSimulator.DEFAULT_PIT_MERGE_COOLDOWN


func _cfg_service_mode() -> int:
	return sim.config_data.service_mode if sim.config_data != null else RaceSimulator.DEFAULT_SERVICE_MODE


func _cfg_topup_floor() -> float:
	return sim.config_data.topup_floor if sim.config_data != null else RaceSimulator.DEFAULT_TOPUP_FLOOR


func _cfg_pit_entry_check_distance() -> float:
	return sim.config_data.pit_entry_check_distance if sim.config_data != null else RaceSimulator.DEFAULT_PIT_ENTRY_CHECK_DISTANCE
