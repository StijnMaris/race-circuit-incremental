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
# Estimated lap time (design Sections 5 and 7.1). Harness-only copies of the
# CircuitBuilder speed-profile constants; production truth stays in
# CircuitBuilder.gd (_compute_speed_profile, REFERENCE_GRIP, CURVATURE_*).
const EST_REFERENCE_GRIP: float = 576.0
const EST_MIN_SPEED: float = 80.0
const EST_MAX_SPEED: float = 320.0
const EST_BRAKING: float = 140.0
const EST_ACCEL: float = 140.0
const EST_CURVATURE_EPSILON: float = 0.0005
const EST_CURVATURE_SMOOTHING_RADIUS: int = 4

func _ready() -> void:
	get_tree().create_timer(600.0).timeout.connect(func() -> void:
		print("DIAG WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")

func _run() -> void:
	var totals: Dictionary = {}
	var qp_totals: Dictionary = {}
	var generated_lap_times: Array[float] = []
	var generated_centre_lap_times: Array[float] = []
	var generated_qp_lap_times: Array[float] = []
	for seed_index in range(SEED_COUNT):
		var generated: Dictionary = CircuitGenerator.generate_circuit(4242 + seed_index * 104729)
		var built: Dictionary = CircuitBuilder.build_from_curve(generated["curve"], 10.0, generated["width_left"], generated["width_right"], Transform2D.IDENTITY)
		var slices: Array = built["slices"]
		print("DIAG circuit seed=", seed_index, " slices=", slices.size(), " lap=", int(built["lap_length"]))
		_measure(slices, float(built["slice_spacing"]), totals)
		var lap_est: float = _estimated_lap_time(slices, _alpha_from_slices(slices))
		var lap_est_centre: float = _estimated_lap_time(slices, _centre_alpha(slices.size()))
		generated_lap_times.append(lap_est)
		generated_centre_lap_times.append(lap_est_centre)
		print("DIAG lap_est seed=", seed_index, " lap_est=", snappedf(lap_est, 0.01), " lap_est_centre=", snappedf(lap_est_centre, 0.01))
		var qp_spacing: float = float(built["slice_spacing"])
		var qp_typed_slices: Array[TrackSlice] = _typed_slices(slices)
		var qp_solve_start_ms: int = Time.get_ticks_msec()
		var qp_result: Dictionary = RacingLineOptimizer.compute_racing_line(qp_typed_slices, qp_spacing)
		var qp_solve_ms: int = Time.get_ticks_msec() - qp_solve_start_ms
		var qp_alpha: Array[float] = _float_alpha(qp_result.get("alpha", []), slices.size())
		var qp_metrics: Dictionary = _measure_for_alpha(slices, qp_alpha, qp_spacing, qp_totals)
		var lap_est_qp: float = _estimated_lap_time(slices, qp_alpha)
		generated_qp_lap_times.append(lap_est_qp)
		print("DIAG qp seed=", seed_index, " ok=", bool(qp_result.get("ok", false)), " solve_ms=", qp_solve_ms, " lap_est_qp=", snappedf(lap_est_qp, 0.01), " dv_max_qp=", snappedf(float(qp_metrics.get("dv_max", 0.0)), 0.1), " dv_over_4_5_qp=", int(qp_metrics.get("dv_over_4_5", 0)), " bend_qp=", snappedf(float(qp_metrics.get("bend", 0.0)), 0.01), " centre_on_curved_qp_pct=", _pct(int(qp_metrics.get("centre_curved", 0)), int(qp_metrics.get("curved", 0))), " pinned_qp_pct=", _pct(int(qp_metrics.get("pinned", 0)), int(qp_metrics.get("slices", 0))))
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
		var mugello_slices: Array = simulator.get("slices")
		# Snapshot authored alpha BEFORE the optimiser call below. The
		# optimiser does not mutate slices, but the snapshot makes the
		# authored comparison base explicit and immune to any change.
		var mugello_authored_alpha: Array[float] = _alpha_from_slices(mugello_slices)
		var mugello_lap_est: float = _estimated_lap_time(mugello_slices, mugello_authored_alpha)
		var mugello_lap_est_centre: float = _estimated_lap_time(mugello_slices, _centre_alpha(mugello_slices.size()))
		print("DIAG mugello(authored) lap_est=", snappedf(mugello_lap_est, 0.01), " lap_est_centre=", snappedf(mugello_lap_est_centre, 0.01))
		var mugello_spacing: float = float(simulator.get("slice_spacing"))
		var mugello_typed_slices: Array[TrackSlice] = _typed_slices(mugello_slices)
		var mugello_qp_solve_start_ms: int = Time.get_ticks_msec()
		var mugello_qp_result: Dictionary = RacingLineOptimizer.compute_racing_line(mugello_typed_slices, mugello_spacing)
		var mugello_qp_solve_ms: int = Time.get_ticks_msec() - mugello_qp_solve_start_ms
		var mugello_qp_alpha: Array[float] = _float_alpha(mugello_qp_result.get("alpha", []), mugello_slices.size())
		var mugello_lap_est_qp: float = _estimated_lap_time(mugello_slices, mugello_qp_alpha)
		var mugello_bend_qp: float = _bend_energy_for_alpha(mugello_slices, mugello_qp_alpha, mugello_spacing)
		var mugello_bend_authored: float = float(mugello_totals.get("bend_line", 0.0))
		var alpha_diff_total: float = 0.0
		var alpha_diff_max: float = 0.0
		var alpha_diff_count: int = mini(mugello_qp_alpha.size(), mugello_authored_alpha.size())
		for diff_index in range(alpha_diff_count):
			var alpha_diff: float = absf(mugello_qp_alpha[diff_index] - mugello_authored_alpha[diff_index])
			alpha_diff_total += alpha_diff
			alpha_diff_max = maxf(alpha_diff_max, alpha_diff)
		var alpha_diff_mean: float = alpha_diff_total / float(maxi(alpha_diff_count, 1))
		var mugello_qp_curvatures: Array[float] = RacingLineOptimizer.compute_line_curvature(mugello_typed_slices, mugello_qp_alpha, mugello_spacing)
		var mugello_authored_curvatures: Array[float] = RacingLineOptimizer.compute_line_curvature(mugello_typed_slices, mugello_authored_alpha, mugello_spacing)
		print("DIAG mugello(qp) ok=", bool(mugello_qp_result.get("ok", false)), " solve_ms=", mugello_qp_solve_ms, " objective=", snappedf(float(mugello_qp_result.get("objective", 0.0)), 0.000001), " max_curvature_error=", snappedf(float(mugello_qp_result.get("max_curvature_error", 0.0)), 0.000001), " iterations=", int(mugello_qp_result.get("iterations", 0)))
		print("DIAG mugello(qp_vs_authored) lap_est_qp=", snappedf(mugello_lap_est_qp, 0.01), " lap_est_authored=", snappedf(mugello_lap_est, 0.01), " bend_qp=", snappedf(mugello_bend_qp, 0.01), " bend_authored=", snappedf(mugello_bend_authored, 0.01), " mean_abs_alpha_diff_px=", snappedf(alpha_diff_mean, 0.01), " max_abs_alpha_diff_px=", snappedf(alpha_diff_max, 0.01), " max_abs_curvature_qp=", snappedf(_max_abs_curvature(mugello_qp_curvatures), 0.000001), " max_abs_curvature_authored=", snappedf(_max_abs_curvature(mugello_authored_curvatures), 0.000001))
	print("DIAG generated%d " % SEED_COUNT, _format_totals(totals))
	print("DIAG generated_qp%d " % SEED_COUNT, _format_totals(qp_totals))
	print("DIAG generated lap_est_median=", snappedf(_median_of(generated_lap_times), 0.01), " lap_est_centre_median=", snappedf(_median_of(generated_centre_lap_times), 0.01), " lap_est_qp_median=", snappedf(_median_of(generated_qp_lap_times), 0.01), " n=", generated_lap_times.size())
	print("DIAG generated_qp_vs_legacy_vs_centre bend_qp=", snappedf(float(qp_totals.get("bend_line", 0.0)), 0.3), " bend_line=", snappedf(float(totals.get("bend_line", 0.0)), 0.3), " bend_centre=", snappedf(float(totals.get("bend_centre", 0.0)), 0.3), " centre_on_curved_qp_pct=", _pct(int(qp_totals.get("centre_curved", 0)), int(qp_totals.get("curved", 0))), " centre_on_curved_legacy_pct=", _pct(int(totals.get("centre_curved", 0)), int(totals.get("curved", 0))), " pinned_qp_pct=", _pct(int(qp_totals.get("pinned", 0)), int(qp_totals.get("slices", 0))), " pinned_legacy_pct=", _pct(int(totals.get("pinned", 0)), int(totals.get("slices", 0))), " dv_max_qp=", snappedf(float(qp_totals.get("dv_max", 0.0)), 0.1), " dv_max_legacy=", snappedf(float(totals.get("dv_max", 0.0)), 0.1), " dv_over_4_5_qp=", int(qp_totals.get("dv_over_4_5", 0)), " dv_over_4_5_legacy=", int(totals.get("dv_over_4_5", 0)))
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

# Estimated lap time (design Sections 5 and 7.1) for a candidate alpha
# array: offset polyline p[i] = slice.get_world_pos(alpha[i]), signed
# line curvature from the turn between segments p[i]-p[i-1] and
# p[i+1]-p[i] divided by their average length (same sign as centre
# curvature in CircuitBuilder: incoming.normalized().angle_to(
# outgoing.normalized()), positive = right bend on screen), wrapped
# moving-average smoothing of +/-4 slices, then the three-pass speed
# profile (REFERENCE_GRIP 576, clamp 80-320, braking/acceleration 140,
# eps 0.0005, 2x wrapped passes, per-slice seg[i] = |p[i+1]-p[i]|),
# then t = sum(seg[i] / avg(v[i], v[i+1]) with indices wrapped.
# The backward pass into slice i covers seg[i]; the forward pass from
# the previous slice covers seg[prev], the distance actually travelled.
func _estimated_lap_time(slices: Array, alpha: Array) -> float:
	var count: int = slices.size()
	if count < 3 or alpha.size() != count:
		return 0.0
	var points: Array[Vector2] = []
	points.resize(count)
	for i in range(count):
		var slice: TrackSlice = slices[i]
		points[i] = slice.get_world_pos(float(alpha[i]))
	var seg: Array[float] = []
	seg.resize(count)
	for i in range(count):
		seg[i] = points[i].distance_to(points[(i + 1) % count])
	var raw_curvature: Array[float] = []
	raw_curvature.resize(count)
	for i in range(count):
		var prev_i: int = (i - 1 + count) % count
		var next_i: int = (i + 1) % count
		var incoming: Vector2 = points[i] - points[prev_i]
		var outgoing: Vector2 = points[next_i] - points[i]
		if incoming.length_squared() <= 0.000001 or outgoing.length_squared() <= 0.000001:
			raw_curvature[i] = 0.0
			continue
		var signed_angle: float = incoming.normalized().angle_to(outgoing.normalized())
		var avg_len: float = (incoming.length() + outgoing.length()) * 0.5
		raw_curvature[i] = signed_angle / avg_len if avg_len > 0.001 else 0.0
	var smooth_curvature: Array[float] = []
	smooth_curvature.resize(count)
	for i in range(count):
		var total: float = 0.0
		for offset in range(-EST_CURVATURE_SMOOTHING_RADIUS, EST_CURVATURE_SMOOTHING_RADIUS + 1):
			total += raw_curvature[(i + offset + count) % count]
		smooth_curvature[i] = total / float(2 * EST_CURVATURE_SMOOTHING_RADIUS + 1)
	var speeds: Array[float] = []
	speeds.resize(count)
	for i in range(count):
		var raw_speed: float = sqrt(EST_REFERENCE_GRIP / maxf(absf(smooth_curvature[i]), EST_CURVATURE_EPSILON))
		speeds[i] = clampf(raw_speed, EST_MIN_SPEED, EST_MAX_SPEED)
	for _repeat in range(2):
		for step in range(count):
			var slice_index: int = count - 1 - step
			var next_speed: float = speeds[(slice_index + 1) % count]
			var allowed_braking: float = sqrt(next_speed * next_speed + 2.0 * EST_BRAKING * seg[slice_index])
			speeds[slice_index] = minf(speeds[slice_index], allowed_braking)
		for slice_index in range(count):
			var prev_i: int = (slice_index - 1 + count) % count
			var prev_speed: float = speeds[prev_i]
			var allowed_accel: float = sqrt(prev_speed * prev_speed + 2.0 * EST_ACCEL * seg[prev_i])
			speeds[slice_index] = minf(speeds[slice_index], allowed_accel)
	var lap_time: float = 0.0
	for i in range(count):
		var avg_speed: float = (speeds[i] + speeds[(i + 1) % count]) * 0.5
		if avg_speed > 0.0 and seg[i] > 0.0:
			lap_time += seg[i] / avg_speed
	return lap_time

func _alpha_from_slices(slices: Array) -> Array[float]:
	var alpha: Array[float] = []
	alpha.resize(slices.size())
	for i in range(slices.size()):
		var slice: TrackSlice = slices[i]
		alpha[i] = slice.racing_line_v
	return alpha

func _centre_alpha(count: int) -> Array[float]:
	var alpha: Array[float] = []
	alpha.resize(count)
	alpha.fill(0.0)
	return alpha

func _typed_slices(slices: Array) -> Array[TrackSlice]:
	var typed: Array[TrackSlice] = []
	typed.resize(slices.size())
	for i in range(slices.size()):
		typed[i] = slices[i] as TrackSlice
	return typed

# Copy a Variant alpha array (e.g. from the optimiser Dictionary) into
# a typed Array[float] of expected_count entries, zero-filled past
# the end of the source array.
func _float_alpha(raw_alpha: Array, expected_count: int) -> Array[float]:
	var alpha: Array[float] = []
	alpha.resize(expected_count)
	for i in range(expected_count):
		alpha[i] = float(raw_alpha[i]) if i < raw_alpha.size() else 0.0
	return alpha

# Median of a copy; for an even count (10 generated seeds) this is the
# average of the two middle values.
func _median_of(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var sorted_values: Array[float] = []
	sorted_values.assign(values)
	sorted_values.sort()
	var middle: int = sorted_values.size() / 2
	if sorted_values.size() % 2 == 1:
		return sorted_values[middle]
	return (sorted_values[middle - 1] + sorted_values[middle]) * 0.5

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

# QP candidate measurement: same metric definitions as _measure()
# above, but reading the candidate alpha[i] instead of
# slice.racing_line_v. Accumulates into totals with the same keys
# as _measure() so _format_totals() prints it unchanged. Bending
# energy uses _measure()'s bend_line formula exactly: for each
# slice, turn angle of the offset polyline at that slice in
# radians, squared, divided by maxf(spacing, 0.001). Returns the
# per-circuit dv_max / dv_over_4_5 / bend / centre_curved /
# curved / pinned / slices values. Does not print a worst-turn
# line (the QP per-seed DIAG qp line carries the headline values).
func _measure_for_alpha(slices: Array, alpha: Array, spacing: float, totals: Dictionary) -> Dictionary:
	var count: int = slices.size()
	var metrics: Dictionary = {"dv_max": 0.0, "dv_over_4_5": 0, "bend": 0.0, "centre_curved": 0, "curved": 0, "pinned": 0, "slices": count}
	if count < 3 or alpha.size() != count:
		return metrics
	var values: Array[float] = []
	values.resize(count)
	for i in range(count):
		values[i] = float(alpha[i])
	_totals_add(totals, "slices", count)
	var zone_names: Array[String] = ["STRAIGHT", "ENTRY", "APEX", "EXIT"]
	var dv_max_local: float = 0.0
	var dv_over_local: int = 0
	var bend_local: float = 0.0
	var centre_curved_local: int = 0
	var curved_local: int = 0
	var pinned_local: int = 0
	for i in range(count):
		var s: TrackSlice = slices[i]
		var next_s: TrackSlice = slices[(i + 1) % count]
		var prev_s: TrackSlice = slices[(i - 1 + count) % count]
		var prev_i: int = (i - 1 + count) % count
		var next_i: int = (i + 1) % count
		var v: float = values[i]
		var bound: float = s.usable_max_v if v >= 0.0 else -s.usable_min_v
		var pinned: bool = bound > 0.0 and absf(v) >= 0.9 * bound
		if pinned:
			_totals_add(totals, "pinned", 1)
			pinned_local += 1
		var dv: float = absf(values[next_i] - v)
		totals["dv_sum"] = float(totals.get("dv_sum", 0.0)) + dv
		totals["dv_max"] = maxf(float(totals.get("dv_max", 0.0)), dv)
		dv_max_local = maxf(dv_max_local, dv)
		if dv > 4.5:
			_totals_add(totals, "dv_over_4_5", 1)
			dv_over_local += 1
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
			curved_local += 1
			totals["inside_curved"] = float(totals.get("inside_curved", 0.0)) + inside_offset
			if absf(v) < 3.0:
				_totals_add(totals, "centre_curved", 1)
				centre_curved_local += 1
		if zone == int(GameEnums.CornerZone.APEX) and curved and inside_offset < -3.0:
			_totals_add(totals, "apex_outside_wrong", 1)
		if zone == int(GameEnums.CornerZone.APEX) and curved and inside_offset > 3.0:
			_totals_add(totals, "apex_inside_ok", 1)
		if zone == int(GameEnums.CornerZone.ENTRY) and curved and inside_offset > 3.0:
			_totals_add(totals, "entry_inside_wrong", 1)
		var line_prev: Vector2 = prev_s.get_world_pos(values[prev_i])
		var line_here: Vector2 = s.get_world_pos(v)
		var line_next: Vector2 = next_s.get_world_pos(values[next_i])
		var turn_line_deg: float = _turn_deg(line_prev, line_here, line_next)
		var turn_centre_deg: float = _turn_deg(prev_s.center_pos, s.center_pos, next_s.center_pos)
		totals["turn_line_sum"] = float(totals.get("turn_line_sum", 0.0)) + turn_line_deg
		totals["turn_centre_sum"] = float(totals.get("turn_centre_sum", 0.0)) + turn_centre_deg
		var denom: float = maxf(spacing, 0.001)
		var bend_term: float = deg_to_rad(turn_line_deg) * deg_to_rad(turn_line_deg) / denom
		totals["bend_line"] = float(totals.get("bend_line", 0.0)) + bend_term
		bend_local += bend_term
		totals["bend_centre"] = float(totals.get("bend_centre", 0.0)) + deg_to_rad(turn_centre_deg) * deg_to_rad(turn_centre_deg) / denom
	# Runs (pinned / inside / outside / centre-on-curved), index-based
	# tests because the candidate values live in values[], not slices.
	_totals_add(totals, "max_pinned_run", _max_run_indexed(count, func(idx: int) -> bool:
		var s: TrackSlice = slices[idx]
		var v: float = values[idx]
		var b: float = s.usable_max_v if v >= 0.0 else -s.usable_min_v
		return b > 0.0 and absf(v) >= 0.9 * b
	))
	_totals_add(totals, "max_inside_run", _max_run_indexed(count, func(idx: int) -> bool:
		var s: TrackSlice = slices[idx]
		return absf(s.curvature) >= STRAIGHT_THRESHOLD and values[idx] * signf(s.curvature) > 6.0
	))
	_totals_add(totals, "max_outside_run", _max_run_indexed(count, func(idx: int) -> bool:
		var s: TrackSlice = slices[idx]
		return absf(s.curvature) >= STRAIGHT_THRESHOLD and values[idx] * signf(s.curvature) < -6.0
	))
	_totals_add(totals, "max_centre_run", _max_run_indexed(count, func(idx: int) -> bool:
		var s: TrackSlice = slices[idx]
		return absf(s.curvature) >= STRAIGHT_THRESHOLD and absf(values[idx]) < 3.0
	))
	# Apex-relative sampling: same +/-10 peak definition as _measure().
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
			var rel_i: int = (i + rel + count) % count
			var key: String = "apexrel_%d" % rel
			totals[key] = float(totals.get(key, 0.0)) + values[rel_i] * peak_sign
			_totals_add(totals, "apexrel_n", 1)
	metrics["dv_max"] = dv_max_local
	metrics["dv_over_4_5"] = dv_over_local
	metrics["bend"] = bend_local
	metrics["centre_curved"] = centre_curved_local
	metrics["curved"] = curved_local
	metrics["pinned"] = pinned_local
	return metrics

# Bending energy of an alpha array over the offset polyline, using
# exactly _measure()'s bend_line formula: sum over slices of
# deg_to_rad(turn_deg)^2 / maxf(spacing, 0.001), where turn_deg is
# _turn_deg() on get_world_pos(alpha) points. Same definition as
# the Session 1.1 baselines, not a different energy.
func _bend_energy_for_alpha(slices: Array, alpha: Array, spacing: float) -> float:
	var count: int = slices.size()
	if count < 3 or alpha.size() != count:
		return 0.0
	var denom: float = maxf(spacing, 0.001)
	var bend: float = 0.0
	for i in range(count):
		var prev_s: TrackSlice = slices[(i - 1 + count) % count]
		var s: TrackSlice = slices[i]
		var next_s: TrackSlice = slices[(i + 1) % count]
		var line_prev: Vector2 = prev_s.get_world_pos(float(alpha[(i - 1 + count) % count]))
		var line_here: Vector2 = s.get_world_pos(float(alpha[i]))
		var line_next: Vector2 = next_s.get_world_pos(float(alpha[(i + 1) % count]))
		var turn_rad: float = deg_to_rad(_turn_deg(line_prev, line_here, line_next))
		bend += turn_rad * turn_rad / denom
	return bend

func _max_run_indexed(count: int, test: Callable) -> int:
	var best: int = 0
	var run: int = 0
	for i in range(count * 2):
		if bool(test.call(i % count)):
			run += 1
			best = maxi(best, run)
		else:
			run = 0
	return best

func _max_abs_curvature(curvatures: Array[float]) -> float:
	var best: float = 0.0
	for curvature in curvatures:
		best = maxf(best, absf(curvature))
	return best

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
