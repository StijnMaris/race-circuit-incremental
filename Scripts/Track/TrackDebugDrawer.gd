class_name TrackDebugDrawer extends Node2D

var simulator: RaceSimulator
const KART_LINE_PREVIEW_LENGTH: float = 220.0
const PIT_SLOT_LENGTH: float = 30.0
const PIT_SLOT_WIDTH: float = 18.0
const PIT_FREE_COLOR: Color = Color(0.8, 0.8, 0.8, 0.9)
const PIT_WAITING_COLOR: Color = Color(1.0, 0.6, 0.2, 1.0)
const PIT_ACTIVE_COLOR: Color = Color(0.4, 1.0, 0.4, 1.0)
const SPEED_LABEL_OFFSET: Vector2 = Vector2(20.0, 4.0)
const SPEED_LABEL_FONT_SIZE: int = 14
const SLIPSTREAM_LABEL_MIN: float = 0.01
const TOW_GAIN_MIN: float = 0.1
const TOW_GAIN_COLOR: Color = Color(0.4, 1.0, 0.4, 1.0)
const TOW_BLOCKED_COLOR: Color = Color(1.0, 0.6, 0.2, 1.0)
var visual_half_width: float = 0.0


func set_simulator(simulator: RaceSimulator) -> void:
	self.simulator = simulator


func _pit_status_label(kart: Kart) -> String:
	var place: int = simulator._pit_order.find(kart) + 1
	var place_text: String = " #%d" % place if place > 0 else ""
	if kart.state == GameEnums.GuideState.PIT_ENTRY:
		return "PIT IN" + place_text
	var parts: PackedStringArray = []
	if simulator.is_pit_service_active(kart, RaceSimulator.PIT_SERVICE_FUEL):
		parts.append("FUEL %.1fs" % simulator.get_pit_service_remaining(kart, RaceSimulator.PIT_SERVICE_FUEL))
	if simulator.is_pit_service_active(kart, RaceSimulator.PIT_SERVICE_TYRES):
		parts.append("TYRES %.1fs" % simulator.get_pit_service_remaining(kart, RaceSimulator.PIT_SERVICE_TYRES))
	if not parts.is_empty():
		return "ACTIVE " + " + ".join(parts)
	var waiting: PackedStringArray = []
	var remaining: int = kart.pit_services_needed & ~kart.pit_services_done
	if (remaining & RaceSimulator.PIT_SERVICE_FUEL) != 0:
		waiting.append("fuel")
	if (remaining & RaceSimulator.PIT_SERVICE_TYRES) != 0:
		waiting.append("tyres")
	return "QUEUED%s %s" % [place_text, "+".join(waiting)]


func _kart_in_pit_slot(slot: int) -> Kart:
	for kart in simulator._pit_slot_of.keys():
		if is_instance_valid(kart) and int(simulator._pit_slot_of[kart]) == slot:
			return kart
	return null


