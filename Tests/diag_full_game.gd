extends Node

const WATCHDOG_SECONDS: float = 55.0
const SAVE_DIR: String = "user://perf"
const SETTLE_SECONDS: float = 8.0
const FRAME_SAMPLES: int = 120

var _main: Node
var _frames: int = FRAME_SAMPLES


## Needs a copied save in user://perf. Arguments: slot=1 mode=frames|race|menu|follow|shot settle=8 frames=120
func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	seed(20261230)
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("FULLGAME WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")


func _argument(key: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(key + "="):
			return argument.trim_prefix(key + "=")
	return fallback


func _run() -> void:
	SaveManager.save_dir = SAVE_DIR
	SaveManager.force_enabled = true
	load("res://Scripts/Track.gd").set("force_nested_tracks", true)
	SaveManager.pending_slot = int(_argument("slot", "1"))
	_frames = int(_argument("frames", str(FRAME_SAMPLES)))
	var load_start: int = Time.get_ticks_usec()
	_main = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	print("FULLGAME load_ms=%.0f" % (float(Time.get_ticks_usec() - load_start) / 1000.0))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var track: Node = _main.get_node("Track")
	_fill_fields(track)
	await _wait(float(_argument("settle", str(SETTLE_SECONDS))))
	var fields: Array = track._simulators().map(func(sim: RaceSimulator) -> int: return sim.karts.size())
	print("FULLGAME fields=%s waiting=%d window=%s gpu=%s" % [fields, track.get_pending_spawn_count(), DisplayServer.window_get_size(), RenderingServer.get_video_adapter_name()])
	var mode: String = _argument("mode", "frames")
	if mode == "frames" or mode == "race":
		await _measure("race, gp view")
	if mode == "frames":
		track.set_track_view(track.KART_LEVEL, 0.0)
		await _measure("race, kart view")
		track.set_track_view(track.GP_LEVEL, 0.0)
		for sim: RaceSimulator in track._simulators():
			sim.set_process(false)
		await _measure("simulators off")
		for sim: RaceSimulator in track._simulators():
			sim.set_process(true)
	if mode == "shot":
		for view: int in [track.GP_LEVEL, track.KART_LEVEL]:
			track.set_track_view(view, 0.0)
			await _wait(0.5)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(SAVE_DIR.path_join("shot_%d.png" % view))
	if mode == "frames" or mode == "follow":
		track.cinematic_camera.enter(track.simulator.karts[0])
		await _wait(1.5)
		await _measure("follow camera")
		track.cinematic_camera.exit()
		await _wait(1.5)
	if mode == "frames" or mode == "menu":
		var before: int = Time.get_ticks_usec()
		_main.get_node("UpgradesMenu").visible = true
		print("FULLGAME menu_open_ms=%.1f" % (float(Time.get_ticks_usec() - before) / 1000.0))
		await _measure("upgrades menu open")
		_main.get_node("UpgradesMenu").visible = false
	print("FULLGAME DONE")
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _measure(label: String) -> void:
	for warm in range(20):
		await get_tree().process_frame
	var times: Array[float] = []
	var gpu: float = 0.0
	var render_cpu: float = 0.0
	var viewport: RID = get_viewport().get_viewport_rid()
	var last: int = Time.get_ticks_usec()
	for index in range(_frames):
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
		render_cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
	times.sort()
	var total: float = times.reduce(func(sum: float, value: float) -> float: return sum + value, 0.0)
	print("FULLGAME %-22s avg=%.2f median=%.2f p95=%.2f worst=%.2f gpu=%.2f render_cpu=%.2f calls=%d" % [label, total / _frames, times[_frames / 2], times[int(_frames * 0.95)], times[-1], gpu / _frames, render_cpu / _frames, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])


func _fill_fields(track: Node) -> void:
	var waiting: Array[StringName] = track.get("_pending_pit_spawn_classes")
	for class_id: StringName in waiting.duplicate():
		if track._simulator_for_class(class_id).karts.size() < track.get_field_capacity():
			track._spawn_kart(false, class_id)
			waiting.erase(class_id)
