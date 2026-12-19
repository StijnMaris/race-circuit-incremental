class_name RacingLineOptimizer extends RefCounted

# Minimum-curvature racing-line optimiser (Design/RacingLineGenerationDesign.md
# Sections 4.1-4.5 and 5) - Phase 1 core solver only.
#
# Role: given the centre-line slices built by CircuitBuilder, choose one
# lateral offset (alpha) per slice minimising the summed linearised
# curvature of the offset path inside the existing corridor. The QP is
# solved by accelerated projected gradient (FISTA) on the box limits,
# wrapped in IQP outer rounds that re-linearise the curvature around
# the new path. CircuitBuilder is NOT wired to this file yet (Session
# 2.1): production still uses the legacy rubber-band line until the
# Session 2.2 harness compares the two. This file never writes to the
# slices it is given; the caller applies the returned alpha to
# slice.racing_line_v.
#
# Return contract (compute_racing_line):
# - "alpha": per-slice lateral offsets. All zeros (the centre line) on
#   every failure path.
# - "ok": true only when a solve completed and its true bending energy
#   is no worse than the centre path's.
# - "objective": J (design Section 4.3) of the RETURNED alpha under the
#   final round's frozen linearisation. Abort paths report 0.0 (no
#   final round is claimed); the worse-than-centre fallback reports J
#   of the returned centre alpha under the final round's coefficients.
# - "max_curvature_error": max |kappa_true - kappa_lin| of the returned
#   alpha under the final round's coefficients (0.0 on abort paths).
# - "iterations": total inner FISTA iterations across all IQP rounds.
# - IQP acceptance: the returned alpha is the best-so-far by TRUE
#   bending energy across all rounds (the centre path initially), so
#   a transiently worse round is never returned. The loop stops
#   before linearising around a FOLDED point (see
#   LINEARISATION_FOLD_SPEED_SQ): a mildly worse but geometrically
#   sane round may still be linearised around, because IQP can
#   recover from it (measured on Mugello: round 1 bending 1.26x
#   centre, round 2 below centre). (Measured 2026-12-06: on
#   generated circuits the round-1 linearised optimum already folds
#   at raw centre kinks whose radius is far smaller than the
#   smoothed-curvature-based corridor allows; linearising around
#   that folded path exploded r and the coefficients.)

# Corridor edge margin (design Section 4.1). Same value as
# CircuitBuilder's RACING_LINE_EDGE_MARGIN today; that constant is
# deleted in Session 4.1 when the builder switches to this file.
const EDGE_MARGIN: float = 6.0

# Ridge (centre tie-breaker) weight multiplying sum a[i]^2, design
# Section 4.3. Scale reasoning at the project spacing ds ~= 10 px: the
# curvature term Hessian (2 ds A^T A, A the banded coefficient rows) has
# diagonal entries about 2 ds (1 + 4 + 1) / ds^4 = 12 / ds^3 ~= 0.012
# (coefficient magnitudes are about |r| / ds^2 with |r| ~= 1 for
# slice-spaced points). The ridge Hessian here is
# 2 * LAMBDACENTRE = 0.000002, about 1.6e-4 of that diagonal - the
# design's "1e-4-scaled relative to the curvature term" starting point.
# That is large enough to pick the centre on straights, where the
# curvature Hessian has a (near-)null constant-offset mode, and small
# enough not to materially shrink the offsets that flatten real bends.
# Open Question 2: the exact value is fixed from harness data in
# Session 2.4; 0.000001 is the starting value.
const LAMBDACENTRE: float = 0.000001

# Apex linear-term weight, design Section 4.3: 0 in phase 1. The term
# itself is implemented as LAMBDAPEX * (-inside[i] * |kappa_centre[i]|
# * ds * a[i]) so raising this one constant later is enough.
const LAMBDAPEX: float = 0.0

# IQP stopping tolerance on max |kappa_true - kappa_lin| (design
# Section 4.3). 0.0001 is about 1% of a typical bend curvature (0.01)
# and about 0.3% of the generator's max centre curvature (0.035), so
# the speed-profile error left by the remaining linearisation mismatch
# stays around 1% or below there. Tighter bends, where the two
# curvature formulas differ by more than this on their own, simply run
# all rounds (the safe side). Open Question 2: fixed in Session 2.4.
const IQP_CURVATURE_TOLERANCE: float = 0.0001

