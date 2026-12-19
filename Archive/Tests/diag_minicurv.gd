extends Node
## Min-curvature candidate shoot-out (design session, 2026-12-06).
## Run: & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_minicurv.tscn
## Candidate = global lane search minimising total bending energy
## (sum turn^2 / segment length) over 4px lanes, corridor-clamped,
## run over two laps of the loop (second lap values are read out, so
## the open-chain ends do not matter). Harness ONLY - builder untouched.
## Curves: generated seeds 0-1 (today's ellipses, legacy check),
## stadium (straights + semicircles), roadcourse (straights, bends,
## concave chicane kink - the future-generator-like shape).
## Prints DIAG2 lines; watchdog quits after 600s. Shell stdout can
## truncate on quit; full lines also land in godot.log - check both.

const LANE_STEP: float = 4.0
const LANE_MIN: float = -24.0
const LANE_MAX: float = 24.0
const MAX_LANE_JUMP: int = 2
const EDGE_MARGIN: float = 6.0
const INF_COST: float = 1e18
# Estimated lap time (design Sections 5 and 7.1), copied from
# Tests/diag_racing_line.gd (Session 1.1): harness-only copies of the
# CircuitBuilder speed-profile constants, so every candidate profile
# below can print a comparable lap_est on its own DIAG2 line.
const EST_REFERENCE_GRIP: float = 576.0
const EST_MIN_SPEED: float = 80.0
const EST_MAX_SPEED: float = 320.0
const EST_BRAKING: float = 140.0
const EST_ACCEL: float = 140.0
const EST_CURVATURE_EPSILON: float = 0.0005
const EST_CURVATURE_SMOOTHING_RADIUS: int = 4

