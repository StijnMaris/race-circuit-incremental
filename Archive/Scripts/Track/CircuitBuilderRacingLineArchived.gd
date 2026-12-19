# Archive: continuous-line CircuitBuilder block copied verbatim from Scripts/Track/CircuitBuilder.gd.
# Archive date: 2026-12-08
# Superseded by Design/ThreePathCruiseDesign.md — not called by live code.
# Preserved field definitions from TrackSlice.gd:
#   `var racing_line_v: float = 0.0` (TrackSlice.gd line 13)
#   `var racing_line_curvature: float = 0.0` (TrackSlice.gd line 14)
# Source ranges copied verbatim: lines 40-91 (constants), 406-419 (optimiser branch of the dispatcher), 422-538 (_compute_racing_line_rubber_band including the window-bump refinement), and 540-581 (_turn_angle_at, _bend_energy_range, _window_max_delta).
# The `static func` header wrapping the optimiser branch below is archive scaffolding only, so the extracted branch (source lines 406-419, verbatim) parses on its own. Nothing else is changed.
extends RefCounted

# Rubber-band racing line (centre-line curves, e.g. generated tracks):
# start on the centre line, then repeatedly relax each point toward
# the average of its neighbours (straightening the path) and clamp it
# back into the corridor. The flattest path in the corridor is the
# ideal line: wide outside on entry, clipping the inside at the apex,
# wide again on exit, straightening esses — with no curvature-sign
# heuristics to get wrong. The corridor per slice is the usable
# bounds tightened by RACING_LINE_EDGE_MARGIN from each track edge, so
# the relaxed path stays on the asphalt. Relaxation sweeps run
# in-place (Gauss-Seidel: each point sees its already-updated
# predecessor), which converges about twice as fast per sweep as
# updating into a separate buffer — 200 sweeps here matched or beat
# 400 buffered iterations in the 2026-12-06 parameter sweep (best
# curvature ratio, gentler sideways steps). A final smoothing pass
# (RACING_LINE_FINAL_SMOOTHING_RADIUS) softens the kinks where the
# path leaves a corridor bound.
const RUBBER_BAND_ITERATIONS: int = 200
const RUBBER_BAND_RELAXATION: float = 0.5
const RACING_LINE_EDGE_MARGIN: float = 6.0
const RACING_LINE_FINAL_SMOOTHING_RADIUS: int = 6

# Minimum-curvature refinement after the rubber band (window-bump
# pattern search minimising sum kappa^2 ds — the standard main-line
# objective from Heilmeier et al. 2020 / TUM minimum-curvature QP and
# the CommonRoad/Unicorn stacks, which solve it with iterative QP;
# here a pattern search approximates it in GDScript). Pure
# length-shortening (the rubber band) is the *shortest-path*
# objective, which by design hugs the inside through long bends;
# this stage trades length for bending, unwinding the line between
# apexes. Measured 2026-12-06 (10 circuits, diag_bend3): bending
# energy 0.63 -> 0.36, mean inside offset on curved slices
# 12.6 -> ~0 px, worst single turn 1.27 -> 0.82 rad, at a similar
# estimated lap time. MINCURV_MAX_DELTA caps the sideways step any
# bump may create, so the guide can still follow the line.
const MINCURV_BUMP_HALF_WIDTH: int = 10
const MINCURV_AMPLITUDES: Array = [6.0, 3.0, 1.5]
const MINCURV_SWEEPS_PER_AMPLITUDE: int = 6
const MINCURV_MAX_DELTA: float = 4.5
const MINCURV_FINAL_SMOOTHING_RADIUS: int = 6
# Apex term added to the bending objective (subtracted):
# MINCURV_APEX_WEIGHT * (inside offset) * |centreline curvature|
# per unit length, summed over curved slices. Pure bending
# minimisation straightens across apexes and stops clipping them
# (mean apex offset ~0 px, line ~centreline); this term pays the
# optimiser to spend inside offset where curvature is high.
# At 0.002 (2026-12-06 diag_apex sweep, 10 circuits): apex mean
# offset 12.5 px and 35/46 apexes clipped >6 px (rubber-band only:
# 13.2 px, 36/46), bending energy 0.41 vs rubber-only 0.97, and
# the best estimated lap time of the variants tried (10.45 s).
# (An earlier |offset| centre penalty at 3e-6 was removed: it
# erased the apexes along with the straight-line wandering.)
const MINCURV_APEX_WEIGHT: float = 0.002