const MAX_IQP_ROUNDS: int = 3
const MAX_INNER_ITERATIONS: int = 2000
const MIN_SLICE_COUNT: int = 7
# Inner-solve stop: largest single-slice move in one projected step.
const CONVERGENCE_STEP_TOLERANCE_PX: float = 0.0001
# |q'|^2 below this is a degenerate linearisation point (the neighbours
# of q coincide, so r is undefined). Same magnitude as CircuitBuilder's
# MIN_SEGMENT_LENGTH_SQ.
const MIN_LINEARISATION_SPEED_SQ: float = 0.000001
# Folded linearisation point: if any |q'|^2 falls below this, the
# offset path has locally doubled back (central chord under ~22% of
# its nominal 2 ds length) and r ~ 1/|q'|^2 is meaningless there, so
# the IQP loop stops instead of linearising around it. Measured
# separation (2026-12-06): healthy points - centre paths and
# Mugello/stadium round points - stay at min |q'|^2 >= 0.41; folded
# generated-circuit round points measure <= 0.011.
const LINEARISATION_FOLD_SPEED_SQ: float = 0.05
const MIN_SEGMENT_LENGTH_SQ: float = 0.000001


static func compute_line_curvature(slices: Array[TrackSlice], alpha: Array[float], spacing: float) -> Array[float]:
	# Signed curvature of the offset polyline p[i] = centre[i] +
	# normal[i] * alpha[i], raw (unsmoothed). Same formula and sign as
	# centre curvature in CircuitBuilder (design Section 5): signed
	# angle from segment p[i]-p[i-1] to p[i+1]-p[i], divided by the
	# average length of those two segments. Positive = right bend on
	# screen. The spacing parameter is part of the API for symmetry
	# with compute_racing_line; the segment lengths come from the
	# actual offset points, so it is not used as a divisor.
	var slice_count: int = slices.size()
	var result: Array[float] = []
	result.resize(slice_count)
	if slice_count == 0:
		return result
	var points: Array[Vector2] = []
	points.resize(slice_count)
	for slice_index in range(slice_count):
		var slice: TrackSlice = slices[slice_index]
		if slice == null:
			points[slice_index] = Vector2.ZERO
			continue
		var alpha_value: float = alpha[slice_index] if slice_index < alpha.size() else 0.0
		points[slice_index] = slice.center_pos + slice.normal * alpha_value
	for slice_index in range(slice_count):
		var prev_i: int = (slice_index - 1 + slice_count) % slice_count
		var next_i: int = (slice_index + 1) % slice_count
		var incoming: Vector2 = points[slice_index] - points[prev_i]
		var outgoing: Vector2 = points[next_i] - points[slice_index]
		if incoming.length_squared() <= MIN_SEGMENT_LENGTH_SQ or outgoing.length_squared() <= MIN_SEGMENT_LENGTH_SQ:
			result[slice_index] = 0.0
			continue
		var average_length: float = (incoming.length() + outgoing.length()) * 0.5
		if average_length <= 0.0 or is_nan(average_length) or is_inf(average_length):
			result[slice_index] = 0.0
			continue
		var signed_angle: float = incoming.normalized().angle_to(outgoing.normalized())
		result[slice_index] = signed_angle / average_length
	return result