func _ready() -> void:
	get_tree().create_timer(600.0).timeout.connect(func() -> void:
		print("DIAG2 WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")

func _run() -> void:
	for seed_index in range(2):
		var generated: Dictionary = CircuitGenerator.generate_circuit(4242 + seed_index * 104729)
		var built: Dictionary = CircuitBuilder.build_from_curve(generated["curve"], 10.0, generated["width_left"], generated["width_right"], Transform2D.IDENTITY)
		_compare("generated%d" % seed_index, built["slices"], float(built["slice_spacing"]))
	var stadium: Dictionary = _build_synthetic(_stadium_points())
	_compare("stadium", stadium["slices"], float(stadium["spacing"]))
	var roadcourse: Dictionary = _build_synthetic(_roadcourse_points())
	_compare("roadcourse", roadcourse["slices"], float(roadcourse["spacing"]))
	print("DIAG2 ALL DONE")
	await get_tree().create_timer(0.2).timeout
	get_tree().quit()

func _build_synthetic(points: Array) -> Dictionary:
	var typed_points: Array[Vector2] = []
	for p in points:
		typed_points.append(p as Vector2)
	var curve: Curve2D = CircuitGenerator._build_closed_curve(typed_points) as Curve2D
	var built: Dictionary = CircuitBuilder.build_from_curve(curve, 10.0, 30.0, 30.0, Transform2D.IDENTITY)
	return {"slices": built["slices"], "spacing": float(built["slice_spacing"])}

func _compare(label: String, slices: Array, spacing: float) -> void:
	if slices.is_empty():
		print("DIAG2 ", label, " EMPTY")
		return
	var centre_values: Array[float] = []
	centre_values.resize(slices.size())
	var current_values: Array[float] = []
	current_values.resize(slices.size())
	for i in range(slices.size()):
		centre_values[i] = 0.0
		current_values[i] = (slices[i] as TrackSlice).racing_line_v
	var candidate: Array[float] = _minicurv_candidate(slices)
	print("DIAG2 curve=", label, " slices=", slices.size())
	_profile(label + ":centre", slices, centre_values)
	_profile(label + ":current", slices, current_values)
	_profile(label + ":minicurv-lanesearch", slices, candidate)
	# QP candidate (Session 2.1 solver): minimum-curvature FISTA/IQP
	# over the same corridor. On ok=false the returned alpha is the
	# centre fallback (all zeros); it is still profiled below and the
	# printed ok flag says so.
	var typed_slices: Array[TrackSlice] = []
	for slice_value in slices:
		typed_slices.append(slice_value as TrackSlice)
	var t0: int = Time.get_ticks_msec()
	var qp_result: Dictionary = RacingLineOptimizer.compute_racing_line(typed_slices, spacing)
	var solve_ms: int = Time.get_ticks_msec() - t0
	var qp_alpha: Array[float] = qp_result.get("alpha", [])
	if qp_alpha.size() != slices.size():
		var resized_alpha: Array[float] = []
		resized_alpha.resize(slices.size())
		resized_alpha.fill(0.0)
		for i in range(mini(qp_alpha.size(), slices.size())):
			resized_alpha[i] = qp_alpha[i]
		qp_alpha = resized_alpha
	print("DIAG2 ", label, ":qp-solve ok=", bool(qp_result.get("ok", false)), " objective=", snappedf(float(qp_result.get("objective", 0.0)), 0.000001), " max_curvature_error=", snappedf(float(qp_result.get("max_curvature_error", 0.0)), 0.000001), " iterations=", int(qp_result.get("iterations", 0)), " solve_ms=", solve_ms)
	_profile(label + ":qp", slices, qp_alpha)

# Global lane search (dynamic programming over lane PAIRS, because
# bending at a slice depends on previous + current + next lanes).
# Neighbouring slices may differ by at most MAX_LANE_JUMP lanes.
func _minicurv_candidate(slices: Array) -> Array[float]:
	var count: int = slices.size()
	var values: Array[float] = []
	values.resize(count)
	if count < 5:
		return values
	var eff_min: Array[float] = []
	eff_min.resize(count)
	var eff_max: Array[float] = []
	eff_max.resize(count)
	for i in range(count):
		var s: TrackSlice = slices[i]
		var bound_min: float = maxf(s.usable_min_v, -(s.width_left - EDGE_MARGIN))
		var bound_max: float = minf(s.usable_max_v, s.width_right - EDGE_MARGIN)
		if bound_min >= 0.0 or bound_max <= 0.0:
			bound_min = s.usable_min_v
			bound_max = s.usable_max_v
		eff_min[i] = bound_min
		eff_max[i] = bound_max
	var lane_vals: Array[float] = []
	var lane_v: float = LANE_MIN
	while lane_v <= LANE_MAX + 0.001:
		lane_vals.append(lane_v)
		lane_v += LANE_STEP
	var lane_count: int = lane_vals.size()
	var total: int = count * 2
	# Effective point per (position on doubled loop, lane).
	var eff_val: Array = []
	eff_val.resize(total)
	for pos in range(total):
		var i: int = pos % count
		var row: Array[float] = []
		row.resize(lane_count)
		for lane_idx in range(lane_count):
			row[lane_idx] = clampf(float(lane_vals[lane_idx]), eff_min[i], eff_max[i])
		eff_val[pos] = row
	var points_by_pos: Array = []
	points_by_pos.resize(total)
	for pos in range(total):
		var i2: int = pos % count
		var s2: TrackSlice = slices[i2]
		var row2: Array[Vector2] = []
		row2.resize(lane_count)
		for lane_idx2 in range(lane_count):
			row2[lane_idx2] = s2.get_world_pos(float((eff_val[pos] as Array)[lane_idx2]))
		points_by_pos[pos] = row2
	# cost_prev[p * L + c]: cheapest cost ending with lanes (p at pos-1, c at pos).
	var cost_prev: Array[float] = []
	cost_prev.resize(lane_count * lane_count)
	var backs: Array = []
	backs.resize(total)
	for pos0 in range(total):
		backs[pos0] = []
	for p0 in range(lane_count):
		for c0 in range(lane_count):
			cost_prev[p0 * lane_count + c0] = 0.0 if absi(c0 - p0) <= MAX_LANE_JUMP else INF_COST
	for pos in range(1, total - 1):
		var cost_next: Array[float] = []
		cost_next.resize(lane_count * lane_count)
		cost_next.fill(INF_COST)
		var back_flat: Array[int] = []
		back_flat.resize(lane_count * lane_count)
		back_flat.fill(-1)
		var pts_prev: Array = points_by_pos[pos - 1]
		var pts_cur: Array = points_by_pos[pos]
		var pts_next: Array = points_by_pos[pos + 1]
		for c in range(lane_count):
			for nxt in range(lane_count):
				if absi(nxt - c) > MAX_LANE_JUMP:
					continue
				var best_cost: float = INF_COST
				var best_p: int = -1
				for p in range(lane_count):
					if absi(c - p) > MAX_LANE_JUMP:
						continue
					var base: float = cost_prev[p * lane_count + c]
					if base >= INF_COST * 0.5:
						continue
					var bend: float = _bend_cost(pts_prev[p] as Vector2, pts_cur[c] as Vector2, pts_next[nxt] as Vector2)
					var trial: float = base + bend
					if trial < best_cost:
						best_cost = trial
						best_p = p
				cost_next[c * lane_count + nxt] = best_cost
				back_flat[c * lane_count + nxt] = best_p
		backs[pos + 1] = back_flat
		cost_prev = cost_next
	# Backtrack from the cheapest final pair.
	var best_final: float = INF_COST
	var final_p: int = 0
	var final_c: int = 0
	for p1 in range(lane_count):
		for c1 in range(lane_count):
			var fc: float = cost_prev[p1 * lane_count + c1]
			if fc < best_final:
				best_final = fc
				final_p = p1
				final_c = c1
	var chosen: Array[int] = []
	chosen.resize(total)
	chosen[total - 2] = final_p
	chosen[total - 1] = final_c
	for pos in range(total - 1, 1, -1):
		var back_flat2: Array = backs[pos]
		if back_flat2.is_empty():
			break
		var idx: int = chosen[pos - 1] * lane_count + chosen[pos]
		chosen[pos - 2] = int(back_flat2[idx])
	# Read out the second lap, then one light smoothing pass.
	for i in range(count):
		values[i] = float((eff_val[count + i] as Array)[chosen[count + i]])
	for i in range(count):
		var sum_v: float = 0.0
		for off in range(-2, 3):
			sum_v += values[(i + off + count) % count]
		values[i] = clampf(sum_v / 5.0, eff_min[i], eff_max[i])
	return values

func _bend_cost(a: Vector2, b: Vector2, c: Vector2) -> float:
	var in_v: Vector2 = b - a
	var out_v: Vector2 = c - b
	var seg_avg: float = (in_v.length() + out_v.length()) * 0.5
	if seg_avg < 0.001 or in_v.length() < 0.001 or out_v.length() < 0.001:
		return 0.0
	var ang: float = absf(in_v.normalized().angle_to(out_v.normalized()))
	return ang * ang / seg_avg

func _point_at(slices: Array, values: Array, idx: int) -> Vector2:
	var count: int = slices.size()
	var j: int = ((idx % count) + count) % count
	return (slices[j] as TrackSlice).get_world_pos(float(values[j]))

func _profile(label: String, slices: Array, values: Array) -> void:
	var count: int = slices.size()
	var bend: float = 0.0
	var dv_max: float = 0.0
	var pinned: int = 0
	var curved: int = 0
	var centre_curved: int = 0
	var inside_sum: float = 0.0
	var absv_sum: float = 0.0
	var curv_pos: int = 0
	var curv_neg: int = 0
	for i in range(count):
		var s: TrackSlice = slices[i]
		var v: float = float(values[i])
		absv_sum += absf(v)
		var bound: float = s.usable_max_v if v >= 0.0 else -s.usable_min_v
		if bound > 0.0 and absf(v) >= 0.9 * bound:
			pinned += 1
		dv_max = maxf(dv_max, absf(float(values[(i + 1) % count]) - v))
		if s.curvature > 0.0012:
			curv_pos += 1
		elif s.curvature < -0.0012:
			curv_neg += 1
		if absf(s.curvature) >= 0.0012:
			curved += 1
			inside_sum += v * signf(s.curvature)
			if absf(v) < 3.0:
				centre_curved += 1
		bend += _bend_cost(_point_at(slices, values, i - 1), _point_at(slices, values, i), _point_at(slices, values, i + 1))
	var rel_offsets: Array[int] = [-30, -20, -10, 0, 10, 20, 30]
	var rel_sums: Dictionary = {}
	var peaks: int = 0
	for i in range(count):
		var peak_abs: float = absf((slices[i] as TrackSlice).curvature)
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
		peaks += 1
		var peak_sign: float = signf((slices[i] as TrackSlice).curvature)
		for rel in rel_offsets:
			var key: String = "r%d" % rel
			rel_sums[key] = float(rel_sums.get(key, 0.0)) + float(values[(i + rel + count) % count]) * peak_sign
	var rel_parts: Array[String] = []
	for rel in rel_offsets:
		rel_parts.append("%+d:%spx" % [rel, snappedf(float(rel_sums.get("r%d" % rel, 0.0)) / float(maxi(peaks, 1)), 0.1)])
	print("DIAG2 ", label, " bend=", snappedf(bend, 0.3), " mean_absv=", snappedf(absv_sum / float(count), 0.1), " mean_inside_curved=", snappedf(inside_sum / float(maxi(curved, 1)), 0.1), " centre_on_curved=", snappedf(100.0 * centre_curved / float(maxi(curved, 1)), 0.1), "% pinned=", snappedf(100.0 * pinned / float(count), 0.1), "% dv_max=", snappedf(dv_max, 0.1), " curv_pos=", curv_pos, " curv_neg=", curv_neg, " peaks=", peaks, " apexrel ", " ".join(rel_parts), " lap_est=", snappedf(_estimated_lap_time(slices, values), 0.01))

# Estimated lap time for a candidate alpha array, copied from
# Tests/diag_racing_line.gd _estimated_lap_time (Session 1.1; design
# Sections 5 and 7.1): offset polyline p[i] = slice.get_world_pos(
# alpha[i]), signed line curvature (turn between segments p[i]-p[i-1]
# and p[i+1]-p[i] over their average length), wrapped moving-average
# smoothing of +/-4 slices, then the three-pass speed profile
# (REFERENCE_GRIP 576, clamp 80-320, braking/acceleration 140, eps
# 0.0005, 2x wrapped passes, per-slice seg[i] = |p[i+1]-p[i]|), then
# t = sum(seg[i] / avg(v[i], v[i+1])) with indices wrapped.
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

func _stadium_points() -> Array:
	var points: Array = []
	var straight_len: float = 500.0
	var radius: float = 150.0
	var centre_y: float = 324.0
	var left_x: float = 200.0
	var right_x: float = left_x + straight_len
	var steps: int = 20
	for i in range(steps + 1):
		points.append(Vector2(left_x + straight_len * float(i) / float(steps), centre_y - radius))
	for i in range(1, steps + 1):
		var ang: float = -PI * 0.5 + PI * float(i) / float(steps)
		points.append(Vector2(right_x + cos(ang) * radius, centre_y + sin(ang) * radius))
	for i in range(1, steps + 1):
		points.append(Vector2(right_x - straight_len * float(i) / float(steps), centre_y + radius))
	for i in range(1, steps):
		var ang2: float = PI * 0.5 + PI * float(i) / float(steps)
		points.append(Vector2(left_x + cos(ang2) * radius, centre_y + sin(ang2) * radius))
	return points

func _roadcourse_points() -> Array:
	return [
		Vector2(160, 130), Vector2(560, 110), Vector2(880, 150),
		Vector2(1000, 260), Vector2(880, 360), Vector2(760, 300),
		Vector2(700, 430), Vector2(520, 500), Vector2(300, 470),
		Vector2(180, 380), Vector2(260, 300), Vector2(170, 220),
	]
