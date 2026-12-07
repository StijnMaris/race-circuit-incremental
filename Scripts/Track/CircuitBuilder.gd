class_name CircuitBuilder extends RefCounted

const MIN_SEGMENT_LENGTH_SQ: float = 0.000001

# --- Corner zones (Design Section 2.4) ---
# Severity below this is a straight: 1 / 0.0012 = radius of about 833 px.
const STRAIGHT_SEVERITY_THRESHOLD: float = 0.0012
const ZONE_WINDOW_SLICES: int = 5
const APEX_SEVERITY_FRACTION: float = 0.9
const ZONE_RISE_RATIO: float = 1.25
const ZONE_RISE_MIN_DELTA: float = 0.0005

# --- Inner-bend compression clamp (Design Section 2.4) ---
const CURVATURE_EPSILON: float = 0.0005
const INSIDE_LIMIT_RADIUS_FACTOR: float = 0.45
const INSIDE_LIMIT_MIN: float = 8.0
const INSIDE_LIMIT_MAX: float = 26.0
const INSIDE_COMPRESSION_RADIUS_THRESHOLD: float = 120.0
const DEFAULT_USABLE_LIMIT: float = 26.0

# --- Session 6.1 smoothing (plan Phase 6 numbers) ---
# Centerline: one wrapped 3-point pass (radius 1). Widens single-slice
# cusps like Mugello's 14 px hairpin; collinear straights are unchanged.
const CENTER_SMOOTHING_RADIUS: int = 1
# Curvature: wrapped moving average over +/-4 slices (9 slices) before
# zones and the speed profile, so single-point angle noise cannot flip
# zones or wobble target speeds.
const CURVATURE_SMOOTHING_RADIUS: int = 4
# Centre derivation under an authored racing line (Mugello only):
# typical offset profile from the curvature bump's second derivative
# (see _compute_racing_line_from_shape). SHAPE_GAIN converts the
# smoothed per-slice second derivative into px of offset; the clamp
# keeps the authored line SHAPE_EDGE_MARGIN inside each track edge.
const SHAPE_SECOND_DERIVATIVE_STEP: int = 3
const SHAPE_SMOOTHING_RADIUS: int = 6
const SHAPE_GAIN: float = 5200.0
const SHAPE_EDGE_MARGIN: float = 5.0
const SHAPE_FINAL_SMOOTHING_RADIUS: int = 6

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

# --- Speed profile (Design Section 2.5), arcade-tuned toward 300 px/s straights ---
# REFERENCE_GRIP = 576 gives worked examples:
# radius 100 px bend (curv 0.01): sqrt(576 / 0.01) = 240 px/s.
# radius 40 px hairpin (curv 0.025): sqrt(576 / 0.025) = about 152 px/s.
# Straight floor (curv 0.0005): sqrt(576 / 0.0005) = about 1073 px/s, clamped to 320.
const REFERENCE_GRIP: float = 576.0
const MIN_REFERENCE_SPEED: float = 80.0
const MAX_REFERENCE_SPEED: float = 320.0
const REFERENCE_BRAKING: float = 140.0
const REFERENCE_ACCEL: float = 140.0

# --- Pit merge (Design Section 2.3) ---
const PIT_LANE_OFFSET_FROM_EDGE: float = 24.0
const PIT_MERGE_LAP_FRACTION: float = 0.12
const PIT_MERGE_MAX_DISTANCE: float = 180.0