static func compute_racing_line(slices: Array[TrackSlice], slice_spacing: float) -> Dictionary:
	# Phase-1 minimum-curvature solve (design Sections 4.1-4.3). Reads
	# the slices but never writes to them. See the file header for the
	# return contract.
	var slice_count: int = slices.size()
	if slice_count < MIN_SLICE_COUNT:
		return _centre_failure(slice_count, 0)
	if slice_spacing <= 0.0 or is_nan(slice_spacing) or is_inf(slice_spacing):
		return _centre_failure(slice_count, 0)
	if not _slice_data_is_finite(slices):
		return _centre_failure(slice_count, 0)

	# --- Corridor (box limits), design Section 4.1 ---
	# Byte-for-byte semantics of CircuitBuilder lines 397-401,
	# including the fallback when the tightened box stops
	# straddling 0.
	var box_lo: Array[float] = []
	box_lo.resize(slice_count)
	var box_hi: Array[float] = []
	box_hi.resize(slice_count)
	for slice_index in range(slice_count):
		var slice: TrackSlice = slices[slice_index]
		var lo: float = maxf(slice.usable_min_v, -(slice.width_left - EDGE_MARGIN))
		var hi: float = minf(slice.usable_max_v, slice.width_right - EDGE_MARGIN)
		if lo >= 0.0 or hi <= 0.0:
			lo = slice.usable_min_v
			hi = slice.usable_max_v
		if lo > hi or not _value_is_finite(lo) or not _value_is_finite(hi):
			return _centre_failure(slice_count, 0)
		box_lo[slice_index] = lo
		box_hi[slice_index] = hi

	# Apex linear-term coefficients (design Section 4.3): the J term is
	# LAMBDAPEX * apex_linear[i] * a[i] with
	# apex_linear[i] = -inside[i] * |kappa_centre[i]| * ds and
	# inside[i] = signf(slice.curvature) (inside = +normal side for a
	# positive-curvature bend, matching CircuitBuilder).
	var apex_linear: Array[float] = []
	apex_linear.resize(slice_count)
	var centre_alpha: Array[float] = []
	centre_alpha.resize(slice_count)
	for slice_index in range(slice_count):
		var slice: TrackSlice = slices[slice_index]
		apex_linear[slice_index] = -signf(slice.curvature) * absf(slice.curvature) * slice_spacing
		centre_alpha[slice_index] = 0.0

	# --- Work arrays, allocated once for the whole call ---
	# Per-iteration buffers are reused in place (rotated, not copied)
	# so the inner FISTA loop allocates nothing.
	var alpha_linearisation: Array[float] = []
	alpha_linearisation.resize(slice_count)
	var alpha_cur: Array[float] = []
	alpha_cur.resize(slice_count)
	var alpha_new: Array[float] = []
	alpha_new.resize(slice_count)
	var y_values: Array[float] = []
	y_values.resize(slice_count)
	var gradient: Array[float] = []
	gradient.resize(slice_count)
	var residuals: Array[float] = []
	residuals.resize(slice_count)
	var coeff_prev: Array[float] = []
	coeff_prev.resize(slice_count)
	var coeff_curr: Array[float] = []
	coeff_curr.resize(slice_count)
	var coeff_next: Array[float] = []
	coeff_next.resize(slice_count)
	var const_b: Array[float] = []
	const_b.resize(slice_count)
	var row_sums: Array[float] = []
	row_sums.resize(slice_count)
	var q_points: Array[Vector2] = []
	q_points.resize(slice_count)

	# Initial iterate: the centre line, clamped into the box.
	for slice_index in range(slice_count):
		alpha_cur[slice_index] = clampf(0.0, box_lo[slice_index], box_hi[slice_index])

	var total_iterations: int = 0
	var last_round_error: float = 0.0
	var last_true_kappa: Array[float] = []
	var have_completed_round: bool = false

	# Best-so-far acceptance state (see header): starts at the centre
	# path, so a round that worsens TRUE bending can never become the
	# returned alpha. (It may still become the next linearisation
	# point if that point is not folded - see the fold check.)
	var centre_true_kappa: Array[float] = compute_line_curvature(slices, centre_alpha, slice_spacing)
	var centre_energy: float = _bending_energy(centre_true_kappa, slice_spacing)
	if is_nan(centre_energy) or is_inf(centre_energy):
		return _centre_failure(slice_count, 0)
	var best_alpha: Array[float] = []
	best_alpha.resize(slice_count)
	for slice_index in range(slice_count):
		best_alpha[slice_index] = 0.0
	var best_true_kappa: Array[float] = centre_true_kappa
	var best_energy: float = centre_energy
	var best_is_centre: bool = true

	# --- IQP outer rounds (design Section 4.3) ---
	for _round_index in range(MAX_IQP_ROUNDS):
		# Linearise around the current path (a0 = 0 on the first round,
		# the previous round's solution afterwards).
		_copy_into(alpha_cur, alpha_linearisation)
		if _is_folded_linearisation_point(slices, alpha_linearisation, slice_spacing):
			break
		if not _build_linearisation(slices, alpha_linearisation, slice_spacing, q_points, coeff_prev, coeff_curr, coeff_next, const_b):
			return _centre_failure(slice_count, total_iterations)
		var lipschitz: float = _lipschitz_bound(coeff_prev, coeff_curr, coeff_next, slice_spacing, row_sums)
		if lipschitz <= 0.0 or is_nan(lipschitz) or is_inf(lipschitz):
			return _centre_failure(slice_count, total_iterations)

		# --- FISTA inner solve on this round's frozen coefficients ---
		_copy_into(alpha_cur, y_values)
		var momentum_t: float = 1.0
		var previous_objective: float = _evaluate_objective(alpha_cur, coeff_prev, coeff_curr, coeff_next, const_b, apex_linear, slice_spacing)
		if is_nan(previous_objective) or is_inf(previous_objective):
			return _centre_failure(slice_count, total_iterations)
		var round_aborted: bool = false
		for _inner_index in range(MAX_INNER_ITERATIONS):
			if not _compute_gradient(y_values, coeff_prev, coeff_curr, coeff_next, const_b, apex_linear, slice_spacing, gradient, residuals):
				round_aborted = true
				break
			var max_step: float = 0.0
			var projection_finite: bool = true
			for slice_index in range(slice_count):
				var projected: float = clampf(y_values[slice_index] - gradient[slice_index] / lipschitz, box_lo[slice_index], box_hi[slice_index])
				if is_nan(projected) or is_inf(projected):
					projection_finite = false
				alpha_new[slice_index] = projected
				max_step = maxf(max_step, absf(projected - alpha_cur[slice_index]))
			if not projection_finite:
				round_aborted = true
				break
			var new_objective: float = _evaluate_objective(alpha_new, coeff_prev, coeff_curr, coeff_next, const_b, apex_linear, slice_spacing)
			if is_nan(new_objective) or is_inf(new_objective):
				round_aborted = true
				break
			total_iterations += 1
			# Rotate buffers: the old alpha_cur buffer becomes the next
			# projection scratch instead of copying the new iterate.
			var retired_buffer: Array[float] = alpha_cur
			if new_objective > previous_objective:
				# Adaptive restart: the objective rose, so drop the
				# momentum and restart from the new iterate.
				momentum_t = 1.0
				alpha_cur = alpha_new
				alpha_new = retired_buffer
				_copy_into(alpha_cur, y_values)
			else:
				var next_t: float = (1.0 + sqrt(1.0 + 4.0 * momentum_t * momentum_t)) * 0.5
				var momentum_coeff: float = (momentum_t - 1.0) / next_t
				var y_finite: bool = true
				for slice_index in range(slice_count):
					var y_value: float = alpha_new[slice_index] + momentum_coeff * (alpha_new[slice_index] - alpha_cur[slice_index])
					if is_nan(y_value) or is_inf(y_value):
						y_finite = false
					y_values[slice_index] = y_value
				if not y_finite:
					round_aborted = true
					break
				momentum_t = next_t
				alpha_cur = alpha_new
				alpha_new = retired_buffer
			previous_objective = new_objective
			if max_step < CONVERGENCE_STEP_TOLERANCE_PX:
				break
		if round_aborted:
			return _centre_failure(slice_count, total_iterations)

		# previous_objective is now J(alpha_cur) under this round's
		# coefficients. Measure this round's linearisation error
		# against the true curvature of the actual offset points, and
		# its TRUE bending energy: the round becomes the best-so-far
		# only if it does not worsen true bending (see header). A
		# transiently worse round does not stop the loop by itself -
		# the fold check at the top of the next round decides whether
		# it is sane to linearise around it.
		last_true_kappa = compute_line_curvature(slices, alpha_cur, slice_spacing)
		last_round_error = _max_curvature_error(alpha_cur, last_true_kappa, coeff_prev, coeff_curr, coeff_next, const_b)
		if is_nan(last_round_error) or is_inf(last_round_error):
			return _centre_failure(slice_count, total_iterations)
		have_completed_round = true
		var round_energy: float = _bending_energy(last_true_kappa, slice_spacing)
		if is_nan(round_energy) or is_inf(round_energy):
			return _centre_failure(slice_count, total_iterations)
		if round_energy <= best_energy:
			best_energy = round_energy
			best_true_kappa = last_true_kappa
			best_is_centre = false
			_copy_into(alpha_cur, best_alpha)
		if last_round_error < IQP_CURVATURE_TOLERANCE:
			break

	if not have_completed_round:
		return _centre_failure(slice_count, total_iterations)

	# --- Final guard: true bending energy vs the centre path ---
	# Both energies use the same formula (sum ds * kappa_true^2 with
	# kappa_true from compute_line_curvature) so the comparison is
	# apples-to-apples. Acceptance tracking above already guarantees
	# best_energy <= centre_energy; the explicit check stays so the
	# guard cannot be weakened by a future acceptance change. The
	# reported objective/error are recomputed for the RETURNED alpha
	# under the final completed round's coefficients (the coeff
	# arrays still hold that round; when the best alpha came from an
	# earlier round, that round was linearised around it).
	var returned_objective: float = _evaluate_objective(best_alpha, coeff_prev, coeff_curr, coeff_next, const_b, apex_linear, slice_spacing)
	var returned_error: float = _max_curvature_error(best_alpha, best_true_kappa, coeff_prev, coeff_curr, coeff_next, const_b)
	if is_nan(returned_objective) or is_inf(returned_objective) or is_nan(returned_error) or is_inf(returned_error):
		return _centre_failure(slice_count, total_iterations)
	if best_is_centre or best_energy > centre_energy:
		return _centre_failure(slice_count, total_iterations, returned_objective, returned_error)

	return {"alpha": best_alpha, "ok": true, "objective": returned_objective, "max_curvature_error": returned_error, "iterations": total_iterations}


