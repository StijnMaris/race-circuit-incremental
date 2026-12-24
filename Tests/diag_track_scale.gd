extends Node

const WATCHDOG_SECONDS: float = 90.0
const JUMP_THRESHOLD: float = 2.0
const JUMP_SAMPLE_SECONDS: float = 30.0
const BEND_MIN_CURVATURE: float = 0.01
const BEND_LANE_OFFSET: float = 15.0


func _ready() -> void:
	seed(20261223)
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("SCALEDIAG WATCHDOG TIMEOUT")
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
	var simulator: RaceSimulator = track.get("simulator") as RaceSimulator
	simulator.set_mistakes_enabled(false)
	var names: PackedStringArray = track.get("trackNames")
	for track_index in range(names.size()):
		track.call("_apply_track", track_index)
		_print_scale(simulator, names[track_index])
		_print_bend_factor(simulator, names[track_index])
	track.call("_apply_track", 0)
	await _print_body_distance_jumps(simulator, names[0])
	print("SCALEDIAG ALL DONE")
	get_tree().quit()


func _print_scale(simulator: RaceSimulator, track_name: String) -> void:
	var world_length: float = 0.0
	var ratio_min: float = INF
	var ratio_max: float = 0.0
	var count: int = simulator.slices.size()
	for index in range(count):
		var segment: float = simulator.slices[index].center_pos.distance_to(simulator.slices[(index + 1) % count].center_pos)
		world_length += segment
		ratio_min = minf(ratio_min, segment / simulator.slice_spacing)
		ratio_max = maxf(ratio_max, segment / simulator.slice_spacing)
	print("SCALEDIAG %s slices=%d spacing=%.2f lap_length=%.0f world_length=%.0f world_per_unit=%.3f segment_ratio=[%.2f..%.2f] kart_scale=%.3f" % [track_name, count, simulator.slice_spacing, simulator.lap_length, world_length, world_length / maxf(simulator.lap_length, 1.0), ratio_min, ratio_max, simulator.kart_width_scale])


func _print_bend_factor(simulator: RaceSimulator, track_name: String) -> void:
	var count: int = simulator.slices.size()
	var samples: int = 0
	var real_total: float = 0.0
	var code_total: float = 0.0
	var code_error: float = 0.0
	for index in range(count):
		var slice: TrackSlice = simulator.slices[index]
		if absf(slice.curvature) < BEND_MIN_CURVATURE:
			continue
		var next: TrackSlice = simulator.slices[(index + 1) % count]
		var inside_v: float = signf(slice.curvature) * BEND_LANE_OFFSET
		var real: float = slice.get_world_pos(inside_v).distance_to(next.get_world_pos(inside_v)) / simulator.slice_spacing
		var code: float = slice.lane_stretch(inside_v)
		real_total += real
		code_total += code
		code_error += absf(code - real)
		samples += 1
	var divisor: float = maxf(float(samples), 1.0)
	print("SCALEDIAG %s inside lane at %.0fpx, bends n=%d: real_length_factor=%.2f lane_stretch=%.2f mean_error=%.2f" % [track_name, BEND_LANE_OFFSET, samples, real_total / divisor, code_total / divisor, code_error / divisor])


func _print_body_distance_jumps(simulator: RaceSimulator, track_name: String) -> void:
	simulator.set_process(false)
	if simulator.karts.is_empty():
		print("SCALEDIAG jumps skipped, no karts")
		return
	var kart: Kart = simulator.karts[0]
	var steps: int = int(JUMP_SAMPLE_SECONDS / RaceSimulator.FIXED_DT)
	var forward_jumps: int = 0
	var backward_steps: int = 0
	var biggest_error: float = 0.0
	var travelled: float = 0.0
	var tracked: float = 0.0
	for step in range(steps):
		var before: float = kart.body_distance_along_track
		simulator._step_guide(RaceSimulator.FIXED_DT)
		simulator._step_body(RaceSimulator.FIXED_DT)
		var moved: float = kart.velocity.length() * RaceSimulator.FIXED_DT
		var delta: float = simulator._nearest_lap_delta(before, kart.body_distance_along_track)
		var error: float = delta - moved
		travelled += moved
		tracked += delta
		biggest_error = maxf(biggest_error, absf(error))
		if error > JUMP_THRESHOLD:
			forward_jumps += 1
		if delta < -0.01:
			backward_steps += 1
		if step % 600 == 0:
			await get_tree().process_frame
	print("SCALEDIAG %s body_distance over %.0fs: travelled_px=%.0f track_distance=%.0f forward_jumps=%d backward_steps=%d biggest_step_error=%.2f" % [track_name, JUMP_SAMPLE_SECONDS, travelled, tracked, forward_jumps, backward_steps, biggest_error])


func _find(node: Node, script_name: String) -> Node:
	var script: Script = node.get_script()
	if script != null and script.resource_path.ends_with(script_name):
		return node
	for child in node.get_children():
		var found: Node = _find(child, script_name)
		if found != null:
			return found
	return null
