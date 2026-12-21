extends Node

const WEIGHTS: Array[float] = [-0.9, -0.75, -0.5, -0.25, 0.0, 1.0]
const WATCHDOG_SECONDS: float = 120.0
const CORNER_CURVATURE: float = 0.004


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("LINE WATCHDOG TIMEOUT")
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
	var slices: Array = simulator.get("slices")
	print("LINE slices=", slices.size())
	var reference: PackedFloat32Array = simulator.get("reference_line")
	print("LINE reference samples=", reference.size())
	var reference_n: Array[float] = _resample(reference, slices.size())
	var configs: Array = [["corner_pins", true], ["solver_only", false]]
	for config in configs:
		var started: int = Time.get_ticks_msec()
		simulator.call("_build_racing_line", 0.0, false, config[1])
		var solve_ms: int = Time.get_ticks_msec() - started
		var stats: Dictionary = _evaluate(slices)
		var line_n: Array[float] = []
		var mean_abs: float = 0.0
		for slice in slices:
			line_n.append(slice.racing_line_n)
			mean_abs += absf(slice.racing_line_n)
		print("LINE ", config[0], " ms=", solve_ms, " time=", snappedf(stats["time"], 0.001), " length=", int(stats["length"]), " mean_abs_n=", snappedf(mean_abs / float(maxi(line_n.size(), 1)), 0.01), " corr_vs_real=", snappedf(_correlation(line_n, reference_n), 0.01))
	simulator.call("_build_racing_line")
	get_tree().quit()


func _evaluate(slices: Array) -> Dictionary:
	var count: int = slices.size()
	var points: Array[Vector2] = []
	var line_slices: Array[TrackSlice] = []
	for slice in slices:
		var point: Vector2 = slice.get_world_pos(slice.get_line_v(slice.racing_line_n))
		points.append(point)
		var line_slice := TrackSlice.new()
		line_slice.center_pos = point
		line_slices.append(line_slice)
	var raw: Array[float] = []
	raw.resize(count)
	for i in range(count):
		var prev_i: int = (i - 1 + count) % count
		var next_i: int = (i + 1) % count
		var incoming: Vector2 = points[i] - points[prev_i]
		var outgoing: Vector2 = points[next_i] - points[i]
		var step: float = (incoming.length() + outgoing.length()) * 0.5
		raw[i] = incoming.normalized().angle_to(outgoing.normalized()) / maxf(step, 0.001)
	var radius: int = CircuitBuilder.CURVATURE_SMOOTHING_RADIUS
	var smoothed: Array[float] = []
	smoothed.resize(count)
	for i in range(count):
		var total: float = 0.0
		for offset in range(-radius, radius + 1):
			total += raw[posmod(i + offset, count)]
		smoothed[i] = total / float(2 * radius + 1)
		line_slices[i].curvature = smoothed[i]
	CircuitBuilder._compute_speed_profile(line_slices)
	var time: float = 0.0
	var length: float = 0.0
	for i in range(count):
		var next_i: int = (i + 1) % count
		var seg: float = points[i].distance_to(points[next_i])
		var speed: float = (line_slices[i].target_speed + line_slices[next_i].target_speed) * 0.5
		length += seg
		time += seg / speed
	var variation: float = 0.0
	var peak: float = 0.0
	for i in range(count):
		variation += absf(smoothed[(i + 1) % count] - smoothed[i])
		peak = maxf(peak, absf(smoothed[i]))
	print("LINE curvature_variation=", snappedf(variation, 0.0001), " peak=", snappedf(peak, 0.0001))
	return {"time": time, "length": length, "apexes": _apex_positions(smoothed, slices)}


func _apex_positions(curvature: Array[float], slices: Array) -> Array:
	var count: int = curvature.size()
	var apexes: Array = []
	var start: int = -1
	for i in range(count * 2):
		var in_corner: bool = absf(curvature[i % count]) > CORNER_CURVATURE
		if in_corner and start < 0:
			start = i
		elif not in_corner and start >= 0:
			var best: int = start
			for j in range(start, i):
				if absf(curvature[j % count]) > absf(curvature[best % count]):
					best = j
			if start < count:
				apexes.append(snappedf(float(best - start) / float(maxi(i - start, 1)), 0.01))
			start = -1
	return apexes


func _resample(samples: PackedFloat32Array, count: int) -> Array[float]:
	var result: Array[float] = []
	if samples.size() < 2:
		return result
	for i in range(count):
		var position: float = float(i) / float(count) * float(samples.size())
		var index_a: int = int(position) % samples.size()
		result.append(lerpf(samples[index_a], samples[(index_a + 1) % samples.size()], position - floorf(position)))
	return result


func _correlation(a: Array[float], b: Array[float]) -> float:
	if a.size() != b.size() or a.is_empty():
		return 0.0
	var mean_a: float = 0.0
	var mean_b: float = 0.0
	for i in range(a.size()):
		mean_a += a[i]
		mean_b += b[i]
	mean_a /= float(a.size())
	mean_b /= float(b.size())
	var covariance: float = 0.0
	var spread_a: float = 0.0
	var spread_b: float = 0.0
	for i in range(a.size()):
		covariance += (a[i] - mean_a) * (b[i] - mean_b)
		spread_a += (a[i] - mean_a) * (a[i] - mean_a)
		spread_b += (b[i] - mean_b) * (b[i] - mean_b)
	return covariance / sqrt(maxf(spread_a * spread_b, 0.000001))


func _find(node: Node, script_name: String) -> Node:
	var script: Script = node.get_script()
	if script != null and script.resource_path.ends_with(script_name):
		return node
	for child in node.get_children():
		var found: Node = _find(child, script_name)
		if found != null:
			return found
	return null