static func _centre_failure(slice_count: int, iterations: int, objective: float = 0.0, max_curvature_error: float = 0.0) -> Dictionary:
	# Centre-line fallback result: alpha all zeros, ok = false.
	var alpha: Array[float] = []
	alpha.resize(slice_count)
	for slice_index in range(slice_count):
		alpha[slice_index] = 0.0
	return {"alpha": alpha, "ok": false, "objective": objective, "max_curvature_error": max_curvature_error, "iterations": iterations}


static func _slice_data_is_finite(slices: Array[TrackSlice]) -> bool:
	for slice in slices:
		if slice == null:
			return false
		if not _value_is_finite(slice.center_pos.x) or not _value_is_finite(slice.center_pos.y):
			return false
		if not _value_is_finite(slice.normal.x) or not _value_is_finite(slice.normal.y):
			return false
		if not _value_is_finite(slice.width_left) or not _value_is_finite(slice.width_right):
			return false
		if not _value_is_finite(slice.usable_min_v) or not _value_is_finite(slice.usable_max_v):
			return false
		if not _value_is_finite(slice.curvature):
			return false
	return true


static func _value_is_finite(value: float) -> bool:
	return (not is_nan(value)) and (not is_inf(value))


static func _is_folded_linearisation_point(slices: Array[TrackSlice], alpha0: Array[float], ds: float) -> bool:
	# True if the linearisation path q = centre + normal * alpha0 has
	# folded anywhere: some central-difference tangent q'[i] has
	# |q'|^2 below LINEARISATION_FOLD_SPEED_SQ because q[i+1] and
	# q[i-1] nearly coincide (the path doubled back). Freezing r
	# there would explode the coefficients, so the IQP loop stops
	# and returns the best-so-far alpha instead. Non-finite tangents
	# do not trigger this (NaN comparisons are false); they are
	# caught by _build_linearisation's abort path instead.
	var slice_count: int = slices.size()
	for slice_index in range(slice_count):
		var prev_i: int = (slice_index - 1 + slice_count) % slice_count
		var next_i: int = (slice_index + 1) % slice_count
		var q_prev: Vector2 = slices[prev_i].center_pos + slices[prev_i].normal * alpha0[prev_i]
		var q_next: Vector2 = slices[next_i].center_pos + slices[next_i].normal * alpha0[next_i]
		var q_prime: Vector2 = (q_next - q_prev) / (2.0 * ds)
		if q_prime.length_squared() < LINEARISATION_FOLD_SPEED_SQ:
			return true
	return false


