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
# (see _estimate_authored_offset_from_shape). SHAPE_GAIN converts the
# smoothed per-slice second derivative into px of offset; the clamp
# keeps the authored line SHAPE_EDGE_MARGIN inside each track edge.
const SHAPE_SECOND_DERIVATIVE_STEP: int = 3
const SHAPE_SMOOTHING_RADIUS: int = 6
const SHAPE_GAIN: float = 5200.0
const SHAPE_EDGE_MARGIN: float = 5.0
const SHAPE_FINAL_SMOOTHING_RADIUS: int = 6

# --- Cruise paths (Design Section 3.2) ---
# Each slice carries 3 lateral paths: -normal side, centre,
# +normal side. On width-edge tracks (generated circuits, no painted
# edge) the two side paths sit at PATH_FRACTION of the corridor bound
# tightened by PATH_EDGE_MARGIN from each track edge and by half the
# biggest vehicle's width from the slice edge. On authored tracks
# (painted edge supplied) the painted edge already is the visible
# asphalt limit, so the lane centre is painted edge minus the car half
# width minus PATH_PAINTED_EDGE_MARGIN (no extra PATH_FRACTION), which
# avoids stacking three margins into ~8 px on Mugello (Session 2.1).
const PATH_FRACTION: float = 0.7
const PATH_EDGE_MARGIN: float = 6.0
const PATH_PAINTED_EDGE_MARGIN: float = 0.5
# Optional one-pass wrapped moving average over path_v (window 3,
# +/-1 slice) to soften kinks where inside-bend compression engages or
# disengages. Smoothed values are re-clamped to each slice's raw path
# bounds. Set PATH_V_SMOOTHING_ENABLED to false to turn it off.
const PATH_V_SMOOTHING_ENABLED: bool = true
const PATH_V_SMOOTHING_RADIUS: int = 1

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


static func build_from_curve(curve: Curve2D, slice_spacing: float = 10.0, default_width_left: float = 30.0, default_width_right: float = 30.0, world_transform: Transform2D = Transform2D.IDENTITY, curve_is_racing_line: bool = false, compute_speed_profile: bool = true, path_edge_left: float = -1.0, path_edge_right: float = -1.0, path_car_half_width: float = 0.0) -> Dictionary:
	# curve_is_racing_line: the sampled curve points are the authored
	# desired line, not the centre line (the hand-authored Mugello
	# Path2D). Generated curves are genuine centre lines and keep the
	# default false. When true, the curve is used only to derive the
	# centre/edges (design Section 6.2): the centre is derived below
	# by shifting each sampled point by -authored_racing_line_v (the
	# shape estimate of the authored offset) along the normal, so
	# derived_centre + normal * authored_racing_line_v lands back on
	# the authored line. The flag name stays as it is.
	# compute_speed_profile: when false, skip only the speed profile
	# (validation builds check centre geometry only). The Mugello
	# centre derivation and the cruise paths still run either way;
	# both are cheap arithmetic.
	# path_edge_left/right: distance from the centre to the edge line
	# the cruise lanes must stay inside (the painted road edge for
	# authored tracks, passed by Track.gd; negative = use the slice
	# widths). path_car_half_width: half the biggest vehicle's width
	# in world px (0 = no car inset, the legacy behaviour). See
	# _compute_paths for how the two combine.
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
		# their TrackSlice defaults (usable bounds +/-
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
	# bend compression, the cruise paths, and the speed profile run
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

	# --- Corner zones, compression, paths, speed profile ---
	# Corner zones and severity first, then the usable-bounds clamp,
	# then (for an authored racing-line curve) the Mugello centre
	# derivation, then the 3 cruise paths, then the speed profile
	# (design Sections 5-6). The speed profile runs only when
	# compute_speed_profile is true. The helpers also guard empty
	# input; the guard here keeps the call site obvious.
	# (slice_count is >= 1 here because of the early returns above,
	# so slices is normally non-empty.)
	if not slices.is_empty():
		_classify_corner_zones(slices)
		_apply_inside_bend_compression(slices)
		_clamp_usable_to_painted_edge(slices, path_edge_left, path_edge_right, path_car_half_width)
		if curve_is_racing_line:
			_derive_centre_from_authored_line(slices)
		_compute_paths(slices, path_edge_left, path_edge_right, path_car_half_width)
		if compute_speed_profile:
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
		var bend_bounds: Vector2 = inside_bend_bounds(slice.curvature)
		slice.usable_min_v = bend_bounds.x
		slice.usable_max_v = bend_bounds.y


