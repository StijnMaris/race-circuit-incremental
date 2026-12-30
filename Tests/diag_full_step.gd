extends Node

const SAVE_DIR: String = "user://perf"
const WATCHDOG_SECONDS: float = 70.0
const EVENT_NAMES: Array[StringName] = [&"OvertakeCompleted", &"LapCompleted", &"MistakeOccurred", &"VehicleSpun", &"VehicleBumped", &"VehicleRecovered", &"VehicleWentOffTrack", &"VehicleMergedFromPit"]

var _event_hash: int = 0
var _event_count: int = 0
var _order: Dictionary = {}


## Steps all three tracks of a copied save in user://perf by hand. Prints the cost per step and a hash of every kart and event.
## Uses the global random generator, so the hash can be compared with other builds.
## Arguments: slot=1 steps=900 seed=1 mistakes=1 boost=0
func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("FULLSTEP WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	for event_name in EVENT_NAMES:
		GameEvents.connect(event_name, _on_event.bind(event_name))
	call_deferred("_run")


func _argument(key: String, fallback: int) -> int:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(key + "="):
			return int(argument.trim_prefix(key + "="))
	return fallback


func _run() -> void:
	seed(9000 + _argument("seed", 1))
	SaveManager.save_dir = SAVE_DIR
	SaveManager.force_enabled = true
	load("res://Scripts/Track.gd").set("force_nested_tracks", true)
	SaveManager.pending_slot = _argument("slot", 1)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var track: Node = main.get_node("Track")
	var waiting: Array[StringName] = track.get("_pending_pit_spawn_classes")
	for class_id: StringName in waiting.duplicate():
		if track._simulator_for_class(class_id).karts.size() < track.get_field_capacity():
			track._spawn_kart(false, class_id)
			waiting.erase(class_id)
	var simulators: Array[RaceSimulator] = track._simulators()
	for simulator in simulators:
		simulator.random = SimRandom.new()
		simulator.set_mistakes_enabled(_argument("mistakes", 1) == 1)
		for index in range(simulator.karts.size()):
			var kart: Kart = simulator.karts[index]
			kart.fuel = 25.0 + 3.5 * index
			_order[kart] = _order.size()
	var steps: int = _argument("steps", 900)
	var warmup: int = steps / 5
	var totals := PackedInt64Array()
	var parts: Dictionary = {"guide": 0, "body": 0, "bumps": 0}
	var running: int = 0
	var step_times := PackedStringArray()
	for step in range(steps):
		var spent: int = 0
		for simulator in simulators:
			if _argument("boost", 0) == 1:
				for kart in simulator.karts:
					kart.boost_multiplier = 1.5 if (step / 200) % 3 == 2 else 1.0
			var a: int = Time.get_ticks_usec()
			simulator._step_guide(RaceSimulator.FIXED_DT)
			var b: int = Time.get_ticks_usec()
			simulator._step_body(RaceSimulator.FIXED_DT)
			var c: int = Time.get_ticks_usec()
			simulator._resolve_bumps()
			var d: int = Time.get_ticks_usec()
			spent += d - a
			if step >= warmup:
				parts["guide"] += b - a
				parts["body"] += c - b
				parts["bumps"] += d - c
			for kart in simulator.karts:
				running = hash([running, kart.position, kart.velocity, kart.heading, kart.guide_speed, kart.lateral_offset, kart.target_v, kart.slipstream, kart.fuel, kart.tyre_condition, kart.laps_completed, int(kart.state)])
		if step >= warmup:
			totals.append(spent)
		if step >= 60:
			step_times.append(str(spent))
	totals.sort()
	var count: int = totals.size()
	print("FULLSTEP karts=%s us_per_step median=%d p95=%d guide=%d body=%d bumps=%d hash=%d events=%d/%d" % [simulators.map(func(sim: RaceSimulator) -> int: return sim.karts.size()), totals[count / 2], totals[int(count * 0.95)], parts["guide"] / count, parts["body"] / count, parts["bumps"] / count, running, _event_count, _event_hash])
	print("STEPTIMES ", " ".join(step_times))
	for frame in range(3):
		await get_tree().process_frame
	get_tree().quit()


func _on_event(a: Variant = null, b: Variant = null, c: Variant = null, d: Variant = null) -> void:
	_event_count += 1
	_event_hash = hash([_event_hash, _event_key(a), _event_key(b), _event_key(c), _event_key(d)])


func _event_key(value: Variant) -> Variant:
	return _order.get(value, -1) if value is Kart else value