static func _build_linearisation(slices: Array[TrackSlice], alpha0: Array[float], ds: float, q_points: Array[Vector2], coeff_prev: Array[float], coeff_curr: Array[float], coeff_next: Array[float], const_b: Array[float]) -> bool:
	# Freeze r[i] at q[i] = centre[i] + normal[i] * alpha0[i] and fill
	# the banded coefficients of design Section 4.2:
	#   kappa_lin[i](a) = const_b[i] + coeff_prev[i] * a[i-1]
	#                   + coeff_curr[i] * a[i] + coeff_next[i] * a[i+1]
	# with const_b[i] = r[i] . c''[i] and
	# coeff[k] = r[i] . (n[k] * w[k]) / ds^2, w = (+1, -2, +1).
	# Returns false on a degenerate or non-finite linearisation point.
	var slice_count: int = slices.size()
	for slice_index in range(slice_count):
		var slice: TrackSlice = slices[slice_index]
		var q_point: Vector2 = slice.center_pos + slice.normal * alpha0[slice_index]
		if is_nan(q_point.x) or is_inf(q_point.x) or is_nan(q_point.y) or is_inf(q_point.y):
			return false
		q_points[slice_index] = q_point
	var ds_sq: float = ds * ds
	for slice_index in range(slice_count):
		var prev_i: int = (slice_index - 1 + slice_count) % slice_count
		var next_i: int = (slice_index + 1) % slice_count
		var q_prime: Vector2 = (q_points[next_i] - q_points[prev_i]) / (2.0 * ds)
		var speed_sq: float = q_prime.length_squared()
		if speed_sq <= MIN_LINEARISATION_SPEED_SQ or is_nan(speed_sq) or is_inf(speed_sq):
			return false
		var denominator: float = speed_sq * sqrt(speed_sq)
		if denominator <= 0.0 or is_nan(denominator) or is_inf(denominator):
			return false
		var r_vec: Vector2 = Vector2(-q_prime.y, q_prime.x) / denominator
		var centre_second: Vector2 = (slices[prev_i].center_pos - slices[slice_index].center_pos * 2.0 + slices[next_i].center_pos) / ds_sq
		var constant_term: float = r_vec.dot(centre_second)
		var prev_coeff: float = r_vec.dot(slices[prev_i].normal) / ds_sq
		var curr_coeff: float = -2.0 * r_vec.dot(slices[slice_index].normal) / ds_sq
		var next_coeff: float = r_vec.dot(slices[next_i].normal) / ds_sq
		if not _value_is_finite(constant_term) or not _value_is_finite(prev_coeff) or not _value_is_finite(curr_coeff) or not _value_is_finite(next_coeff):
			return false
		const_b[slice_index] = constant_term
		coeff_prev[slice_index] = prev_coeff
		coeff_curr[slice_index] = curr_coeff
		coeff_next[slice_index] = next_coeff
	return true


