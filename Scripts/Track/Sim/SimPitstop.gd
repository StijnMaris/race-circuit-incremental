class_name SimPitstop
extends RefCounted

const EXTRA_CREW_TIME_FACTOR: float = 0.75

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


func pit_lane_lateral(lane: float, stop_lane: float) -> float:
	var box_t: float = clampf(1.0 - absf(lane - stop_lane) / RaceSimulator.PIT_BOX_SLIDE_DISTANCE, 0.0, 1.0)
	return lerpf(sim.pit_lane_offset, sim.pit_box_offset, box_t)


func _kart_lane_lateral(kart: Kart, lane: float) -> float:
	if _pit_slot(kart) >= _first_waiting_slot():
		return sim.pit_lane_offset
	return pit_lane_lateral(lane, pit_stop_lane(kart))


func _nearest_lap_delta(from_distance: float, to_distance: float) -> float:
	if sim.lap_length <= 0.0:
		return to_distance - from_distance
	return fposmod(to_distance - from_distance + sim.lap_length * 0.5, sim.lap_length) - sim.lap_length * 0.5


func _pit_entry_lateral_at(kart: Kart, distance: float) -> float:
	var lane: float = lane_d(distance)
	if lane <= pit_lane_length():
		return _kart_lane_lateral(kart, lane)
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
		return _kart_lane_lateral(kart, lane)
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
	if not _needs_pit_service(kart) or _entry_slot(_services_wanted(kart)) < 0:
		return false
	if _in_pit_entry_window(kart):
		return true
	var ramp_start_d: float = pit_entry_ramp_start(absf(sim.pit_lane_offset - sim.cruise_line_v(kart, pit_lane_start())))
	return fposmod(ramp_start_d - kart.distance_along_track, sim.lap_length) <= lookahead


func pit_capacity() -> int:
	return int(floorf(sim.pit_box_distance / RaceSimulator.PIT_QUEUE_SPACING)) + 1


func boxes_per_service() -> int:
	@warning_ignore("integer_division")
	var room: int = maxi(1, pit_capacity() / 2)
	return clampi(sim.pit_boxes_per_service, 1, room)


func _open_tyre_boxes() -> int:
	return mini(get_pit_bay_count(RaceSimulator.PIT_SERVICE_TYRES), boxes_per_service())


func _open_fuel_boxes() -> int:
	return mini(get_pit_bay_count(RaceSimulator.PIT_SERVICE_FUEL), boxes_per_service())


func _first_waiting_slot() -> int:
	return boxes_per_service() + _open_fuel_boxes()


func _multi_box_slot() -> int:
	if get_multi_bay_count() <= 0:
		return -1
	return boxes_per_service() - _open_tyre_boxes()


func box_services(slot: int) -> int:
	if slot < 0:
		return 0
	var per_service: int = boxes_per_service()
	if slot >= per_service:
		return RaceSimulator.PIT_SERVICE_FUEL if slot < _first_waiting_slot() else 0
	if slot < per_service - _open_tyre_boxes():
		return 0
	if slot == _multi_box_slot():
		return RaceSimulator.PIT_SERVICE_TYRES | RaceSimulator.PIT_SERVICE_FUEL
	return RaceSimulator.PIT_SERVICE_TYRES


func _pit_slot(kart: Kart) -> int:
	return int(sim._pit_slot_of.get(kart, 0))


func _slot_lane(slot: int) -> float:
	return sim.pit_box_distance - float(slot) * RaceSimulator.PIT_QUEUE_SPACING


func _used_slots() -> Dictionary:
	var used: Dictionary = {}
	for other in sim._pit_slot_of.keys():
		var holder: Kart = other as Kart
		var slot: int = int(sim._pit_slot_of[other])
		if holder.state == GameEnums.GuideState.PIT_EXIT and lane_d(holder.body_distance_along_track) > _slot_lane(slot) + RaceSimulator.PIT_BOX_SLIDE_DISTANCE:
			continue
		used[slot] = true
	return used


func _free_box(service_bit: int, needs_both: bool, from_lane: float) -> int:
	var used: Dictionary = _used_slots()
	var multi: int = _multi_box_slot()
	if needs_both and multi >= 0 and not used.has(multi) and _slot_lane(multi) >= from_lane - 0.5:
		return multi
	var fallback: int = -1
	for slot in range(_first_waiting_slot()):
		if used.has(slot) or (box_services(slot) & service_bit) == 0 or _slot_lane(slot) < from_lane - 0.5:
			continue
		if slot != multi:
			return slot
		fallback = slot
	return fallback


func _free_waiting_slot() -> int:
	var used: Dictionary = _used_slots()
	for slot in range(_first_waiting_slot(), pit_capacity()):
		if not used.has(slot):
			return slot
	return -1


func _next_service_bit(services: int) -> int:
	if (services & RaceSimulator.PIT_SERVICE_FUEL) != 0:
		return RaceSimulator.PIT_SERVICE_FUEL
	return services & RaceSimulator.PIT_SERVICE_TYRES


