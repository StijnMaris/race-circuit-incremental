extends Node

const KART_COUNT: int = 4
const WATCHDOG_SECONDS: float = 150.0
const SIM_SPEED: float = 10.0
const LOW_FUEL: float = 15.0
const LOW_TYRES: float = 15.0
const ROUND_LIMIT_SECONDS: float = 260.0
const EXPECTED_BASE_BOTH: float = 11.5
const EXPECTED_MULTI_BOTH: float = 6.5
const EXPECTED_SPEED_SINGLE: float = 3.75 + 4.875
const EXPECTED_SPEED_MULTI: float = 4.875
const DWELL_TOLERANCE: float = 0.6

var _simulator: RaceSimulator
var _track: Node
var _sim_clock: float = 0.0


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("PITBAYS WATCHDOG TIMEOUT sim_clock=", snappedf(_sim_clock, 0.1))
		Engine.time_scale = 1.0
		get_tree().quit()
	)
	call_deferred("_run")


func _process(delta: float) -> void:
	_sim_clock += delta


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	var menu: Node = _find_by_script(main, "MainMenu.gd")
	if menu != null and menu is CanvasItem:
		(menu as CanvasItem).visible = false
	_track = _find_by_script(main, "Track.gd")
	_simulator = _track.get("simulator") as RaceSimulator
	_simulator.set_mistakes_enabled(false)
	_sim_clock = 0.0
	Engine.time_scale = SIM_SPEED

	var group_a: Array = await _spawn_until_total(KART_COUNT)
	_force_low(group_a)
	var result_a: Dictionary = await _measure_round(group_a, "a_default_1_1", ROUND_LIMIT_SECONDS)

	_remove_group(group_a)
	_simulator.add_pit_bays(RaceSimulator.PIT_SERVICE_FUEL, 1)
	_simulator.add_pit_bays(RaceSimulator.PIT_SERVICE_TYRES, 1)
	var group_b: Array = await _spawn_group(KART_COUNT)
	_force_low(group_b)
	var result_b: Dictionary = await _measure_round(group_b, "b_two_two_bays", ROUND_LIMIT_SECONDS)

	_remove_group(group_b)
	_simulator.add_pit_bays(RaceSimulator.PIT_SERVICE_FUEL, -1)
	_simulator.add_pit_bays(RaceSimulator.PIT_SERVICE_TYRES, -1)
	_simulator.add_multi_bays(1)
	var group_c: Array = await _spawn_group(KART_COUNT)
	_force_low(group_c)
	var result_c: Dictionary = await _measure_round(group_c, "c_multi_bay", ROUND_LIMIT_SECONDS)

	_remove_group(group_c)
	_simulator.add_multi_bays(-1)
	_simulator.add_pit_bays(RaceSimulator.PIT_SERVICE_FUEL, -1)
	_simulator.add_pit_bays(RaceSimulator.PIT_SERVICE_TYRES, -1)
	var purchase_ok: bool = _verify_purchases()

	_simulator.add_multi_bays(-1)
	_simulator.add_pit_bays(RaceSimulator.PIT_SERVICE_FUEL, -1)
	_simulator.add_pit_bays(RaceSimulator.PIT_SERVICE_TYRES, -1)
	var single_group: Array = await _spawn_group(1)
	_force_low(single_group)
	var speed_single: Dictionary = await _measure_round(single_group, "speed_single_bay", ROUND_LIMIT_SECONDS)

	_simulator.add_multi_bays(1)
	var multi_group: Array = await _spawn_group(1)
	_force_low(multi_group)
	var speed_multi: Dictionary = await _measure_round(multi_group, "speed_multi_bay", ROUND_LIMIT_SECONDS)

	_print_summary(result_a, result_b, result_c, purchase_ok, speed_single, speed_multi)
	Engine.time_scale = 1.0
	get_tree().quit()


