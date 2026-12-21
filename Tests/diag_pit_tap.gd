extends Node

const RUN_SECONDS: float = 230.0
const KART_COUNT: int = 4
const MISS_PROGRESS: float = 0.3

var _perfect: int = 0
var _miss: int = 0


func _ready() -> void:
	get_tree().create_timer(150.0, true, false, true).timeout.connect(func() -> void:
		print("PITTAP WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	GameEvents.PitTapResolved.connect(_on_pit_tap_resolved)
	call_deferred("_run")


func _on_pit_tap_resolved(_vehicle: Node2D, perfect: bool) -> void:
	if perfect:
		_perfect += 1
	else:
		_miss += 1


func _run() -> void:
	var mode: String = "tap_off"
	for arg in OS.get_cmdline_user_args():
		if arg == "tap_perfect" or arg == "tap_miss" or arg == "tap_off":
			mode = arg
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	var menu: Node = _find_by_script(main, "MainMenu.gd")
	if menu != null and menu is CanvasItem:
		(menu as CanvasItem).visible = false
	var track: Node = _find_by_script(main, "Track.gd")
	var simulator: Node = track.get("simulator")
	simulator.call("set_mistakes_enabled", false)
	var config: Resource = simulator.get("config_data")
	if mode == "tap_off":
		config.set("pit_tap_enabled", false)
	else:
		config.set("pit_tap_enabled", true)
	while (simulator.get("karts") as Array).size() < KART_COUNT:
		track.call("_queue_pit_spawn", &"")
		await get_tree().create_timer(1.0).timeout
	var karts: Array = (simulator.get("karts") as Array).slice(0, KART_COUNT)
	for kart in karts:
		kart.set("fuel", 12.0)
	Engine.time_scale = 4.0
	var entry_start: Dictionary = {}
	var stop_total: float = 0.0
	var stops: int = 0
	var pit_seconds: float = 0.0
	var kart_seconds: float = 0.0
	var max_queue: int = 0
	var prev_state: Dictionary = {}
	var elapsed: float = 0.0
	while elapsed < RUN_SECONDS:
		await get_tree().physics_frame
		var delta: float = get_physics_process_delta_time()
		elapsed += delta
		if mode != "tap_off" and simulator.call("get_pit_tap_kart") != null:
			var progress: float = float(simulator.call("get_pit_tap_progress"))
			if mode == "tap_perfect" and progress >= 1.0:
				simulator.call("try_pit_tap")
			elif mode == "tap_miss" and progress >= MISS_PROGRESS:
				simulator.call("try_pit_tap")
		max_queue = maxi(max_queue, (simulator.get("_pit_order") as Array).size())
		for kart in karts:
			var state: int = int(kart.get("state"))
			var before: int = int(prev_state.get(kart, -1))
			var in_pit: bool = state == int(GameEnums.GuideState.PIT_ENTRY) or state == int(GameEnums.GuideState.PIT_STOP) or state == int(GameEnums.GuideState.PIT_EXIT)
			kart_seconds += delta
			if in_pit:
				pit_seconds += delta
			if state == int(GameEnums.GuideState.PIT_ENTRY) and before != state and not entry_start.has(kart):
				entry_start[kart] = elapsed
			if before == int(GameEnums.GuideState.PIT_EXIT) and state != int(GameEnums.GuideState.PIT_EXIT) and entry_start.has(kart):
				stop_total += elapsed - float(entry_start[kart])
				stops += 1
				entry_start.erase(kart)
			prev_state[kart] = state
	var mean_stop: float = stop_total / float(stops) if stops > 0 else 0.0
	var pit_share: float = pit_seconds / kart_seconds if kart_seconds > 0.0 else 0.0
	print("PITTAP mode=", mode, " stops=", stops, " mean_stop_s=", snappedf(mean_stop, 0.01), " pit_share=", snappedf(pit_share, 0.001), " max_queue=", max_queue, " perfect=", _perfect, " miss=", _miss)
	Engine.time_scale = 1.0
	get_tree().quit()


func _find_by_script(node: Node, script_name: String) -> Node:
	var script: Script = node.get_script() as Script
	if script != null and script.resource_path.ends_with(script_name):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, script_name)
		if found != null:
			return found
	return null
