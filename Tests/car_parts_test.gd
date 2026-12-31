extends Node

const DT: float = RaceSimulator.FIXED_DT

var _failures: int = 0
var _track: Node
var _manager: UpgradeManager


func _ready() -> void:
	get_tree().create_timer(55.0, true, false, true).timeout.connect(func() -> void:
		print("PARTS WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")


func _run() -> void:
	load("res://Scripts/Track.gd").set("force_nested_tracks", true)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	_track = main.get_node("Track")
	_manager = main.get_node("UpgradesMenu").upgradeManagerNode
	_track.set_process(false)
	for sim: RaceSimulator in _track._simulators():
		sim.set_process(false)
	_test_tiers_add_up()
	_test_wear()
	_test_late_car()
	print("PARTS DONE failures=%d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _test_tiers_add_up() -> void:
	_reset_bonuses()
	for tier in range(3):
		GameEvents.IncreaseClassSpeedMultiplier.emit(0.08, &"MX5")
	var car: Kart = _track._spawn_kart(false, &"MX5")
	_check_near("three tiers of 8 percent make 24 percent", car.speed_multiplier, 1.24)


func _test_wear() -> void:
	_reset_bonuses()
	var sim: RaceSimulator = _track.kart_track.simulator
	var plain: Kart = _track._spawn_kart(false, &"JunkKart")
	var tuned: Kart = _track._spawn_kart(false, &"JunkKart")
	tuned.tyre_life_multiplier = 1.3
	tuned.fuel_range_multiplier = 1.3
	for kart: Kart in [plain, tuned]:
		kart.tyre_care = 1.0
		kart.guide_speed = 80.0
		kart.fuel = 100.0
		kart.tyre_condition = 100.0
		sim._pit._deplete_wear(kart, sim.slices[0], 5.0)
	_check_near("tyres last 30 percent longer", (100.0 - plain.tyre_condition) / (100.0 - tuned.tyre_condition), 1.3)
	_check_near("fuel lasts 30 percent longer", (100.0 - plain.fuel) / (100.0 - tuned.fuel), 1.3)


func _test_late_car() -> void:
	_reset_bonuses()
	GameEvents.IncreaseClassTyreLife.emit(0.1, &"GT3")
	GameEvents.IncreaseClassFuelRange.emit(0.1, &"GT3")
	var gt3: Kart = _track._spawn_kart(false, &"GT3")
	var lmp2: Kart = _track._spawn_kart(false, &"LMP2")
	_check_near("a car bought later gets tyre life", gt3.tyre_life_multiplier, 1.1)
	_check_near("a car bought later gets fuel range", gt3.fuel_range_multiplier, 1.1)
	_check_near("other cars keep their tyre life", lmp2.tyre_life_multiplier, 1.0)
	_check_near("other cars keep their fuel range", lmp2.fuel_range_multiplier, 1.0)


func _reset_bonuses() -> void:
	for stat: String in ["speed", "acceleration", "braking", "grip", "tyre_life", "fuel_range"]:
		(_track.get("_class_%s_multipliers" % stat) as Dictionary).clear()


func _check(label: String, passed: bool) -> void:
	if not passed:
		_failures += 1
		print("PARTS FAIL ", label)


func _check_near(label: String, got: float, want: float) -> void:
	_check("%s: got %f, want %f" % [label, got, want], absf(got - want) < 0.001)