func _print_summary(result_a: Dictionary, result_b: Dictionary, result_c: Dictionary, purchase_ok: bool, speed_single: Dictionary, speed_multi: Dictionary) -> void:
	var default_dwell_ok: bool = absf(float(result_a["dwell_both_mean"]) - EXPECTED_BASE_BOTH) <= DWELL_TOLERANCE
	var multi_dwell_ok: bool = absf(float(result_c["multi_parallel_dwell_mean"]) - EXPECTED_MULTI_BOTH) <= DWELL_TOLERANCE
	var wait_fuel_improved: bool = float(result_b["wait_fuel_mean"]) < float(result_a["wait_fuel_mean"])
	var wait_tyre_improved: bool = float(result_b["wait_tyre_mean"]) < float(result_a["wait_tyre_mean"])
	var speed_single_ok: bool = absf(float(speed_single["dwell_both_mean"]) - EXPECTED_SPEED_SINGLE) <= DWELL_TOLERANCE
	var speed_multi_ok: bool = absf(float(speed_multi["dwell_both_mean"]) - EXPECTED_SPEED_MULTI) <= DWELL_TOLERANCE
	print("PITBAYS summary default_dwell=%.2f (expected %.2f ok=%s) multi_dwell=%.2f (expected %.2f ok=%s) waits_1_1=[fuel %.2f tyre %.2f] waits_2_2=[fuel %.2f tyre %.2f] waits_improved=%s purchase_ok=%s speed_single=%.2f (expected %.3f ok=%s) speed_multi=%.2f (expected %.3f ok=%s)" % [
		float(result_a["dwell_both_mean"]), EXPECTED_BASE_BOTH, str(default_dwell_ok),
		float(result_c["multi_parallel_dwell_mean"]), EXPECTED_MULTI_BOTH, str(multi_dwell_ok),
		float(result_a["wait_fuel_mean"]), float(result_a["wait_tyre_mean"]),
		float(result_b["wait_fuel_mean"]), float(result_b["wait_tyre_mean"]),
		str(wait_fuel_improved and wait_tyre_improved), str(purchase_ok),
		float(speed_single["dwell_both_mean"]), EXPECTED_SPEED_SINGLE, str(speed_single_ok),
		float(speed_multi["dwell_both_mean"]), EXPECTED_SPEED_MULTI, str(speed_multi_ok),
	])
	var all_ok: bool = default_dwell_ok and multi_dwell_ok and wait_fuel_improved and wait_tyre_improved and purchase_ok and speed_single_ok and speed_multi_ok
	print("PITBAYS ALL DONE ok=", str(all_ok))


func _verify_purchases() -> bool:
	var db: UpgradeDatabase = load("res://Resources/UpgradeDatabase.tres") as UpgradeDatabase
	if db == null:
		print("PITBAYS purchase ERROR database missing")
		return false
	var fuel_bay2: UpgradeData = _upgrade_by_id(db, "PitFuelBay2")
	var fuel_speed: UpgradeData = _upgrade_by_id(db, "PitFuelSpeed")
	var tyre_bay2: UpgradeData = _upgrade_by_id(db, "PitTyreBay2")
	var tyre_speed: UpgradeData = _upgrade_by_id(db, "PitTyreSpeed")
	var multi_bay: UpgradeData = _upgrade_by_id(db, "PitMultiBay")
	if fuel_bay2 == null or fuel_speed == null or tyre_bay2 == null or tyre_speed == null or multi_bay == null:
		print("PITBAYS purchase ERROR upgrade tiles missing")
		return false
	GameEvents.CheatAddCurrency.emit(10000)
	var ok: bool = true
	GameEvents.UpgradeRequested.emit(multi_bay)
	var locked_multi_ok: bool = _simulator.get_multi_bay_count() == 0
	print("PITBAYS purchase locked_multi_refused=%s multi_bays=%d" % [str(locked_multi_ok), _simulator.get_multi_bay_count()])
	ok = ok and locked_multi_ok
	GameEvents.UpgradeRequested.emit(_upgrade_by_id(db, "BasePayStep"))
	GameEvents.UpgradeRequested.emit(fuel_bay2)
	var fuel_step_ok: bool = _simulator.get_pit_bay_count(RaceSimulator.PIT_SERVICE_FUEL) == 2
	print("PITBAYS purchase PitFuelBay2 fuel_bays=%d ok=%s" % [_simulator.get_pit_bay_count(RaceSimulator.PIT_SERVICE_FUEL), str(fuel_step_ok)])
	ok = ok and fuel_step_ok
	GameEvents.UpgradeRequested.emit(fuel_speed)
	GameEvents.UpgradeRequested.emit(multi_bay)
	var half_multi_ok: bool = _simulator.get_multi_bay_count() == 0
	print("PITBAYS purchase half_unlocked_multi_refused=%s multi_bays=%d" % [str(half_multi_ok), _simulator.get_multi_bay_count()])
	ok = ok and half_multi_ok
	GameEvents.UpgradeRequested.emit(tyre_bay2)
	var tyre_step_ok: bool = _simulator.get_pit_bay_count(RaceSimulator.PIT_SERVICE_TYRES) == 2
	print("PITBAYS purchase PitTyreBay2 tyre_bays=%d ok=%s" % [_simulator.get_pit_bay_count(RaceSimulator.PIT_SERVICE_TYRES), str(tyre_step_ok)])
	ok = ok and tyre_step_ok
	GameEvents.UpgradeRequested.emit(tyre_speed)
	GameEvents.UpgradeRequested.emit(multi_bay)
	var multi_step_ok: bool = _simulator.get_multi_bay_count() == 1
	print("PITBAYS purchase PitMultiBay multi_bays=%d ok=%s" % [_simulator.get_multi_bay_count(), str(multi_step_ok)])
	ok = ok and multi_step_ok
	print("PITBAYS purchase bays=[fuel %d tyre %d multi %d] purchase_ok=%s" % [_simulator.get_pit_bay_count(RaceSimulator.PIT_SERVICE_FUEL), _simulator.get_pit_bay_count(RaceSimulator.PIT_SERVICE_TYRES), _simulator.get_multi_bay_count(), str(ok)])
	return ok