static func _lipschitz_bound(coeff_prev: Array[float], coeff_curr: Array[float], coeff_next: Array[float], ds: float, row_sums: Array[float]) -> float:
	# Gershgorin row-sum bound for the Hessian 2 ds A^T A + 2 *
	# LAMBDACENTRE I (the apex term is linear, so it adds nothing).
	# Each banded row i of A contributes the outer product of its
	# three coefficients to columns i-1, i, i+1; accumulating the
	# absolute contributions into per-variable row sums bounds every
	# row sum of |H| by the triangle inequality, in O(N).
	var slice_count: int = coeff_prev.size()
	for slice_index in range(slice_count):
		row_sums[slice_index] = 0.0
	var scale: float = 2.0 * ds
	for slice_index in range(slice_count):
		var prev_i: int = (slice_index - 1 + slice_count) % slice_count
		var next_i: int = (slice_index + 1) % slice_count
		var cm: float = coeff_prev[slice_index]
		var c0: float = coeff_curr[slice_index]
		var cp: float = coeff_next[slice_index]
		row_sums[prev_i] += scale * (absf(cm * cm) + absf(cm * c0) + absf(cm * cp))
		row_sums[slice_index] += scale * (absf(c0 * cm) + absf(c0 * c0) + absf(c0 * cp))
		row_sums[next_i] += scale * (absf(cp * cm) + absf(cp * c0) + absf(cp * cp))
	var bound: float = 0.0
	for slice_index in range(slice_count):
		bound = maxf(bound, row_sums[slice_index])
	return bound + 2.0 * LAMBDACENTRE


