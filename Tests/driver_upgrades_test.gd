extends Node

const DRIVER_PREFIX := "Driver"

var _failures: int = 0


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		print("DRIVER WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _frames(20)
	var manager: UpgradeManager = main.find_child("UpgradeManager", true, false)
	var simulator: RaceSimulator = main.find_child("Track", true, false).simulator
	var first: Kart = simulator.karts[0]
	var consistency: float = first.consistency
	var weight: float = first.driver_weight
	var corner: float = first.corner_skill()

	var bought: int = 0
	for upgrade in manager.GetUpgrades():
		if String(upgrade.saveID).begins_with(DRIVER_PREFIX):
			manager.Purchase(upgrade)
			bought += 1
	_check("tiles", bought, 16.0)
	_check("consistency", first.consistency, 1.0 - (1.0 - consistency) * 0.5625)
	_check("weight", first.driver_weight, weight - 15.0)
	_check("pass_reach", simulator.training.pass_reach, 1.4)
	_check("corner", first.corner_skill(), corner * 1.06)
	_check("slide_avoid", simulator.training.slide_avoid, 0.4)
	_check("spin_time", simulator.training.spin_time, 0.7)
	_check("tow_gain", simulator.training.tow_gain, 1.25)
	_check("fuel_range", simulator.training.fuel_range, 1.2)
	_check("pit_speed", simulator.training.pit_speed, 1.15)

	var saved: Dictionary = manager.export_levels()
	_check("saved", saved.size(), 16.0)

	var late: Kart = main.find_child("Track", true, false)._spawn_kart(true)
	_check("late_kart_corner", late.corner_speed_factor, late.vehicle_class.corner_speed_factor * 1.06)
	var rolled_weight: float = float(late.get("_rolled_traits")[&"driver_weight"])
	_check("late_kart_weight", late.driver_weight, rolled_weight - 15.0)

	simulator.time_scale = 4.0
	await _frames(1200)
	print("DRIVER DONE failures=%d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _check(label: String, got: float, want: float) -> void:
	if not is_equal_approx(got, want):
		_failures += 1
		print("DRIVER FAIL %s got=%f want=%f" % [label, got, want])
