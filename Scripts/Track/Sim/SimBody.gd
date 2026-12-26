class_name SimBody
extends RefCounted

var sim: RaceSimulator


func _init(owner: RaceSimulator) -> void:
	sim = owner


func _step_body(delta_time: float) -> void:
	var geometry: SimGeometry = sim._geometry
	var guide: SimGuide = sim._guide
	var has_mistakes: bool = not sim._mistake_types.is_empty()
	if sim.slices.is_empty() or sim.lap_length <= 0.0:
		return
	for kart in sim.karts:
		if kart == null:
			continue
		var guide_pos: Vector2 = sim.get_guide_world_pos(kart)
		var mistake_type_body: int = sim._mistakes._active_mistake_type(kart) if has_mistakes else GameEnums.MistakeType.NONE

		if mistake_type_body == int(GameEnums.MistakeType.SPINOUT):
			var spin_slice: TrackSlice = sim._geometry._nearest_local_slice(kart)
			var spin_dir: float = signf(spin_slice.curvature) if spin_slice != null and absf(spin_slice.curvature) > 0.0005 else 1.0
			kart.heading += RaceSimulator.SPIN_ROTATION_SPEED / sim.training.spin_time * spin_dir * delta_time
			kart.velocity = kart.velocity.move_toward(Vector2.ZERO, RaceSimulator.SPIN_DRAG * delta_time)
		else:
			var turn_factor: float = 1.0
			var mistake_grip_factor: float = 1.0
			if mistake_type_body != GameEnums.MistakeType.NONE:
				match mistake_type_body:
					GameEnums.MistakeType.LOCKED_BRAKES:
						turn_factor = 0.4
						mistake_grip_factor *= 0.4
					GameEnums.MistakeType.OVERSTEER_DRIFT:
						mistake_grip_factor *= 0.55
					GameEnums.MistakeType.RUNNING_WIDE:
						mistake_grip_factor *= 0.6
					_:
						pass

			var steer_target: Vector2 = _body_steer_target(kart, guide_pos)
			kart.steer_target_pos = steer_target
			var kart_position: Vector2 = kart.position
			for other in sim.get_nearby_karts(kart, RaceSimulator.CACHED_NEARBY_WINDOW):
				var neighbor_dist: float = kart_position.distance_to(other.position)
				if neighbor_dist >= RaceSimulator.AVOIDANCE_DISTANCE:
					continue
				var away: Vector2 = Vector2.from_angle(kart.heading + PI / 2.0) if neighbor_dist <= 0.01 else (kart_position - other.position) / neighbor_dist
				steer_target += away * (RaceSimulator.AVOIDANCE_DISTANCE - neighbor_dist) * RaceSimulator.AVOIDANCE_STRENGTH
			if steer_target.distance_squared_to(kart_position) > 1.0:
				var desired_angle: float = (steer_target - kart_position).angle()
				var diff: float = wrapf(desired_angle - kart.heading, -PI, PI)
				var max_turn: float = kart.turn_rate * kart.turn_rate_multiplier * turn_factor * delta_time
				kart.heading += clampf(diff, -max_turn, max_turn)

			var desired_speed: float = guide._desired_speed(kart)

			var forward_direction: Vector2 = Vector2.from_angle(kart.heading)
			var velocity: Vector2 = kart.velocity
			var along_speed: float = velocity.dot(forward_direction)
			var forward_speed: float = along_speed
			var rate: float = kart.step_acceleration * guide._slipstream_accel_factor(kart) * kart.boost_multiplier * kart.step_tyre_factor if desired_speed > forward_speed else kart.braking * kart.braking_multiplier
			forward_speed = move_toward(forward_speed, desired_speed, rate * delta_time)
			var lateral_velocity: Vector2 = velocity - forward_direction * along_speed
			var grip_factor: float = clampf(kart.grip * kart.grip_multiplier * delta_time, 0.0, 1.0)
			if kart.bump_grip_timer > 0.0:
				grip_factor *= RaceSimulator.BUMP_GRIP_FACTOR
			if kart.surface == GameEnums.SurfaceType.RUNOFF:
				grip_factor *= RaceSimulator.RUNOFF_GRIP_FACTOR
			grip_factor *= mistake_grip_factor
			grip_factor = clampf(grip_factor * RaceSimulator.GRIP_ALIGNMENT_MULTIPLIER, 0.0, 1.0)
			lateral_velocity = lateral_velocity.lerp(Vector2.ZERO, grip_factor)
			kart.velocity = forward_direction * forward_speed + lateral_velocity

		kart.position += kart.velocity * delta_time
		kart.rotation = kart.heading
		kart.slip_angle = wrapf(kart.velocity.angle() - kart.heading, -PI, PI) if kart.velocity.length() > 1.0 else 0.0

		var local_slice: TrackSlice = geometry._nearest_local_slice(kart)
		if local_slice != null:
			var track_position: Vector2 = geometry.track_position_near(kart.position, local_slice)
			kart.body_distance_along_track = track_position.x
			kart.body_lateral_offset = track_position.y
			if kart.unpaid_laps > 0 and track_position.x < sim.lap_length * 0.5:
				kart.unpaid_laps -= 1
				GameEvents.LapCompleted.emit(kart)
			var previous_surface: GameEnums.SurfaceType = kart.surface
			var new_surface: GameEnums.SurfaceType = GameEnums.SurfaceType.RUNOFF
			var on_pit_lane: bool = kart.state == GameEnums.GuideState.PIT_EXIT or kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP
			if on_pit_lane and kart.body_lateral_offset > local_slice.width_right - RaceSimulator.EDGE_MARGIN:
				new_surface = GameEnums.SurfaceType.ASPHALT
			elif kart.body_lateral_offset >= -local_slice.width_left + RaceSimulator.EDGE_MARGIN and kart.body_lateral_offset <= local_slice.width_right - RaceSimulator.EDGE_MARGIN:
				new_surface = GameEnums.SurfaceType.ASPHALT
			elif kart.body_lateral_offset >= -local_slice.width_left and kart.body_lateral_offset <= local_slice.width_right:
				new_surface = GameEnums.SurfaceType.KERB
			else:
				new_surface = GameEnums.SurfaceType.RUNOFF
			kart.surface = new_surface
			if new_surface == GameEnums.SurfaceType.RUNOFF and previous_surface != GameEnums.SurfaceType.RUNOFF:
				GameEvents.VehicleWentOffTrack.emit(kart)