func _services_wanted(kart: Kart) -> int:
	var wanted: int = 0
	if kart.fuel <= _cfg_fuel_trigger_threshold():
		wanted |= RaceSimulator.PIT_SERVICE_FUEL
	if kart.tyre_condition <= (100.0 - _cfg_tyre_wear_trigger()):
		wanted |= RaceSimulator.PIT_SERVICE_TYRES
	return wanted


func _has_waiting_karts() -> bool:
	for kart in sim._pit_order:
		if _pit_slot(kart) >= _first_waiting_slot():
			return true
	return false


func _entry_slot(services: int) -> int:
	if not _has_waiting_karts():
		var both: int = RaceSimulator.PIT_SERVICE_FUEL | RaceSimulator.PIT_SERVICE_TYRES
		var box: int = _free_box(_next_service_bit(services), services == both, -INF)
		if box >= 0:
			return box
	return _free_waiting_slot()


func _is_stranded(kart: Kart, service_bit: int) -> bool:
	for slot in range(_first_waiting_slot()):
		if (box_services(slot) & service_bit) != 0 and _slot_lane(slot) >= _slot_lane(_pit_slot(kart)) - 0.5:
			return false
	return true


func _assign_pit_boxes() -> void:
	var line_blocked: bool = false
	var both: int = RaceSimulator.PIT_SERVICE_FUEL | RaceSimulator.PIT_SERVICE_TYRES
	for kart in sim._pit_order:
		if sim._pit_jobs.has(kart):
			continue
		var remaining: int = _remaining_pit_services(kart)
		var slot: int = _pit_slot(kart)
		var waiting: bool = slot >= _first_waiting_slot()
		if remaining == 0 or (box_services(slot) & remaining) != 0:
			continue
		if not (waiting and line_blocked):
			var box: int = _free_box(_next_service_bit(remaining), remaining == both, _slot_lane(slot))
			if box >= 0:
				sim._pit_slot_of[kart] = box
				continue
		if waiting:
			line_blocked = true
			var spot: int = _free_waiting_slot()
			if spot >= 0 and spot < slot:
				sim._pit_slot_of[kart] = spot


func pit_stop_lane(kart: Kart) -> float:
	return _slot_lane(_pit_slot(kart))


func pit_approach_speed(kart: Kart, lane: float, stop_lane: float) -> float:
	return minf(_pit_lane_speed(kart), sqrt(2.0 * sim._eff_braking(kart) * _distance_to_stop(lane, stop_lane)))


func _distance_to_stop(lane: float, stop_lane: float) -> float:
	var ahead: float = stop_lane - lane
	if lane > pit_lane_length():
		ahead += sim.lap_length
	return maxf(ahead, 0.0)


func guide_speed_limit(kart: Kart, delta_time: float) -> float:
	return _distance_to_stop(lane_d(kart.distance_along_track), pit_stop_lane(kart)) / delta_time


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
	var needed: int = _services_wanted(kart)
	if needed == 0:
		return
	var slot: int = _entry_slot(needed)
	if slot < 0:
		return
	sim._pit_order.append(kart)
	sim._pit_slot_of[kart] = slot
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
	_tick_pit_job(kart, delta_time)
	if sim._pit_jobs.has(kart):
		return
	if _remaining_pit_services(kart) == 0:
		_finish_pit_stop(kart)
		return
	_try_start_next_pit_service(kart)


func _tick_pit_job(kart: Kart, delta_time: float) -> void:
	if not sim._pit_jobs.has(kart):
		return
	var job: Dictionary = sim._pit_jobs[kart]
	for service_bit in job.keys():
		job[service_bit] = maxf(0.0, float(job[service_bit]) - delta_time)
		if float(job[service_bit]) <= 0.0:
			_complete_pit_service(kart, int(service_bit))


func _complete_pit_service(kart: Kart, service_bit: int) -> void:
	if kart == null:
		return
	kart.pit_services_done = kart.pit_services_done | service_bit
	if not sim._pit_jobs.has(kart):
		return
	var job: Dictionary = sim._pit_jobs[kart]
	job.erase(service_bit)
	if job.is_empty():
		sim._pit_jobs.erase(kart)


func add_pit_bays(service_bit: int, delta: int) -> void:
	if service_bit != RaceSimulator.PIT_SERVICE_FUEL and service_bit != RaceSimulator.PIT_SERVICE_TYRES:
		return
	sim._pit_bay_count[service_bit] = maxi(1, get_pit_bay_count(service_bit) + delta)


func get_pit_bay_count(service_bit: int) -> int:
	return int(sim._pit_bay_count.get(service_bit, 0))


func add_multi_bays(delta: int) -> void:
	sim._multi_bay_count = clampi(sim._multi_bay_count + delta, 0, 1)


func get_multi_bay_count() -> int:
	return int(sim._multi_bay_count)


