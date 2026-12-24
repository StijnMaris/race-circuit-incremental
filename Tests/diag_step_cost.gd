extends Node

const WATCHDOG_SECONDS: float = 400.0
const FIELD_SIZES: Array[int] = [8, 16, 24]
const STEPS: int = 1500
const WARMUP_STEPS: int = 200
const EVENT_NAMES: Array[StringName] = [&"OvertakeCompleted", &"LapCompleted", &"MistakeOccurred", &"VehicleSpun", &"VehicleBumped", &"VehicleRecovered", &"VehicleWentOffTrack", &"VehicleMergedFromPit"]
const CLASS_IDS: Array[StringName] = [&"JunkKart", &"RentalKart", &"SportKart", &"MX5", &"GT4", &"Formula4", &"GT3", &"Formula1"]

var _simulator: RaceSimulator
var _event_hash: int = 0
var _event_count: int = 0


func _ready() -> void:
	for event_name in EVENT_NAMES:
		GameEvents.connect(event_name, _on_event.bind(event_name))
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("STEPCOST WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	for field_size in FIELD_SIZES:
		for track_index in range(3):
			await _measure(field_size, track_index)
	print("STEPCOST ALL DONE")
	get_tree().quit()


func _measure(field_size: int, track_index: int) -> void:
	seed(500 + field_size * 10 + track_index)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	main.get_node("MainMenu").call("StartGame")
	var track: Node = _find(main)
	var simulator: RaceSimulator = track.get("simulator") as RaceSimulator
	_simulator = simulator
	_event_hash = 0
	_event_count = 0
	simulator.set_process(false)
	track.set_process(false)
	track.call("_apply_track", track_index)
	for index in range(simulator.karts.size(), field_size):
		track.call("_spawn_kart", false, CLASS_IDS[index % CLASS_IDS.size()])
	var guide_us := PackedInt64Array()
	var body_us := PackedInt64Array()
	var bumps_us := PackedInt64Array()
	var total_us := PackedInt64Array()
	var running: int = 0
	for step in range(STEPS):
		var a: int = Time.get_ticks_usec()
		simulator._step_guide(RaceSimulator.FIXED_DT)
		var b: int = Time.get_ticks_usec()
		simulator._step_body(RaceSimulator.FIXED_DT)
		var c: int = Time.get_ticks_usec()
		simulator._resolve_bumps()
		var d: int = Time.get_ticks_usec()
		if step >= WARMUP_STEPS:
			guide_us.append(b - a)
			body_us.append(c - b)
			bumps_us.append(d - c)
			total_us.append(d - a)
		for kart in simulator.karts:
			running = hash([running, kart.position, kart.velocity, kart.heading, kart.guide_speed, kart.lateral_offset, kart.target_v, kart.slipstream, kart.fuel, kart.tyre_condition, int(kart.state)])
	print("STEPCOST karts=%d track=%d median_us guide=%d body=%d bumps=%d total=%d p95=%d hash=%d%d events=%d" % [simulator.karts.size(), track_index, _percentile(guide_us, 0.5), _percentile(body_us, 0.5), _percentile(bumps_us, 0.5), _percentile(total_us, 0.5), _percentile(total_us, 0.95), running, _event_hash, _event_count])
	main.free()
	await get_tree().process_frame


func _on_event(a: Variant = null, b: Variant = null, c: Variant = null, d: Variant = null) -> void:
	_event_count += 1
	_event_hash = hash([_event_hash, _event_key(a), _event_key(b), _event_key(c), _event_key(d)])


func _event_key(value: Variant) -> Variant:
	return _simulator.karts.find(value) if value is Kart else value


func _percentile(values: PackedInt64Array, share: float) -> int:
	values.sort()
	return values[int((values.size() - 1) * share)]


func _find(node: Node) -> Node:
	var script: Script = node.get_script()
	if script != null and script.resource_path.ends_with("/Track.gd"):
		return node
	for child in node.get_children():
		var found: Node = _find(child)
		if found != null:
			return found
	return null
