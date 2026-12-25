extends Node

const WATCHDOG_SECONDS: float = 280.0
const STEPS_PER_FRAME: int = 600
const MAX_LAP_SECONDS: float = 400.0
const RACE_SECONDS: float = 240.0
const RACE_KARTS: int = 6
const TRAITS: Array[StringName] = [&"corner_confidence", &"throttle_skill", &"braking_point", &"tyre_care", &"driver_weight"]
const NEW_TRAITS: Array[StringName] = [&"throttle_skill", &"braking_point", &"tyre_care", &"driver_weight", &"slipstream_skill"]
const NEUTRAL_VALUES: Dictionary = {&"driver_weight": Kart.AVERAGE_DRIVER_WEIGHT}
const TRAIT_SPREADS: Dictionary = {
	&"corner_confidence": 0.15,
	&"throttle_skill": Kart.THROTTLE_SPREAD,
	&"braking_point": Kart.BRAKING_POINT_SPREAD,
	&"tyre_care": Kart.TYRE_CARE_SPREAD,
	&"driver_weight": Kart.DRIVER_WEIGHT_SPREAD,
}
const WORN_TYRES: float = 60.0

var _track: Node = null
var _simulator: RaceSimulator = null
var _overtakes: int = 0


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("DRIVERVAR WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _argument(key: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(key + "="):
			return argument.trim_prefix(key + "=")
	return fallback


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	_track = _find(main, "Track.gd")
	_simulator = _track.get("simulator") as RaceSimulator
	_track.set_process(false)
	_simulator.set_process(false)
	_simulator.set_mistakes_enabled(false)
	var form_spread: float = _simulator.config_data.driver_form_spread
	_simulator.config_data.driver_form_spread = 0.0
	GameEvents.OvertakeCompleted.connect(func(_passing: Node2D, _passed: Node2D) -> void: _overtakes += 1)
	for class_id in _argument("classes", "RentalKart,MX5,GT4,Formula1").split(",", false):
		await _measure_traits(StringName(class_id))
	_simulator.config_data.driver_form_spread = float(_argument("form", str(form_spread)))
	for class_id in _argument("race", "").split(",", false):
		for seed_value in range(1, int(_argument("seeds", "3")) + 1):
			await _measure_race(StringName(class_id), seed_value, false)
			await _measure_race(StringName(class_id), seed_value, true)
	print("DRIVERVAR ALL DONE")
	get_tree().quit()


func _measure_traits(class_id: StringName) -> void:
	var baseline: float = await _solo_lap(class_id, &"", 1.0)
	var parts: PackedStringArray = []
	for driver_trait in TRAITS:
		var spread: float = float(TRAIT_SPREADS[driver_trait])
		var low: float = await _solo_lap(class_id, driver_trait, _neutral(driver_trait) - spread)
		var high: float = await _solo_lap(class_id, driver_trait, _neutral(driver_trait) + spread)
		parts.append("%s low=%+.2f%% high=%+.2f%%" % [driver_trait, (low / baseline - 1.0) * 100.0, (high / baseline - 1.0) * 100.0])
	print("DRIVERVAR %s lap=%.2fs %s" % [class_id, baseline, " | ".join(parts)])


func _clear_karts() -> void:
	for kart in _simulator.karts.duplicate():
		_simulator.remove_kart(kart)
		kart.queue_free()


func _solo_lap(class_id: StringName, driver_trait: StringName, value: float) -> float:
	_clear_karts()
	var kart: Kart = _track.call("_spawn_kart", false, class_id) as Kart
	_make_neutral(kart)
	if driver_trait != &"":
		kart.set(driver_trait, value)
	var elapsed: float = 0.0
	var lap_start: float = -1.0
	while elapsed < MAX_LAP_SECONDS:
		_step()
		elapsed += RaceSimulator.FIXED_DT
		if kart.laps_completed == 0:
			kart.tyre_condition = WORN_TYRES
			kart.fuel = 100.0
		elif lap_start < 0.0:
			lap_start = elapsed
		elif kart.laps_completed >= 2:
			break
		if int(elapsed / RaceSimulator.FIXED_DT) % STEPS_PER_FRAME == 0:
			await get_tree().process_frame
	return elapsed - lap_start


func _neutral(driver_trait: StringName) -> float:
	return float(NEUTRAL_VALUES.get(driver_trait, 1.0))


func _make_neutral(kart: Kart) -> void:
	for driver_trait in TRAITS:
		kart.set(driver_trait, _neutral(driver_trait))
	kart.set("_line_roll_commitment", 0.0)
	kart.set("_line_roll_apex", 0.0)
	kart.set("_line_roll_side", 0.0)


func _measure_race(class_id: StringName, seed_value: int, use_new_traits: bool) -> void:
	_clear_karts()
	seed(seed_value)
	var confidence_scale: float = float(_argument("confidence", "1.0"))
	var karts: Array[Kart] = []
	for index in range(RACE_KARTS):
		var kart: Kart = _track.call("_spawn_kart", true, class_id) as Kart
		karts.append(kart)
		kart.roll_driver_traits()
		kart.corner_confidence = 1.0 + (kart.corner_confidence - 1.0) * confidence_scale
		if not use_new_traits:
			for driver_trait in NEW_TRAITS:
				kart.set(driver_trait, _neutral(driver_trait))
		for step in range(120):
			_step()
	_overtakes = 0
	var travelled: Array[float] = []
	travelled.resize(RACE_KARTS)
	travelled.fill(0.0)
	var off_track: int = 0
	var steps: int = int(RACE_SECONDS / RaceSimulator.FIXED_DT)
	for step in range(steps):
		_step()
		for index in range(RACE_KARTS):
			travelled[index] += karts[index].velocity.length() * RaceSimulator.FIXED_DT
			off_track += int(karts[index].surface == GameEnums.SurfaceType.RUNOFF)
		if step % STEPS_PER_FRAME == 0:
			await get_tree().process_frame
	print("DRIVERVAR race %s seed=%d confidence_scale=%.2f new_traits=%s overtakes=%d distance_spread=%.1f%% off_track=%.2f%%" % [class_id, seed_value, confidence_scale, use_new_traits, _overtakes, (float(travelled.max()) / float(travelled.min()) - 1.0) * 100.0, 100.0 * off_track / float(steps * RACE_KARTS)])


func _step() -> void:
	_simulator._step_guide(RaceSimulator.FIXED_DT)
	_simulator._step_body(RaceSimulator.FIXED_DT)
	_simulator._resolve_bumps()


func _find(node: Node, script_name: String) -> Node:
	var script: Script = node.get_script()
	if script != null and script.resource_path.ends_with(script_name):
		return node
	for child in node.get_children():
		var found: Node = _find(child, script_name)
		if found != null:
			return found
	return null