## Lateral bounds (x = min_v, y = max_v) from DEFAULT_USABLE_LIMIT and
## the inside-bend compression only (no painted edge, no car width); see
## _apply_inside_bend_compression for the formula. RaceSimulator reuses
## it for per-passer pass lanes. Example: curvature 0.04 (radius 25 px)
## gives (-26, 11.25): the +normal inside bound is pulled to 11.25 px.
static func inside_bend_bounds(curvature: float) -> Vector2:
	var bounds := Vector2(-DEFAULT_USABLE_LIMIT, DEFAULT_USABLE_LIMIT)
	var abs_curvature: float = absf(curvature)
	if abs_curvature <= CURVATURE_EPSILON:
		return bounds
	var radius: float = 1.0 / maxf(abs_curvature, CURVATURE_EPSILON)
	if radius >= INSIDE_COMPRESSION_RADIUS_THRESHOLD:
		return bounds
	var inside_limit: float = clampf(radius * INSIDE_LIMIT_RADIUS_FACTOR, INSIDE_LIMIT_MIN, INSIDE_LIMIT_MAX)
	if curvature > 0.0:
		# Inside is +normal: pull the max bound toward 0.
		bounds.y = minf(bounds.y, inside_limit)
	elif curvature < 0.0:
		# Inside is -normal: push the min bound toward 0.
		bounds.x = maxf(bounds.x, -inside_limit)
	return bounds


static func _clamp_usable_to_painted_edge(slices: Array[TrackSlice], path_edge_left: float, path_edge_right: float, path_car_half_width: float) -> void:
	# Per-track pass/defence/swerves corridor: on authored tracks
	# Track.gd supplies the painted road half-width as the lane edge,
	# so the usable bounds (pass lanes, defence offsets, wreck swerves,
	# FOLLOW tuck-in) are clamped to painted edge minus the kart half
	# width minus PATH_PAINTED_EDGE_MARGIN. Without this, usable bounds
	# stay at +/-26 px and passing karts aim at grass on Mugello
	# (painted half-width 18 px). Generated tracks pass a negative edge,
	# so their usable corridor stays at +/-26 px (before inside-bend
	# compression). Runs after _apply_inside_bend_compression so the
	# inside clamp and the painted edge intersect.
	# Each slice also keeps the car-free side limit (painted edge minus
	# PATH_PAINTED_EDGE_MARGIN, -1 = none) so pass lanes can subtract the
	# passer's own half width instead of the widest car's.
	if slices.is_empty():
		return
	var limit_left: float = -1.0
	var side_edge_left: float = -1.0
	if path_edge_left >= 0.0:
		side_edge_left = path_edge_left - PATH_PAINTED_EDGE_MARGIN
		limit_left = side_edge_left - path_car_half_width
	var limit_right: float = -1.0
	var side_edge_right: float = -1.0
	if path_edge_right >= 0.0:
		side_edge_right = path_edge_right - PATH_PAINTED_EDGE_MARGIN
		limit_right = side_edge_right - path_car_half_width
	for slice in slices:
		slice.painted_edge_left = side_edge_left
		slice.painted_edge_right = side_edge_right
		if limit_left > 0.0:
			slice.usable_min_v = maxf(slice.usable_min_v, -limit_left)
		if limit_right > 0.0:
			slice.usable_max_v = minf(slice.usable_max_v, limit_right)


