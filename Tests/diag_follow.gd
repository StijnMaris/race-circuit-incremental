extends Node
## Follow-tracking diagnostic: does the kart guide actually track
## the cruise path target, or does it stay near the centre (alpha=0)?
## Run headless:
## & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_follow.tscn
## Boots the real game, turns events OFF through the game's own F5 + F6
## toggles (Track._unhandled_input: F5 -> set_mistakes_enabled(false),
## F6 -> set_overtaking_enabled(false); together: no mistake rolls, no
## overtaking brain, no bump impulses), samples kart 0
## on Mugello, then switches to generated seed index 2 (4242 + 2*104729,
## unchanged seed) via Track._apply_new_procedural_circuit and samples again.
## Prints FOLLOW lines; one FOLLOWLAP trace line per kart at each window
## start and each time that kart completes a lap; watchdog quits after 180s.

var sample_count: int = 0
var sum_abs_alpha: float = 0.0
var sum_abs_lat_err: float = 0.0
var sum_abs_body_err: float = 0.0
var sum_lat_alpha: float = 0.0
var sum_alpha_sq: float = 0.0
var sum_abs_target_err: float = 0.0
var sum_abs_lat: float = 0.0
var sum_abs_target: float = 0.0
var sum_abs_look: float = 0.0
var sum_lat_look: float = 0.0
var sum_look_sq: float = 0.0
var sum_abs_body: float = 0.0
var sum_body_alpha: float = 0.0
var sum_body_alpha_sq: float = 0.0
var sum_abs_body_err2: float = 0.0
var state_counts: Dictionary = {}
# Last laps_completed seen per kart index, for the once-per-lap trace.
var _lap_seen: Dictionary = {}