static func build_from_curve(curve: Curve2D, slice_spacing: float = 10.0, default_width_left: float = 30.0, default_width_right: float = 30.0, world_transform: Transform2D = Transform2D.IDENTITY, curve_is_racing_line: bool = false, compute_racing_line: bool = true) -> Dictionary:
	# curve_is_racing_line: the sampled curve points are the ideal
	# racing line, not the centre line (the hand-authored Mugello
	# Path2D). Generated curves are genuine centre lines and keep the
	# default false. When true, the centre/edges are derived below by
	# shifting each sampled point by -authored_racing_line_v (the
	# shape estimate of the authored offset) along the normal, so
	# derived_centre + normal * authored_racing_line_v lands back on
	# the authored line. The optimised alpha then replaces
	# racing_line_v for Mugello too (design Section 6).
	# compute_racing_line: when false, skip the optimiser call and the
	# speed profile (validation builds check centre geometry only).
	# The Mugello centre derivation above still runs, generated
	# slices keep racing_line_v = 0, Mugello slices keep 0 offset
	# from the derived centre (the authored alpha stays only in
	# authored_racing_line_v), and racing_line_curvature keeps its
	# 0.0 default.
	# --- Guard ---
	var empty_slices: Array[TrackSlice] = []
	if curve == null or slice_spacing <= 0.0:
		return {"slices": empty_slices, "lap_length": 0.0, "slice_spacing": slice_spacing}
	var lap_length: float = curve.get_baked_length()
	if lap_length <= 0.0:
		return {"slices": empty_slices, "lap_length": 0.0, "slice_spacing": slice_spacing}

	# --- Resampling ---
	# Tile the closed loop evenly: the slice count is the lap length divided
	# by the requested spacing (rounded, min 1), and the actual step is what
	# remains, so slices wrap seamlessly with no short tail slice. Downstream
	# code does O(1) lookup as int(posmod(distance_along_track, lap_length) / slice_spacing),
	# so the returned spacing must be this actual step, not the request.
	var slice_count: int = maxi(1, int(round(lap_length / slice_spacing)))
	var actual_step: float = lap_length / float(slice_count)
	var points: Array[Vector2] = []
	points.resize(slice_count)
	for slice_index in range(slice_count):
		var distance_along_track: float = float(slice_index) * actual_step
		# Wrap with posmod so the duplicated closing point of a closed curve
		# (last point = first point) never creates a zero-length tail slice.
		var wrapped_distance_along_track: float = fposmod(distance_along_track, lap_length)
		points[slice_index] = world_transform * curve.sample_baked(wrapped_distance_along_track)

	# --- Centerline rounding (Session 6.1) ---
	# One wrapped moving-average pass (window 3, i.e. +/-1 slice) over
	# the sampled centers, into a separate buffer, BEFORE any frame,
	# edge, or curvature math below reads `points`. This widens
	# single-slice cusps (Mugello's 14 px hairpin at distance_along_track~469) to a sane
	# radius, while collinear straight points average to themselves
	# and are unchanged. Frames/edges/curvature are then computed
	# from the smoothed centers.
	var center_smooth_buffer: Array[Vector2] = []
	center_smooth_buffer.resize(slice_count)
	for slice_index in range(slice_count):
		var total: Vector2 = Vector2.ZERO
		for offset in range(-CENTER_SMOOTHING_RADIUS, CENTER_SMOOTHING_RADIUS + 1):
			var window_i: int = ((slice_index + offset) % slice_count + slice_count) % slice_count
			total += points[window_i]
		center_smooth_buffer[slice_index] = total / float(2 * CENTER_SMOOTHING_RADIUS + 1)
	for i in range(slice_count):
		points[i] = center_smooth_buffer[i]

	# --- Frames and edges ---
	var slices: Array[TrackSlice] = []
	slices.resize(slice_count)
	for slice_index in range(slice_count):
		var prev_i: int = (slice_index - 1 + slice_count) % slice_count
		var next_i: int = (slice_index + 1) % slice_count
		var center_pos: Vector2 = points[slice_index]
		# Forward from adjacent transformed points (next - prev, wrapped).
		# Using world-space neighbors automatically respects any rotation
		# or scale in world_transform, unlike transforming a local tangent would.
		var forward: Vector2 = points[next_i] - points[prev_i]
		if forward.length_squared() <= MIN_SEGMENT_LENGTH_SQ:
			# Degenerate central difference (coincident neighbors): try the
			# one-sided segments, then the curve tangent mapped through world_transform.
			forward = points[next_i] - center_pos
			if forward.length_squared() <= MIN_SEGMENT_LENGTH_SQ:
				forward = center_pos - points[prev_i]
			if forward.length_squared() <= MIN_SEGMENT_LENGTH_SQ:
				var wrapped_distance_along_track: float = fposmod(float(slice_index) * actual_step, lap_length)
				var curve_tangent: Vector2 = curve.sample_baked_with_rotation(wrapped_distance_along_track).x
				forward = world_transform.basis_xform(curve_tangent)
		if forward.length_squared() <= MIN_SEGMENT_LENGTH_SQ:
			forward = Vector2.RIGHT
		else:
			forward = forward.normalized()
		var normal: Vector2 = Vector2(-forward.y, forward.x)
		var slice: TrackSlice = TrackSlice.new()
		slice.index = slice_index
		slice.distance_along_track = float(slice_index) * actual_step
		slice.center_pos = center_pos
		slice.forward = forward
		slice.normal = normal
		# Widths are the defaults for now; Session 2.2 clamps the usable
		# bounds (usable_min_v / usable_max_v), not these widths.
		slice.width_left = default_width_left
		slice.width_right = default_width_right
		slice.edge_left_pos = center_pos - normal * default_width_left
		slice.edge_right_pos = center_pos + normal * default_width_right
		# Curvature is filled in the pass below. The remaining fields keep
		# their TrackSlice defaults (racing_line_v 0, usable bounds +/-
		# 26 px, corner_zone STRAIGHT, corner_severity 0) until the
		# Session 2.2 passes after the curvature pass overwrite them;
		# target_speed starts at the straight-line default until the
		# speed profile overwrites it.
		slice.target_speed = 300.0
		slices[slice_index] = slice

	# --- Curvature ---
	# Signed angle from the incoming segment direction to the outgoing one,
	# divided by the step (same incoming/outgoing idea as the archived
	# CalculateCornerSpeedLimit, but signed). Positive = right bend,
	# negative = left bend, 0 = straight (see Design Section 2.2).
	for slice_index in range(slice_count):
		var prev_i: int = (slice_index - 1 + slice_count) % slice_count
		var next_i: int = (slice_index + 1) % slice_count
		var incoming: Vector2 = points[slice_index] - points[prev_i]
		var outgoing: Vector2 = points[next_i] - points[slice_index]
		if incoming.length_squared() <= MIN_SEGMENT_LENGTH_SQ or outgoing.length_squared() <= MIN_SEGMENT_LENGTH_SQ:
			slices[slice_index].curvature = 0.0
			continue
		var signed_angle: float = incoming.normalized().angle_to(outgoing.normalized())
		slices[slice_index].curvature = signed_angle / actual_step

	# --- Curvature smoothing (Session 6.1) ---
	# Wrapped moving average over +/-4 slices (9 slices), stored back
	# into slice.curvature BEFORE corner-zone classification, inside-
	# bend compression, the racing line, and the speed profile run
	# below. All of those helpers read slice.curvature, so they all
	# now work on the smoothed value: single-point angle spikes can
	# no longer flip a zone or wobble a target speed.
	var curvature_buffer: Array[float] = []
	curvature_buffer.resize(slice_count)
	for slice_index in range(slice_count):
		var curvature_total: float = 0.0
		for offset in range(-CURVATURE_SMOOTHING_RADIUS, CURVATURE_SMOOTHING_RADIUS + 1):
			var window_i: int = ((slice_index + offset) % slice_count + slice_count) % slice_count
			curvature_total += slices[window_i].curvature
		curvature_buffer[slice_index] = curvature_total / float(2 * CURVATURE_SMOOTHING_RADIUS + 1)
	for i in range(slice_count):
		slices[i].curvature = curvature_buffer[i]

	# --- Corner zones, compression, racing line, speed profile ---
	# Corner zones and severity first, then the usable-bounds clamp
	# (the racing line reads the clamped inside bound), then the
	# racing line, then the speed profile (design Sections 5-6). The
	# racing-line step derives the Mugello centre from the authored
	# alpha before optimising (see _compute_racing_line), and the
	# speed profile runs only after that step and only when
	# compute_racing_line is true. The helpers also guard empty
	# input; the guard here keeps the call site obvious.
	# (slice_count is >= 1 here because of the early returns above,
	# so slices is normally non-empty.)
	if not slices.is_empty():
		_classify_corner_zones(slices)
		_apply_inside_bend_compression(slices)
		_compute_racing_line(slices, curve_is_racing_line, actual_step, compute_racing_line)
		if compute_racing_line:
			_compute_speed_profile(slices)

	# Pit merge configuration (Design Section 2.3): the pit lane runs
	# outside the right edge, and merges back by pit_merge_distance along the lap.
	var pit_lane_offset: float = default_width_right + PIT_LANE_OFFSET_FROM_EDGE
	var pit_merge_distance: float = minf(lap_length * PIT_MERGE_LAP_FRACTION, PIT_MERGE_MAX_DISTANCE)
	return {"slices": slices, "lap_length": lap_length, "slice_spacing": actual_step, "pit_lane_offset": pit_lane_offset, "pit_merge_distance": pit_merge_distance}