func _resolve_bumps() -> void:
	for kart_a_index in range(sim.karts.size()):
		var kart_a: Kart = sim.karts[kart_a_index]
		if kart_a == null:
			continue
		var diagonal_a: float = kart_a.half_diagonal
		for other in sim.get_nearby_karts(kart_a, RaceSimulator.CACHED_NEARBY_WINDOW):
			var reach: float = diagonal_a + other.half_diagonal
			if kart_a.position.distance_squared_to(other.position) >= reach * reach:
				continue
			var kart_b_index: int = sim.karts.find(other)
			if kart_b_index <= kart_a_index:
				continue
			if other.elevation_layer != kart_a.elevation_layer:
				continue
			var kart_b: Kart = other
			if sim._pit.is_parked_pit_pair(kart_a, kart_b):
				continue
			var contact: Dictionary = sim._kart_box_overlap(kart_a, kart_b)
			if not bool(contact["overlap"]):
				continue
			var normal: Vector2 = contact["normal"]
			var overlap: float = float(contact["depth"])
			kart_a.position += normal * overlap * 0.5
			kart_b.position -= normal * overlap * 0.5
			if sim.mistakes_enabled and kart_a.bump_grip_timer <= 0.0 and kart_b.bump_grip_timer <= 0.0:
				kart_a.velocity += normal * RaceSimulator.BUMP_FORCE
				kart_b.velocity -= normal * RaceSimulator.BUMP_FORCE
				kart_a.bump_grip_timer = RaceSimulator.BUMP_GRIP_DURATION
				kart_b.bump_grip_timer = RaceSimulator.BUMP_GRIP_DURATION
				GameEvents.VehicleBumped.emit(kart_a, kart_b)
				var spinning_a: bool = sim._is_spinning(kart_a)
				var spinning_b: bool = sim._is_spinning(kart_b)
				if spinning_a != spinning_b:
					var wreck_kart: Kart = kart_a if spinning_a else kart_b
					var other_kart: Kart = kart_b if spinning_a else kart_a
					var chain_chance: float = clampf(RaceSimulator.CHAIN_SPIN_CHANCE * (1.2 - other_kart.consistency) * clampf(other_kart.velocity.length() / 200.0, 0.4, 1.6), 0.05, 0.45) * (1.0 - sim.training.chain_avoid)
					if randf() < chain_chance:
						var chain_incident_id: int = wreck_kart.spin_incident_id
						var chain_count: int = int(sim._spin_incident_counts.get(chain_incident_id, 1))
						if chain_count < RaceSimulator.MAX_SPIN_INCIDENT_SIZE:
							sim._spin_incident_counts[chain_incident_id] = chain_count + 1
							var other_slice: TrackSlice = sim.get_slice_at_distance(other_kart.distance_along_track)
							var other_zone: int = other_slice.corner_zone if other_slice != null else int(GameEnums.CornerZone.STRAIGHT)
							sim._trigger_mistake(other_kart, int(GameEnums.MistakeType.SPINOUT), other_zone, true, chain_incident_id)


