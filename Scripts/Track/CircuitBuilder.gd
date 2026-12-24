class_name CircuitBuilder extends RefCounted

const MIN_SEGMENT_LENGTH_SQ: float = 0.000001

const STRAIGHT_SEVERITY_THRESHOLD: float = 0.0012
const ZONE_WINDOW_SLICES: int = 5
const APEX_SEVERITY_FRACTION: float = 0.9
const ZONE_RISE_RATIO: float = 1.25
const ZONE_RISE_MIN_DELTA: float = 0.0005

const CURVATURE_EPSILON: float = 0.0005
const INSIDE_LIMIT_RADIUS_FACTOR: float = 0.45
const INSIDE_LIMIT_MIN: float = 8.0
const INSIDE_LIMIT_MAX: float = 26.0
const INSIDE_COMPRESSION_RADIUS_THRESHOLD: float = 120.0
const DEFAULT_USABLE_LIMIT: float = 26.0

const CENTER_SMOOTHING_RADIUS: int = 1
const CURVATURE_SMOOTHING_RADIUS: int = 4
const SHAPE_SECOND_DERIVATIVE_STEP: int = 3
const SHAPE_SMOOTHING_RADIUS: int = 6
const SHAPE_GAIN: float = 5200.0
const SHAPE_EDGE_MARGIN: float = 5.0
const SHAPE_FINAL_SMOOTHING_RADIUS: int = 6

const PATH_FRACTION: float = 0.7
const PATH_EDGE_MARGIN: float = 6.0
const PATH_PAINTED_EDGE_MARGIN: float = 0.5
const PATH_V_SMOOTHING_ENABLED: bool = true
const PATH_V_SMOOTHING_RADIUS: int = 1

const REFERENCE_GRIP: float = 576.0
const MIN_REFERENCE_SPEED: float = 80.0
const MAX_REFERENCE_SPEED: float = 320.0
const REFERENCE_BRAKING: float = 140.0
const REFERENCE_ACCEL: float = 140.0

const PIT_LANE_OFFSET_FROM_EDGE: float = 24.0
const PIT_MERGE_LAP_FRACTION: float = 0.12
const PIT_MERGE_MAX_DISTANCE: float = 180.0


## curve_is_racing_line: the sampled curve points are the authored desired
## line, not the centre line; the centre is derived by shifting each point
## by -authored_racing_line_v along the normal.
## compute_speed_profile: false skips only the speed profile (validation
## builds check centre geometry only).
## path_edge_left/right: distance from the centre to the edge line the
## cruise lanes must stay inside (negative = use the slice widths).
## path_car_half_width: half the biggest vehicle's width in world px
## (0 = no car inset).
static func build_from_curve(curve: Curve2D, slice_spacing: float = 10.0, default_width_left: float = 30.0, default_width_right: float = 30.0, world_transform: Transform2D = Transform2D.IDENTITY, curve_is_racing_line: bool = false, compute_speed_profile: bool = true, path_edge_left: float = -1.0, path_edge_right: float = -1.0, path_car_half_width: float = 0.0) -> Dictionary:
	var empty_slices: Array[TrackSlice] = []
	if curve == null or slice_spacing <= 0.0:
		return {"slices": empty_slices, "lap_length": 0.0, "slice_spacing": slice_spacing}
	var lap_length: float = curve.get_baked_length()
	if lap_length <= 0.0:
		return {"slices": empty_slices, "lap_length": 0.0, "slice_spacing": slice_spacing}

	var slice_count: int = maxi(1, int(round(lap_length / slice_spacing)))
	var actual_step: float = lap_length / float(slice_count)
	var points: Array[Vector2] = []
	points.resize(slice_count)
	for slice_index in range(slice_count):
		var distance_along_track: float = float(slice_index) * actual_step
		var wrapped_distance_along_track: float = fposmod(distance_along_track, lap_length)
		points[slice_index] = world_transform * curve.sample_baked(wrapped_distance_along_track)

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

	var slices: Array[TrackSlice] = []
	slices.resize(slice_count)
	for slice_index in range(slice_count):
		var prev_i: int = (slice_index - 1 + slice_count) % slice_count
		var next_i: int = (slice_index + 1) % slice_count
		var center_pos: Vector2 = points[slice_index]
		var forward: Vector2 = points[next_i] - points[prev_i]
		if forward.length_squared() <= MIN_SEGMENT_LENGTH_SQ:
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
		slice.width_left = default_width_left
		slice.width_right = default_width_right
		slice.edge_left_pos = center_pos - normal * default_width_left
		slice.edge_right_pos = center_pos + normal * default_width_right
		slice.target_speed = 300.0
		slices[slice_index] = slice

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

	if not slices.is_empty():
		_classify_corner_zones(slices)
		_apply_inside_bend_compression(slices)
		_clamp_usable_to_painted_edge(slices, path_edge_left, path_edge_right, path_car_half_width)
		if curve_is_racing_line:
			_derive_centre_from_authored_line(slices)
		_compute_paths(slices, path_edge_left, path_edge_right, path_car_half_width)
		if compute_speed_profile:
			_compute_speed_profile(slices)

	var world_lap_length: float = _apply_world_distances(slices)
	var pit_lane_offset: float = default_width_right + PIT_LANE_OFFSET_FROM_EDGE
	var pit_merge_distance: float = minf(lap_length * PIT_MERGE_LAP_FRACTION, PIT_MERGE_MAX_DISTANCE) * world_lap_length / lap_length
	return {"slices": slices, "lap_length": world_lap_length, "authored_lap_length": lap_length, "slice_spacing": world_lap_length / float(slice_count), "pit_lane_offset": pit_lane_offset, "pit_merge_distance": pit_merge_distance}