func _upgrade_by_id(db: UpgradeDatabase, save_id: String) -> UpgradeData:
	for upgrade in db.upgrades:
		if upgrade != null and String(upgrade.saveID) == save_id:
			return upgrade
	return null


func _measure_round(group: Array, label: String, max_sim_seconds: float) -> Dictionary:
	var fuel_bit: int = RaceSimulator.PIT_SERVICE_FUEL
	var tyre_bit: int = RaceSimulator.PIT_SERVICE_TYRES
	var both_bits: int = fuel_bit | tyre_bit
	var visits: Array[Dictionary] = []
	var open: Dictionary = {}
	var done: Dictionary = {}
	var last_clock: float = _sim_clock
	var start_clock: float = _sim_clock
	var timed_out: bool = false
	while true:
		await get_tree().process_frame
		var now: float = _sim_clock
		var dt: float = maxf(0.0, now - last_clock)
		last_clock = now
		for kart in group:
			if kart == null or not is_instance_valid(kart):
				continue
			var state: int = int(kart.state)
			if done.has(kart):
				continue
			if not open.has(kart):
				if state == GameEnums.GuideState.PIT_ENTRY:
					open[kart] = {
						"entry": now,
						"needed": int(kart.pit_services_needed),
						"fuel_started": false,
						"tyre_started": false,
						"fuel_wait": -1.0,
						"tyre_wait": -1.0,
						"active": 0.0,
						"prev_active": false,
						"parallel": false,
					}
				continue
			var visit: Dictionary = open[kart]
			if bool(visit["prev_active"]):
				visit["active"] = float(visit["active"]) + dt
			var fuel_active: bool = _simulator.is_pit_service_active(kart, fuel_bit)
			var tyre_active: bool = _simulator.is_pit_service_active(kart, tyre_bit)
			if fuel_active and not bool(visit["fuel_started"]):
				visit["fuel_started"] = true
				visit["fuel_wait"] = now - float(visit["entry"])
			if tyre_active and not bool(visit["tyre_started"]):
				visit["tyre_started"] = true
				visit["tyre_wait"] = now - float(visit["entry"])
			if fuel_active and tyre_active:
				visit["parallel"] = true
			visit["prev_active"] = fuel_active or tyre_active
			if state == GameEnums.GuideState.PIT_EXIT:
				if bool(visit["prev_active"]):
					visit["active"] = float(visit["active"]) + dt
				visits.append({
					"dwell": float(visit["active"]),
					"fuel_wait": float(visit["fuel_wait"]),
					"tyre_wait": float(visit["tyre_wait"]),
					"both": (int(visit["needed"]) & both_bits) == both_bits,
					"parallel": bool(visit["parallel"]),
				})
				open.erase(kart)
				done[kart] = true
		if done.size() >= group.size():
			break
		if now - start_clock >= max_sim_seconds:
			timed_out = true
			break
	var dwells_both: Array[float] = []
	var waits_fuel: Array[float] = []
	var waits_tyre: Array[float] = []
	var parallel_dwells: Array[float] = []
	var both_count: int = 0
	for visit in visits:
		if bool(visit["both"]):
			both_count += 1
			dwells_both.append(float(visit["dwell"]))
			if bool(visit["parallel"]):
				parallel_dwells.append(float(visit["dwell"]))
		if float(visit["fuel_wait"]) >= 0.0:
			waits_fuel.append(float(visit["fuel_wait"]))
		if float(visit["tyre_wait"]) >= 0.0:
			waits_tyre.append(float(visit["tyre_wait"]))
	var both_share: float = float(both_count) / float(visits.size()) if visits.size() > 0 else 0.0
	var dwell_both_mean: float = _mean(dwells_both)
	var multi_parallel_mean: float = _mean(parallel_dwells)
	var result: Dictionary = {
		"label": label,
		"visits": visits.size(),
		"both_visits": both_count,
		"both_share": both_share,
		"dwell_both_mean": dwell_both_mean,
		"multi_parallel_count": parallel_dwells.size(),
		"multi_parallel_dwell_mean": multi_parallel_mean,
		"wait_fuel_mean": _mean(waits_fuel),
		"wait_tyre_mean": _mean(waits_tyre),
		"timed_out": timed_out,
	}
	print("PITBAYS config=%s bays=[fuel %d tyre %d multi %d] visits=%d both=%d both_share=%.3f dwell_both_mean=%.2f multi_parallel=%d multi_parallel_dwell_mean=%.2f wait_fuel_mean=%.2f wait_tyre_mean=%.2f timed_out=%s" % [
		label,
		_simulator.get_pit_bay_count(fuel_bit),
		_simulator.get_pit_bay_count(tyre_bit),
		_simulator.get_multi_bay_count(),
		visits.size(), both_count, both_share, dwell_both_mean,
		parallel_dwells.size(), multi_parallel_mean,
		float(result["wait_fuel_mean"]), float(result["wait_tyre_mean"]), str(timed_out),
	])
	if timed_out:
		var states: Array = []
		for kart in group:
			if kart != null and is_instance_valid(kart):
				states.append([int(kart.state), snappedf(float(kart.fuel), 0.1), snappedf(float(kart.tyre_condition), 0.1), snappedf(float(kart.distance_along_track), 1.0), int(kart.laps_completed), snappedf(float(kart.guide_speed), 1.0)])
		print("PITBAYS timeout_states=", states, " open=", open.size(), " done=", done.size())
		print("PITBAYS timeout_pit order=", (_simulator.get("_pit_order") as Array).size(), " slots=", (_simulator.get("_pit_slot_of") as Dictionary).size(), " fuel_q=", (_simulator.get("_fuel_queue") as Array).size(), " tyre_q=", (_simulator.get("_tyre_queue") as Array).size(), " cap=", _simulator.get("_pit").call("pit_capacity"), " lap=", _simulator.lap_length)
	return result


