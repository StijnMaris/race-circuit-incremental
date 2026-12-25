class_name SimPitstop
extends RefCounted

var sim: RaceSimulator


func _init(owner: RaceSimulator) -> void:
	sim = owner
	_layout_pit_servers(0, 0, 0, get_pit_bay_count(RaceSimulator.PIT_SERVICE_FUEL), get_pit_bay_count(RaceSimulator.PIT_SERVICE_TYRES), get_multi_bay_count())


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


func pit_lane_lateral(lane: float, stop_lane: float) -> float:
	var box_t: float = clampf(1.0 - absf(lane - stop_lane) / RaceSimulator.PIT_BOX_SLIDE_DISTANCE, 0.0, 1.0)
	return lerpf(sim.pit_lane_offset, sim.pit_box_offset, box_t)


func _nearest_lap_delta(from_distance: float, to_distance: float) -> float:
	if sim.lap_length <= 0.0:
		return to_distance - from_distance
	return fposmod(to_distance - from_distance + sim.lap_length * 0.5, sim.lap_length) - sim.lap_length * 0.5


func _pit_entry_lateral_at(kart: Kart, distance: float) -> float:
	var lane: float = lane_d(distance)
	if lane <= pit_lane_length():
		return pit_lane_lateral(lane, pit_stop_lane(kart))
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
		return pit_lane_lateral(lane, pit_stop_lane(kart))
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
	var is_sport: bool = sim._is_sport_class(kart)
	var tank_laps: float = _fuel_tank_laps(is_sport)
	var tyre_laps: float = _tyre_life_laps(is_sport)
	var fuel_span: float = maxf(tank_laps * sim.training.fuel_range * sim.lap_length, 0.001)
	kart.fuel = clampf(kart.fuel - (100.0 / fuel_span) * travelled, 0.0, 100.0)
	var curvature: float = absf(slice.curvature) if slice != null else 0.0
	var tyre_span: float = maxf(tyre_laps * sim.lap_length, 0.001)
	var tyre_wear: float = (100.0 / tyre_span) * travelled * (1.0 + curvature * 10.0) / kart.tyre_care
	kart.tyre_condition = clampf(kart.tyre_condition - tyre_wear, 0.0, 100.0)


func _check_pit_entry(kart: Kart) -> void:
	if _needs_pit_service(kart) and _in_pit_entry_window(kart):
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
	var config: ConfigData = sim.config_data
	if config == null:
		return kart.fuel <= RaceSimulator.DEFAULT_FUEL_TRIGGER_THRESHOLD or kart.tyre_condition <= (100.0 - RaceSimulator.DEFAULT_TYRE_WEAR_TRIGGER)
	return kart.fuel <= config.fuel_trigger_threshold or kart.tyre_condition <= (100.0 - config.tyre_wear_trigger)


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
	return int(sim._pit_slot_of.get(kart, 0))


func _free_slot_index() -> int:
	var used: Dictionary = {}
	for other in sim._pit_slot_of.keys():
		used[int(sim._pit_slot_of[other])] = true
	for index in range(pit_capacity()):
		if not used.has(index):
			return index
	return -1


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


func _is_in_pit_lane(kart: Kart) -> bool:
	return kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP or kart.state == GameEnums.GuideState.PIT_EXIT


func is_parked_pit_pair(kart_a: Kart, kart_b: Kart) -> bool:
	if not _is_in_pit_lane(kart_a) or not _is_in_pit_lane(kart_b):
		return false
	return kart_a.state == GameEnums.GuideState.PIT_STOP or kart_b.state == GameEnums.GuideState.PIT_STOP


func _enter_pit_lane(kart: Kart) -> void:
	if kart == null:
		return
	var needs_fuel: bool = kart.fuel <= _cfg_fuel_trigger_threshold()
	var needs_tyres: bool = kart.tyre_condition <= (100.0 - _cfg_tyre_wear_trigger())
	if not needs_fuel and not needs_tyres:
		return
	if sim._pit_order.size() >= pit_capacity():
		return
	var slot: int = _pit_slot(kart) if sim._pit_slot_of.has(kart) else _free_slot_index()
	if slot < 0:
		return
	sim._pit_order.append(kart)
	sim._pit_slot_of[kart] = slot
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
	return maxf(kart.top_speed * kart.speed_multiplier, 0.0) * _cfg_pit_lane_speed_factor() * sim.training.pit_speed


