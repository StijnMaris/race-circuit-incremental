extends Node

const DRIVERS: int = 6
const TIMED_LAPS: int = 2
const MAX_STEPS: int = 60 * 600

var _kart: Node2D = null
var _laps: int = 0


func _ready() -> void:
	get_tree().create_timer(500.0, true, false, true).timeout.connect(func() -> void:
		print("EARN WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	seed(1)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	main.find_child("Track", true, false).set("force_nested_tracks", true)
	add_child(main)
	await get_tree().process_frame
	var track: Node = main.find_child("Track", true, false)
	for sim: RaceSimulator in track.call("_simulators"):
		sim.set_process(false)
		sim.set_mistakes_enabled(false)
		for kart in sim.karts.duplicate():
			sim.remove_kart(kart)
			kart.queue_free()
	GameEvents.LapCompleted.connect(func(vehicle: Node2D) -> void:
		if vehicle == _kart:
			_laps += 1
	)
	for preset: VehicleClassData in track.get("vehicle_classes"):
		var sim: RaceSimulator = track.call("_simulator_for_class", preset.class_id)
		var total: float = 0.0
		var timed: int = 0
		for driver in range(DRIVERS):
			var seconds: float = _lap_seconds(track, sim, preset.class_id)
			if seconds > 0.0:
				total += seconds
				timed += 1
		var lap: float = total / float(maxi(timed, 1))
		var paid: float = sim.authored_lap_length * sim.lap_pay_multiplier
		print("EARN ", preset.class_id, " drivers=", timed, " lap_s=", snappedf(lap, 0.01), " paid_px_per_s=", snappedf(paid / maxf(lap, 0.001), 0.1))
	get_tree().quit()


func _lap_seconds(track: Node, sim: RaceSimulator, class_id: StringName) -> float:
	_kart = track.call("_spawn_kart", false, class_id)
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