static func _classify_corner_zones(slices: Array[TrackSlice]) -> void:
	# Severity choice (Session 6.1): corner_severity is abs(curvature)
	# directly. The +/-4-slice curvature smoothing in build_from_curve
	# has already removed single-point spikes before this runs, so the
	# old extra window-3 severity smoothing here is removed (double
	# smoothing would only blur real corner boundaries further). The
	# zone thresholds below are unchanged; only their input is now
	# the pre-smoothed curvature.
	var slice_count: int = slices.size()
	if slice_count == 0:
		return
	var severities: Array[float] = []
	severities.resize(slice_count)
	for slice_index in range(slice_count):
		var severity_value: float = absf(slices[slice_index].curvature)
		severities[slice_index] = severity_value
		slices[slice_index].corner_severity = severity_value
	# Zone method (wrapped, all indices taken around the closed loop):
	# - severity < STRAIGHT_SEVERITY_THRESHOLD: STRAIGHT (radius > ~833 px).
	# - severity >= 0.9 * max severity in the +/-5 slice window: APEX.
	# - severity 5 slices ahead clearly higher: ENTRY (still rising).
	# - severity 5 slices behind clearly higher: EXIT (already falling).
	# - Fallback for shoulders/plateaus that are none of the above:
	#   ENTRY if ahead >= behind, else EXIT, so every non-straight
	#   slice still gets a corner zone.
	for slice_index in range(slice_count):
		var severity: float = severities[slice_index]
		if severity < STRAIGHT_SEVERITY_THRESHOLD:
			slices[slice_index].corner_zone = int(GameEnums.CornerZone.STRAIGHT)
			continue
		var local_max: float = 0.0
		for offset in range(-ZONE_WINDOW_SLICES, ZONE_WINDOW_SLICES + 1):
			var window_i: int = ((slice_index + offset) % slice_count + slice_count) % slice_count
			local_max = maxf(local_max, severities[window_i])
		if severity >= APEX_SEVERITY_FRACTION * local_max:
			slices[slice_index].corner_zone = int(GameEnums.CornerZone.APEX)
			continue
		var ahead_i: int = (slice_index + ZONE_WINDOW_SLICES) % slice_count
		var behind_i: int = ((slice_index - ZONE_WINDOW_SLICES) % slice_count + slice_count) % slice_count
		var ahead_severity: float = severities[ahead_i]
		var behind_severity: float = severities[behind_i]
		if _is_clearly_higher(ahead_severity, severity):
			slices[slice_index].corner_zone = int(GameEnums.CornerZone.ENTRY)
		elif _is_clearly_higher(behind_severity, severity):
			slices[slice_index].corner_zone = int(GameEnums.CornerZone.EXIT)
		elif ahead_severity >= behind_severity:
			slices[slice_index].corner_zone = int(GameEnums.CornerZone.ENTRY)
		else:
			slices[slice_index].corner_zone = int(GameEnums.CornerZone.EXIT)


