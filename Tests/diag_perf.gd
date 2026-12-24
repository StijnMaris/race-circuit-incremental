extends Node

const WATCHDOG_SECONDS: float = 170.0
const FRAME_SAMPLES: int = 240
const SPLIT_STEPS: int = 600
const FIELD_SIZES: Array[int] = [8, 16]
const CLASS_IDS: Array[StringName] = [&"JunkKart", &"RentalKart", &"SportKart", &"MX5", &"GT4", &"Formula4", &"GT3", &"Formula1"]


func _ready() -> void:
	seed(20261224)
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("PERF WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	main.get_node("MainMenu").call("StartGame")
	await get_tree().create_timer(0.5).timeout
	var track: Node = _find(main)
	var simulator: RaceSimulator = track.get("simulator") as RaceSimulator
	simulator.set_mistakes_enabled(false)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	print("PERF gpu=", RenderingServer.get_video_adapter_name(), " window=", DisplayServer.window_get_size())
	for field_size in FIELD_SIZES:
		while simulator.karts.size() < field_size:
			track.call("_spawn_kart", false, CLASS_IDS[simulator.karts.size() % CLASS_IDS.size()])
		await get_tree().create_timer(3.0).timeout
		for scale in [1.0, 2.0, 4.0]:
			await _measure_frames(simulator, field_size, scale)
		simulator.set_process(false)
		await _measure_frames(simulator, field_size, 0.0)
		_measure_split(simulator, field_size)
		simulator.set_process(true)
	print("PERF ALL DONE")
	get_tree().quit()


func _measure_frames(simulator: RaceSimulator, field_size: int, scale: float) -> void:
	simulator.time_scale = maxf(scale, 1.0)
	for warm in range(30):
		await get_tree().process_frame
	var frames: Array[float] = []
	var gpu: float = 0.0
	var render_cpu: float = 0.0
	var viewport: RID = get_viewport().get_viewport_rid()
	var last: int = Time.get_ticks_usec()
	for index in range(FRAME_SAMPLES):
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		frames.append(float(now - last) / 1000.0)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
		render_cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
	frames.sort()
	var total: float = 0.0
	for value in frames:
		total += value
	print("PERF karts=%d speed=%s avg_ms=%.2f p95_ms=%.2f worst_ms=%.2f gpu_ms=%.2f render_cpu_ms=%.2f draw_calls=%d" % [field_size, "sim_off" if scale == 0.0 else "%dx" % int(scale), total / FRAME_SAMPLES, frames[int(FRAME_SAMPLES * 0.95)], frames[-1], gpu / FRAME_SAMPLES, render_cpu / FRAME_SAMPLES, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])


func _measure_split(simulator: RaceSimulator, field_size: int) -> void:
	var guide: int = 0
	var body: int = 0
	var bumps: int = 0
	var plans: int = 0
	var trajectories: int = 0
	var planned: int = 0
	for step in range(SPLIT_STEPS):
		var a: int = Time.get_ticks_usec()
		simulator._step_guide(RaceSimulator.FIXED_DT)
		var b: int = Time.get_ticks_usec()
		simulator._step_body(RaceSimulator.FIXED_DT)
		var c: int = Time.get_ticks_usec()
		simulator._resolve_bumps()
		var d: int = Time.get_ticks_usec()
		guide += b - a
		body += c - b
		bumps += d - c
		if step % 10 == 0:
			var ordered: Array[Kart] = simulator._build_sorted_karts()
			simulator._lane_plan._trajectories.clear()
			var e: int = Time.get_ticks_usec()
			for kart in ordered:
				simulator._lane_plan._trajectory(kart, simulator._lane_plan.horizon_seconds(kart))
			var f: int = Time.get_ticks_usec()
			for index in range(ordered.size()):
				simulator._lane_plan.plan_for(ordered[index], ordered, index)
			trajectories += f - e
			plans += Time.get_ticks_usec() - f
			planned += 1
	print("PERF karts=%d per_step_us guide=%d (of which overtaking+plans) body=%d bumps=%d | full plan of whole field: trajectories=%d plans=%d" % [field_size, guide / SPLIT_STEPS, body / SPLIT_STEPS, bumps / SPLIT_STEPS, trajectories / planned, plans / planned])


func _find(node: Node) -> Node:
	var script: Script = node.get_script()
	if script != null and script.resource_path.ends_with("/Track.gd"):
		return node
	for child in node.get_children():
		var found: Node = _find(child)
		if found != null:
			return found
	return null
