extends Node
## Spawn wiggle diagnostic: samples a freshly spawned kart every physics
## frame for its first seconds and prints how far its nose points away
## from the track direction, plus where the guide sits relative to the body.
## Run headless:
## & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_spawn.tscn
## Watchdog quits after 60s.

const SAMPLE_SECONDS: float = 5.0


func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("SPAWN WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	# MainMenu pauses the tree on boot; skip it like pressing Play.
	await get_tree().process_frame
	get_tree().paused = false
	var menu: Node = _find_by_script(main, "MainMenu.gd")
	if menu != null and menu is CanvasItem:
		(menu as CanvasItem).visible = false
	var track: Node = _find_by_script(main, "Track.gd")
	if track == null:
		print("SPAWN NO TRACK")
		get_tree().quit()
		return
	var simulator: Node = track.get("simulator")
	simulator.call("set_mistakes_enabled", false)
	simulator.call("set_overtaking_enabled", false)
	var karts: Array = simulator.get("karts")
	if karts.is_empty():
		print("SPAWN NO FIRST KART")
	else:
		await _sample(simulator, karts[0], "first")
	track.call("_queue_pit_spawn", &"")
	await get_tree().physics_frame
	karts = simulator.get("karts")
	await _sample(simulator, karts[karts.size() - 1], "bought")
	print("SPAWN ALL DONE")
	get_tree().quit()


func _sample(simulator: Node, kart: Node, label: String) -> void:
	var waited: float = 0.0
	var max_err: float = 0.0
	var behind_frames: int = 0
	var frames: int = 0
	var reversals: int = 0
	var prev_sign: float = 0.0
	print("SPAWN ", label, " state=", kart.get("state"), " v=", snappedf(float(kart.get("lateral_offset")), 0.1), " d=", snappedf(float(kart.get("distance_along_track")), 0.1))
	while waited < SAMPLE_SECONDS:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		frames += 1
		var slice: Object = simulator.call("get_slice_at_distance", float(kart.get("body_distance_along_track")))
		var forward: Vector2 = slice.get("forward")
		var heading: float = float(kart.get("heading"))
		var err: float = rad_to_deg(wrapf(heading - forward.angle(), -PI, PI))
		max_err = maxf(max_err, absf(err))
		if absf(err) > 2.0:
			var s: float = signf(err)
			if prev_sign != 0.0 and s != prev_sign:
				reversals += 1
			prev_sign = s
		var guide_pos: Vector2 = simulator.call("get_guide_world_pos", kart)
		var pos: Vector2 = kart.get("position")
		var along: float = (guide_pos - pos).dot(forward)
		if along < 0.0:
			behind_frames += 1
		if frames % 9 == 0:
			print("  t=", snappedf(waited, 0.01), " err_deg=", snappedf(err, 0.1), " state=", kart.get("state"), " speed=", snappedf((kart.get("velocity") as Vector2).length(), 0.1), " guide_speed=", snappedf(float(kart.get("guide_speed")), 0.1), " guide_ahead=", snappedf(along, 0.1), " guide_side=", snappedf((guide_pos - pos).dot(forward.orthogonal()), 0.1))
	print("SPAWN ", label, " RESULT max_err_deg=", snappedf(max_err, 0.1), " side_flips=", reversals, " guide_behind_frames=", behind_frames, "/", frames)


func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null