func _update_pit_stop(kart: Kart, delta_time: float) -> void:
	if kart == null:
		return
	if sim._pit_tap_open and sim._pit_tap_kart == kart:
		sim._pit_tap_elapsed += delta_time
		if sim._pit_tap_elapsed > _cfg_pit_tap_ring_time() + _cfg_pit_tap_window():
			sim._pit_tap_open = false
			GameEvents.PitTapResolved.emit(kart, false)
	_tick_pit_servers(kart, delta_time)
	if _is_serviced(kart):
		return
	if _remaining_pit_services(kart) == 0:
		_finish_pit_stop(kart)
		return
	_try_start_next_pit_service(kart)


func _tick_pit_servers(kart: Kart, delta_time: float) -> void:
	for index in range(sim._pit_servers.size()):
		var server: Dictionary = sim._pit_servers[index]
		if server["kart"] != kart:
			continue
		var remaining: Dictionary = server["remaining"]
		for service_bit in remaining.keys():
			var left: float = maxf(0.0, float(remaining[service_bit]) - delta_time)
			remaining[service_bit] = left
			if left <= 0.0:
				_complete_pit_service(kart, int(service_bit))


func _complete_pit_service(kart: Kart, service_bit: int) -> void:
	if kart == null:
		return
	kart.pit_services_done = kart.pit_services_done | service_bit
	var index: int = _server_index_for(kart, service_bit)
	if index >= 0:
		_release_server_service(index, service_bit)


func _release_server_service(index: int, service_bit: int) -> void:
	var server: Dictionary = sim._pit_servers[index]
	server["services"] = int(server["services"]) & ~service_bit
	var remaining: Dictionary = server["remaining"]
	remaining.erase(service_bit)
	if int(server["services"]) == 0:
		server["kart"] = null


func _free_servers_for_kart(kart: Kart) -> void:
	if kart == null:
		return
	for index in range(sim._pit_servers.size()):
		var server: Dictionary = sim._pit_servers[index]
		if server["kart"] != kart:
			continue
		server["kart"] = null
		server["services"] = 0
		(server["remaining"] as Dictionary).clear()


func add_pit_bays(service_bit: int, delta: int) -> void:
	if service_bit != RaceSimulator.PIT_SERVICE_FUEL and service_bit != RaceSimulator.PIT_SERVICE_TYRES:
		return
	var fuel_bays: int = get_pit_bay_count(RaceSimulator.PIT_SERVICE_FUEL)
	var tyre_bays: int = get_pit_bay_count(RaceSimulator.PIT_SERVICE_TYRES)
	var multi_bays: int = get_multi_bay_count()
	var current: int = fuel_bays if service_bit == RaceSimulator.PIT_SERVICE_FUEL else tyre_bays
	var target: int = clampi(current + delta, 1, pit_capacity())
	if target == current:
		return
	var new_fuel: int = target if service_bit == RaceSimulator.PIT_SERVICE_FUEL else fuel_bays
	var new_tyre: int = target if service_bit == RaceSimulator.PIT_SERVICE_TYRES else tyre_bays
	_layout_pit_servers(fuel_bays, tyre_bays, multi_bays, new_fuel, new_tyre, multi_bays)


func get_pit_bay_count(service_bit: int) -> int:
	return int(sim._pit_bay_count.get(service_bit, 0))


func add_multi_bays(delta: int) -> void:
	var current: int = get_multi_bay_count()
	var target: int = clampi(current + delta, 0, 1)
	if target == current:
		return
	var fuel_bays: int = get_pit_bay_count(RaceSimulator.PIT_SERVICE_FUEL)
	var tyre_bays: int = get_pit_bay_count(RaceSimulator.PIT_SERVICE_TYRES)
	_layout_pit_servers(fuel_bays, tyre_bays, current, fuel_bays, tyre_bays, target)


