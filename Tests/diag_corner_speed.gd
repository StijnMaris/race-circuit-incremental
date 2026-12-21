extends Node

const CLASS_IDS: Array[StringName] = [&"JunkKart", &"RentalKart", &"SportKart", &"MX5", &"GT4", &"Formula4", &"SuperKart", &"GT3", &"MP4_4"]
const TIME_SCALE: float = 8.0
const RUN_CAP_SECONDS: float = 400.0
const WATCHDOG_SECONDS: float = 900.0

var _corner_target_max: float = 0.0
var _track: Node
var _simulator: Node


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("CORNER WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	await get_tree().create_timer(0.5).timeout
	_track = _find(main, "Track.gd")
	_simulator = _track.get("simulator")
	_simulator.call("set_mistakes_enabled", false)
	_simulator.call("set_overtaking_enabled", false)
	var targets: Array[float] = []
	for s in _simulator.get("slices"):
		targets.append(float(s.get("target_speed")))
	targets.sort()
	_corner_target_max = targets[int(targets.size() * 0.2)]
	print("CORNER slices=", targets.size(), " target_speed min=", int(targets[0]), " p20=", int(_corner_target_max), " median=", int(targets[targets.size() / 2]), " max=", int(targets[-1]))
	Engine.time_scale = TIME_SCALE
	var results: Dictionary = {}
	for class_id in CLASS_IDS:
		var configured: Dictionary = await _run_class(class_id, false)
		var forced: Dictionary = await _run_class(class_id, true)
		results[class_id] = [configured, forced]
		print("CORNER ", class_id, " factor=", configured["factor"], " | configured: ", _format(configured), " | factor=1.0: ", _format(forced))
	Engine.time_scale = 1.0
	_print_summary(results)
	get_tree().quit()


func _run_class(class_id: StringName, force_factor_one: bool) -> Dictionary:
	for k in _simulator.get("karts").duplicate():
		_simulator.call("remove_kart", k)
		k.queue_free()
	var kart: Node = _track.call("_spawn_kart", false, class_id)
	if kart == null:
		return {"factor": 0.0, "lap_time": -1.0, "corner_mean": 0.0, "min": 0.0, "max": 0.0}
	kart.set("corner_confidence", 1.0)
	var factor: float = float(kart.get("corner_speed_factor"))
	if force_factor_one:
		kart.set("corner_speed_factor", 1.0)
	var elapsed: float = 0.0
	var lap_start: float = -1.0
	var lap_time: float = -1.0
	var corner_sum: float = 0.0
	var corner_count: int = 0
	var min_speed: float = 100000.0
	var max_speed: float = 0.0
	while elapsed < RUN_CAP_SECONDS:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		var laps: int = int(kart.get("laps_completed"))
		if laps >= 2:
			lap_time = elapsed - lap_start
			break
		if laps == 1 and lap_start < 0.0:
			lap_start = elapsed
		if laps == 1:
			var speed: float = (kart.get("velocity") as Vector2).length()
			min_speed = minf(min_speed, speed)
			max_speed = maxf(max_speed, speed)
			var slice: Object = _simulator.call("get_slice_at_distance", float(kart.get("distance_along_track")))
			if slice != null and float(slice.get("target_speed")) <= _corner_target_max:
				corner_sum += speed
				corner_count += 1
	if min_speed > max_speed:
		min_speed = 0.0
	return {
		"factor": factor,
		"lap_time": lap_time,
		"corner_mean": corner_sum / float(maxi(corner_count, 1)),
		"min": min_speed,
		"max": max_speed,
	}


func _format(r: Dictionary) -> String:
	return "lap=" + str(snappedf(float(r["lap_time"]), 0.1)) + "s corner_mean=" + str(int(r["corner_mean"])) + " min=" + str(int(r["min"])) + " max=" + str(int(r["max"]))


func _print_summary(results: Dictionary) -> void:
	var order: Array = []
	for class_id in CLASS_IDS:
		order.append([float(results[class_id][0]["lap_time"]), class_id])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var names: Array[String] = []
	for entry in order:
		names.append(str(entry[1]))
	print("CORNER lap_time_order_fastest_first=", ", ".join(names))
	print("CORNER expected_order=MP4_4, GT3, SuperKart, Formula4, GT4, MX5, SportKart, RentalKart, JunkKart")
	var changed: int = 0
	for class_id in CLASS_IDS:
		var conf: Dictionary = results[class_id][0]
		var forced: Dictionary = results[class_id][1]
		var f: float = float(conf["factor"])
		var cm_conf: float = float(conf["corner_mean"])
		var cm_forced: float = float(forced["corner_mean"])
		var moved: bool = absf(f - 1.0) < 0.001 or (cm_conf - cm_forced) * (f - 1.0) > 0.0
		if not moved:
			changed += 1
	print("CORNER classes_where_factor_did_not_move_corner_speed_the_right_way=", changed)
	print("CORNER ALL DONE")


func _find(node: Node, script_file: String) -> Node:
	var s: Script = node.get_script() as Script
	if s != null and s.resource_path.ends_with(script_file):
		return node
	for c in node.get_children():
		var r: Node = _find(c, script_file)
		if r != null:
			return r
	return null
