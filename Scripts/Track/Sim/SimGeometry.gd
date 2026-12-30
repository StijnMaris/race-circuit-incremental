class_name SimGeometry
extends RefCounted

var sim: RaceSimulator
var _centres := PackedVector2Array()


func _init(owner: RaceSimulator) -> void:
	sim = owner


func get_slice_at_distance(distance_along_track: float) -> TrackSlice:
	return sim.get_slice_at_distance(distance_along_track)


func cache_track() -> void:
	_centres.resize(sim.slices.size())
	for index in range(sim.slices.size()):
		_centres[index] = sim.slices[index].center_pos


func _kart_width(kart: Kart) -> float:
	return 2.0 * _kart_half_extents(kart).y


func _kart_half_extents(kart: Kart) -> Vector2:
	if kart != null and kart.half_extents_scale == sim.kart_width_scale and kart.half_extents_class == kart.vehicle_class:
		return kart.half_extents
	var length: float = RaceSimulator.FALLBACK_KART_LENGTH
	var width: float = RaceSimulator.FALLBACK_KART_WIDTH
	if kart != null and kart.vehicle_class != null:
		length = kart.vehicle_class.body_length
		width = kart.vehicle_class.body_width
	var half: Vector2 = Vector2(maxf(length * sim.kart_width_scale, RaceSimulator.MIN_KART_WIDTH), maxf(width * sim.kart_width_scale, RaceSimulator.MIN_KART_WIDTH)) * 0.5
	if kart != null:
		kart.half_extents = half
		kart.half_diagonal = half.length()
		kart.half_extents_scale = sim.kart_width_scale
		kart.half_extents_class = kart.vehicle_class
	return half


func get_kart_box_corners(kart: Kart) -> PackedVector2Array:
	var corners := PackedVector2Array()
	if kart == null:
		return corners
	var half: Vector2 = _kart_half_extents(kart)
	var forward: Vector2 = Vector2.from_angle(kart.heading) * half.x
	var side: Vector2 = Vector2.from_angle(kart.heading + PI / 2.0) * half.y
	corners.append(kart.position + forward - side)
	corners.append(kart.position + forward + side)
	corners.append(kart.position - forward + side)
	corners.append(kart.position - forward - side)
	return corners


const BODY_CORNER_FRACTION: float = 0.6
const NO_OVERLAP: Dictionary = {"overlap": false, "normal": Vector2.ZERO, "depth": 0.0}


func _kart_corner_radius(kart: Kart) -> float:
	return _kart_half_extents(kart).y * BODY_CORNER_FRACTION


func _kart_core_half(kart: Kart) -> Vector2:
	var half: Vector2 = _kart_half_extents(kart)
	var radius: float = half.y * BODY_CORNER_FRACTION
	return Vector2(half.x - radius, half.y - radius)


func _core_corners(kart: Kart, core_half: Vector2) -> PackedVector2Array:
	var corners := PackedVector2Array()
	var forward: Vector2 = Vector2.from_angle(kart.heading) * core_half.x
	var side: Vector2 = Vector2.from_angle(kart.heading + PI / 2.0) * core_half.y
	corners.append(kart.position + forward - side)
	corners.append(kart.position + forward + side)
	corners.append(kart.position - forward + side)
	corners.append(kart.position - forward - side)
	return corners


func get_kart_outline_points(kart: Kart) -> PackedVector2Array:
	var points := PackedVector2Array()
	if kart == null:
		return points
	var core: Vector2 = _kart_core_half(kart)
	var radius: float = _kart_corner_radius(kart)
	var signs: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	var arc_steps: int = 5
	for quadrant in range(4):
		var centre: Vector2 = Vector2(signs[quadrant].x * core.x, signs[quadrant].y * core.y)
		for step in range(arc_steps + 1):
			var angle: float = (float(quadrant) + float(step) / float(arc_steps)) * PI / 2.0
			var local: Vector2 = centre + Vector2.from_angle(angle) * radius
			points.append(kart.position + local.rotated(kart.heading))
	points.append(points[0])
	return points