# Archive scaffolding only: wraps source lines 406-419 (verbatim) so they parse outside _compute_racing_line.
static func _archived_optimiser_branch(slices: Array, slice_spacing: float, compute_enabled: bool) -> void:
	if not compute_enabled:
		return
	var result: Dictionary = RacingLineOptimizer.compute_racing_line(slices, slice_spacing)
	var raw_alpha: Array = result.get("alpha", []) as Array
	var alpha: Array[float] = []
	alpha.resize(slices.size())
	for slice_index in range(slices.size()):
		alpha[slice_index] = float(raw_alpha[slice_index]) if slice_index < raw_alpha.size() else 0.0
	if bool(result.get("ok", false)):
		for slice_index in range(slices.size()):
			slices[slice_index].racing_line_v = alpha[slice_index]
	var line_curvatures: Array[float] = RacingLineOptimizer.compute_line_curvature(slices, alpha, slice_spacing)
	for slice_index in range(slices.size()):
		slices[slice_index].racing_line_curvature = line_curvatures[slice_index] if slice_index < line_curvatures.size() else 0.0


static func _compute_racing_line_rubber_band(slices: Array) -> void:
	var slice_count: int = slices.size()
	if slice_count < 3:
		return
	# Corridor per slice: usable bounds tightened by the edge margin.
	var eff_min: Array[float] = []
	eff_min.resize(slice_count)
	var eff_max: Array[float] = []
	eff_max.resize(slice_count)
	for slice_index in range(slice_count):
		var slice: TrackSlice = slices[slice_index]
		var bound_min: float = maxf(slice.usable_min_v, -(slice.width_left - RACING_LINE_EDGE_MARGIN))
		var bound_max: float = minf(slice.usable_max_v, slice.width_right - RACING_LINE_EDGE_MARGIN)
		if bound_min >= 0.0 or bound_max <= 0.0:
			bound_min = slice.usable_min_v
			bound_max = slice.usable_max_v
		eff_min[slice_index] = bound_min
		eff_max[slice_index] = bound_max
	# Relaxation (in-place/Gauss-Seidel): pull each point toward its
	# neighbours' average, then project back into the corridor along
	# the slice normal. Updating points in place means the predecessor
	# neighbour is always this sweep's fresh value.
	var points: Array[Vector2] = []
	points.resize(slice_count)
	for slice_index in range(slice_count):
		points[slice_index] = slices[slice_index].center_pos
	for _iteration in range(RUBBER_BAND_ITERATIONS):
		for slice_index in range(slice_count):
			var prev_i: int = (slice_index - 1 + slice_count) % slice_count
			var next_i: int = (slice_index + 1) % slice_count
			var neighbour_avg: Vector2 = (points[prev_i] + points[next_i]) * 0.5
			var moved: Vector2 = points[slice_index].lerp(neighbour_avg, RUBBER_BAND_RELAXATION)
			var slice: TrackSlice = slices[slice_index]
			var offset: float = (moved - slice.center_pos).dot(slice.normal)
			var clamped_offset: float = clampf(offset, eff_min[slice_index], eff_max[slice_index])
			points[slice_index] = slice.center_pos + slice.normal * clamped_offset
	for slice_index in range(slice_count):
		var slice = slices[slice_index]
		slice.racing_line_v = clampf((points[slice_index] - slice.center_pos).dot(slice.normal), eff_min[slice_index], eff_max[slice_index])
	# One gentle smoothing pass (RACING_LINE_FINAL_SMOOTHING_RADIUS) to
	# soften kinks where the relaxed path joins/leaves a corridor
	# bound, re-clamped after.
	var smooth_window_count: float = float(2 * RACING_LINE_FINAL_SMOOTHING_RADIUS + 1)
	var smoothed_values: Array[float] = []
	smoothed_values.resize(slice_count)
	for slice_index in range(slice_count):
		var total: float = 0.0
		for offset in range(-RACING_LINE_FINAL_SMOOTHING_RADIUS, RACING_LINE_FINAL_SMOOTHING_RADIUS + 1):
			var window_i: int = ((slice_index + offset) % slice_count + slice_count) % slice_count
			total += slices[window_i].racing_line_v
		smoothed_values[slice_index] = total / smooth_window_count
	for i in range(slice_count):
		slices[i].racing_line_v = clampf(smoothed_values[i], eff_min[i], eff_max[i])
	# Minimum-curvature refinement: window-bump pattern search.
	# For each centre slice (every other slice, alternating sweep
	# direction), try adding a raised-cosine bump of +/- amplitude
	# over +/-MINCURV_BUMP_HALF_WIDTH slices and keep the best if it
	# lowers the local bending energy (sum kappa^2 ds) without
	# pushing any sideways step past MINCURV_MAX_DELTA. Amplitudes
	# shrink over rounds [6, 3, 1.5] px. Correlated multi-slice moves
	# are what let the line bulge out between apexes — single-slice
	# moves (coordinate descent) cannot escape the shortest-path
	# shape. Ends with a gentle smoothing pass, re-clamped.
	if slice_count >= 7:
		var bend_points: Array[Vector2] = []
		bend_points.resize(slice_count)
		for slice_index in range(slice_count):
			var bend_slice = slices[slice_index]
			bend_points[slice_index] = bend_slice.center_pos + bend_slice.normal * bend_slice.racing_line_v
		for amp in MINCURV_AMPLITUDES:
			for sweep in range(MINCURV_SWEEPS_PER_AMPLITUDE):
				var forward: bool = sweep % 2 == 0
				for step in range(0, slice_count, 2):
					var centre: int = step if forward else slice_count - 1 - step
					var orig: Array[float] = []
					for jj in range(centre - MINCURV_BUMP_HALF_WIDTH, centre + MINCURV_BUMP_HALF_WIDTH + 1):
						orig.append(slices[((jj % slice_count) + slice_count) % slice_count].racing_line_v)
					var best_e: float = _bend_energy_range(slices, bend_points, centre - MINCURV_BUMP_HALF_WIDTH - 2, centre + MINCURV_BUMP_HALF_WIDTH + 2)
					var best_delta: float = 0.0
					for delta in [amp, -amp]:
						for jj2 in range(orig.size()):
							var j2: int = centre - MINCURV_BUMP_HALF_WIDTH + jj2
							var wi: int = ((j2 % slice_count) + slice_count) % slice_count
							var w: float = 0.5 * (1.0 + cos(PI * float(j2 - centre) / float(MINCURV_BUMP_HALF_WIDTH)))
							var trial_v: float = clampf(orig[jj2] + delta * w, eff_min[wi], eff_max[wi])
							slices[wi].racing_line_v = trial_v
							bend_points[wi] = slices[wi].center_pos + slices[wi].normal * trial_v
						if _window_max_delta(slices, centre - MINCURV_BUMP_HALF_WIDTH - 1, centre + MINCURV_BUMP_HALF_WIDTH) <= MINCURV_MAX_DELTA:
							var trial_e: float = _bend_energy_range(slices, bend_points, centre - MINCURV_BUMP_HALF_WIDTH - 2, centre + MINCURV_BUMP_HALF_WIDTH + 2)
							if trial_e < best_e - 0.000001:
								best_e = trial_e
								best_delta = delta
						for jj3 in range(orig.size()):
							var j3: int = centre - MINCURV_BUMP_HALF_WIDTH + jj3
							var wi3: int = ((j3 % slice_count) + slice_count) % slice_count
							slices[wi3].racing_line_v = orig[jj3]
							bend_points[wi3] = slices[wi3].center_pos + slices[wi3].normal * orig[jj3]
					if best_delta != 0.0:
						for jj4 in range(orig.size()):
							var j4: int = centre - MINCURV_BUMP_HALF_WIDTH + jj4
							var wi4: int = ((j4 % slice_count) + slice_count) % slice_count
							var w4: float = 0.5 * (1.0 + cos(PI * float(j4 - centre) / float(MINCURV_BUMP_HALF_WIDTH)))
							var applied_v: float = clampf(orig[jj4] + best_delta * w4, eff_min[wi4], eff_max[wi4])
							slices[wi4].racing_line_v = applied_v
							bend_points[wi4] = slices[wi4].center_pos + slices[wi4].normal * applied_v
		var bend_window_count: float = float(2 * MINCURV_FINAL_SMOOTHING_RADIUS + 1)
		var bend_smoothed: Array[float] = []
		bend_smoothed.resize(slice_count)
		for slice_index in range(slice_count):
			var total: float = 0.0
			for offset in range(-MINCURV_FINAL_SMOOTHING_RADIUS, MINCURV_FINAL_SMOOTHING_RADIUS + 1):
				var window_i: int = ((slice_index + offset) % slice_count + slice_count) % slice_count
				total += slices[window_i].racing_line_v
			bend_smoothed[slice_index] = total / bend_window_count
		for i in range(slice_count):
			slices[i].racing_line_v = clampf(bend_smoothed[i], eff_min[i], eff_max[i])