static func _compute_paths(slices: Array[TrackSlice], path_edge_left: float = -1.0, path_edge_right: float = -1.0, path_car_half_width: float = 0.0) -> void:
	# Cruise paths (design Section 3.2, tuned in Session 2.1):
	# Per slice the corridor is the usable bounds tightened by
	# PATH_EDGE_MARGIN from each slice edge and by
	# path_car_half_width (half the biggest vehicle's width) from the
	# lane edge line (the painted road edge on authored tracks when
	# path_edge_left/right is non-negative, else the slice width).
	# A non-positive inset limit (edge narrower than the car) is
	# ignored on that side. If the corridor collapses (bound_min >= 0
	# or bound_max <= 0) it falls back to the usable bounds.
	# Painted-edge sides use the corridor directly (fraction 1.0):
	# the painted edge minus the car half width minus
	# PATH_PAINTED_EDGE_MARGIN is already the final lane centre bound,
	# so Mugello lands at ~10.9 px half offset instead of stacking
	# PATH_FRACTION on top and landing at ~8 px. Width-edge sides
	# (generated tracks) keep PATH_FRACTION times the corridor.
	# Inside/outside equalisation: in a bend the inside bound can be
	# compressed below the outside bound by inside-bend compression.
	# When that happens the outside bound is pulled in to match the
	# inside one, so the inside path is never shallower than the
	# outside path in tight corners.
	# Path 1 is the centre clamped into the corridor. With
	# PATH_V_SMOOTHING_ENABLED one wrapped moving-average pass
	# (radius PATH_V_SMOOTHING_RADIUS) smooths path 0 and path 2,
	# re-clamped to the raw per-slice path bounds so paths never leave
	# the corridor.
	var slice_count: int = slices.size()
	if slice_count == 0:
		return
	var raw_min: Array[float] = []
	raw_min.resize(slice_count)
	var raw_max: Array[float] = []
	raw_max.resize(slice_count)
	var left_fraction: float = 1.0 if path_edge_left >= 0.0 else PATH_FRACTION
	var right_fraction: float = 1.0 if path_edge_right >= 0.0 else PATH_FRACTION
	for slice_index in range(slice_count):
		var slice: TrackSlice = slices[slice_index]
		var bound_min: float = maxf(slice.usable_min_v, -(slice.width_left - PATH_EDGE_MARGIN))
		var bound_max: float = minf(slice.usable_max_v, slice.width_right - PATH_EDGE_MARGIN)
		var lane_edge_left: float = path_edge_left if path_edge_left >= 0.0 else slice.width_left
		var lane_edge_right: float = path_edge_right if path_edge_right >= 0.0 else slice.width_right
		var car_limit_left: float = lane_edge_left - path_car_half_width
		var car_limit_right: float = lane_edge_right - path_car_half_width
		if car_limit_left > 0.0:
			bound_min = maxf(bound_min, -car_limit_left)
		if car_limit_right > 0.0:
			bound_max = minf(bound_max, car_limit_right)
		if bound_min >= 0.0 or bound_max <= 0.0:
			bound_min = slice.usable_min_v
			bound_max = slice.usable_max_v
		# sign(curvature) is the inside side (see
		# _apply_inside_bend_compression): positive curvature = +normal
		# inside, negative = -normal inside. Pull the outside bound in
		# whenever the inside bound is shallower than the outside one.
		if slice.curvature > 0.0:
			bound_min = maxf(bound_min, -bound_max)
		elif slice.curvature < 0.0:
			bound_max = minf(bound_max, -bound_min)
		raw_min[slice_index] = bound_min * left_fraction
		raw_max[slice_index] = bound_max * right_fraction
		slice.path_v[0] = raw_min[slice_index]
		slice.path_v[1] = clampf(0.0, raw_min[slice_index], raw_max[slice_index])
		slice.path_v[2] = raw_max[slice_index]
	if not PATH_V_SMOOTHING_ENABLED or slice_count < 3:
		return
	var window_count: float = float(2 * PATH_V_SMOOTHING_RADIUS + 1)
	var left_smoothed: Array[float] = []
	left_smoothed.resize(slice_count)
	var right_smoothed: Array[float] = []
	right_smoothed.resize(slice_count)
	for slice_index in range(slice_count):
		var left_total: float = 0.0
		var right_total: float = 0.0
		for offset in range(-PATH_V_SMOOTHING_RADIUS, PATH_V_SMOOTHING_RADIUS + 1):
			var window_i: int = ((slice_index + offset) % slice_count + slice_count) % slice_count
			left_total += slices[window_i].path_v[0]
			right_total += slices[window_i].path_v[2]
		left_smoothed[slice_index] = left_total / window_count
		right_smoothed[slice_index] = right_total / window_count
	for slice_index in range(slice_count):
		var slice: TrackSlice = slices[slice_index]
		slice.path_v[0] = clampf(left_smoothed[slice_index], raw_min[slice_index], minf(0.0, raw_max[slice_index]))
		slice.path_v[1] = clampf(0.0, raw_min[slice_index], raw_max[slice_index])
		slice.path_v[2] = clampf(right_smoothed[slice_index], maxf(0.0, raw_min[slice_index]), raw_max[slice_index])