func _kart_box_overlap(kart_a: Kart, kart_b: Kart) -> Dictionary:
	var full_a: Vector2 = _kart_half_extents(kart_a)
	var full_b: Vector2 = _kart_half_extents(kart_b)
	var delta: Vector2 = kart_a.position - kart_b.position
	var reach: float = full_a.length() + full_b.length()
	if delta.length_squared() >= reach * reach:
		return NO_OVERLAP
	var result: Dictionary = {"overlap": false, "normal": Vector2.ZERO, "depth": 0.0}
	var radius_sum: float = _kart_corner_radius(kart_a) + _kart_corner_radius(kart_b)
	var half_a: Vector2 = _kart_core_half(kart_a)
	var half_b: Vector2 = _kart_core_half(kart_b)
	var forward_a: Vector2 = Vector2.from_angle(kart_a.heading)
	var side_a: Vector2 = Vector2(-forward_a.y, forward_a.x)
	var forward_b: Vector2 = Vector2.from_angle(kart_b.heading)
	var side_b: Vector2 = Vector2(-forward_b.y, forward_b.x)
	var best_depth: float = INF
	var best_normal: Vector2 = side_a
	var cores_overlap: bool = true
	var axes: Array[Vector2] = [forward_a, side_a, forward_b, side_b]
	for axis: Vector2 in axes:
		var radius_a: float = half_a.x * absf(forward_a.dot(axis)) + half_a.y * absf(side_a.dot(axis))
		var radius_b: float = half_b.x * absf(forward_b.dot(axis)) + half_b.y * absf(side_b.dot(axis))
		var centre_distance: float = delta.dot(axis)
		var depth: float = radius_a + radius_b - absf(centre_distance)
		if depth <= 0.0:
			cores_overlap = false
			break
		if depth < best_depth:
			best_depth = depth
			best_normal = axis if centre_distance >= 0.0 else -axis
	if cores_overlap:
		result["overlap"] = true
		result["normal"] = best_normal
		result["depth"] = best_depth + radius_sum
		return result
	var corners_a: PackedVector2Array = _core_corners(kart_a, half_a)
	var corners_b: PackedVector2Array = _core_corners(kart_b, half_b)
	var closest: Array = _closest_points(corners_a, corners_b)
	var gap: float = float(closest[0])
	if gap >= radius_sum:
		return result
	var offset: Vector2 = (closest[1] as Vector2) - (closest[2] as Vector2)
	var normal: Vector2 = offset.normalized() if offset.length_squared() > 0.000001 else delta.normalized()
	result["overlap"] = true
	result["normal"] = normal
	result["depth"] = radius_sum - gap
	return result


func _closest_points(poly_a: PackedVector2Array, poly_b: PackedVector2Array) -> Array:
	var best_distance: float = INF
	var best_a: Vector2 = Vector2.ZERO
	var best_b: Vector2 = Vector2.ZERO
	for i in range(poly_a.size()):
		var vertex: Vector2 = poly_a[i]
		for j in range(poly_b.size()):
			var point: Vector2 = Geometry2D.get_closest_point_to_segment(vertex, poly_b[j], poly_b[(j + 1) % poly_b.size()])
			var distance: float = vertex.distance_to(point)
			if distance < best_distance:
				best_distance = distance
				best_a = vertex
				best_b = point
	for i in range(poly_b.size()):
		var vertex: Vector2 = poly_b[i]
		for j in range(poly_a.size()):
			var point: Vector2 = Geometry2D.get_closest_point_to_segment(vertex, poly_a[j], poly_a[(j + 1) % poly_a.size()])
			var distance: float = vertex.distance_to(point)
			if distance < best_distance:
				best_distance = distance
				best_a = point
				best_b = vertex
	return [best_distance, best_a, best_b]

func _pair_width(kart_a: Kart, kart_b: Kart) -> float:
	return maxf(2.0 * kart_a.half_extents.y, 2.0 * kart_b.half_extents.y)


func _slice_at_offset(kart: Kart, extra: float) -> TrackSlice:
	if kart == null:
		return null
	return get_slice_at_distance(kart.distance_along_track + extra)


func _nearest_local_slice(kart: Kart) -> TrackSlice:
	if kart == null or sim.slices.is_empty():
		return null
	var slice_count: int = _centres.size()
	var center_idx: int = _slice_index_at_distance(kart.body_distance_along_track)
	if center_idx < 0 or center_idx >= slice_count:
		center_idx = kart.current_slice_index
	if center_idx < 0 or center_idx >= slice_count:
		center_idx = _slice_index_at_distance(kart.distance_along_track)
	if center_idx < 0 or center_idx >= slice_count:
		return null
	var best: int = -1
	var best_dist_sq: float = INF
	var kart_position: Vector2 = kart.position
	for index in range(center_idx - RaceSimulator.CORRIDOR_SEARCH_RADIUS, center_idx + RaceSimulator.CORRIDOR_SEARCH_RADIUS + 1):
		var dist_sq: float = kart_position.distance_squared_to(_centres[posmod(index, slice_count)])
		if dist_sq < best_dist_sq:
			best = index
			best_dist_sq = dist_sq
	return sim.slices[posmod(best, slice_count)] if best_dist_sq < INF else null


