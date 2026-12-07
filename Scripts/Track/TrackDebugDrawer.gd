class_name TrackDebugDrawer extends Node2D

var simulator: RaceSimulator
# >0 draws the white edge lines at this half-width instead of the
# slice widths. Set by Track.gd for authored tracks so the lines
# follow the painted road in the artwork (the simulator road is
# deliberately wider than the paint). 0 = use slice widths
# (procedural renderer draws at slice widths, so they agree).
var visual_half_width: float = 0.0


func set_simulator(simulator: RaceSimulator) -> void:
	self.simulator = simulator


func _ready() -> void:
	z_index = 100
	z_as_relative = false


func _process(_delta: float) -> void:
	if visible and simulator != null:
		queue_redraw()


func _draw() -> void:
	if simulator == null or simulator.slices.is_empty():
		return
	var slices: Array[TrackSlice] = simulator.slices

	var edge_color := Color(1.0, 1.0, 1.0, 0.8)
	var left_points := PackedVector2Array()
	var right_points := PackedVector2Array()
	for slice in slices:
		if slice == null:
			continue
		if visual_half_width > 0.0:
			left_points.append(slice.center_pos - slice.normal * visual_half_width)
			right_points.append(slice.center_pos + slice.normal * visual_half_width)
		else:
			left_points.append(slice.edge_left_pos)
			right_points.append(slice.edge_right_pos)
	if not left_points.is_empty():
		left_points.append(left_points[0])
		draw_polyline(left_points, edge_color, 2.0)
	if not right_points.is_empty():
		right_points.append(right_points[0])
		draw_polyline(right_points, edge_color, 2.0)

	var min_speed: float = slices[0].target_speed
	var max_speed: float = slices[0].target_speed
	for slice in slices:
		if slice != null:
			min_speed = minf(min_speed, slice.target_speed)
			max_speed = maxf(max_speed, slice.target_speed)
	var speed_range: float = max_speed - min_speed

	var low_color := Color(1.0, 0.25, 0.2, 0.9)
	var mid_color := Color(1.0, 0.85, 0.2, 0.9)
	var high_color := Color(0.3, 1.0, 0.4, 0.9)
	for slice_index in range(slices.size()):
		var from_slice: TrackSlice = slices[slice_index]
		var to_slice: TrackSlice = slices[(slice_index + 1) % slices.size()]
		if from_slice == null or to_slice == null:
			continue
		var normalized_speed: float = 0.0
		if speed_range > 0.0:
			normalized_speed = (from_slice.target_speed - min_speed) / speed_range
		var line_color: Color
		if normalized_speed < 0.5:
			line_color = low_color.lerp(mid_color, normalized_speed * 2.0)
		else:
			line_color = mid_color.lerp(high_color, (normalized_speed - 0.5) * 2.0)
		line_color.a = 0.9
		draw_line(from_slice.get_world_pos(from_slice.racing_line_v), to_slice.get_world_pos(to_slice.racing_line_v), line_color, 3.0)

	# Centre line (offset 0), dashed magenta drawn over the racing line so
	# the sideways shift is visible: the dashes sit on the racing line on
	# straights (offset ~0) and separate from it in corners.
	var center_color := Color(1.0, 0.2, 1.0, 0.85)
	for slice_index in range(slices.size()):
		var from_slice: TrackSlice = slices[slice_index]
		var to_slice: TrackSlice = slices[(slice_index + 1) % slices.size()]
		if from_slice == null or to_slice == null:
			continue
		var from_pos: Vector2 = from_slice.get_world_pos(0.0)
		var to_pos: Vector2 = to_slice.get_world_pos(0.0)
		var segment_length: float = from_pos.distance_to(to_pos)
		if segment_length <= 0.0:
			continue
		var dash_dir: Vector2 = (to_pos - from_pos) / segment_length
		var draw_from: float = 0.0
		while draw_from < segment_length:
			var draw_to: float = minf(draw_from + 6.0, segment_length)
			draw_line(from_pos + dash_dir * draw_from, from_pos + dash_dir * draw_to, center_color, 2.0)
			draw_from += 12.0

	# Authored Mugello line (grey, thin): hand-authored baseline next to
	# the coloured optimised line so the comparison is visible. Generated
	# circuits (all-zero authored values) draw nothing extra.
	var authored_color := Color(0.6, 0.6, 0.6, 0.9)
	var authored_points := PackedVector2Array()
	var has_authored_line := false
	for slice in slices:
		if slice == null:
			continue
		if slice.authored_racing_line_v != 0.0:
			has_authored_line = true
		authored_points.append(slice.get_world_pos(slice.authored_racing_line_v))
	if has_authored_line and not authored_points.is_empty():
		authored_points.append(authored_points[0])
		draw_polyline(authored_points, authored_color, 1.5)

	var leash_color := Color(0.3, 0.8, 1.0, 0.9)
	for kart in simulator.karts:
		if kart == null:
			continue
		draw_line(kart.position, kart.guide_world_pos, leash_color, 1.5)
		draw_circle(kart.guide_world_pos, 3.0, leash_color)

	# Aim point (white ring): the lookahead slice's racing-line point
	# the guide is chasing this tick (CRUISE/REJOIN only - other states
	# aim at pass lanes/pit lane instead). The cyan seek point above
	# sits at the guide's current, still-moving offset, so in
	# transitions it legitimately sits between the centre and racing
	# lines; the ring shows where it is heading.
	var aim_color := Color(1.0, 1.0, 1.0, 0.9)
	for kart in simulator.karts:
		if kart == null:
			continue
		if kart.state != GameEnums.GuideState.CRUISE and kart.state != GameEnums.GuideState.REJOIN_LINE:
			continue
		var aim_slice: TrackSlice = simulator._lookahead_slice(kart)
		if aim_slice == null:
			continue
		var aim_pos: Vector2 = aim_slice.get_world_pos(aim_slice.racing_line_v)
		draw_arc(aim_pos, 5.0, 0.0, TAU, 20, aim_color, 1.5)
		draw_circle(aim_pos, 1.5, aim_color)
