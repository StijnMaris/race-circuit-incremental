extends Node

const WATCHDOG_SECONDS: float = 1500.0
const STEPS_PER_FRAME: int = 600
const RACE_SECONDS: float = 480.0
const RACE_KARTS: int = 6
const SEEDS: int = 4
const SOLO_CLASSES: Array[StringName] = [&"RentalKart", &"MX5", &"GT3", &"Formula1"]
const RACE_CLASSES: Array[StringName] = [&"RentalKart", &"GT3", &"Formula1"]
const PACE_TILES: Array[String] = ["DriverFitness", "DriverThrottle", "DriverCornering", "DriverBraking"]
const NEUTRAL: Dictionary = {&"corner_confidence": 1.0, &"aggression": 0.6, &"consistency": 0.75, &"throttle_skill": 1.0, &"braking_point": 1.0, &"tyre_care": 1.0, &"slipstream_skill": 1.0, &"driver_weight": 75.0}

var _track: Node = null
var _simulator: RaceSimulator = null
var _database: UpgradeDatabase = load("res://Resources/UpgradeDatabase.tres")
var _passes: int = 0
var _mistakes: int = 0
var _spins: int = 0


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("TILES WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	seed(1)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	_track = main.find_child("Track", true, false)
	_simulator = _track.get("simulator") as RaceSimulator
	_track.set_process(false)
	_simulator.set_process(false)
	GameEvents.OvertakeCompleted.connect(func(_a: Node2D, _b: Node2D) -> void: _passes += 1)
	GameEvents.MistakeOccurred.connect(func(_kart: Node2D, _type: int, _zone: int) -> void: _mistakes += 1)
	GameEvents.VehicleSpun.connect(func(_kart: Node2D, _chain: bool) -> void: _spins += 1)

	var form_spread: float = _simulator.config_data.driver_form_spread
	_simulator.config_data.driver_form_spread = 0.0
	_simulator.set_mistakes_enabled(false)
	for class_id in SOLO_CLASSES:
		var base: float = await _solo_lap(class_id, [])
		var parts: PackedStringArray = []
		for tile in PACE_TILES:
			parts.append("%s %+.2f%%" % [tile.trim_prefix("Driver"), (await _solo_lap(class_id, [tile]) / base - 1.0) * 100.0])
		parts.append("all4 %+.2f%%" % ((await _solo_lap(class_id, PACE_TILES) / base - 1.0) * 100.0))
		print("TILES solo %s lap=%.2fs %s" % [class_id, base, " | ".join(parts)])

	_simulator.config_data.driver_form_spread = form_spread
	var every: Array = []
	for upgrade in _database.upgrades:
		if String(upgrade.saveID).begins_with("Driver"):
			every.append(String(upgrade.saveID))
	for class_id in RACE_CLASSES:
		if not OS.get_cmdline_user_args().has("quick"):
			await _compare(class_id, "normal", true, [], every)
		await _compare(class_id, "overtaking_tile_only", false, [], ["DriverOvertaking"])
	print("TILES ALL DONE")
	get_tree().quit()


func _training_for(tiles: Array) -> DriverTraining:
	var training := DriverTraining.new()
	for upgrade in _database.upgrades:
		if String(upgrade.saveID) in tiles:
			for effect in upgrade.effects:
				var flat: bool = effect.operationType == GameEnums.OperationType.FLAT_ADD
				training.add(effect.attributeType, effect.valuePerLevel if flat else effect.valuePerLevel / 100.0)
	return training


func _clear_karts() -> void:
	for kart in _simulator.karts.duplicate():
		_simulator.remove_kart(kart)
		kart.queue_free()


func _solo_lap(class_id: StringName, tiles: Array) -> float:
	_clear_karts()
	seed(1)
	_simulator.training = _training_for(tiles)
	var kart: Kart = _track.call("_spawn_kart", false, class_id) as Kart
	kart.set("_rolled_traits", NEUTRAL.duplicate())
	kart.corner_confidence = 1.0
	kart.form = 0.0
	for roll in [&"_line_roll_commitment", &"_line_roll_apex", &"_line_roll_side"]:
		kart.set(roll, 0.0)
	kart.apply_training(_simulator.training)
	var step: int = 0
	var lap_start: int = -1
	while step < 60 * 400:
		_step()
		step += 1
		if kart.laps_completed == 0:
			kart.tyre_condition = 80.0
			kart.fuel = 80.0
		elif lap_start < 0:
			lap_start = step
		elif kart.laps_completed >= 3:
			break
		if lap_start >= 0:
			kart.tyre_condition = 80.0
			kart.fuel = 80.0
		if step % STEPS_PER_FRAME == 0:
			await get_tree().process_frame
	return float(step - lap_start) * RaceSimulator.FIXED_DT / 2.0


func _compare(class_id: StringName, label: String, mistakes: bool, before: Array, after: Array) -> void:
	var rows: Array = []
	for tiles in [before, after]:
		var total: Dictionary = {"passes": 0.0, "mistakes": 0.0, "spins": 0.0, "stops": 0.0, "speed": 0.0}
		for seed_value in range(1, SEEDS + 1):
			await _race(class_id, seed_value, mistakes, tiles, total)
		rows.append(total)
	var kart_minutes: float = SEEDS * RACE_SECONDS / 60.0
	for index in range(2):
		var row: Dictionary = rows[index]
		print("TILES race %s %s %s passes/min=%.2f mistakes/10min=%.1f spins/10min=%.1f pitstops=%d avg_speed=%.1f" % [class_id, label, "without" if index == 0 else "with", row.passes / kart_minutes, row.mistakes / kart_minutes * 10.0, row.spins / kart_minutes * 10.0, int(row.stops), row.speed / SEEDS])


func _race(class_id: StringName, seed_value: int, mistakes: bool, tiles: Array, total: Dictionary) -> void:
	_clear_karts()
	_simulator.set_mistakes_enabled(false)
	_simulator.set_mistakes_enabled(mistakes)
	seed(seed_value)
	_simulator.training = _training_for(tiles)
	var karts: Array[Kart] = []
	for index in range(RACE_KARTS):
		var kart: Kart = _track.call("_spawn_kart", true, class_id) as Kart
		kart.roll_driver_traits()
		kart.apply_training(_simulator.training)
		karts.append(kart)
		for step in range(120):
			_step()
	_passes = 0
	_mistakes = 0
	_spins = 0
	var stopped: Dictionary = {}
	var travelled: float = 0.0
	var steps: int = int(RACE_SECONDS / RaceSimulator.FIXED_DT)
	for step in range(steps):
		_step()
		for kart in karts:
			travelled += kart.velocity.length() * RaceSimulator.FIXED_DT
			var in_box: bool = kart.state == GameEnums.GuideState.PIT_STOP
			if in_box and not stopped.get(kart, false):
				total.stops += 1.0
			stopped[kart] = in_box
		if step % STEPS_PER_FRAME == 0:
			await get_tree().process_frame
	total.passes += _passes
	total.mistakes += _mistakes
	total.spins += _spins
	total.speed += travelled / (RACE_SECONDS * RACE_KARTS)


func _step() -> void:
	_simulator._step_guide(RaceSimulator.FIXED_DT)
	_simulator._step_body(RaceSimulator.FIXED_DT)
	_simulator._resolve_bumps()
