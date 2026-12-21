extends Node

const SIM_SECONDS: float = 480.0
const TIME_SCALE: float = 8.0

var _overtakes: int = 0


func _ready() -> void:
	get_tree().create_timer(200.0, true, false, true).timeout.connect(func() -> void:
		print("OVT WATCHDOG TIMEOUT")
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
	var track: Node = _find(main, "Track.gd")
	var simulator: Node = track.get("simulator")
	simulator.call("set_mistakes_enabled", false)
	var classes: Array[StringName] = [&"JunkKart", &"RentalKart", &"SportKart", &"SuperKart"]
	for i in 7:
		track.call("_spawn_kart", false, classes[(i + 1) % classes.size()])
	GameEvents.OvertakeCompleted.connect(func(_a: Node2D, _b: Node2D) -> void: _overtakes += 1)
	Engine.time_scale = TIME_SCALE
	await get_tree().create_timer(SIM_SECONDS, true, false, false).timeout
	Engine.time_scale = 1.0
	var laps: int = 0
	var karts: Array = simulator.get("karts")
	for k in karts:
		laps += int(k.get("laps_completed"))
	print("OVT karts=", karts.size(), " lap_len=", int(simulator.get("lap_length")), " kart_laps=", laps, " overtakes=", _overtakes, " per_kart_lap=", snappedf(float(_overtakes) / maxf(1.0, float(laps)), 0.01))
	get_tree().quit()


func _find(node: Node, script_file: String) -> Node:
	var s: Script = node.get_script() as Script
	if s != null and s.resource_path.ends_with(script_file):
		return node
	for c in node.get_children():
		var r: Node = _find(c, script_file)
		if r != null:
			return r
	return null
