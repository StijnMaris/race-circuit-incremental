class_name TrackDebugDrawer extends Node2D

var simulator: RaceSimulator
# How far ahead of each kart its own racing line is drawn (px).
const KART_LINE_PREVIEW_LENGTH: float = 220.0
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

	# Cruise paths 0 and 2, fixed colours, drawn as wrapped per-slice
	# segments: path 0 (-normal side) in cyan, path 2 (+normal side) in
	# orange. Path 1 is the dashed magenta loop below.
	var path0_color := Color(0.3, 0.8, 1.0, 0.9)
	var path2_color := Color(1.0, 0.6, 0.2, 0.9)
	for slice_index in range(slices.size()):
		var from_slice: TrackSlice = slices[slice_index]
		var to_slice: TrackSlice = slices[(slice_index + 1) % slices.size()]
		if from_slice == null or to_slice == null:
			continue
		draw_line(from_slice.get_world_pos(from_slice.get_path_v(0)), to_slice.get_world_pos(to_slice.get_path_v(0)), path0_color, 2.0)
		draw_line(from_slice.get_world_pos(from_slice.get_path_v(2)), to_slice.get_world_pos(to_slice.get_path_v(2)), path2_color, 2.0)

	# Shared racing line (TrackSlice.racing_line_n at full commitment),
	# green: what a fully committed driver with no variation would drive.
	var racing_line_color := Color(0.3, 1.0, 0.4, 0.9)
	var racing_line_points := PackedVector2Array()
	for slice in slices:
		if slice != null:
			racing_line_points.append(slice.get_world_pos(slice.get_line_v(slice.racing_line_n)))
	if racing_line_points.size() >= 2:
		racing_line_points.append(racing_line_points[0])
		draw_polyline(racing_line_points, racing_line_color, 2.0)

	# Dashed magenta = middle cruise path (path 1), drawn between the
	# cyan path 0 and orange path 2 above so the sideways shift between
	# paths is visible. Reads get_path_v(1), not 0: path 1 is the
	# centre clamped into the usable corridor, so it is not 0 where
	# the corridor is asymmetric (Mugello car inset).
	var center_color := Color(1.0, 0.2, 1.0, 0.85)
	for slice_index in range(slices.size()):
		var from_slice: TrackSlice = slices[slice_index]
		var to_slice: TrackSlice = slices[(slice_index + 1) % slices.size()]
		if from_slice == null or to_slice == null:
			continue
		var from_pos: Vector2 = from_slice.get_world_pos(from_slice.get_path_v(1))
		var to_pos: Vector2 = to_slice.get_world_pos(to_slice.get_path_v(1))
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

	# Aim point (white ring): the lookahead slice's cruise-target point
	# the guide is chasing this tick (CRUISE/REJOIN only - other states
	# aim at pass lanes/pit lane instead), i.e. the point on the kart's
	# chosen cruise path ahead of it. The cyan seek point above sits at
	# the guide's current, still-moving offset, so in transitions it
	# legitimately sits between cruise paths; the ring shows where it
	# is heading.
	var aim_color := Color(1.0, 1.0, 1.0, 0.9)
	for kart in simulator.karts:
		if kart == null:
			continue
		if kart.state != GameEnums.GuideState.CRUISE and kart.state != GameEnums.GuideState.REJOIN_LINE:
			continue
		var aim_slice: TrackSlice = simulator._lookahead_slice(kart)
		if aim_slice == null:
			continue
		var aim_pos: Vector2 = aim_slice.get_world_pos(simulator._cruise_target_v(kart, aim_slice))
		draw_arc(aim_pos, 5.0, 0.0, TAU, 20, aim_color, 1.5)
		draw_circle(aim_pos, 1.5, aim_color)

	# Collision boxes: each kart's rotated collision rectangle, taken from
	# RaceSimulator.get_kart_box_corners (the same box _resolve_bumps
	# tests), plus a heading tick from the centre to the nose. The box
	# turns bright yellow while kart.bump_grip_timer > 0 (a fresh hit).
	var collision_color := Color(1.0, 0.25, 0.25, 0.8)
	var collision_hit_color := Color(1.0, 0.95, 0.3, 1.0)
	for kart in simulator.karts:
		if kart == null or not is_instance_valid(kart):
			continue
		var box_corners: PackedVector2Array = simulator.get_kart_box_corners(kart)
		if box_corners.size() < 4:
			continue
		var box_color: Color = collision_hit_color if kart.bump_grip_timer > 0.0 else collision_color
		box_corners.append(box_corners[0])
		draw_polyline(box_corners, box_color, 1.5)
		draw_line(kart.position, (box_corners[0] + box_corners[1]) * 0.5, box_color, 1.0)

	# Each kart's own racing line (RaceSimulator.cruise_line_v) for the
	# next KART_LINE_PREVIEW_LENGTH px from its body, in the class tint,
	# so per-driver line variety is visible. The small square is where
	# the body is steering this tick (kart.steer_target_pos).
	for kart in simulator.karts:
		if kart == null:
			continue
		var line_color: Color = kart.vehicle_class.tint_color if kart.vehicle_class != null else Color.WHITE
		line_color.a = 0.9
		var line_points := PackedVector2Array()
		var preview_distance: float = 0.0
		while preview_distance <= KART_LINE_PREVIEW_LENGTH:
			var sample_distance: float = kart.body_distance_along_track + preview_distance
			line_points.append(simulator._world_pos_at(sample_distance, simulator.cruise_line_v(kart, sample_distance)))
			preview_distance += 10.0
		if line_points.size() >= 2:
			draw_polyline(line_points, line_color, 1.5)
		var aim_pos: Vector2 = kart.steer_target_pos
		draw_rect(Rect2(aim_pos - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Color(0.0, 0.0, 0.0, 0.85))
		draw_rect(Rect2(aim_pos - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), line_color)

	# Pit lanes (debug): pit-lane centre line, merge start/end markers,
	# generic and per-kart merge ramps, pit-entry slide approximation and
	# PIT IN / PIT STOP labels. The path samplers below index
	# simulator.slices directly, so skip the rest of the overlay on a
	# degenerate circuit.
	if simulator.lap_length <= 0.0 or simulator.slice_spacing <= 0.0 or simulator.slices.has(null):
		return
	var pit_color := Color(1.0, 0.85, 0.1, 0.95)

	# Whole lane path (solid yellow), sampled every 10 px from the entry
	# ramp start through the entry ramp, the lane and the exit ramp to
	# the pit exit (lane end): racing line -> pit lane offset over the
	# entry ramp, pit lane offset along the lane, then pit lane offset ->
	# racing line over the exit ramp.
	var lane_length: float = simulator.pit_lane_length()
	var lane_start_d: float = simulator.pit_lane_start()
	var lap_length: float = simulator.lap_length
	var entry_slice: TrackSlice = simulator.get_slice_at_distance(lane_start_d)
	var entry_line_v: float = entry_slice.get_line_v(entry_slice.racing_line_n) if entry_slice != null else 0.0
	var entry_ramp_start_d: float = simulator.pit_entry_ramp_start(absf(simulator.pit_lane_offset - entry_line_v))
	var merge_end_d: float = fposmod(lane_start_d + lane_length, lap_length)
	var merge_slice: TrackSlice = simulator.get_slice_at_distance(merge_end_d)
	var merge_line_v: float = merge_slice.get_line_v(merge_slice.racing_line_n) if merge_slice != null else 0.0
	var ramp_start_d: float = simulator.pit_merge_ramp_start(absf(simulator.pit_lane_offset - merge_line_v))
	var box_d: float = simulator.pit_box_distance_along_track()

	var lane_span: float = fposmod(merge_end_d - entry_ramp_start_d, lap_length)
	if lane_span < 1.0:
		lane_span += lap_length
	var entry_ramp_span: float = fposmod(lane_start_d - entry_ramp_start_d, lap_length)
	var exit_ramp_offset: float = fposmod(ramp_start_d - entry_ramp_start_d, lap_length)
	var lane_points := PackedVector2Array()
	var lane_step: float = 0.0
	while lane_step <= lane_span:
		var lane_distance: float = entry_ramp_start_d + lane_step
		var lane_slice: TrackSlice = simulator.get_slice_at_distance(lane_distance)
		if lane_slice == null:
			break
		var lane_line_v: float = lane_slice.get_line_v(lane_slice.racing_line_n)
		var lane_lateral: float = simulator.pit_lane_lateral(simulator.lane_d(lane_distance))
		if lane_step < entry_ramp_span:
			var entry_t: float = clampf(lane_step / maxf(entry_ramp_span, 1.0), 0.0, 1.0)
			lane_lateral = lerpf(lane_line_v, simulator.pit_lane_offset, entry_t)
		elif lane_step > exit_ramp_offset:
			var exit_t: float = clampf((lane_step - exit_ramp_offset) / maxf(lane_span - exit_ramp_offset, 1.0), 0.0, 1.0)
			lane_lateral = lerpf(simulator.pit_lane_offset, lane_line_v, exit_t)
		lane_points.append(simulator._world_pos_at(lane_distance, lane_lateral))
		lane_step += 10.0
	if lane_points.size() >= 2:
		draw_polyline(lane_points, pit_color, 2.0)

	# Per-kart pit paths (class tint, thin): every kart in PIT_ENTRY or
	# PIT_EXIT shows the path it actually follows for the next 400 px
	# from its body, sampled every 10 px from the simulator's entry/exit
	# lateral helpers.
	for kart in simulator.karts:
		if kart == null or not is_instance_valid(kart):
			continue
		var is_pit_entry: bool = kart.state == GameEnums.GuideState.PIT_ENTRY
		var is_pit_exit: bool = kart.state == GameEnums.GuideState.PIT_EXIT
		if not is_pit_entry and not is_pit_exit:
			continue
		var path_color: Color = kart.vehicle_class.tint_color if kart.vehicle_class != null else Color.WHITE
		path_color.a = 0.9
		var path_points := PackedVector2Array()
		var path_offset: float = 0.0
		while path_offset <= 400.0:
			var path_distance: float = kart.body_distance_along_track + path_offset
			if simulator.get_slice_at_distance(path_distance) != null:
				var path_lateral: float = simulator._pit_entry_lateral_at(kart, path_distance) if is_pit_entry else simulator._pit_exit_lateral_at(kart, path_distance)
				path_points.append(simulator._world_pos_at(path_distance, path_lateral))
			path_offset += 10.0
		if path_points.size() >= 2:
			draw_polyline(path_points, path_color, 1.5)

	# Pit markers (yellow): a tick from lateral -12 across to beyond the
	# pit lane at the entry ramp start, the pit box / spawn point and the
	# exit ramp start/end, each with a small label.
	var marker_font: Font = ThemeDB.fallback_font
	var pit_markers: Array = [
		[entry_ramp_start_d, "PIT ENTRY"],
		[box_d, "PIT BOX / SPAWN"],
		[ramp_start_d, "MERGE START"],
		[merge_end_d, "MERGE END"],
	]
	for marker in pit_markers:
		var marker_slice: TrackSlice = simulator.get_slice_at_distance(float(marker[0]))
		if marker_slice == null:
			continue
		var marker_outer: Vector2 = marker_slice.get_world_pos(simulator.pit_lane_offset + 12.0)
		draw_line(marker_slice.get_world_pos(-12.0), marker_outer, pit_color, 2.0)
		draw_string(marker_font, marker_outer + Vector2(4.0, 4.0), String(marker[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pit_color)

	# PIT IN / PIT STOP labels (yellow): karts sliding onto the pit lane
	# and karts stopped for service.
	for kart in simulator.karts:
		if kart == null or not is_instance_valid(kart):
			continue
		var pit_label: String = ""
		match kart.state:
			GameEnums.GuideState.PIT_ENTRY:
				pit_label = "PIT IN"
			GameEnums.GuideState.PIT_STOP:
				pit_label = "PIT STOP"
			_:
				continue
		draw_string(marker_font, kart.position + Vector2(-20.0, -16.0), pit_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pit_color)

	# Pass/defence lane + leader gap (Session 1.2): karts in FOLLOW /
	# PASS_SETUP / PASS_COMMIT show the lateral target they are steering
	# for (kart.target_v - for FOLLOW that is the tuck-in line plus any
	# leader defence offset; for PASS_* it is the locked pass lane) as a
	# short along-track segment, plus the gap to kart.pass_target in
	# pixels. A negative gap means the kart is already past its target
	# (normal late in PASS_COMMIT, before OvertakeCompleted fires).
	var follow_color := Color(1.0, 0.9, 0.2, 0.95)
	var setup_color := Color(0.4, 1.0, 0.4, 0.95)
	var commit_color := Color(0.7, 0.8, 1.0, 0.95)
	var gap_font: Font = ThemeDB.fallback_font
	for kart in simulator.karts:
		if kart == null:
			continue
		var pass_color: Color = follow_color
		var state_label: String = "FOLLOW"
		match kart.state:
			GameEnums.GuideState.FOLLOW:
				pass_color = follow_color
				state_label = "FOLLOW"
			GameEnums.GuideState.PASS_SETUP:
				pass_color = setup_color
				state_label = "SETUP"
			GameEnums.GuideState.PASS_COMMIT:
				pass_color = commit_color
				state_label = "COMMIT"
			_:
				continue
		var pass_slice: TrackSlice = simulator.get_slice_at_distance(kart.distance_along_track)
		if pass_slice != null:
			var lane_point: Vector2 = pass_slice.get_world_pos(kart.target_v)
			draw_line(lane_point - pass_slice.forward * 7.0, lane_point + pass_slice.forward * 7.0, pass_color, 2.5)
			draw_circle(lane_point, 2.0, pass_color)
		var leader: Kart = kart.pass_target
		if leader == null or not is_instance_valid(leader):
			continue
		var gap: float = simulator._distance_gap_ahead(kart, leader)
		if gap > simulator.lap_length * 0.5:
			# Wrapped past half the lap: the kart is ahead of its pass
			# target, so show the signed gap (negative = ahead by).
			gap = -simulator._distance_gap_ahead(leader, kart)
		draw_string(gap_font, kart.position + Vector2(-26.0, -16.0), "%s gap %dpx" % [state_label, int(round(gap))], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pass_color)