func _ready() -> void:
	get_tree().create_timer(180.0).timeout.connect(func() -> void:
		print("FOLLOW WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")

func _run() -> void:
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	# MainMenu boots on top and pauses the scene tree; dismiss it the way
	# the Play button does, or the karts never move and every sample reads 0.
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	await get_tree().create_timer(0.5).timeout
	var track: Node = _find_by_script(main, "Track.gd")
	var simulator: Node = track.get("simulator")
	# Events off through the game's own F5 (mistakes) and F6 (overtaking)
	# toggles (no new flag), so mistake rolls, the overtaking brain and
	# bump impulses cannot contaminate the guide/body tracking numbers.
	track.call("_unhandled_input", _key(KEY_F5))
	track.call("_unhandled_input", _key(KEY_F6))
	print("FOLLOW mistakes_enabled=", simulator.get("mistakes_enabled"), " overtaking_enabled=", simulator.get("overtaking_enabled"))
	await _sample(simulator, "mugello", 18.0)
	# Switch to generated seed index 2 through the game's own F3 path.
	track.call("_apply_new_procedural_circuit", 4242 + 2 * 104729)
	await get_tree().create_timer(0.5).timeout
	await _sample(simulator, "generated-seed2", 18.0)
	print("FOLLOW ALL DONE")
	await get_tree().create_timer(0.2).timeout
	get_tree().quit()

func _sample(simulator: Node, label: String, seconds: float) -> void:
	sample_count = 0
	sum_abs_alpha = 0.0
	sum_abs_lat_err = 0.0
	sum_abs_body_err = 0.0
	sum_lat_alpha = 0.0
	sum_alpha_sq = 0.0
	sum_abs_target_err = 0.0
	sum_abs_lat = 0.0
	sum_abs_target = 0.0
	sum_abs_look = 0.0
	sum_lat_look = 0.0
	sum_look_sq = 0.0
	sum_abs_body = 0.0
	sum_body_alpha = 0.0
	sum_body_alpha_sq = 0.0
	sum_abs_body_err2 = 0.0
	state_counts.clear()
	print("FOLLOW ", label, " spacing=", float(simulator.get("slice_spacing")), " lap=", float(simulator.get("lap_length")), " slices=", (simulator.get("slices") as Array).size(), " karts=", (simulator.get("karts") as Array).size())
	var karts: Array = simulator.get("karts")
	if karts.is_empty():
		print("FOLLOW ", label, " NO KARTS")
		return
	_lap_seen.clear()
	_trace_lap(simulator, karts, label, true)
	var kart: Node = karts[0]
	var waited: float = 0.0
	while waited < seconds:
		await get_tree().create_timer(0.05).timeout
		waited += 0.05
		_trace_lap(simulator, karts, label, false)
		var dist: float = float(kart.get("distance_along_track"))
		var slice: TrackSlice = simulator.call("get_slice_at_distance", dist) as TrackSlice
		if slice == null:
			continue
		var alpha: float = float(simulator.call("_cruise_target_v", kart, simulator.call("_lateral_target_slice", kart)))
		var look_slice: TrackSlice = simulator.call("_lookahead_slice", kart) as TrackSlice
		var look_alpha: float = float(simulator.call("_cruise_target_v", kart, look_slice)) if look_slice != null else 0.0
		var lat: float = float(kart.get("lateral_offset"))
		var body_lat: float = float(kart.get("body_lateral_offset"))
		var body_slice: TrackSlice = simulator.call("get_slice_at_distance", float(kart.get("body_distance_along_track"))) as TrackSlice
		var body_alpha: float = float(simulator.call("cruise_line_v", kart, float(kart.get("body_distance_along_track"))))
		var target_v: float = float(kart.get("target_v"))
		var state_val: int = int(kart.get("state"))
		state_counts[state_val] = int(state_counts.get(state_val, 0)) + 1
		sample_count += 1
		sum_abs_alpha += absf(alpha)
		sum_abs_lat_err += absf(lat - alpha)
		sum_abs_body_err += absf(body_lat - alpha)
		sum_abs_target_err += absf(target_v - alpha)
		sum_lat_alpha += lat * alpha
		sum_alpha_sq += alpha * alpha
		sum_abs_lat += absf(lat)
		sum_abs_target += absf(target_v)
		sum_abs_look += absf(look_alpha)
		sum_lat_look += lat * look_alpha
		sum_look_sq += look_alpha * look_alpha
		sum_abs_body += absf(body_lat)
		sum_body_alpha += body_lat * body_alpha
		sum_body_alpha_sq += body_alpha * body_alpha
		sum_abs_body_err2 += absf(body_lat - body_alpha)
		if sample_count % 40 == 0:
			print("FOLLOWTRACE ", label, " t=", snappedf(waited, 0.1), " dist=", int(dist), " alpha=", snappedf(alpha, 1), " look=", snappedf(look_alpha, 1), " target=", snappedf(target_v, 1), " lat=", snappedf(lat, 1), " body=", snappedf(body_lat, 1), " body_alpha=", snappedf(body_alpha, 1), " speed=", int(float(kart.get("guide_speed"))))
	var n: float = float(maxi(sample_count, 1))
	var gain: float = sum_lat_alpha / maxf(sum_alpha_sq, 0.001)
	print("FOLLOW ", label, " n=", sample_count, " mean_abs_alpha=", snappedf(sum_abs_alpha / n, 0.1), " gain_lat_vs_alpha=", snappedf(gain, 0.01), " gain_lat_vs_look=", snappedf(sum_lat_look / maxf(sum_look_sq, 0.001), 0.01), " gain_body_vs_bodyalpha=", snappedf(sum_body_alpha / maxf(sum_body_alpha_sq, 0.001), 0.01), " mean_abs_lat=", snappedf(sum_abs_lat / n, 0.1), " mean_abs_body=", snappedf(sum_abs_body / n, 0.1), " mean_abs_target=", snappedf(sum_abs_target / n, 0.1), " mean_abs_look=", snappedf(sum_abs_look / n, 0.1), " mean_lat_err=", snappedf(sum_abs_lat_err / n, 0.1), " mean_body_err_vs_bodyalpha=", snappedf(sum_abs_body_err2 / n, 0.1), " mean_target_err=", snappedf(sum_abs_target_err / n, 0.1), " states=", state_counts)

## Session 1.1: one FOLLOWLAP line per kart per lap (plus one per kart
## at each window start, tagged start) with the guide's distance and
## lateral offset, the resolved cruise lane, _cruise_target_v and the
## ahead gap to the nearest kart ahead - so the follower and the
## passing chain can be measured instead of eyeballed.
func _trace_lap(simulator: Node, karts: Array, label: String, force: bool) -> void:
	for index in range(karts.size()):
		var traced_kart: Kart = karts[index] as Kart
		if traced_kart == null:
			continue
		var laps: int = traced_kart.laps_completed
		if not force and int(_lap_seen.get(index, laps)) == laps:
			continue
		_lap_seen[index] = laps
		var lateral_slice: TrackSlice = simulator.call("_lateral_target_slice", traced_kart) as TrackSlice
		var cruise_target_v: float = float(simulator.call("_cruise_target_v", traced_kart, lateral_slice))
		var leader: Kart = simulator.call("_nearest_leader_ahead", traced_kart) as Kart
		var ahead_gap: float = -1.0
		var leader_index: int = -1
		if leader != null:
			ahead_gap = float(simulator.call("_distance_gap_ahead", traced_kart, leader))
			leader_index = karts.find(leader)
		print("FOLLOWLAP ", label, " ", "start" if force else "lap", " kart=", index, " lap=", laps, " state=", int(traced_kart.state), " guide_distance=", int(traced_kart.distance_along_track), " guide_v=", snappedf(traced_kart.lateral_offset, 0.1), " cruise_target_v=", snappedf(cruise_target_v, 0.1), " target_v=", snappedf(traced_kart.target_v, 0.1), " ahead_gap=", snappedf(ahead_gap, 0.1), " leader=", leader_index, " guide_speed=", int(traced_kart.guide_speed))

func _key(code: Key) -> InputEventKey:
	var key_event := InputEventKey.new()
	key_event.keycode = code
	key_event.pressed = true
	return key_event

func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null
