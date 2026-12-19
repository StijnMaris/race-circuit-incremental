extends Node
## Backwards-driving diagnostic: runs a full field with mistakes and
## overtaking on and logs every episode where a kart's body moves
## against the track direction for more than BACKWARDS_MIN_TIME.
## Run headless:
## & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_backwards.tscn
## Watchdog quits after 150s.

const KART_COUNT: int = 8
const RUN_SIM_SECONDS: float = 300.0
const TIME_SCALE: float = 4.0
const BACKWARDS_SPEED: float = -10.0
const BACKWARDS_MIN_TIME: float = 0.5

var _back_time: Dictionary = {}
var _logged: Dictionary = {}
var _trace: Dictionary = {}


func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func() -> void:
		print("BACK WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	var menu: Node = _find_by_script(main, "MainMenu.gd")
	if menu != null and menu is CanvasItem:
		(menu as CanvasItem).visible = false
	var track: Node = _find_by_script(main, "Track.gd")
	var simulator: Node = track.get("simulator")
	var classes: Array[StringName] = [&"JunkKart", &"RentalKart", &"SportKart", &"SuperKart"]
	for i in range(KART_COUNT - 1):
		track.call("_queue_pit_spawn", classes[i % classes.size()])
	simulator.set("time_scale", TIME_SCALE)
	var sim_time: float = 0.0
	var episodes: int = 0
	var flipped: bool = false
	var flip_kart: Node = null
	var flip_back_time: float = 0.0
	while sim_time < RUN_SIM_SECONDS:
		await get_tree().process_frame
		var dt: float = get_process_delta_time() * TIME_SCALE
		sim_time += dt
		var karts: Array = simulator.get("karts")
		# Forced wrong-way test: at 60 s turn kart 3 fully round at speed
		# and check it turns back (safety net in _body_steer_target).
		if not flipped and sim_time > 60.0 and karts.size() > 3:
			flipped = true
			flip_kart = karts[3]
			flip_kart.set("heading", float(flip_kart.get("heading")) + PI)
			flip_kart.set("velocity", -(flip_kart.get("velocity") as Vector2))
			_logged[flip_kart] = true
			print("BACK FORCED FLIP kart=3 at t=", snappedf(sim_time, 0.01))
		if flip_kart != null and sim_time < 75.0:
			var fs: Object = simulator.call("get_slice_at_distance", float(flip_kart.get("body_distance_along_track")))
			if (flip_kart.get("velocity") as Vector2).dot(fs.get("forward")) < BACKWARDS_SPEED:
				flip_back_time += dt
		elif flip_kart != null and sim_time >= 75.0 and _logged.get(flip_kart, false) == true:
			_logged[flip_kart] = false
			print("BACK FORCED FLIP backwards_time=", snappedf(flip_back_time, 0.01), "s (recovered if well under 15)")
		for kart in karts:
			if kart == null:
				continue
			var body_d: float = float(kart.get("body_distance_along_track"))
			var slice: Object = simulator.call("get_slice_at_distance", body_d)
			if slice == null:
				continue
			var forward: Vector2 = slice.get("forward")
			var fwd_speed: float = (kart.get("velocity") as Vector2).dot(forward)
			var line: String = "t=%.2f st=%d mt=%s body_d=%.0f guide_d=%.0f body_v=%.1f guide_v=%.1f fwd=%.0f gspd=%.0f hd_err=%.0f lap=%.0f" % [sim_time, int(kart.get("state")), str(simulator.call("_active_mistake_type", kart)), body_d, float(kart.get("distance_along_track")), float(kart.get("body_lateral_offset")), float(kart.get("lateral_offset")), fwd_speed, float(kart.get("guide_speed")), rad_to_deg(wrapf(float(kart.get("heading")) - forward.angle(), -PI, PI)), float(simulator.get("lap_length"))]
			var trace: Array = _trace.get(kart, [])
			trace.append(line)
			if trace.size() > 40:
				trace.pop_front()
			_trace[kart] = trace
			if fwd_speed < BACKWARDS_SPEED:
				_back_time[kart] = float(_back_time.get(kart, 0.0)) + dt
			else:
				_back_time[kart] = 0.0
			if float(_back_time[kart]) >= BACKWARDS_MIN_TIME and not _logged.has(kart):
				_logged[kart] = true
				episodes += 1
				print("BACK EPISODE kart=", karts.find(kart), " class=", kart.get("vehicle_class").get("class_id") if kart.get("vehicle_class") != null else "?")
				for entry in trace:
					print("   ", entry)
				_print_after(simulator, kart, karts.find(kart))
	print("BACK RESULT episodes=", episodes, " sim_s=", int(sim_time))
	get_tree().quit()


func _print_after(simulator: Node, kart: Node, index: int) -> void:
	# Follow the same kart for 4 more sim seconds to see if it loops.
	var waited: float = 0.0
	var step: int = 0
	while waited < 4.0:
		await get_tree().process_frame
		waited += get_process_delta_time() * TIME_SCALE
		step += 1
		if step % 4 != 0:
			continue
		var body_d: float = float(kart.get("body_distance_along_track"))
		var slice: Object = simulator.call("get_slice_at_distance", body_d)
		var forward: Vector2 = slice.get("forward")
		print("   AFTER k=", index, " +", snappedf(waited, 0.01), " st=", kart.get("state"), " body_d=", int(body_d), " guide_d=", int(float(kart.get("distance_along_track"))), " fwd=", int((kart.get("velocity") as Vector2).dot(forward)), " hd_err=", int(rad_to_deg(wrapf(float(kart.get("heading")) - forward.angle(), -PI, PI))), " body_v=", snappedf(float(kart.get("body_lateral_offset")), 0.1), " steer_brg=", int(rad_to_deg(wrapf(((kart.get("steer_target_pos") as Vector2) - (kart.get("position") as Vector2)).angle() - float(kart.get("heading")), -PI, PI))), " steer_dist=", int(((kart.get("steer_target_pos") as Vector2) - (kart.get("position") as Vector2)).length()), " guide_dist=", int(((simulator.call("get_guide_world_pos", kart) as Vector2) - (kart.get("position") as Vector2)).length()), " guide_brg=", int(rad_to_deg(wrapf(((simulator.call("get_guide_world_pos", kart) as Vector2) - (kart.get("position") as Vector2)).angle() - float(kart.get("heading")), -PI, PI))), " pos=", kart.get("position"))


func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null
