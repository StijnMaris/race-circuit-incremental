extends Node

const DT: float = RaceSimulator.FIXED_DT
const GP_CARS: Array[StringName] = [&"GT3", &"Formula2", &"LMP2", &"MP4_4", &"Hypercar", &"Formula1"]

var _failures: int = 0
var _track: Node
var _manager: UpgradeManager


func _ready() -> void:
	get_tree().create_timer(55.0, true, false, true).timeout.connect(func() -> void:
		print("FULLTRACK WATCHDOG TIMEOUT")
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
	_test_prices()
	_test_swap()
	_test_boost()
	print("FULLTRACK DONE failures=%d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _test_prices() -> void:
	for upgrade in _manager.GetUpgrades():
		if CarCard.class_of(upgrade) != &"" and String(upgrade.saveID).begins_with("BuyNext"):
			var owned_at_start: int = 1 if CarCard.class_of(upgrade) == BuyAdvisor.STARTING_CLASS else 0
			_check("%s stops at 5 cars" % upgrade.saveID, upgrade.maxLevel + owned_at_start == 5)
		for level in range(1, upgrade.maxLevel):
			_check("%s level %d costs more" % [upgrade.saveID, level + 1], upgrade.cost_at(level) > upgrade.cost_at(level - 1))


func _test_swap() -> void:
	GameEvents.GpTrackUnlocked.emit()
	var sim: RaceSimulator = _track.simulator
	GameEvents.IncreaseCarAmountForClass.emit(8, &"GT3")
	_run_race(20.0)
	_check("track fills to 8", _count(sim, &"GT3") == 8)
	_check("better car would race on a full track", _track.would_race(&"Formula1"))
	_check("same car would wait on a full track", not _track.would_race(&"GT3"))
	GameEvents.IncreaseCarAmountForClass.emit(1, &"Formula1")
	_run_race(10.0)
	_check("better car takes the slowest place", _count(sim, &"Formula1") == 1 and _count(sim, &"GT3") == 7)
	_check("replaced car waits", _track._pending_pit_spawn_classes == ([&"GT3"] as Array[StringName]))
	GameEvents.IncreaseFieldCapacity.emit(4)
	_run_race(10.0)
	_check("replaced car returns when there is room", _count(sim, &"GT3") == 8 and _track.get_pending_spawn_count() == 0)
	for class_id: StringName in GP_CARS:
		GameEvents.IncreaseCarAmountForClass.emit(5, class_id)
	_run_race(60.0)
	var racing: Array[StringName] = []
	for kart in sim.karts:
		racing.append(kart.vehicle_class.class_id)
	var worst_racing: float = INF
	for class_id in racing:
		worst_racing = minf(worst_racing, _track._class_earning(class_id))
	var best_waiting: float = 0.0
	for class_id: StringName in _track._pending_pit_spawn_classes:
		best_waiting = maxf(best_waiting, _track._class_earning(class_id))
	_check("best cars race, the rest wait", sim.karts.size() == 12 and best_waiting <= worst_racing)
	_check("no car is lost", sim.karts.size() + _track.get_pending_spawn_count() == 39)


func _test_boost() -> void:
	_track.OnBoostButtonDown()
	_check("boost starts on a full charge", _track.is_boosting())
	_run_track(_track.configData.boost_burst_time + 0.5)
	_check("boost ends by itself", not _track.is_boosting())
	_track.OnBoostButtonDown()
	_check("boost waits for its charge", not _track.is_boosting())
	_run_track(_track.configData.boost_recharge_time + 0.5)
	_track.OnBoostButtonDown()
	_check("boost is back after the recharge", _track.is_boosting())


func _count(sim: RaceSimulator, class_id: StringName) -> int:
	return sim.karts.filter(func(kart: Kart) -> bool: return kart.vehicle_class.class_id == class_id).size()


func _run_track(seconds: float) -> void:
	for step in range(roundi(seconds / DT)):
		_track._process(DT)


func _run_race(seconds: float) -> void:
	var sim: RaceSimulator = _track.simulator
	for step in range(roundi(seconds / DT)):
		_track._process(DT)
		sim._step_guide(DT)
		sim._step_body(DT)
		sim._resolve_bumps()


func _check(label: String, passed: bool) -> void:
	if not passed:
		_failures += 1
		print("FULLTRACK FAIL ", label)