static func _apply_world_distances(slices: Array[TrackSlice]) -> float:
	var slice_count: int = slices.size()
	var world_lap_length: float = 0.0
	for slice_index in range(slice_count):
		world_lap_length += slices[slice_index].center_pos.distance_to(slices[(slice_index + 1) % slice_count].center_pos)
	var world_step: float = world_lap_length / float(slice_count)
	for slice_index in range(slice_count):
		var slice: TrackSlice = slices[slice_index]
		var previous: TrackSlice = slices[posmod(slice_index - 1, slice_count)]
		var next: TrackSlice = slices[(slice_index + 1) % slice_count]
		slice.distance_along_track = float(slice_index) * world_step
		if world_step > 0.0:
			slice.lane_stretch_centre = (next.center_pos - previous.center_pos).dot(slice.forward) / (2.0 * world_step)
			slice.lane_stretch_per_px = (next.normal - previous.normal).dot(slice.forward) / (2.0 * world_step)
	return world_lap_length


static func _classify_corner_zones(slices: Array[TrackSlice]) -> void:
	var slice_count: int = slices.size()
	if slice_count == 0:
		return
	var severities: Array[float] = []
	severities.resize(slice_count)
	for slice_index in range(slice_count):
		var severity_value: float = absf(slices[slice_index].curvature)
		severities[slice_index] = severity_value
		slices[slice_index].corner_severity = severity_value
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
	return other > current * ZONE_RISE_RATIO and other - current > ZONE_RISE_MIN_DELTA


static func _apply_inside_bend_compression(slices: Array[TrackSlice]) -> void:
	for slice in slices:
		var bend_bounds: Vector2 = inside_bend_bounds(slice.curvature)
		slice.usable_min_v = bend_bounds.x
		slice.usable_max_v = bend_bounds.y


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
		bounds.y = minf(bounds.y, inside_limit)
	elif curvature < 0.0:
		bounds.x = maxf(bounds.x, -inside_limit)
	return bounds


static func _clamp_usable_to_painted_edge(slices: Array[TrackSlice], path_edge_left: float, path_edge_right: float, path_car_half_width: float) -> void:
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
	_estimate_authored_offset_from_shape(slices)
	for slice in slices:
		slice.center_pos = slice.center_pos - slice.normal * slice.authored_racing_line_v
		slice.edge_left_pos = slice.center_pos - slice.normal * slice.width_left
		slice.edge_right_pos = slice.center_pos + slice.normal * slice.width_right


static func _estimate_authored_offset_from_shape(slices: Array[TrackSlice]) -> void:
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
	var second: Array[float] = []
	second.resize(slice_count)
	for slice_index in range(slice_count):
		var plus_i: int = (slice_index + SHAPE_SECOND_DERIVATIVE_STEP) % slice_count
		var minus_i: int = (slice_index - SHAPE_SECOND_DERIVATIVE_STEP + slice_count) % slice_count
		second[slice_index] = slices[plus_i].curvature - 2.0 * slices[slice_index].curvature + slices[minus_i].curvature
	var smooth_window_count: float = float(2 * SHAPE_SMOOTHING_RADIUS + 1)
	for slice_index in range(slice_count):
		var total: float = 0.0
		for offset in range(-SHAPE_SMOOTHING_RADIUS, SHAPE_SMOOTHING_RADIUS + 1):
			var window_i: int = ((slice_index + offset) % slice_count + slice_count) % slice_count
			total += second[window_i]
		var smoothed_second: float = total / smooth_window_count
		slices[slice_index].authored_racing_line_v = clampf(-SHAPE_GAIN * smoothed_second, eff_min[slice_index], eff_max[slice_index])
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
	var slice_count: int = slices.size()
	if slice_count == 0:
		return
	var seg: Array[float] = []
	seg.resize(slice_count)
	for slice_index in range(slice_count):
		var next_i: int = (slice_index + 1) % slice_count
		seg[slice_index] = slices[slice_index].center_pos.distance_to(slices[next_i].center_pos)
	for slice in slices:
		slice.target_speed = clampf(sqrt(REFERENCE_GRIP / maxf(absf(slice.curvature), CURVATURE_EPSILON)), MIN_REFERENCE_SPEED, MAX_REFERENCE_SPEED)
	for _repeat in range(2):
		for step in range(slice_count):
			var slice_index: int = slice_count - 1 - step
			var next_i: int = (slice_index + 1) % slice_count
			var next_speed: float = slices[next_i].target_speed
			var allowed_braking: float = sqrt(next_speed * next_speed + 2.0 * REFERENCE_BRAKING * seg[slice_index])
			slices[slice_index].target_speed = minf(slices[slice_index].target_speed, allowed_braking)
		for slice_index in range(slice_count):
			var prev_i: int = ((slice_index - 1) % slice_count + slice_count) % slice_count
			var prev_speed: float = slices[prev_i].target_speed
			var allowed_accel: float = sqrt(prev_speed * prev_speed + 2.0 * REFERENCE_ACCEL * seg[prev_i])
			slices[slice_index].target_speed = minf(slices[slice_index].target_speed, allowed_accel)