func _draw_pit_slots() -> void:
	var font: Font = ThemeDB.fallback_font
	var half_length: float = PIT_SLOT_LENGTH * 0.5
	var half_width: float = PIT_SLOT_WIDTH * 0.5
	for slot in range(simulator._pit.pit_capacity()):
		var lane: float = simulator.pit_box_distance - float(slot) * RaceSimulator.PIT_QUEUE_SPACING
		var distance: float = simulator.pit_lane_start() + lane
		var lateral: float = simulator.pit_lane_lateral(lane, lane)
		var occupant: Kart = _kart_in_pit_slot(slot)
		var color: Color = PIT_FREE_COLOR
		if occupant != null:
			color = PIT_ACTIVE_COLOR if simulator._pit._is_serviced(occupant) else PIT_WAITING_COLOR
		var corners := PackedVector2Array([
			simulator._world_pos_at(distance - half_length, lateral - half_width),
			simulator._world_pos_at(distance + half_length, lateral - half_width),
			simulator._world_pos_at(distance + half_length, lateral + half_width),
			simulator._world_pos_at(distance - half_length, lateral + half_width),
		])
		corners.append(corners[0])
		draw_polyline(corners, color, 2.0)
		draw_string(font, corners[3] + Vector2(2.0, 10.0), "P%d" % (slot + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)


func _draw_pit_bay_list(origin: Vector2) -> void:
	var font: Font = ThemeDB.fallback_font
	var type_counts: Dictionary = {}
	for index in range(simulator._pit_servers.size()):
		var server: Dictionary = simulator._pit_servers[index]
		var type_name: String = "MULTI"
		if not bool(server["multi"]):
			type_name = "FUEL" if simulator._pit._bay_accepts(index, RaceSimulator.PIT_SERVICE_FUEL) else "TYRES"
		type_counts[type_name] = int(type_counts.get(type_name, 0)) + 1
		var status: String = "free"
		var color: Color = PIT_FREE_COLOR
		var kart: Kart = server["kart"]
		if kart != null and is_instance_valid(kart):
			status = "P%d" % (simulator._pit._pit_slot(kart) + 1)
			var remaining: Dictionary = server["remaining"]
			for service_bit in remaining.keys():
				var service_name: String = "fuel" if int(service_bit) == RaceSimulator.PIT_SERVICE_FUEL else "tyres"
				status += " %s %.1fs" % [service_name, float(remaining[service_bit])]
			color = PIT_ACTIVE_COLOR
		draw_string(font, origin + Vector2(0.0, float(index) * 12.0), "%s %d: %s" % [type_name, int(type_counts[type_name]), status], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)


func _draw_speed_labels() -> void:
	for kart in simulator.karts:
		if kart == null or not is_instance_valid(kart):
			continue
		var origin: Vector2 = kart.position + SPEED_LABEL_OFFSET
		_draw_outlined_text(origin, "%.0f / %.0f" % [kart.velocity.length(), simulator._guide.current_top_speed(kart)], Color.WHITE)
		if kart.slipstream < SLIPSTREAM_LABEL_MIN:
			continue
		var gain: float = simulator._guide.slipstream_speed_gain(kart)
		var tow_color: Color = TOW_GAIN_COLOR if gain >= TOW_GAIN_MIN or simulator._guide.is_accelerating(kart) else TOW_BLOCKED_COLOR
		_draw_outlined_text(origin + Vector2(0.0, SPEED_LABEL_FONT_SIZE), "TOW %.0f%% %+.1f" % [kart.slipstream * 100.0, gain], tow_color)


func _draw_outlined_text(origin: Vector2, text: String, color: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, SPEED_LABEL_FONT_SIZE, 4, Color.BLACK)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, SPEED_LABEL_FONT_SIZE, color)