## Returns Vector2(distance_along_track, lateral_offset), continuous across slice borders.
func track_position_near(world_position: Vector2, nearest: TrackSlice) -> Vector2:
	var count: int = sim.slices.size()
	var along: float = (world_position - nearest.center_pos).dot(nearest.forward)
	var start: TrackSlice = nearest if along >= 0.0 else sim.slices[posmod(nearest.index - 1, count)]
	var end: TrackSlice = sim.slices[(start.index + 1) % count]
	var from_start: Vector2 = world_position - start.center_pos
	var from_end: Vector2 = world_position - end.center_pos
	var past_start: float = maxf(from_start.dot(start.forward), 0.0)
	var before_end: float = maxf(-from_end.dot(end.forward), 0.0)
	var blend: float = past_start / maxf(past_start + before_end, 0.001)
	var lateral: float = lerpf(from_start.dot(start.normal), from_end.dot(end.normal), blend)
	return Vector2(fposmod(start.distance_along_track + blend * sim.slice_spacing, sim.lap_length), lateral)


func _slice_index_at_distance(distance_along_track: float) -> int:
	if sim.slices.is_empty() or sim.lap_length <= 0.0 or sim.slice_spacing <= 0.0:
		return -1
	return int(fposmod(distance_along_track, sim.lap_length) / sim.slice_spacing) % sim.slices.size()


func _lookahead_slice(kart: Kart, distance_factor: float = 1.0) -> TrackSlice:
	if kart == null:
		return null
	var offset: float = clampf(kart.guide_speed * RaceSimulator.LOOKAHEAD_TIME_FACTOR, RaceSimulator.LOOKAHEAD_MIN_DISTANCE, RaceSimulator.LOOKAHEAD_MAX_DISTANCE)
	return sim.get_slice_at_distance(kart.distance_along_track + offset * distance_factor)


func _lateral_target_slice(kart: Kart) -> TrackSlice:
	if kart == null:
		return null
	var offset: float = clampf(kart.guide_speed * RaceSimulator.LATERAL_LOOKAHEAD_TIME_FACTOR, RaceSimulator.LATERAL_LOOKAHEAD_MIN_DISTANCE, RaceSimulator.LATERAL_LOOKAHEAD_MAX_DISTANCE)
	return get_slice_at_distance(kart.distance_along_track + offset)


func _build_racing_line(speed_weight: float = RaceSimulator.RACING_LINE_SPEED_WEIGHT, optimise_time: bool = RaceSimulator.RACING_LINE_OPTIMISE_TIME, corner_pins: bool = RaceSimulator.RACING_LINE_CORNER_PINS) -> void:
	var count: int = sim.slices.size()
	if count < 5:
		for slice in sim.slices:
			slice.racing_line_n = 0.0
		return
	var offsets: PackedFloat32Array = PackedFloat32Array()
	offsets.resize(count)
	for slice_index in range(count):
		offsets[slice_index] = sim.slices[slice_index].path_v[1]
	var weights: PackedFloat32Array = _racing_line_weights(speed_weight)
	if corner_pins:
		var pins: Array[PackedFloat32Array] = SimLineRules.new(sim).corner_pins()
		_relax_line(offsets, weights, pins[0], pins[1])
	else:
		_relax_line(offsets, weights, PackedFloat32Array(), PackedFloat32Array())
	if optimise_time:
		SimLineOptimiser.new(sim).optimise(offsets)
	for slice_index in range(count):
		var slice: TrackSlice = sim.slices[slice_index]
		slice.racing_line_n = _normalised_offset(slice, offsets[slice_index])


func _normalised_offset(slice: TrackSlice, offset: float) -> float:
	var centre: float = slice.path_v[1]
	var line_n: float = 0.0
	if offset > centre and slice.path_v[2] > centre:
		line_n = (offset - centre) / (slice.path_v[2] - centre)
	elif offset < centre and slice.path_v[0] < centre:
		line_n = -(offset - centre) / (slice.path_v[0] - centre)
	return clampf(line_n, -1.0, 1.0)