func _leave_side_room(kart: Kart, lateral: float, pursuit_distance: float) -> float:
	var lowest: float = -INF
	var highest: float = INF
	var own_half_length: float = kart.half_extents.x
	var own_distance: float = kart.body_distance_along_track
	var lap_length: float = sim.lap_length
	var half_lap: float = lap_length * 0.5
	for other in sim.get_nearby_karts(kart, RaceSimulator.CACHED_NEARBY_WINDOW):
		var half_lengths: float = own_half_length + other.half_extents.x
		var centre_delta: float = fposmod(other.body_distance_along_track - own_distance + half_lap, lap_length) - half_lap
		if absf(centre_delta) > (half_lengths + RaceSimulator.SIDE_ROOM_REACH) * 2.0:
			continue
		if not sim._is_racing_state(other.state):
			continue
		var gap_ahead: float = sim._overtaking._body_gap_ahead(kart, other)
		var gap: float = maxf(gap_ahead, -gap_ahead - half_lengths * 2.0)
		if gap > RaceSimulator.SIDE_ROOM_REACH:
			continue
		var side_distance: float = other.body_lateral_offset - kart.body_lateral_offset
		var clearance: float = sim._overtaking._pass_clearance(kart, other)
		if gap > 0.0 and absf(side_distance) < clearance * 0.5:
			continue
		if side_distance > 0.0:
			highest = minf(highest, other.body_lateral_offset - clearance - RaceSimulator.SIDE_ROOM_MARGIN)
		else:
			lowest = maxf(lowest, other.body_lateral_offset + clearance + RaceSimulator.SIDE_ROOM_MARGIN)
	if is_inf(lowest) and is_inf(highest):
		return lateral
	var target: float = (lowest + highest) * 0.5 if lowest > highest else clampf(lateral, lowest, highest)
	if is_equal_approx(target, lateral):
		return lateral
	var slice: TrackSlice = sim.get_slice_at_distance(pursuit_distance)
	var bounds: Vector2 = sim._overtaking._pass_lane_bounds(slice, kart)
	return clampf(target, minf(bounds.x, lateral), maxf(bounds.y, lateral))


func _body_steer_target(kart: Kart, guide_pos: Vector2) -> Vector2:
	if sim.slices.is_empty() or sim.lap_length <= 0.0 or sim.slice_spacing <= 0.0:
		return guide_pos
	var body_speed: float = kart.velocity.length()
	var recovering: bool = kart.state == GameEnums.GuideState.SPIN_RECOVERY or kart.state == GameEnums.GuideState.MISTAKE
	if body_speed < RaceSimulator.PURSUIT_MIN_SPEED and recovering:
		return guide_pos
	var body_slice: TrackSlice = sim.get_slice_at_distance(kart.body_distance_along_track)
	if body_slice != null and absf(wrapf(kart.heading - body_slice.forward.angle(), -PI, PI)) > RaceSimulator.PURSUIT_WRONG_WAY_ANGLE:
		return guide_pos
	var pursuit_distance: float = kart.body_distance_along_track + clampf(body_speed * RaceSimulator.PURSUIT_TIME_FACTOR, RaceSimulator.PURSUIT_MIN_DISTANCE, RaceSimulator.PURSUIT_MAX_DISTANCE)
	var lateral: float = kart.lateral_offset
	if kart.state == GameEnums.GuideState.PIT_EXIT:
		lateral = sim._pit_exit_lateral_at(kart, pursuit_distance)
	elif kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP:
		var sample_distance: float = pursuit_distance
		var body_lane: float = sim.lane_d(kart.body_distance_along_track)
		if body_lane <= sim.pit_lane_length():
			var look_ahead: float = pursuit_distance - kart.body_distance_along_track
			sample_distance = kart.body_distance_along_track + minf(look_ahead, maxf(sim._pit.pit_stop_lane(kart) - body_lane, 0.0))
		lateral = sim._pit_entry_lateral_at(kart, sample_distance)
	elif kart.state == GameEnums.GuideState.CRUISE:
		lateral = sim._geometry.cruise_line_v(kart, pursuit_distance)
		if sim._defense_offsets.has(kart):
			var pursuit_slice: TrackSlice = sim.get_slice_at_distance(pursuit_distance)
			lateral = clampf(lateral + float(sim._defense_offsets[kart]), pursuit_slice.usable_min_v, pursuit_slice.usable_max_v)
	if sim._is_racing_state(kart.state):
		lateral = _leave_side_room(kart, lateral, pursuit_distance)
	var pursuit_pos: Vector2 = sim._geometry._world_pos_at(pursuit_distance, lateral)
	var bearing_error: float = absf(wrapf((pursuit_pos - kart.position).angle() - kart.heading, -PI, PI))
	if bearing_error > RaceSimulator.PURSUIT_MAX_BEARING_ERROR:
		return guide_pos
	return pursuit_pos