func _draw_lane_plans() -> void:
	var ok_color := Color(0.2, 1.0, 0.5, 0.95)
	var brake_color := Color(1.0, 0.2, 0.2, 0.95)
	var obstacle_color := Color(1.0, 0.5, 0.1, 0.85)
	var font: Font = ThemeDB.fallback_font
	for kart in simulator._lane_plan.plans.keys():
		if kart == null or not is_instance_valid(kart):
			continue
		var plan: Dictionary = simulator._lane_plan.plans[kart]
		var feasible: bool = bool(plan["feasible"])
		var plan_color: Color = ok_color if feasible else brake_color
		for obstacle in plan["obstacles"]:
			var other: Kart = obstacle["kart"]
			var obstacle_v: float = float(obstacle["v"])
			var clearance: float = float(obstacle["clearance"])
			var obstacle_d: float = other.body_distance_along_track
			var body_half: float = simulator._kart_half_extents(other).y
			var zone_color: Color = obstacle_color
			zone_color.a = 0.3
			draw_line(simulator._world_pos_at(obstacle_d, obstacle_v - clearance), simulator._world_pos_at(obstacle_d, obstacle_v + clearance), zone_color, 1.5)
			var band_from: Vector2 = simulator._world_pos_at(obstacle_d, obstacle_v - body_half)
			var band_to: Vector2 = simulator._world_pos_at(obstacle_d, obstacle_v + body_half)
			draw_line(band_from, band_to, obstacle_color, 3.0)
			draw_circle(simulator._world_pos_at(obstacle_d, obstacle_v), 2.5, obstacle_color)
			draw_string(font, band_to + Vector2(4.0, 0.0), "%.2fs" % float(obstacle["enter"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, obstacle_color)
		var path: Array = plan["path"]
		if path.size() >= 2:
			var points := PackedVector2Array()
			for node in path:
				points.append(simulator._world_pos_at(float(node["d"]), float(node["v"])))
			draw_polyline(points, plan_color, 2.5)
			for point_index in range(1, points.size()):
				draw_circle(points[point_index], 3.0, plan_color)
		var label: String = "PLAN lane %.0f (%d ahead)" % [float(plan["lane_v"]), (plan["obstacles"] as Array).size()]
		if not feasible:
			var fail: Dictionary = plan.get("fail", {})
			label = "NO PATH brake cap %d" % int(roundf(float(plan["brake_cap"])))
			if not fail.is_empty():
				label += " [%s grp%d obs%d free%d need%.0f have%.0f]" % [fail["reason"], int(fail["group"]), int(fail["obstacles"]), int(fail["free_lanes"]), float(fail["need"]), float(fail["have"])]
		draw_string(font, kart.position + Vector2(-26.0, 22.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, plan_color)


func _ready() -> void:
	z_index = 100
	z_as_relative = false


func _process(_delta: float) -> void:
	if simulator != null:
		simulator._lane_plan.collect_failure_details = visible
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

	var path0_color := Color(0.3, 0.8, 1.0, 0.9)
	var path2_color := Color(1.0, 0.6, 0.2, 0.9)
	for slice_index in range(slices.size()):
		var from_slice: TrackSlice = slices[slice_index]
		var to_slice: TrackSlice = slices[(slice_index + 1) % slices.size()]
		if from_slice == null or to_slice == null:
			continue
		draw_line(from_slice.get_world_pos(from_slice.get_path_v(0)), to_slice.get_world_pos(to_slice.get_path_v(0)), path0_color, 2.0)
		draw_line(from_slice.get_world_pos(from_slice.get_path_v(2)), to_slice.get_world_pos(to_slice.get_path_v(2)), path2_color, 2.0)

	var racing_line_color := Color(0.3, 1.0, 0.4, 0.9)
	var racing_line_points := PackedVector2Array()
	for slice in slices:
		if slice != null:
			racing_line_points.append(slice.get_world_pos(slice.get_line_v(slice.racing_line_n)))
	if racing_line_points.size() >= 2:
		racing_line_points.append(racing_line_points[0])
		draw_polyline(racing_line_points, racing_line_color, 2.0)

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

	var collision_color := Color(1.0, 0.25, 0.25, 0.8)
	var collision_hit_color := Color(1.0, 0.95, 0.3, 1.0)
	for kart in simulator.karts:
		if kart == null or not is_instance_valid(kart):
			continue
		var box_corners: PackedVector2Array = simulator.get_kart_box_corners(kart)
		if box_corners.size() < 4:
			continue
		var box_color: Color = collision_hit_color if kart.bump_grip_timer > 0.0 else collision_color
		draw_polyline(simulator.get_kart_outline_points(kart), box_color, 1.5)
		draw_line(kart.position, (box_corners[0] + box_corners[1]) * 0.5, box_color, 1.0)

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

	if simulator.lap_length > 0.0 and not simulator.slices.has(null):
		_draw_lane_plans()

	if simulator.lap_length <= 0.0 or simulator.slice_spacing <= 0.0 or simulator.slices.has(null):
		return
	var pit_color := Color(1.0, 0.85, 0.1, 0.95)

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
		var lane_lateral: float = simulator.pit_lane_lateral(simulator.lane_d(lane_distance), simulator.pit_box_distance)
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

	_draw_pit_slots()
	var bay_list_height: float = float(simulator._pit_servers.size()) * 12.0
	_draw_pit_bay_list(simulator._world_pos_at(box_d, simulator.pit_box_offset) + Vector2(-20.0, -40.0 - bay_list_height))

	for kart in simulator.karts:
		if kart == null or not is_instance_valid(kart):
			continue
		if kart.state != GameEnums.GuideState.PIT_ENTRY and kart.state != GameEnums.GuideState.PIT_STOP:
			continue
		var label_color: Color = pit_color
		var pit_label: String = _pit_status_label(kart)
		if pit_label.begins_with("ACTIVE"):
			label_color = Color(0.4, 1.0, 0.4, 1.0)
		elif pit_label.begins_with("QUEUED"):
			label_color = Color(1.0, 0.6, 0.2, 1.0)
		draw_string(marker_font, kart.position + Vector2(-20.0, -16.0), pit_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, label_color)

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
			gap = -simulator._distance_gap_ahead(leader, kart)
		draw_string(gap_font, kart.position + Vector2(-26.0, -16.0), "%s gap %dpx" % [state_label, int(round(gap))], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pass_color)

	_draw_speed_labels()