func get_multi_bay_count() -> int:
	return int(sim._multi_bay_count)


func multiply_pit_service_time(service_bit: int, factor: float) -> void:
	if service_bit != RaceSimulator.PIT_SERVICE_FUEL and service_bit != RaceSimulator.PIT_SERVICE_TYRES:
		return
	var current: float = float(sim._pit_service_time_mult.get(service_bit, 1.0))
	sim._pit_service_time_mult[service_bit] = maxf(current * factor, 0.05)


func _layout_pit_servers(fuel_bays: int, tyre_bays: int, multi_bays: int, new_fuel: int, new_tyre: int, new_multi: int) -> void:
	var fuel_servers: Array = sim._pit_servers.slice(0, fuel_bays)
	var tyre_servers: Array = sim._pit_servers.slice(fuel_bays, fuel_bays + tyre_bays)
	var multi_servers: Array = sim._pit_servers.slice(fuel_bays + tyre_bays, fuel_bays + tyre_bays + multi_bays)
	fuel_servers = _resize_bay_list(fuel_servers, new_fuel, false)
	tyre_servers = _resize_bay_list(tyre_servers, new_tyre, false)
	multi_servers = _resize_bay_list(multi_servers, new_multi, true)
	sim._pit_servers = fuel_servers + tyre_servers + multi_servers
	sim._pit_bay_count[RaceSimulator.PIT_SERVICE_FUEL] = fuel_servers.size()
	sim._pit_bay_count[RaceSimulator.PIT_SERVICE_TYRES] = tyre_servers.size()
	sim._multi_bay_count = multi_servers.size()


func _resize_bay_list(servers: Array, target: int, multi: bool) -> Array:
	while servers.size() < target:
		servers.append({"kart": null, "services": 0, "remaining": {}, "multi": multi})
	while servers.size() > target:
		var tail: Dictionary = servers[servers.size() - 1]
		if tail["kart"] != null:
			break
		servers.pop_back()
	return servers


func _bay_accepts(index: int, service_bit: int) -> bool:
	var fuel_bays: int = get_pit_bay_count(RaceSimulator.PIT_SERVICE_FUEL)
	if index < fuel_bays:
		return service_bit == RaceSimulator.PIT_SERVICE_FUEL
	if index < fuel_bays + get_pit_bay_count(RaceSimulator.PIT_SERVICE_TYRES):
		return service_bit == RaceSimulator.PIT_SERVICE_TYRES
	return bool((sim._pit_servers[index] as Dictionary).get("multi", false))


func _free_bay_index(service_bit: int) -> int:
	for index in range(sim._pit_servers.size()):
		if not _bay_accepts(index, service_bit):
			continue
		var server: Dictionary = sim._pit_servers[index]
		if server["kart"] == null and not bool(server.get("multi", false)):
			return index
	for index in range(sim._pit_servers.size()):
		if not _bay_accepts(index, service_bit):
			continue
		if (sim._pit_servers[index] as Dictionary)["kart"] == null:
			return index
	return -1


func _free_multi_bay_index() -> int:
	for index in range(sim._pit_servers.size()):
		var server: Dictionary = sim._pit_servers[index]
		if not bool(server.get("multi", false)):
			continue
		if server["kart"] == null:
			return index
	return -1


func _server_index_for(kart: Kart, service_bit: int) -> int:
	if kart == null:
		return -1
	for index in range(sim._pit_servers.size()):
		var server: Dictionary = sim._pit_servers[index]
		if server["kart"] != kart:
			continue
		if (int(server["services"]) & service_bit) != 0:
			return index
	return -1


func _is_serviced(kart: Kart) -> bool:
	if kart == null:
		return false
	for index in range(sim._pit_servers.size()):
		if (sim._pit_servers[index] as Dictionary)["kart"] == kart:
			return true
	return false


func _service_total_time(service_bit: int) -> float:
	var base: float = _cfg_fuel_service_time() if service_bit == RaceSimulator.PIT_SERVICE_FUEL else _cfg_tyre_service_time()
	return maxf(base * float(sim._pit_service_time_mult.get(service_bit, 1.0)), 0.001)