func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for value in values:
		total += value
	return total / float(values.size())


func _remove_group(group: Array) -> void:
	for kart in group:
		if kart == null or not is_instance_valid(kart):
			continue
		_simulator.remove_kart(kart)
		kart.queue_free()


func _force_low(group: Array) -> void:
	for kart in group:
		if kart == null or not is_instance_valid(kart):
			continue
		kart.fuel = LOW_FUEL
		kart.tyre_condition = LOW_TYRES


func _spawn_until_total(target: int) -> Array:
	while _simulator.karts.size() < target:
		var before: int = _simulator.karts.size()
		_track.call("_queue_pit_spawn", &"")
		await _wait_for_kart_count(before + 1)
	return _simulator.karts.slice(0, target)


func _spawn_group(count: int) -> Array:
	var start_count: int = _simulator.karts.size()
	while _simulator.karts.size() < start_count + count:
		var before: int = _simulator.karts.size()
		var wait_target: int = start_count + count
		_track.call("_queue_pit_spawn", &"")
		await _wait_for_kart_count(mini(before + 1, wait_target))
	return _simulator.karts.slice(start_count, start_count + count)


func _wait_for_kart_count(target: int) -> void:
	var waited: float = 0.0
	while _simulator.karts.size() < target and waited < 60.0:
		await get_tree().process_frame
		waited += get_process_delta_time()


func _find_by_script(node: Node, script_name: String) -> Node:
	var script: Script = node.get_script() as Script
	if script != null and script.resource_path.ends_with(script_name):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, script_name)
		if found != null:
			return found
	return null