static func _evaluate_objective(values: Array[float], coeff_prev: Array[float], coeff_curr: Array[float], coeff_next: Array[float], const_b: Array[float], apex_linear: Array[float], ds: float) -> float:
	# J(a) from design Section 4.3 under the frozen coefficients.
	# Returns INF on any non-finite residual so the caller can abort.
	var slice_count: int = values.size()
	var total: float = 0.0
	for slice_index in range(slice_count):
		var prev_i: int = (slice_index - 1 + slice_count) % slice_count
		var next_i: int = (slice_index + 1) % slice_count
		var kappa: float = const_b[slice_index] + coeff_prev[slice_index] * values[prev_i] + coeff_curr[slice_index] * values[slice_index] + coeff_next[slice_index] * values[next_i]
		if is_nan(kappa) or is_inf(kappa):
			return INF
		total += ds * kappa * kappa + LAMBDACENTRE * values[slice_index] * values[slice_index] + LAMBDAPEX * apex_linear[slice_index] * values[slice_index]
	return total


static func _compute_gradient(point: Array[float], coeff_prev: Array[float], coeff_curr: Array[float], coeff_next: Array[float], const_b: Array[float], apex_linear: Array[float], ds: float, gradient_out: Array[float], residuals_out: Array[float]) -> bool:
	# Gradient of J at `point` from the per-slice linearised-curvature
	# residuals: each residual kappa_lin[i] scatters
	# 2 ds kappa_lin[i] * (its three coefficients) into the gradient,
	# plus the ridge gradient 2 LAMBDACENTRE a[i] and the apex linear
	# gradient LAMBDAPEX * apex_linear[i]. O(N), no matrix. Returns
	# false on any non-finite point, residual, or gradient entry.
	var slice_count: int = point.size()
	for slice_index in range(slice_count):
		if is_nan(point[slice_index]) or is_inf(point[slice_index]):
			return false
		gradient_out[slice_index] = 2.0 * LAMBDACENTRE * point[slice_index] + LAMBDAPEX * apex_linear[slice_index]
	for slice_index in range(slice_count):
		var prev_i: int = (slice_index - 1 + slice_count) % slice_count
		var next_i: int = (slice_index + 1) % slice_count
		var kappa: float = const_b[slice_index] + coeff_prev[slice_index] * point[prev_i] + coeff_curr[slice_index] * point[slice_index] + coeff_next[slice_index] * point[next_i]
		if is_nan(kappa) or is_inf(kappa):
			return false
		residuals_out[slice_index] = kappa
		var weighted: float = 2.0 * ds * kappa
		gradient_out[prev_i] += weighted * coeff_prev[slice_index]
		gradient_out[slice_index] += weighted * coeff_curr[slice_index]
		gradient_out[next_i] += weighted * coeff_next[slice_index]
	for slice_index in range(slice_count):
		if is_nan(gradient_out[slice_index]) or is_inf(gradient_out[slice_index]):
			return false
	return true


static func _max_curvature_error(values: Array[float], true_kappa: Array[float], coeff_prev: Array[float], coeff_curr: Array[float], coeff_next: Array[float], const_b: Array[float]) -> float:
	# Max |kappa_true - kappa_lin| at `values` under the frozen
	# coefficients (the IQP round check in design Section 4.3).
	# Returns INF on any non-finite input.
	var slice_count: int = values.size()
	var max_error: float = 0.0
	for slice_index in range(slice_count):
		var prev_i: int = (slice_index - 1 + slice_count) % slice_count
		var next_i: int = (slice_index + 1) % slice_count
		var kappa_lin: float = const_b[slice_index] + coeff_prev[slice_index] * values[prev_i] + coeff_curr[slice_index] * values[slice_index] + coeff_next[slice_index] * values[next_i]
		var error: float = absf(true_kappa[slice_index] - kappa_lin)
		if is_nan(error) or is_inf(error):
			return INF
		max_error = maxf(max_error, error)
	return max_error


static func _bending_energy(kappa_true: Array[float], ds: float) -> float:
	# Sum ds * kappa_true^2. Used identically for the candidate and
	# the centre path in the final guard.
	var total: float = 0.0
	for kappa in kappa_true:
		total += ds * kappa * kappa
	return total


static func _copy_into(source: Array[float], destination: Array[float]) -> void:
	for slice_index in range(source.size()):
		destination[slice_index] = source[slice_index]