func is_pit_service_active(kart: Kart, service_bit: int) -> bool:
	return _server_index_for(kart, service_bit) >= 0


func get_pit_service_remaining(kart: Kart, service_bit: int) -> float:
	var index: int = _server_index_for(kart, service_bit)
	if index < 0:
		return -1.0
	var remaining: Dictionary = (sim._pit_servers[index] as Dictionary)["remaining"]
	return float(remaining.get(service_bit, 0.0))


func get_pit_service_progress(kart: Kart, service_bit: int) -> float:
	var index: int = _server_index_for(kart, service_bit)
	if index < 0:
		return 0.0
	var remaining: Dictionary = (sim._pit_servers[index] as Dictionary)["remaining"]
	var total: float = _service_total_time(service_bit)
	if total <= 0.0:
		return 1.0
	return clampf(1.0 - float(remaining.get(service_bit, 0.0)) / total, 0.0, 1.0)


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
	if _is_serviced(kart):
		return true
	if not is_parked_at_stop(kart):
		return false
	var remaining: int = _remaining_pit_services(kart)
	var both: int = RaceSimulator.PIT_SERVICE_FUEL | RaceSimulator.PIT_SERVICE_TYRES
	var multi_index: int = _free_multi_bay_index()
	if multi_index >= 0 and (remaining | _multi_bay_topup(kart)) == both and _heads_needed_queues(kart, remaining):
		kart.pit_services_needed = both
		_start_multi_service(kart, multi_index, both)
		return true
	if (remaining & RaceSimulator.PIT_SERVICE_FUEL) != 0 and _station_available(sim._fuel_queue, RaceSimulator.PIT_SERVICE_FUEL, kart):
		_start_pit_service(kart, RaceSimulator.PIT_SERVICE_FUEL)
		return true
	if (remaining & RaceSimulator.PIT_SERVICE_TYRES) != 0 and _station_available(sim._tyre_queue, RaceSimulator.PIT_SERVICE_TYRES, kart):
		_start_pit_service(kart, RaceSimulator.PIT_SERVICE_TYRES)
		return true
	return false


func _multi_bay_topup(kart: Kart) -> int:
	var topup: int = 0
	if (kart.pit_services_needed & RaceSimulator.PIT_SERVICE_FUEL) == 0 and kart.fuel <= _cfg_topup_floor():
		topup |= RaceSimulator.PIT_SERVICE_FUEL
	if (kart.pit_services_needed & RaceSimulator.PIT_SERVICE_TYRES) == 0 and kart.tyre_condition <= _cfg_topup_floor():
		topup |= RaceSimulator.PIT_SERVICE_TYRES
	return topup


func _heads_needed_queues(kart: Kart, remaining: int) -> bool:
	if (remaining & RaceSimulator.PIT_SERVICE_FUEL) != 0 and not _queue_head(sim._fuel_queue, kart):
		return false
	return (remaining & RaceSimulator.PIT_SERVICE_TYRES) == 0 or _queue_head(sim._tyre_queue, kart)


func _queue_head(queue: Array[Kart], kart: Kart) -> bool:
	if queue.is_empty():
		return true
	return queue[0] == kart


func _station_available(queue: Array[Kart], service_bit: int, kart: Kart) -> bool:
	if _free_bay_index(service_bit) < 0:
		return false
	return _queue_head(queue, kart)


func _start_multi_service(kart: Kart, index: int, service_bits: int) -> void:
	if kart == null or index < 0:
		return
	var server: Dictionary = sim._pit_servers[index]
	server["kart"] = kart
	server["services"] = int(server["services"]) | service_bits
	var remaining: Dictionary = server["remaining"]
	if (service_bits & RaceSimulator.PIT_SERVICE_FUEL) != 0:
		remaining[RaceSimulator.PIT_SERVICE_FUEL] = _service_total_time(RaceSimulator.PIT_SERVICE_FUEL)
		sim._fuel_queue.erase(kart)
	if (service_bits & RaceSimulator.PIT_SERVICE_TYRES) != 0:
		remaining[RaceSimulator.PIT_SERVICE_TYRES] = _service_total_time(RaceSimulator.PIT_SERVICE_TYRES)
		sim._tyre_queue.erase(kart)
	if _cfg_pit_tap_enabled() and sim._pit_tap_kart != kart:
		sim._pit_tap_kart = kart
		sim._pit_tap_elapsed = 0.0
		sim._pit_tap_open = true