static func _is_clearly_higher(other: float, current: float) -> bool:
	# "Clearly higher" needs both a ratio and an absolute rise, so a
	# wobble just above the straight threshold cannot flip a zone.
	return other > current * ZONE_RISE_RATIO and other - current > ZONE_RISE_MIN_DELTA


static func _apply_inside_bend_compression(slices: Array[TrackSlice]) -> void:
	# Sign convention, pinned down with the canonical east/south example
	# (this corrects the 2.1 report claim that apexes sit toward -normal):
	# heading east, forward = Vector2.RIGHT, so
	# normal = Vector2(-forward.y, forward.x) = Vector2.DOWN.
	# A right-hand turn on screen in Godot's y-down space turns east
	# toward Vector2.DOWN, which has positive angle_to, hence
	# positive curvature - and the turn centre/apex lies on the south
	# side of the eastbound path, i.e. on the +normal side.
	# So: inside side = sign(curvature) side, and the apex offset sign
	# along normal = sign(curvature). Negative curvature (left bend,
	# toward Vector2.UP when heading east) puts the inside on -normal.
	#
	# Inside-only clamp formula per slice:
	# radius = 1 / max(abs(curvature), CURVATURE_EPSILON)
	# inside_limit = clampf(radius * 0.45, 8.0, 26.0)
	# Only tight bends tighten (guard: radius < 120 px; the 26 px clamp
	# means no visible tightening until radius < about 58 px). The
	# outside bound is never touched here.
	for slice in slices:
		slice.usable_min_v = -DEFAULT_USABLE_LIMIT
		slice.usable_max_v = DEFAULT_USABLE_LIMIT
		var abs_curvature: float = absf(slice.curvature)
		if abs_curvature <= CURVATURE_EPSILON:
			continue
		var radius: float = 1.0 / maxf(abs_curvature, CURVATURE_EPSILON)
		if radius >= INSIDE_COMPRESSION_RADIUS_THRESHOLD:
			continue
		var inside_limit: float = clampf(radius * INSIDE_LIMIT_RADIUS_FACTOR, INSIDE_LIMIT_MIN, INSIDE_LIMIT_MAX)
		if slice.curvature > 0.0:
			# Inside is +normal: pull the max bound toward 0.
			slice.usable_max_v = minf(slice.usable_max_v, inside_limit)
		elif slice.curvature < 0.0:
			# Inside is -normal: push the min bound toward 0.
			slice.usable_min_v = maxf(slice.usable_min_v, -inside_limit)