static func _turn_angle_at(points: Array[Vector2], idx: int) -> float:
	var count: int = points.size()
	var prev_i: int = (idx - 1 + count) % count
	var next_i: int = (idx + 1) % count
	var in_v: Vector2 = points[idx] - points[prev_i]
	var out_v: Vector2 = points[next_i] - points[idx]
	if in_v.length() < 0.001 or out_v.length() < 0.001:
		return 0.0
	return absf(in_v.normalized().angle_to(out_v.normalized()))


# Sum of kappa^2 * ds minus the apex term (see
# MINCURV_APEX_WEIGHT) over the wrapped index range [lo, hi]
# (indices may be negative or past the end). kappa^2 * ds at a
# point is (turn angle)^2 / average neighbouring segment length.
static func _bend_energy_range(slices: Array, points: Array[Vector2], lo: int, hi: int) -> float:
	var count: int = points.size()
	var energy: float = 0.0
	for idx in range(lo, hi + 1):
		var j: int = ((idx % count) + count) % count
		var prev_i: int = (j - 1 + count) % count
		var next_i: int = (j + 1) % count
		var seg_avg: float = (points[j].distance_to(points[prev_i]) + points[j].distance_to(points[next_i])) * 0.5
		if seg_avg < 0.001:
			continue
		var ang: float = _turn_angle_at(points, j)
		energy += ang * ang / seg_avg
		var centre_curv: float = slices[j].curvature
		if absf(centre_curv) > 0.004:
			energy -= MINCURV_APEX_WEIGHT * (slices[j].racing_line_v * signf(centre_curv)) * absf(centre_curv) * seg_avg
	return energy


# Largest sideways step |v[i+1] - v[i]| over the wrapped range.
static func _window_max_delta(slices: Array, lo: int, hi: int) -> float:
	var count: int = slices.size()
	var worst: float = 0.0
	for idx in range(lo, hi + 1):
		var a: int = ((idx % count) + count) % count
		var b: int = ((idx + 1) % count + count) % count
		worst = maxf(worst, absf(slices[b].racing_line_v - slices[a].racing_line_v))
	return worst