func _start_pit_service(kart: Kart, service_bit: int) -> void:
	if kart == null:
		return
	var index: int = _free_bay_index(service_bit)
	if index < 0:
		return
	var server: Dictionary = sim._pit_servers[index]
	server["kart"] = kart
	server["services"] = int(server["services"]) | service_bit
	var remaining: Dictionary = server["remaining"]
	remaining[service_bit] = _service_total_time(service_bit)
	if service_bit == RaceSimulator.PIT_SERVICE_FUEL:
		sim._fuel_queue.erase(kart)
	else:
		sim._tyre_queue.erase(kart)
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
			if not sim._tyre_queue.has(kart) and not is_pit_service_active(kart, RaceSimulator.PIT_SERVICE_TYRES):
				sim._tyre_queue.append(kart)
	else:
		if kart.fuel <= floor_value and (kart.pit_services_needed & RaceSimulator.PIT_SERVICE_FUEL) == 0:
			kart.pit_services_needed = kart.pit_services_needed | RaceSimulator.PIT_SERVICE_FUEL
			if not sim._fuel_queue.has(kart) and not is_pit_service_active(kart, RaceSimulator.PIT_SERVICE_FUEL):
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
	for index in range(sim._pit_servers.size()):
		var server: Dictionary = sim._pit_servers[index]
		var serving: Kart = server["kart"]
		if serving == null:
			continue
		if not is_instance_valid(serving) or serving.state != GameEnums.GuideState.PIT_STOP:
			server["kart"] = null
			server["services"] = 0
			(server["remaining"] as Dictionary).clear()
	var tap_kart: Kart = sim._pit_tap_kart
	if tap_kart != null and (not is_instance_valid(tap_kart) or tap_kart.state != GameEnums.GuideState.PIT_STOP):
		sim._pit_tap_kart = null
		sim._pit_tap_open = false
	_release_left_slots()


func _release_left_slots() -> void:
	for other in sim._pit_slot_of.keys():
		var parked: Kart = other as Kart
		if parked == null or not is_instance_valid(parked) or not sim.karts.has(parked):
			sim._pit_slot_of.erase(other)
			continue
		if parked.state != GameEnums.GuideState.PIT_ENTRY and parked.state != GameEnums.GuideState.PIT_STOP and parked.state != GameEnums.GuideState.PIT_EXIT:
			sim._pit_slot_of.erase(other)
			continue
		if parked.state == GameEnums.GuideState.PIT_EXIT and lane_d(parked.body_distance_along_track) > pit_lane_length():
			sim._pit_slot_of.erase(other)


func _is_waiting_for_station(kart: Kart) -> bool:
	if kart == null or not is_instance_valid(kart) or not sim.karts.has(kart):
		return false
	return kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP


func _fuel_tank_laps(is_sport: bool) -> float:
	if sim.config_data != null:
		return sim.config_data.fuel_tank_laps_sport if is_sport else sim.config_data.fuel_tank_laps_rental
	return RaceSimulator.DEFAULT_FUEL_TANK_LAPS_SPORT if is_sport else RaceSimulator.DEFAULT_FUEL_TANK_LAPS_RENTAL


func _tyre_life_laps(is_sport: bool) -> float:
	if sim.config_data != null:
		return sim.config_data.tyre_life_laps_sport if is_sport else sim.config_data.tyre_life_laps_rental
	return RaceSimulator.DEFAULT_TYRE_LIFE_LAPS_SPORT if is_sport else RaceSimulator.DEFAULT_TYRE_LIFE_LAPS_RENTAL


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
		_complete_pit_service(kart, RaceSimulator.PIT_SERVICE_FUEL)
	if (remaining & RaceSimulator.PIT_SERVICE_TYRES) != 0:
		sim._tyre_queue.erase(kart)
		_complete_pit_service(kart, RaceSimulator.PIT_SERVICE_TYRES)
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