func _relax_line(offsets: PackedFloat32Array, weights: PackedFloat32Array, targets: PackedFloat32Array, pulls: PackedFloat32Array) -> void:
	var count: int = offsets.size()
	var anchored: bool = not pulls.is_empty()
	var centres := PackedVector2Array()
	var normals := PackedVector2Array()
	var points := PackedVector2Array()
	var lowest := PackedFloat64Array()
	var highest := PackedFloat64Array()
	for slice_index in range(count):
		var slice: TrackSlice = sim.slices[slice_index]
		centres.append(slice.center_pos)
		normals.append(slice.normal)
		points.append(slice.center_pos + slice.normal * offsets[slice_index])
		lowest.append(minf(slice.path_v[0], slice.path_v[2]))
		highest.append(maxf(slice.path_v[0], slice.path_v[2]))
	for stride in RaceSimulator.RACING_LINE_STRIDES:
		if stride * 4 >= count:
			continue
		for _sweep in range(RaceSimulator.RACING_LINE_SWEEPS_PER_STRIDE):
			for slice_index in range(count):
				var before: int = posmod(slice_index - stride, count)
				var after: int = (slice_index + stride) % count
				var centre: Vector2 = centres[slice_index]
				var p_m1: Vector2 = points[before]
				var p_p1: Vector2 = points[after]
				var a0: Vector2 = points[posmod(slice_index - 2 * stride, count)] - 2.0 * p_m1 + centre
				var b0: Vector2 = p_m1 - 2.0 * centre + p_p1
				var c0: Vector2 = centre - 2.0 * p_p1 + points[(slice_index + 2 * stride) % count]
				var weight_a: float = weights[before]
				var weight_b: float = weights[slice_index]
				var weight_c: float = weights[after]
				var normal: Vector2 = normals[slice_index]
				var numerator: float = normal.dot(weight_a * a0 - 2.0 * weight_b * b0 + weight_c * c0)
				var denominator: float = weight_a + 4.0 * weight_b + weight_c
				var best_offset: float = -numerator / denominator
				if anchored and pulls[slice_index] > 0.0:
					best_offset = (-numerator + pulls[slice_index] * targets[slice_index]) / (denominator + pulls[slice_index])
				offsets[slice_index] = clampf(best_offset, lowest[slice_index], highest[slice_index])
				points[slice_index] = centre + normal * offsets[slice_index]


func _racing_line_weights(speed_weight: float) -> PackedFloat32Array:
	var count: int = sim.slices.size()
	var weights: PackedFloat32Array = PackedFloat32Array()
	weights.resize(count)
	var slowest: float = INF
	var fastest: float = -INF
	for slice in sim.slices:
		slowest = minf(slowest, slice.target_speed)
		fastest = maxf(fastest, slice.target_speed)
	var speed_range: float = fastest - slowest
	for slice_index in range(count):
		var relative_speed: float = 0.0
		if speed_range > 0.001:
			relative_speed = (sim.slices[slice_index].target_speed - slowest) / speed_range
		weights[slice_index] = 1.0 + speed_weight * relative_speed * relative_speed
	return weights



func cruise_line_v(kart: Kart, distance_along_track: float) -> float:
	var slices: Array[TrackSlice] = sim.slices
	var lap_length: float = sim.lap_length
	var spacing: float = sim.slice_spacing
	if kart == null or slices.is_empty() or lap_length <= 0.0 or spacing <= 0.0:
		return 0.0
	var count: int = slices.size()
	var apex_position: float = fposmod(distance_along_track + kart.line_apex_shift(), lap_length) / spacing
	var apex_index: int = int(apex_position) % count
	var shared_n: float = lerpf(slices[apex_index].racing_line_n, slices[(apex_index + 1) % count].racing_line_n, apex_position - floorf(apex_position))
	var straight_weight: float = 1.0 - absf(shared_n)
	var kart_n: float = clampf(kart.line_commitment() * shared_n + kart.line_straight_bias() * straight_weight, -1.0, 1.0)
	var position: float = fposmod(distance_along_track, lap_length) / spacing
	var index_a: int = int(position) % count
	var path_a: Array[float] = slices[index_a].path_v
	var path_b: Array[float] = slices[(index_a + 1) % count].path_v
	var side: int = 2 if kart_n >= 0.0 else 0
	var amount: float = absf(kart_n)
	return lerpf(lerpf(path_a[1], path_a[side], amount), lerpf(path_b[1], path_b[side], amount), position - floorf(position))


func _world_pos_at(distance_along_track: float, lateral_offset: float) -> Vector2:
	var position: float = fposmod(distance_along_track, sim.lap_length) / sim.slice_spacing
	var index_a: int = int(position) % sim.slices.size()
	var index_b: int = (index_a + 1) % sim.slices.size()
	var blend: float = position - floorf(position)
	return sim.slices[index_a].get_world_pos(lateral_offset).lerp(sim.slices[index_b].get_world_pos(lateral_offset), blend)
