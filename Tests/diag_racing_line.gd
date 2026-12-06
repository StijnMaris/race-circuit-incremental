extends Node
## Racing-line measurement harness (design session, 2026-12-06).
## Run: & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_racing_line.tscn
## Measures the CURRENT generated-track line (rubber band + min-bend):
## centre-sticking, outside-sticking and harsh inside-hugging, as defined
## in _measure() below, plus apex-relative offsets (slices before/at/
## after each apex peak) which do not depend on zone labels.
## Prints DIAG lines; ends with DIAG ALL DONE.
## Watchdog quits after 600s so a failed check cannot hang headless Godot.
## NOTE: shell stdout capture can truncate on quit; the same DIAG lines
## also land in the Godot app_userdata godot.log - check both.

const SEED_COUNT: int = 10
const STRAIGHT_THRESHOLD: float = 0.0012
const APEX_REL_OFFSETS: Array[int] = [-30, -20, -10, -5, 0, 5, 10, 20, 30]

func _ready() -> void:
	get_tree().create_timer(600.0).timeout.connect(func() -> void:
		print("DIAG WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")

func _run() -> void:
	var totals: Dictionary = {}
	for seed_index in range(SEED_COUNT):
		var generated: Dictionary = CircuitGenerator.generate_circuit(4242 + seed_index * 104729)
		var built: Dictionary = CircuitBuilder.build_from_curve(generated["curve"], 10.0, generated["width_left"], generated["width_right"], Transform2D.IDENTITY)
		var slices: Array = built["slices"]
		print("DIAG circuit seed=", seed_index, " slices=", slices.size(), " lap=", int(built["lap_length"]))
		_measure(slices, float(built["slice_spacing"]), totals)
	# Mugello: boot the real game and measure its (authored) slices separately.
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	var simulator: Node = _find_simulator(main)
	if simulator != null:
		var mugello_totals: Dictionary = {}
		_measure(simulator.get("slices"), float(simulator.get("slice_spacing")), mugello_totals)
		print("DIAG mugello(authored) ", _format_totals(mugello_totals))
	print("DIAG generated%d " % SEED_COUNT, _format_totals(totals))
	print("DIAG ALL DONE")
	await get_tree().create_timer(0.2).timeout
	get_tree().quit()

func _find_simulator(root_node: Node) -> Node:
	if root_node.get_script() != null and (root_node.get_script() as Script).resource_path.ends_with("RaceSimulator.gd"):
		return root_node
	for child in root_node.get_children():
		var found: Node = _find_simulator(child)
		if found != null:
			return found
	return null

# Claim checks (plain words):
# - Centre-sticking: share of curved slices with |v| < 3 px.
# - Wrong-side at apex: inside_offset < -3 px, where inside_offset is
#   racing_line_v signed toward the inside of the bend (sign(curvature)).
# - Inside at entry: inside_offset > +3 px on ENTRY slices.
# - Pinned to an edge: |v| >= 90% of that side's usable bound.
# - Harshness: max per-slice sideways step |dv|, largest turn angle of
#   the racing-line polyline vs the centre line, bending energy
#   sum(turn_rad^2 / spacing) for line vs centre.
# - Apex-relative: for each local curvature peak, inside_offset at
#   APEX_REL_OFFSETS slices from the peak, signed by the peak's own
#   curvature sign. Ideal: negative (outside) well before/after,
#   positive (inside) at 0.
func _measure(slices: Array, spacing: float, totals: Dictionary) -> void:
	var count: int = slices.size()
	if count < 3:
		return
	_totals_add(totals, "slices", count)
	var zone_names: Array[String] = ["STRAIGHT", "ENTRY", "APEX", "EXIT"]
	var worst_turn_line_deg: float = 0.0
	var worst_turn_centre_deg: float = 0.0
	var worst_turn_u: float = 0.0
	for i in range(count):
		var s: TrackSlice = slices[i]
		var next_s: TrackSlice = slices[(i + 1) % count]
		var prev_s: TrackSlice = slices[(i - 1 + count) % count]
		var v: float = s.racing_line_v
		var bound: float = s.usable_max_v if v >= 0.0 else -s.usable_min_v
		var pinned: bool = bound > 0.0 and absf(v) >= 0.9 * bound
		if pinned:
			_totals_add(totals, "pinned", 1)
		var dv: float = absf(next_s.racing_line_v - v)
		totals["dv_sum"] = float(totals.get("dv_sum", 0.0)) + dv
		totals["dv_max"] = maxf(float(totals.get("dv_max", 0.0)), dv)
		if dv > 4.5:
			_totals_add(totals, "dv_over_4_5", 1)
		var curved: bool = absf(s.curvature) >= STRAIGHT_THRESHOLD
		var inside_offset: float = v * signf(s.curvature) if curved else 0.0
		var zone: int = s.corner_zone
		var zkey: String = zone_names[mini(maxi(zone, 0), 3)]
		_totals_add(totals, "zone_" + zkey, 1)
		totals["inside_" + zkey] = float(totals.get("inside_" + zkey, 0.0)) + inside_offset
		totals["absv_" + zkey] = float(totals.get("absv_" + zkey, 0.0)) + absf(v)
		if absf(v) < 3.0:
			_totals_add(totals, "centre_" + zkey, 1)
		if pinned:
			_totals_add(totals, "pinned_" + zkey, 1)
		if curved:
			_totals_add(totals, "curved", 1)
			totals["inside_curved"] = float(totals.get("inside_curved", 0.0)) + inside_offset
			if absf(v) < 3.0:
				_totals_add(totals, "centre_curved", 1)
		if zone == int(GameEnums.CornerZone.APEX) and curved and inside_offset < -3.0:
			_totals_add(totals, "apex_outside_wrong", 1)
		if zone == int(GameEnums.CornerZone.APEX) and curved and inside_offset > 3.0:
			_totals_add(totals, "apex_inside_ok", 1)
		if zone == int(GameEnums.CornerZone.ENTRY) and curved and inside_offset > 3.0:
			_totals_add(totals, "entry_inside_wrong", 1)
		# Turn angles + bending energy of line vs centre at this slice.
		var line_prev: Vector2 = prev_s.get_world_pos(prev_s.racing_line_v)
		var line_here: Vector2 = s.get_world_pos(v)
		var line_next: Vector2 = next_s.get_world_pos(next_s.racing_line_v)
		var turn_line_deg: float = _turn_deg(line_prev, line_here, line_next)
		var turn_centre_deg: float = _turn_deg(prev_s.center_pos, s.center_pos, next_s.center_pos)
		if turn_line_deg > worst_turn_line_deg:
			worst_turn_line_deg = turn_line_deg
			worst_turn_u = s.distance_along_track
		worst_turn_centre_deg = maxf(worst_turn_centre_deg, turn_centre_deg)
		totals["turn_line_sum"] = float(totals.get("turn_line_sum", 0.0)) + turn_line_deg
		totals["turn_centre_sum"] = float(totals.get("turn_centre_sum", 0.0)) + turn_centre_deg
		var denom: float = maxf(spacing, 0.001)
		totals["bend_line"] = float(totals.get("bend_line", 0.0)) + deg_to_rad(turn_line_deg) * deg_to_rad(turn_line_deg) / denom
		totals["bend_centre"] = float(totals.get("bend_centre", 0.0)) + deg_to_rad(turn_centre_deg) * deg_to_rad(turn_centre_deg) / denom
	# Runs (pinned / inside / outside / centre-on-curved).
	_totals_add(totals, "max_pinned_run", _max_run(slices, func(s: TrackSlice) -> bool:
		var b: float = s.usable_max_v if s.racing_line_v >= 0.0 else -s.usable_min_v
		return b > 0.0 and absf(s.racing_line_v) >= 0.9 * b
	))
	_totals_add(totals, "max_inside_run", _max_run(slices, func(s: TrackSlice) -> bool:
		return absf(s.curvature) >= STRAIGHT_THRESHOLD and s.racing_line_v * signf(s.curvature) > 6.0
	))
	_totals_add(totals, "max_outside_run", _max_run(slices, func(s: TrackSlice) -> bool:
		return absf(s.curvature) >= STRAIGHT_THRESHOLD and s.racing_line_v * signf(s.curvature) < -6.0
	))
	_totals_add(totals, "max_centre_run", _max_run(slices, func(s: TrackSlice) -> bool:
		return absf(s.curvature) >= STRAIGHT_THRESHOLD and absf(s.racing_line_v) < 3.0
	))
	# Apex-relative sampling: local peaks of |curvature| in a +/-10 window.
	for i in range(count):
		var peak: TrackSlice = slices[i]
		var peak_abs: float = absf(peak.curvature)
		if peak_abs < 0.004:
			continue
		var is_peak: bool = true
		for off in range(-10, 11):
			if off == 0:
				continue
			if absf((slices[(i + off + count) % count] as TrackSlice).curvature) > peak_abs:
				is_peak = false
				break
		if not is_peak:
			continue
		_totals_add(totals, "apex_peaks", 1)
		var peak_sign: float = signf(peak.curvature)
		for rel in APEX_REL_OFFSETS:
			var rel_slice: TrackSlice = slices[(i + rel + count) % count]
			var key: String = "apexrel_%d" % rel
			totals[key] = float(totals.get(key, 0.0)) + rel_slice.racing_line_v * peak_sign
			_totals_add(totals, "apexrel_n", 1)
	print("DIAG  worst_turn_line_deg=", snappedf(worst_turn_line_deg, 0.1), " at_u=", int(worst_turn_u), " worst_turn_centre_deg=", snappedf(worst_turn_centre_deg, 0.1), " spacing=", snappedf(spacing, 0.2))

func _totals_add(totals: Dictionary, key: String, amount: int) -> void:
	if key.begins_with("max_"):
		totals[key] = maxi(int(totals.get(key, 0)), amount)
	else:
		totals[key] = int(totals.get(key, 0)) + amount

func _max_run(slices: Array, test: Callable) -> int:
	var count: int = slices.size()
	var best: int = 0
	var run: int = 0
	for i in range(count * 2):
		if bool(test.call(slices[i % count])):
			run += 1
			best = maxi(best, run)
		else:
			run = 0
	return best

func _turn_deg(a: Vector2, b: Vector2, c: Vector2) -> float:
	var v1: Vector2 = b - a
	var v2: Vector2 = c - b
	if v1.length() < 0.001 or v2.length() < 0.001:
		return 0.0
	return absf(rad_to_deg(v1.normalized().angle_to(v2.normalized())))

func _pct(part: int, whole: int) -> float:
	return snappedf(100.0 * float(part) / float(maxi(whole, 1)), 0.1)

func _mean(totals: Dictionary, key: String, whole_key: String) -> float:
	return snappedf(float(totals.get(key, 0.0)) / float(maxi(int(totals.get(whole_key, 0)), 1)), 0.1)

func _format_totals(t: Dictionary) -> String:
	var parts: Array[String] = []
	parts.append("slices=%d" % int(t.get("slices", 0)))
	parts.append("curved=%d centre_on_curved=%s%% mean_inside_on_curved=%spx" % [int(t.get("curved", 0)), _pct(int(t.get("centre_curved", 0)), int(t.get("curved", 0))), _mean(t, "inside_curved", "curved")])
	for zkey in ["STRAIGHT", "ENTRY", "APEX", "EXIT"]:
		var zn: int = int(t.get("zone_" + zkey, 0))
		if zn == 0:
			continue
		parts.append("%s n=%d mean_inside=%spx mean_absv=%spx centre=%s%% pinned=%s%%" % [zkey, zn, _mean(t, "inside_" + zkey, "zone_" + zkey), _mean(t, "absv_" + zkey, "zone_" + zkey), _pct(int(t.get("centre_" + zkey, 0)), zn), _pct(int(t.get("pinned_" + zkey, 0)), zn)])
	parts.append("apex_outside_wrong=%d apex_inside_ok=%d entry_inside_wrong=%d" % [int(t.get("apex_outside_wrong", 0)), int(t.get("apex_inside_ok", 0)), int(t.get("entry_inside_wrong", 0))])
	parts.append("pinned_all=%s%% max_pinned_run=%d max_inside_run=%d max_outside_run=%d max_centre_run=%d" % [_pct(int(t.get("pinned", 0)), int(t.get("slices", 0))), int(t.get("max_pinned_run", 0)), int(t.get("max_inside_run", 0)), int(t.get("max_outside_run", 0)), int(t.get("max_centre_run", 0))])
	parts.append("dv_mean=%spx dv_max=%spx dv_over_4_5=%d turn_line_mean_deg=%s turn_centre_mean_deg=%s bend_line=%s bend_centre=%s" % [snappedf(float(t.get("dv_sum", 0.0)) / float(maxi(int(t.get("slices", 0)), 1)), 0.2), snappedf(float(t.get("dv_max", 0.0)), 0.1), int(t.get("dv_over_4_5", 0)), snappedf(float(t.get("turn_line_sum", 0.0)) / float(maxi(int(t.get("slices", 0)), 1)), 0.2), snappedf(float(t.get("turn_centre_sum", 0.0)) / float(maxi(int(t.get("slices", 0)), 1)), 0.2), snappedf(float(t.get("bend_line", 0.0)), 0.3), snappedf(float(t.get("bend_centre", 0.0)), 0.3)])
	var apex_n: int = maxi(int(t.get("apex_peaks", 0)), 1)
	var apex_parts: Array[String] = []
	for rel in APEX_REL_OFFSETS:
		apex_parts.append("%+d:%spx" % [rel, snappedf(float(t.get("apexrel_%d" % rel, 0.0)) / float(apex_n), 0.1)])
	parts.append("apex_peaks=%d apexrel_inside(mean,neg=outside) %s" % [int(t.get("apex_peaks", 0)), " ".join(apex_parts)])
	return " ".join(parts)