static func _compute_racing_line(slices: Array[TrackSlice], curve_is_racing_line: bool, slice_spacing: float, compute_enabled: bool) -> void:
	# Racing-line step, in design Section 6 order:
	# - Racing-line curve (hand-authored Mugello): the shape estimate
	#   gives the authored offset per slice. Copy it into
	#   authored_racing_line_v (the comparison baseline), reset
	#   racing_line_v to 0, then derive the true centre by shifting
	#   each sampled point back by -normal * authored_racing_line_v
	#   and rebuild the edges from the shifted centre with the same
	#   width rule as the frames pass. This derivation runs even
	#   when compute_enabled is false, so centres/edges stay correct
	#   on validation builds. The shape estimate only has to place
	#   the centre/edges plausibly against the fixed background.
	# - Centre-line curve (generated tracks): sampled points already
	#   are the centre, so nothing to derive.
	# - Then, when compute_enabled, run the minimum-curvature
	#   optimiser on the (derived-)centre slices for BOTH kinds of
	#   curve: the generated line ships for Mugello too. On ok,
	#   racing_line_v takes the optimiser alpha; on failure it stays
	#   0 (centre-line fallback, or derived-centre fallback for
	#   Mugello with the authored alpha only in
	#   authored_racing_line_v) and the circuit still builds.
	# - Finally set racing_line_curvature from the shipped alpha
	#   (the optimiser's all-zero failure alpha gives the centre
	#   path's curvature, which is correct on the fallback).
	# _compute_racing_line_rubber_band is no longer called; the
	# function and its constants stay untouched until Session 4.1.
	if curve_is_racing_line:
		_compute_racing_line_from_shape(slices)
		for slice in slices:
			slice.authored_racing_line_v = slice.racing_line_v
			slice.racing_line_v = 0.0
		for slice in slices:
			slice.center_pos = slice.center_pos - slice.normal * slice.authored_racing_line_v
			slice.edge_left_pos = slice.center_pos - slice.normal * slice.width_left
			slice.edge_right_pos = slice.center_pos + slice.normal * slice.width_right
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


static func _compute_racing_line_rubber_band(slices: Array[TrackSlice]) -> void:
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
		var slice: TrackSlice = slices[slice_index]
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
			var bend_slice: TrackSlice = slices[slice_index]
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
static func _bend_energy_range(slices: Array[TrackSlice], points: Array[Vector2], lo: int, hi: int) -> float:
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
static func _window_max_delta(slices: Array[TrackSlice], lo: int, hi: int) -> float:
	var count: int = slices.size()
	var worst: float = 0.0
	for idx in range(lo, hi + 1):
		var a: int = ((idx % count) + count) % count
		var b: int = ((idx + 1) % count + count) % count
		worst = maxf(worst, absf(slices[b].racing_line_v - slices[a].racing_line_v))
	return worst