func multiply_pit_service_time(service_bit: int, factor: float) -> void:
	if service_bit != RaceSimulator.PIT_SERVICE_FUEL and service_bit != RaceSimulator.PIT_SERVICE_TYRES:
		return
	var current: float = float(sim._pit_service_time_mult.get(service_bit, 1.0))
	sim._pit_service_time_mult[service_bit] = maxf(current * factor, 0.05)


func _service_total_time(service_bit: int) -> float:
	var base: float = _cfg_fuel_service_time() if service_bit == RaceSimulator.PIT_SERVICE_FUEL else _cfg_tyre_service_time()
	var extra_crews: int = maxi(0, get_pit_bay_count(service_bit) - boxes_per_service())
	var crew_factor: float = pow(EXTRA_CREW_TIME_FACTOR, float(extra_crews))
	return maxf(base * crew_factor * float(sim._pit_service_time_mult.get(service_bit, 1.0)), 0.001)


func _is_serviced(kart: Kart) -> bool:
	return sim._pit_jobs.has(kart)


func is_pit_service_active(kart: Kart, service_bit: int) -> bool:
	return sim._pit_jobs.has(kart) and (sim._pit_jobs[kart] as Dictionary).has(service_bit)


func get_pit_service_remaining(kart: Kart, service_bit: int) -> float:
	if not is_pit_service_active(kart, service_bit):
		return -1.0
	return float(sim._pit_jobs[kart][service_bit])


func get_pit_service_progress(kart: Kart, service_bit: int) -> float:
	if not is_pit_service_active(kart, service_bit):
		return 0.0
	var total: float = _service_total_time(service_bit)
	return clampf(1.0 - float(sim._pit_jobs[kart][service_bit]) / total, 0.0, 1.0)


func _finish_pit_stop(kart: Kart, perfect: bool = false) -> void:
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
	sim._pit_jobs.erase(kart)
	_clear_pit_tap_for(kart)
	kart.start_new_stint()
	kart.guide_speed = 0.0
	kart.state = GameEnums.GuideState.PIT_EXIT
	if serviced != 0:
		GameEvents.PitStopFinished.emit(kart, perfect)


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
	var offered: int = box_services(_pit_slot(kart))
	if _pit_slot(kart) == _multi_box_slot():
		var topup: int = _multi_bay_topup(kart)
		kart.pit_services_needed |= topup
		remaining |= topup
	var services: int = remaining & offered
	if services == 0 and _is_stranded(kart, _next_service_bit(remaining)):
		services = remaining
	if services == 0:
		return false
	_start_pit_job(kart, services)
	return true


func _multi_bay_topup(kart: Kart) -> int:
	var topup: int = 0
	if (kart.pit_services_needed & RaceSimulator.PIT_SERVICE_FUEL) == 0 and kart.fuel <= _cfg_topup_floor():
		topup |= RaceSimulator.PIT_SERVICE_FUEL
	if (kart.pit_services_needed & RaceSimulator.PIT_SERVICE_TYRES) == 0 and kart.tyre_condition <= _cfg_topup_floor():
		topup |= RaceSimulator.PIT_SERVICE_TYRES
	return topup


func _start_pit_job(kart: Kart, services: int) -> void:
	var job: Dictionary = {}
	for service_bit in [RaceSimulator.PIT_SERVICE_FUEL, RaceSimulator.PIT_SERVICE_TYRES]:
		if (services & service_bit) != 0:
			job[service_bit] = _service_total_time(service_bit)
	sim._pit_jobs[kart] = job
	if _cfg_pit_tap_enabled() and sim._pit_tap_kart != kart:
		sim._pit_tap_kart = kart
		sim._pit_tap_elapsed = 0.0
		sim._pit_tap_open = true
	_apply_topup_extra(kart, services)


func _apply_topup_extra(kart: Kart, services: int) -> void:
	if _cfg_service_mode() != 1 or services != RaceSimulator.PIT_SERVICE_FUEL:
		return
	if kart.tyre_condition <= _cfg_topup_floor():
		kart.pit_services_needed |= RaceSimulator.PIT_SERVICE_TYRES


func _prune_pit_queues() -> void:
	for order_index in range(sim._pit_order.size() - 1, -1, -1):
		if not _is_waiting_for_station(sim._pit_order[order_index]):
			sim._pit_order.remove_at(order_index)
	for other in sim._pit_jobs.keys():
		var serving: Kart = other as Kart
		if serving == null or not is_instance_valid(serving) or serving.state != GameEnums.GuideState.PIT_STOP:
			sim._pit_jobs.erase(other)
	var tap_kart: Kart = sim._pit_tap_kart
	if tap_kart != null and (not is_instance_valid(tap_kart) or tap_kart.state != GameEnums.GuideState.PIT_STOP):
		sim._pit_tap_kart = null
		sim._pit_tap_open = false
	_release_left_slots()
	_assign_pit_boxes()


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
	for service_bit in [RaceSimulator.PIT_SERVICE_FUEL, RaceSimulator.PIT_SERVICE_TYRES]:
		if (remaining & service_bit) != 0:
			_complete_pit_service(kart, service_bit)
	_finish_pit_stop(kart, true)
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
