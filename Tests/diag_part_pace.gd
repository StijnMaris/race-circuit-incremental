extends Node

const DRIVERS: int = 6
const TIMED_LAPS: int = 2
const MAX_STEPS: int = 60 * 600
const NEXT_CAR: Dictionary = {
	&"JunkKart": &"RentalKart", &"RentalKart": &"SportKart", &"MX5": &"S2000", &"S2000": &"GT4",
	&"GT4": &"SuperKart", &"Formula4": &"SuperKart", &"GT3": &"LMP2", &"Formula2": &"MP4_4", &"MP4_4": &"Formula1",
}
const LAST_CAR_GAINS: Dictionary = {&"SportKart": 0.12, &"SuperKart": 0.1, &"LMP2": 0.08, &"Hypercar": 0.1, &"Formula1": 0.1}

var _kart: Node2D = null
var _laps: int = 0
var _track: Node


func _ready() -> void:
	get_tree().create_timer(240.0, true, false, true).timeout.connect(func() -> void:
		print("PARTPACE WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	_track = main.find_child("Track", true, false)
	_track.set("force_nested_tracks", true)
	add_child(main)
	await get_tree().process_frame
	for sim: RaceSimulator in _track.call("_simulators"):
		sim.set_process(false)
		sim.set_mistakes_enabled(false)
		for kart in sim.karts.duplicate():
			sim.remove_kart(kart)
			kart.queue_free()
	GameEvents.LapCompleted.connect(func(vehicle: Node2D) -> void:
		if vehicle == _kart:
			_laps += 1
	)
	var wanted: PackedStringArray = OS.get_cmdline_user_args()
	var classes: Array[StringName] = []
	for preset: VehicleClassData in _track.get("vehicle_classes"):
		if wanted.is_empty() or wanted.has(String(preset.class_id)):
			classes.append(preset.class_id)
	var stock: Dictionary = {}
	for class_id in classes:
		stock[class_id] = _pace(class_id)
	var manager: UpgradeManager = main.get_node("UpgradesMenu").upgradeManagerNode
	for class_id in classes:
		_max_parts(manager, class_id)
		_report(class_id, stock)
	get_tree().quit()


func _max_parts(manager: UpgradeManager, class_id: StringName) -> void:
	for part in manager.GetUpgrades():
		if not CarParts.is_part(part) or UpgradeTreeLayout.group_key(part) != class_id:
			continue
		for tier in range(part.maxLevel):
			for effect in part.effects:
				manager.ApplyEffect(effect, effect.valuePerLevel)


func _report(class_id: StringName, stock: Dictionary) -> void:
	var before: float = stock[class_id]
	var after: float = _pace(class_id)
	var target: float = before * (1.0 + float(LAST_CAR_GAINS.get(class_id, 0.0)))
	if NEXT_CAR.has(class_id):
		if not stock.has(NEXT_CAR[class_id]):
			print("PARTPACE %s needs %s in the same run" % [class_id, NEXT_CAR[class_id]])
			return
		target = stock[NEXT_CAR[class_id]]
	var gain: float = after / before - 1.0
	print("PARTPACE %s stock=%.1f maxed=%.1f gain=%.1f%% target=%.1f off=%+.1f%% share=%.2f" % [class_id, before, after, gain * 100.0, target, (after / target - 1.0) * 100.0, gain / maxf(_track.call("_class_stat_bonus", class_id), 0.001)])


func _pace(class_id: StringName) -> float:
	seed(7)
	var sim: RaceSimulator = _track.call("_simulator_for_class", class_id)
	sim.random._own.seed = 7
	var total: float = 0.0
	for driver in range(DRIVERS):
		total += _lap_seconds(sim, class_id)
	return sim.authored_lap_length * sim.lap_pay_multiplier * DRIVERS / maxf(total, 0.001)


func _lap_seconds(sim: RaceSimulator, class_id: StringName) -> float:
	_kart = _track.call("_spawn_kart", false, class_id)
	_laps = 0
	var start: int = 0
	var result: float = 0.0
	for step in range(MAX_STEPS):
		var before: int = _laps
		sim._step_guide(RaceSimulator.FIXED_DT)
		sim._step_body(RaceSimulator.FIXED_DT)
		if _laps == before:
			continue
		if _laps == 1:
			start = step
		elif _laps == 1 + TIMED_LAPS:
			result = float(step - start) * RaceSimulator.FIXED_DT / float(TIMED_LAPS)
			break
	sim.remove_kart(_kart)
	_kart.queue_free()
	return result