static func _compute_racing_line_from_shape(slices: Array[TrackSlice]) -> void:
	# Typical racing-line offset profile from the curvature bump shape.
	# Curvature through a corner is a bump: it rises on entry, peaks at
	# the apex, falls on exit. Its second derivative therefore goes
	# positive (entry shoulder) -> negative (apex) -> positive (exit)
	# for a right bend, and the offset of an ideal line from the centre
	# goes outside -> inside -> outside over the same stretch — i.e.
	# offset = -gain * kappa''. For a left bend every sign flips and
	# the same formula still gives outside -> inside -> outside. On
	# straights kappa'' is ~0, so the offset is ~0. This only estimates
	# how far the authored line sits from the true centre (see
	# _compute_racing_line); build_from_curve shifts the centre by the
	# result, so the authored line itself is reproduced exactly.
	var slice_count: int = slices.size()
	if slice_count < 7:
		return
	var eff_min: Array[float] = []
	eff_min.resize(slice_count)
	var eff_max: Array[float] = []
	eff_max.resize(slice_count)
	for slice_index in range(slice_count):
		var slice: TrackSlice = slices[slice_index]
		var bound_min: float = maxf(slice.usable_min_v, -(slice.width_left - SHAPE_EDGE_MARGIN))
		var bound_max: float = minf(slice.usable_max_v, slice.width_right - SHAPE_EDGE_MARGIN)
		if bound_min >= 0.0 or bound_max <= 0.0:
			bound_min = slice.usable_min_v
			bound_max = slice.usable_max_v
		eff_min[slice_index] = bound_min
		eff_max[slice_index] = bound_max
	# Second derivative of curvature (per-slice units), central
	# difference over +/-SHAPE_SECOND_DERIVATIVE_STEP slices.
	var second: Array[float] = []
	second.resize(slice_count)
	for slice_index in range(slice_count):
		var plus_i: int = (slice_index + SHAPE_SECOND_DERIVATIVE_STEP) % slice_count
		var minus_i: int = (slice_index - SHAPE_SECOND_DERIVATIVE_STEP + slice_count) % slice_count
		second[slice_index] = slices[plus_i].curvature - 2.0 * slices[slice_index].curvature + slices[minus_i].curvature
	# Smooth the second derivative, convert to offset, clamp per slice.
	var smooth_window_count: float = float(2 * SHAPE_SMOOTHING_RADIUS + 1)
	for slice_index in range(slice_count):
		var total: float = 0.0
		for offset in range(-SHAPE_SMOOTHING_RADIUS, SHAPE_SMOOTHING_RADIUS + 1):
			var window_i: int = ((slice_index + offset) % slice_count + slice_count) % slice_count
			total += second[window_i]
		var smoothed_second: float = total / smooth_window_count
		slices[slice_index].racing_line_v = clampf(-SHAPE_GAIN * smoothed_second, eff_min[slice_index], eff_max[slice_index])
	# One gentle final smoothing pass (SHAPE_FINAL_SMOOTHING_RADIUS),
	# re-clamped, so the derived centre does not wiggle slice-to-slice
	# (a wider radius here keeps centre/edge steps small at the cost of
	# a few px of apex offset).
	var final_window_count: float = float(2 * SHAPE_FINAL_SMOOTHING_RADIUS + 1)
	var smoothed_values: Array[float] = []
	smoothed_values.resize(slice_count)
	for slice_index in range(slice_count):
		var total: float = 0.0
		for offset in range(-SHAPE_FINAL_SMOOTHING_RADIUS, SHAPE_FINAL_SMOOTHING_RADIUS + 1):
			var window_i: int = ((slice_index + offset) % slice_count + slice_count) % slice_count
			total += slices[window_i].racing_line_v
		smoothed_values[slice_index] = total / final_window_count
	for i in range(slice_count):
		slices[i].racing_line_v = clampf(smoothed_values[i], eff_min[i], eff_max[i])


