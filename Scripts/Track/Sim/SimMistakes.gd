class_name SimMistakes
extends RefCounted

var sim: RaceSimulator


func _init(owner: RaceSimulator) -> void:
	sim = owner


func _active_mistake_type(kart: Kart) -> int:
	if kart == null:
		return int(GameEnums.MistakeType.NONE)
	return int(sim._mistake_types.get(kart, GameEnums.MistakeType.NONE))


func _is_spinning(kart: Kart) -> bool:
	return kart != null and kart.state == GameEnums.GuideState.SPIN_RECOVERY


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
	return int(GameEnums.MistakeType.RUNNING_WIDE)


func _boost_speed_ratio(kart: Kart, slice: TrackSlice) -> float:
	if kart == null or slice == null:
		return 0.0
	var grip_scale: float = sqrt(clampf(sim._eff_grip(kart) / RaceSimulator.REFERENCE_GRIP_STAT, 0.5, 2.0))
	var safe_speed: float = slice.target_speed * grip_scale * kart.corner_speed_factor * kart.corner_confidence
	if safe_speed <= 0.0:
		return 0.0
	return kart.guide_speed * RaceSimulator.BOOST_RISK_SPEED_SHARE / safe_speed


func _boost_risk_chance_per_sec(kart: Kart, slice: TrackSlice) -> float:
	if kart == null or slice == null:
		return 0.0
	var severity_n: float = clampf(slice.corner_severity / 0.02, 0.0, 1.0)
	if severity_n <= 0.0:
		return 0.0
	var excess: float = _boost_speed_ratio(kart, slice) - RaceSimulator.BOOST_RISK_SPEED_RATIO
	if excess <= 0.0:
		return 0.0
	return clampf(excess * severity_n * RaceSimulator.BOOST_RISK_RATE * (1.15 - kart.consistency), 0.0, 4.0)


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


## A fresh spin (incident_id < 0) gets the next incident id with count 1; a chained spin joins the wreck's incident and the caller has already incremented its count.
func _trigger_mistake(kart: Kart, mistake_type: int, zone: int, is_chain: bool, incident_id: int) -> void:
	if kart == null or mistake_type == int(GameEnums.MistakeType.NONE):
		return
	if not is_chain and sim.training.avoids_mistake(mistake_type):
		return
	var duration: float = RaceSimulator.DEEP_ENTRY_DURATION
	match mistake_type:
		GameEnums.MistakeType.DEEP_ENTRY:
			duration = RaceSimulator.DEEP_ENTRY_DURATION
		GameEnums.MistakeType.LOCKED_BRAKES:
			duration = RaceSimulator.LOCKED_BRAKES_DURATION
		GameEnums.MistakeType.OVERSTEER_DRIFT:
			duration = RaceSimulator.OVERSTEER_DURATION
		GameEnums.MistakeType.RUNNING_WIDE:
			duration = RaceSimulator.RUNNING_WIDE_DURATION
		GameEnums.MistakeType.SPINOUT:
			duration = RaceSimulator.SPIN_DURATION * sim.training.spin_time
	sim._mistake_types[kart] = mistake_type
	sim._mistake_durations[kart] = duration
	kart.mistake_timer = duration
	kart.mistake_cooldown = duration + RaceSimulator.MISTAKE_COOLDOWN_TIME
	if mistake_type == int(GameEnums.MistakeType.SPINOUT):
		kart.state = GameEnums.GuideState.SPIN_RECOVERY
		var resolved_incident_id: int = incident_id
		if resolved_incident_id < 0:
			resolved_incident_id = sim._next_spin_incident_id
			sim._next_spin_incident_id += 1
			sim._spin_incident_counts[resolved_incident_id] = 1
		kart.spin_incident_id = resolved_incident_id
		kart.pass_target = null
		kart.chosen_pass_side = 0.0
		GameEvents.VehicleSpun.emit(kart, is_chain)
	else:
		kart.state = GameEnums.GuideState.MISTAKE
		kart.pass_target = null
		kart.chosen_pass_side = 0.0
	GameEvents.MistakeOccurred.emit(kart, mistake_type, zone)