static func _derive_centre_from_authored_line(slices: Array[TrackSlice]) -> void:
	# Mugello centre derivation (design Section 6.2): the sampled
	# curve is the authored desired line, used only to derive the
	# centre/edges. Estimate the authored offset from the curvature
	# bump shape, then shift each sampled point back by
	# -normal * authored_racing_line_v and rebuild both edges from
	# the shifted centre with the same width rule as the frames
	# pass, so derived_centre + normal * authored_racing_line_v
	# lands back on the authored line station by station.
	_estimate_authored_offset_from_shape(slices)
	for slice in slices:
		slice.center_pos = slice.center_pos - slice.normal * slice.authored_racing_line_v
		slice.edge_left_pos = slice.center_pos - slice.normal * slice.width_left
		slice.edge_right_pos = slice.center_pos + slice.normal * slice.width_right


static func _estimate_authored_offset_from_shape(slices: Array[TrackSlice]) -> void:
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
	# _derive_centre_from_authored_line); build_from_curve shifts the
	# centre by the result, so the authored line itself is reproduced
	# exactly.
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
		slices[slice_index].authored_racing_line_v = clampf(-SHAPE_GAIN * smoothed_second, eff_min[slice_index], eff_max[slice_index])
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
			total += slices[window_i].authored_racing_line_v
		smoothed_values[slice_index] = total / final_window_count
	for i in range(slice_count):
		slices[i].authored_racing_line_v = clampf(smoothed_values[i], eff_min[i], eff_max[i])


static func _compute_speed_profile(slices: Array[TrackSlice]) -> void:
	# Three passes (Design Section 5), repeated twice so the wrapped
	# braking/acceleration limits converge around the loop seam.
	# Pass 1 reads slice.curvature directly (already smoothed
	# +/-4 slices in build_from_curve, so no second smoothing
	# array here). Passes 2-3 use per-slice centre spacing
	# seg[i] = |center_pos[i+1] - center_pos[i]|, wrapped, instead
	# of a constant step, so braking/acceleration distances are
	# measured along the centre line in world space.
	# A zero-length seg is harmless (allowed = neighbouring speed);
	# nothing divides by seg.
	var slice_count: int = slices.size()
	if slice_count == 0:
		return
	# Per-slice centre spacing, wrapped: seg[i] is the segment
	# travelled from slice i to slice i+1.
	var seg: Array[float] = []
	seg.resize(slice_count)
	for slice_index in range(slice_count):
		var next_i: int = (slice_index + 1) % slice_count
		seg[slice_index] = slices[slice_index].center_pos.distance_to(slices[next_i].center_pos)
	# Pass 1 (direct centre curvature):
	# sqrt(REFERENCE_GRIP / max(abs(slice.curvature), eps)),
	# clamped to [MIN_REFERENCE_SPEED, MAX_REFERENCE_SPEED].
	# Worked examples with REFERENCE_GRIP = 576: radius 100 px -> 240 px/s,
	# radius 40 px hairpin -> about 152 px/s, straight -> clamped 320 px/s.
	for slice in slices:
		slice.target_speed = clampf(sqrt(REFERENCE_GRIP / maxf(absf(slice.curvature), CURVATURE_EPSILON)), MIN_REFERENCE_SPEED, MAX_REFERENCE_SPEED)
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