static func _compute_speed_profile(slices: Array[TrackSlice]) -> void:
	# Three passes (Design Section 5), repeated twice so the wrapped
	# braking/acceleration limits converge around the loop seam.
	# Passes 2-3 use per-slice line spacing seg[i] = |p[i+1] - p[i]| on
	# the offset polyline p[i] = slice.get_world_pos(racing_line_v),
	# wrapped, instead of a constant step, so braking/acceleration
	# distances are measured along the driven line in world space.
	# A zero-length seg is harmless (allowed = neighbouring speed);
	# nothing divides by seg.
	var slice_count: int = slices.size()
	if slice_count == 0:
		return
	# Smoothed line curvature: an internal copy of the raw
	# racing_line_curvature with a wrapped moving average of
	# +/-CURVATURE_SMOOTHING_RADIUS slices; the raw per-slice
	# slice.racing_line_curvature stays unsmoothed. Centre
	# slice.curvature is not read here (it still drives corner
	# zones and the other centre-curvature consumers, unchanged).
	var smoothed_line_curvature: Array[float] = []
	smoothed_line_curvature.resize(slice_count)
	for slice_index in range(slice_count):
		var curvature_total: float = 0.0
		for offset in range(-CURVATURE_SMOOTHING_RADIUS, CURVATURE_SMOOTHING_RADIUS + 1):
			var window_i: int = ((slice_index + offset) % slice_count + slice_count) % slice_count
			curvature_total += slices[window_i].racing_line_curvature
		smoothed_line_curvature[slice_index] = curvature_total / float(2 * CURVATURE_SMOOTHING_RADIUS + 1)
	# Per-slice line spacing along the offset polyline, wrapped:
	# seg[i] is the segment travelled from slice i to slice i+1.
	var seg: Array[float] = []
	seg.resize(slice_count)
	for slice_index in range(slice_count):
		var next_i: int = (slice_index + 1) % slice_count
		var line_pos: Vector2 = slices[slice_index].get_world_pos(slices[slice_index].racing_line_v)
		var next_line_pos: Vector2 = slices[next_i].get_world_pos(slices[next_i].racing_line_v)
		seg[slice_index] = line_pos.distance_to(next_line_pos)
	# Pass 1 (smoothed line curvature):
	# sqrt(REFERENCE_GRIP / max(abs(kappa_line_smooth), eps)),
	# clamped to [MIN_REFERENCE_SPEED, MAX_REFERENCE_SPEED].
	# Worked examples with REFERENCE_GRIP = 576: radius 100 px -> 240 px/s,
	# radius 40 px hairpin -> about 152 px/s, straight -> clamped 320 px/s.
	for slice_index in range(slice_count):
		var kappa_line_smooth: float = smoothed_line_curvature[slice_index]
		var raw_speed: float = sqrt(REFERENCE_GRIP / maxf(absf(kappa_line_smooth), CURVATURE_EPSILON))
		slices[slice_index].target_speed = clampf(raw_speed, MIN_REFERENCE_SPEED, MAX_REFERENCE_SPEED)
	for _repeat in range(2):
		# Pass 2 (backward braking): walk backward so each slice is
		# lowered by the already-lowered next slice:
		# allowed = sqrt(next^2 + 2 * REFERENCE_BRAKING * seg[i]),
		# where seg[i] is the segment from slice i to the next slice.
		for step in range(slice_count):
			var slice_index: int = slice_count - 1 - step
			var next_i: int = (slice_index + 1) % slice_count
			var next_speed: float = slices[next_i].target_speed
			var allowed_braking: float = sqrt(next_speed * next_speed + 2.0 * REFERENCE_BRAKING * seg[slice_index])
			slices[slice_index].target_speed = minf(slices[slice_index].target_speed, allowed_braking)
		# Pass 3 (forward acceleration): walk forward so each slice is
		# limited by the already-limited previous slice:
		# allowed = sqrt(prev^2 + 2 * REFERENCE_ACCEL * seg[prev]),
		# where seg[prev] is the segment actually travelled prev -> i.
		for slice_index in range(slice_count):
			var prev_i: int = ((slice_index - 1) % slice_count + slice_count) % slice_count
			var prev_speed: float = slices[prev_i].target_speed
			var allowed_accel: float = sqrt(prev_speed * prev_speed + 2.0 * REFERENCE_ACCEL * seg[prev_i])
			slices[slice_index].target_speed = minf(slices[slice_index].target_speed, allowed_accel)
