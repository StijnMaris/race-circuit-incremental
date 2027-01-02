class_name SimOvertaking
extends RefCounted

const GuideState = GameEnums.GuideState
const MistakeType = GameEnums.MistakeType
const SurfaceType = GameEnums.SurfaceType

const LANE_PREDICT_MAX_SECONDS: float = 3.0
const PREDICTED_LANE_CLOSE_WEIGHT: float = 0.8
const PASS_SLACK_MARGIN: float = 0.01
const SIDE_UNKNOWN: int = 0
const SIDE_AHEAD: int = 1
const SIDE_BEHIND: int = 2

var sim: RaceSimulator
var prediction_enabled: bool = true
var _pass_roster: Array[Kart] = []
var _pass_sides := PackedByteArray()
var _pass_distances := PackedFloat64Array()
var _pass_widths := PackedFloat64Array()
var _pass_slack := PackedFloat64Array()
var _corner_distances := PackedFloat32Array()
var _lap_length: float = 0.0
var _half_lap: float = 0.0
var _slice_spacing: float = 10.0
var _slice_count: int = 0
var _stretch_centres := PackedFloat64Array()
var _stretch_per_px := PackedFloat64Array()


func _init(owner: RaceSimulator) -> void:
	sim = owner


func _update_overtaking() -> void:
	if not sim.overtaking_enabled:
		return
	if sim.karts.is_empty() or sim.lap_length <= 0.0:
		return
	_detect_completed_passes()
	var iteration: Array[Kart] = sim._sorted_karts.duplicate() if sim._sorted_karts.size() == sim.karts.size() else sim._build_sorted_karts()
	sim._defense.open_pace_cache()
	sim._lane_plan.update_all(iteration)
	var wrecks: Array[Kart] = []
	for kart in sim._sorted_karts:
		if kart.state == GuideState.SPIN_RECOVERY:
			wrecks.append(kart)
	for kart in iteration:
		if kart == null:
			continue
		if kart.state == GuideState.PIT_EXIT or kart.state == GuideState.PIT_ENTRY or kart.state == GuideState.PIT_STOP or kart.state == GuideState.SPIN_RECOVERY or kart.state == GuideState.MISTAKE:
			continue
		if kart.state == GuideState.CRUISE or kart.state == GuideState.FOLLOW or kart.state == GuideState.REJOIN_LINE:
			var wreck: Kart = null
			var best_wreck_gap: float = RaceSimulator.SPIN_AVOID_DISTANCE
			for other in wrecks:
				if other == kart:
					continue
				if other.elevation_layer != kart.elevation_layer:
					continue
				var wreck_gap: float = _distance_gap_ahead(kart, other)
				if wreck_gap < best_wreck_gap and wreck_gap < sim.lap_length * 0.5:
					wreck = other
					best_wreck_gap = wreck_gap
			if wreck != null:
				var wreck_slice: TrackSlice = sim.get_slice_at_distance(wreck.distance_along_track)
				if wreck_slice != null:
					var swerve_lane_offset: float = sim._geometry._pair_width(kart, wreck) * RaceSimulator.LANE_WIDTH_FACTOR
					var side_away: float = -1.0 if wreck.body_lateral_offset >= kart.lateral_offset else 1.0
					kart.pass_target = wreck
					kart.state = GuideState.PASS_SETUP
					kart.chosen_pass_side = side_away
					kart.target_v = clampf(wreck.body_lateral_offset + side_away * swerve_lane_offset, wreck_slice.usable_min_v, wreck_slice.usable_max_v)
					continue
		var tracked_leader: Kart = null
		if kart.pass_target != null and is_instance_valid(kart.pass_target):
			tracked_leader = kart.pass_target

		if tracked_leader != null and (kart.state == GuideState.FOLLOW or kart.state == GuideState.PASS_SETUP):
			var between: Kart = _kart_between(kart, tracked_leader)
			if between != null:
				kart.pass_target = between
				tracked_leader = between
				kart.chosen_pass_side = 0.0
				sim._pass_commit_elapsed.erase(kart)

		if kart.state == GuideState.CRUISE or kart.state == GuideState.REJOIN_LINE:
			if kart.state == GuideState.REJOIN_LINE:
				if absf(kart.lateral_offset - sim._geometry.cruise_line_v(kart, kart.distance_along_track)) < RaceSimulator.REJOIN_TOLERANCE:
					kart.state = GuideState.CRUISE
			var nearest_leader: Kart = _nearest_leader_ahead(kart)
			if nearest_leader != null and kart.guide_speed > nearest_leader.guide_speed + RaceSimulator.MIN_CLOSING_SPEED:
				var nearest_gap: float = _distance_gap_ahead(kart, nearest_leader)
				var closing_speed: float = _predicted_closing_speed(kart, nearest_leader)
				var interaction: float = maxf(
					RaceSimulator.INTERACTION_DISTANCE + minf(closing_speed, RaceSimulator.CLOSING_SPEED_MARGIN_CAP) * RaceSimulator.CLOSING_SPEED_MARGIN_FACTOR,
					clampf(closing_speed * RaceSimulator.SETUP_TTC_SECONDS, 0.0, RaceSimulator.MAX_SETUP_DISTANCE))
				var overlaps: bool = absf(kart.lateral_offset - nearest_leader.lateral_offset) < sim._geometry._pair_width(kart, nearest_leader) * RaceSimulator.LATERAL_OVERLAP_FACTOR
				var body_already_ahead: bool = _is_body_ahead(nearest_leader, kart)
				if nearest_gap < interaction and overlaps and not body_already_ahead:
					kart.state = GuideState.FOLLOW
					kart.pass_target = nearest_leader

		elif kart.state == GuideState.FOLLOW:
			if tracked_leader == null:
				_reset_pass_to_line(kart)
			else:
				var gap: float = _distance_gap_ahead(kart, tracked_leader)
				if gap > RaceSimulator.FOLLOW_ABORT_DISTANCE:
					_reset_pass_to_line(kart)
				else:
					kart.target_v = _tow_lane_v(kart, tracked_leader)
					var overlaps: bool = absf(kart.lateral_offset - tracked_leader.lateral_offset) < sim._geometry._pair_width(kart, tracked_leader) * RaceSimulator.LATERAL_OVERLAP_FACTOR
					if _body_gap_ahead(kart, tracked_leader) < _pull_out_distance(kart, tracked_leader) and overlaps and not _pit_blocks_pass(kart) and _reaches_leader_before_corner(kart, tracked_leader, 1.0):
						kart.chosen_pass_side = _choose_pass_side(kart, tracked_leader)
						kart.state = GuideState.PASS_SETUP

		elif kart.state == GuideState.PASS_SETUP:
			if tracked_leader == null:
				_reset_pass_to_line(kart)
			else:
				var body_gap: float = _body_gap_ahead(kart, tracked_leader)
				if _is_body_ahead(tracked_leader, kart):
					_reset_pass_to_line(kart)
				elif body_gap > _setup_abort_distance(kart, tracked_leader) or _should_tuck_for_corner(kart, tracked_leader, body_gap):
					kart.state = GuideState.FOLLOW
					kart.chosen_pass_side = 0.0
				else:
					var lane_slice: TrackSlice = sim.get_slice_at_distance(tracked_leader.body_distance_along_track)
					if lane_slice == null:
						kart.state = GuideState.FOLLOW
						kart.chosen_pass_side = 0.0
					else:
						var clearance: float = _pass_clearance(kart, tracked_leader)
						var side: float = kart.chosen_pass_side
						var lane_v: float = _planned_lane(kart)
						var room: float = 0.0
						var lane_blocked: bool = false
						if not is_nan(lane_v) and lane_v != tracked_leader.body_lateral_offset:
							side = signf(lane_v - tracked_leader.body_lateral_offset)
							room = absf(lane_v - tracked_leader.body_lateral_offset)
						else:
							var reactive: Dictionary = _reactive_lane(kart, tracked_leader, lane_slice, clearance)
							side = reactive["side"]
							if is_nan(lane_v):
								lane_v = reactive["lane_v"]
								room = reactive["room"]
								lane_blocked = reactive["blocked"]
						kart.chosen_pass_side = side
						kart.target_v = lane_v
						if not lane_blocked and room >= clearance and _is_body_side_clear(kart, tracked_leader) and body_gap < RaceSimulator.COMMIT_DISTANCE and not _pit_blocks_pass(kart):
							sim._pass_commit_elapsed.erase(kart)
							kart.state = GuideState.PASS_COMMIT

		elif kart.state == GuideState.PASS_COMMIT:
			if tracked_leader == null:
				sim._pass_commit_elapsed.erase(kart)
				kart.pass_target = null
				kart.chosen_pass_side = 0.0
				kart.state = GuideState.REJOIN_LINE
			else:
				if not sim._pass_commit_elapsed.has(kart):
					sim._pass_commit_elapsed[kart] = 0.0
				sim._pass_commit_elapsed[kart] = float(sim._pass_commit_elapsed[kart]) + RaceSimulator.FIXED_DT
				var commit_elapsed: float = float(sim._pass_commit_elapsed[kart])
				if _should_tuck_for_corner(kart, tracked_leader, _body_gap_ahead(kart, tracked_leader)):
					sim._pass_commit_elapsed.erase(kart)
					kart.chosen_pass_side = 0.0
					kart.state = GuideState.FOLLOW
					continue
				if _switch_closing_side(kart, tracked_leader):
					sim._pass_commit_elapsed.erase(kart)
					kart.state = GuideState.PASS_SETUP
					continue
				var lane_slice: TrackSlice = sim.get_slice_at_distance(tracked_leader.body_distance_along_track)
				if lane_slice != null:
					var commit_planned_v: float = _planned_lane(kart)
					kart.target_v = commit_planned_v if not is_nan(commit_planned_v) else _pass_lane_v(kart, tracked_leader, lane_slice, kart.chosen_pass_side)
				var ahead_gap: float = sim._nearest_lap_delta(tracked_leader.body_distance_along_track, kart.body_distance_along_track)
				var complete_gap: float = RaceSimulator.PASS_COMPLETE_LENGTHS * RaceSimulator.KART_LENGTH_WIDTH_FACTOR * sim._kart_width(kart)
				if ahead_gap > complete_gap:
					sim._pass_commit_elapsed.erase(kart)
					var next_kart: Kart = _chain_target(kart, tracked_leader)
					if next_kart != null:
						kart.pass_target = next_kart
						kart.state = GuideState.PASS_SETUP
					else:
						kart.pass_target = null
						kart.chosen_pass_side = 0.0
						kart.state = GuideState.REJOIN_LINE
				elif commit_elapsed >= RaceSimulator.PASS_COMMIT_TIMEOUT:
					sim._pass_commit_elapsed.erase(kart)
					kart.pass_target = null
					kart.chosen_pass_side = 0.0
					kart.state = GuideState.REJOIN_LINE
				elif ahead_gap < 0.0 and is_nan(_planned_lane(kart)) and _is_lane_blocked(kart, tracked_leader, kart.target_v, true):
					sim._pass_commit_elapsed.erase(kart)
					kart.state = GuideState.PASS_SETUP
				else:
					var fell_behind_gap: float = _body_gap_ahead(kart, tracked_leader)
					if commit_elapsed >= 1.0 and fell_behind_gap > RaceSimulator.COMMIT_DISTANCE:
						sim._pass_commit_elapsed.erase(kart)
						kart.pass_target = tracked_leader
						kart.chosen_pass_side = 0.0
						kart.state = GuideState.FOLLOW

	sim._defense.update(iteration)
	sim._defense.close_pace_cache()


func _reactive_lane(kart: Kart, leader: Kart, lane_slice: TrackSlice, clearance: float) -> Dictionary:
	var side: float = kart.chosen_pass_side
	if side == 0.0:
		side = _choose_pass_side(kart, leader)
	var lane_v: float = _pass_lane_v(kart, leader, lane_slice, side)
	var room: float = minf(absf(lane_v - leader.body_lateral_offset), _predicted_lane_room(kart, leader, side))
	if room < clearance:
		var other_v: float = _pass_lane_v(kart, leader, lane_slice, -side)
		var other_room: float = minf(absf(other_v - leader.body_lateral_offset), _predicted_lane_room(kart, leader, -side))
		if other_room >= clearance or other_room > room + RaceSimulator.PASS_SIDE_SWITCH_HYSTERESIS:
			side = -side
			lane_v = other_v
			room = other_room
	var blocked: bool = _is_lane_blocked(kart, leader, lane_v, false)
	if blocked:
		var free_v: float = _pass_lane_v(kart, leader, lane_slice, -side)
		var free_room: float = absf(free_v - leader.body_lateral_offset)
		if free_room >= clearance and not _is_lane_blocked(kart, leader, free_v, false):
			side = -side
			lane_v = free_v
			room = free_room
			blocked = false
	return {"side": side, "lane_v": lane_v, "room": room, "blocked": blocked}


func cache_corners() -> void:
	var count: int = sim.slices.size()
	_corner_distances.resize(count)
	_corner_distances.fill(INF)
	var distance: float = INF
	for step in range(count * 2 - 1, -1, -1):
		var index: int = step % count
		distance = 0.0 if sim.slices[index].corner_severity >= SimDefense.CORNER_SEVERITY_MIN else distance + sim.slice_spacing
		_corner_distances[index] = distance
	_lap_length = sim.lap_length
	_half_lap = _lap_length * 0.5
	_slice_spacing = sim.slice_spacing
	_slice_count = count
	_stretch_centres.resize(count)
	_stretch_per_px.resize(count)
	for index in range(count):
		var slice: TrackSlice = sim.slices[index]
		_stretch_centres[index] = slice.lane_stretch_centre
		_stretch_per_px[index] = slice.lane_stretch_per_px
		slice.bend_bounds = CircuitBuilder.inside_bend_bounds(slice.curvature)


func clear_pass_tracking() -> void:
	_pass_roster.clear()
	_pass_sides.clear()
	_pass_slack.clear()


func forget_kart(kart: Kart) -> void:
	var index: int = _pass_roster.find(kart)
	if index >= 0:
		_forget_sides(index, _pass_roster.size())
		_pass_slack.fill(0.0)


func _forget_sides(index: int, count: int) -> void:
	for other in range(count):
		_pass_sides[index * count + other] = SIDE_UNKNOWN
		_pass_sides[other * count + index] = SIDE_UNKNOWN


func _match_pass_roster() -> void:
	if _pass_roster == sim.karts:
		return
	var old_roster: Array[Kart] = _pass_roster
	var old_sides: PackedByteArray = _pass_sides
	var old_count: int = old_roster.size()
	var count: int = sim.karts.size()
	_pass_roster = sim.karts.duplicate()
	_pass_slack.clear()
	_pass_sides = PackedByteArray()
	_pass_sides.resize(count * count)
	var old_indices := PackedInt32Array()
	for kart in _pass_roster:
		old_indices.append(old_roster.find(kart) if kart != null else -1)
	for i in range(count):
		if old_indices[i] < 0:
			continue
		for j in range(i + 1, count):
			if old_indices[j] >= 0:
				_pass_sides[i * count + j] = old_sides[old_indices[i] * old_count + old_indices[j]]


## _pass_slack[i] is how far any gap in row i may still change before it can reach a limit that matters,
## so a row is only scanned again once its karts have moved that far relative to kart i.
func _detect_completed_passes() -> void:
	_match_pass_roster()
	var karts: Array[Kart] = _pass_roster
	var lap_length: float = sim.lap_length
	var half_lap: float = lap_length * 0.5
	var count: int = karts.size()
	var distances := PackedFloat64Array()
	var widths := PackedFloat64Array()
	distances.resize(count)
	widths.resize(count)
	for i in range(count):
		var kart: Kart = karts[i]
		if kart == null:
			distances[i] = NAN
			continue
		if _is_in_pit_state(kart):
			distances[i] = NAN
			_forget_sides(i, count)
			continue
		distances[i] = kart.body_distance_along_track
		widths[i] = 2.0 * kart.half_extents.y
	var can_skip: bool = _pass_slack.size() == count and _pass_widths == widths
	var moves := PackedFloat64Array()
	moves.resize(count)
	var least_move: float = INF
	var most_move: float = -INF
	if can_skip:
		for i in range(count):
			var move: float = fposmod(distances[i] - _pass_distances[i] + half_lap, lap_length) - half_lap
			if is_nan(move):
				if is_nan(distances[i]) != is_nan(_pass_distances[i]):
					can_skip = false
					break
				continue
			moves[i] = move
			least_move = minf(least_move, move)
			most_move = maxf(most_move, move)
	if not can_skip:
		_pass_slack.resize(count)
		_pass_slack.fill(0.0)
	_pass_distances = distances
	_pass_widths = widths
	for i in range(count):
		if is_nan(distances[i]):
			continue
		if can_skip:
			var slack: float = _pass_slack[i] - maxf(most_move - moves[i], moves[i] - least_move)
			_pass_slack[i] = slack
			if slack > PASS_SLACK_MARGIN:
				continue
		_pass_slack[i] = _scan_pass_row(i, distances, widths)


func _scan_pass_row(i: int, distances: PackedFloat64Array, widths: PackedFloat64Array) -> float:
	var lap_length: float = sim.lap_length
	var half_lap: float = lap_length * 0.5
	var tracking_range: float = lap_length * 0.25
	var count: int = distances.size()
	var offset: float = distances[i]
	var own_width: float = widths[i]
	var row: int = i * count
	var slack: float = INF
	for j in range(i + 1, count):
		var gap: float = fposmod(distances[j] - offset + half_lap, lap_length) - half_lap
		if is_nan(gap):
			continue
		var distance: float = absf(gap)
		var complete_gap: float = RaceSimulator.PASS_COMPLETE_LENGTHS * RaceSimulator.KART_LENGTH_WIDTH_FACTOR * maxf(own_width, widths[j])
		slack = minf(slack, minf(absf(distance - tracking_range), absf(distance - complete_gap)))
		if distance > tracking_range:
			_pass_sides[row + j] = SIDE_UNKNOWN
			continue
		if distance <= complete_gap:
			continue
		var side: int = SIDE_AHEAD if gap > 0.0 else SIDE_BEHIND
		var previous_side: int = _pass_sides[row + j]
		if previous_side == side:
			continue
		_pass_sides[row + j] = side
		if previous_side == SIDE_UNKNOWN:
			continue
		if side == SIDE_AHEAD:
			sim.announce(GameEvents.OvertakeCompleted, [_pass_roster[j], _pass_roster[i]])
		else:
			sim.announce(GameEvents.OvertakeCompleted, [_pass_roster[i], _pass_roster[j]])
	return slack


func _is_in_pit_state(kart: Kart) -> bool:
	return kart.state == GuideState.PIT_ENTRY or kart.state == GuideState.PIT_STOP or kart.state == GuideState.PIT_EXIT


func _planned_lane(kart: Kart) -> float:
	var plan: Dictionary = sim._lane_plan.plans.get(kart, {})
	if plan.is_empty() or not bool(plan["feasible"]):
		return NAN
	return float(plan["lane_v"])


func _pit_blocks_pass(kart: Kart) -> bool:
	return sim._will_pit_soon(kart, RaceSimulator.PIT_PASS_LOCKOUT_DISTANCE)


func _reset_pass_to_line(kart: Kart) -> void:
	if kart == null:
		return
	sim._pass_commit_elapsed.erase(kart)
	kart.pass_target = null
	kart.chosen_pass_side = 0.0
	if not sim.slices.is_empty() and absf(kart.lateral_offset - sim._geometry.cruise_line_v(kart, kart.distance_along_track)) >= RaceSimulator.REJOIN_TOLERANCE:
		kart.state = GuideState.REJOIN_LINE
	else:
		kart.state = GuideState.CRUISE


func _nearest_leader_ahead(kart: Kart) -> Kart:
	if kart == null or sim.lap_length <= 0.0:
		return null
	var best: Kart = null
	var lap_length: float = sim.lap_length
	var best_gap: float = minf(RaceSimulator.LEADER_SEARCH_DISTANCE, lap_length * 0.5)
	var own_distance: float = kart.distance_along_track
	for other in sim.get_nearby_karts(kart, RaceSimulator.CACHED_NEARBY_WINDOW):
		var gap: float = fposmod(other.distance_along_track - own_distance, lap_length)
		if gap >= best_gap:
			continue
		if absf(kart.lateral_offset - other.lateral_offset) >= sim._geometry._pair_width(kart, other) * RaceSimulator.LATERAL_OVERLAP_FACTOR:
			continue
		best_gap = gap
		best = other
	return best


func _chain_target(kart: Kart, passed: Kart) -> Kart:
	var best: Kart = null
	var best_gap: float = RaceSimulator.UNREACHABLE_GAP
	for other in sim.get_nearby_karts(kart, RaceSimulator.CACHED_NEARBY_WINDOW):
		if other == passed or other == kart or other.elevation_layer != kart.elevation_layer or sim._is_spinning(other):
			continue
		if _is_body_ahead(other, kart):
			continue
		if kart.guide_speed <= other.guide_speed + RaceSimulator.MIN_CLOSING_SPEED:
			continue
		var closing: float = kart.guide_speed - other.guide_speed
		var gap: float = _body_gap_ahead(kart, other)
		if gap > RaceSimulator.CHAIN_PASS_DISTANCE + closing * RaceSimulator.CHAIN_PASS_CLOSING_SECONDS:
			continue
		var reach: float = sim._geometry._pair_width(kart, other) * RaceSimulator.LATERAL_OVERLAP_FACTOR
		var line_v: float = sim._geometry.cruise_line_v(kart, kart.distance_along_track)
		if absf(other.body_lateral_offset - kart.body_lateral_offset) >= reach and absf(other.body_lateral_offset - line_v) >= reach:
			continue
		if gap < best_gap:
			best_gap = gap
			best = other
	return best


## The clamped result can still overlap; callers re-check _is_lane_blocked.
func _lane_clear_of_others(kart: Kart, leader: Kart, lane_v: float, side: float, slice: TrackSlice) -> float:
	var bounds: Vector2 = _pass_lane_bounds(slice, kart)
	var result: float = lane_v
	for other in sim.get_nearby_karts(kart, RaceSimulator.CACHED_NEARBY_WINDOW):
		if other == leader or other == kart:
			continue
		var clearance: float = _pass_clearance(kart, other) + RaceSimulator.PASS_LANE_SLACK
		if absf(other.body_lateral_offset - result) >= clearance or _is_body_ahead(other, kart):
			continue
		var closing: float = kart.guide_speed - other.guide_speed
		var gap: float = _body_gap_ahead(kart, other)
		if gap > 0.0 and closing <= 0.0:
			continue
		if gap > RaceSimulator.BLOCKED_LANE_DISTANCE + maxf(closing, 0.0) * RaceSimulator.CHAIN_PASS_CLOSING_SECONDS:
			continue
		result = other.body_lateral_offset + side * clearance
	return clampf(result, bounds.x, bounds.y)


func _kart_between(kart: Kart, leader: Kart) -> Kart:
	if sim._is_spinning(leader):
		return null
	var best: Kart = null
	var best_gap: float = RaceSimulator.UNREACHABLE_GAP
	for other in sim.get_nearby_karts(kart, RaceSimulator.CACHED_NEARBY_WINDOW):
		if other == leader or other == kart or other.elevation_layer != kart.elevation_layer:
			continue
		if sim._nearest_lap_delta(leader.body_distance_along_track, other.body_distance_along_track) >= 0.0:
			continue
		var reach: float = sim._geometry._pair_width(kart, other) * RaceSimulator.LATERAL_OVERLAP_FACTOR
		if absf(other.body_lateral_offset - kart.body_lateral_offset) >= reach and absf(other.body_lateral_offset - kart.target_v) >= reach:
			continue
		if _is_body_ahead(other, kart):
			continue
		var gap: float = _body_gap_ahead(kart, other)
		if gap < best_gap:
			best_gap = gap
			best = other
	return best


func _choose_pass_side(kart: Kart, leader: Kart) -> float:
	if kart == null or leader == null:
		return 1.0
	var lane_offset: float = _pass_clearance(kart, leader) + RaceSimulator.PASS_LANE_SLACK + RaceSimulator.PASS_LANE_AIM_MARGIN
	var slice_ahead: TrackSlice = sim._slice_at_offset(leader, RaceSimulator.LANE_SCORE_SLICE_OFFSET_DISTANCE)
	var corner_slice: TrackSlice = sim._slice_at_offset(leader, RaceSimulator.CORNER_SCORE_SLICE_OFFSET_DISTANCE)
	var has_corner: bool = false
	var inside_sign: float = 0.0
	if corner_slice != null and absf(corner_slice.curvature) > RaceSimulator.CORNER_CURVATURE_EPSILON:
		has_corner = true
		inside_sign = signf(corner_slice.curvature)
	var best_side: float = 1.0
	var best_score: float = -RaceSimulator.UNREACHABLE_GAP
	var best_room: float = -RaceSimulator.UNREACHABLE_GAP
	for side in [1.0, -1.0]:
		var candidate_v: float = leader.body_lateral_offset + float(side) * lane_offset
		var score: float = 0.0
		var room: float = 0.0
		if slice_ahead != null:
			var bounds: Vector2 = _pass_lane_bounds(slice_ahead, kart)
			room = minf(candidate_v - bounds.x, bounds.y - candidate_v)
			if candidate_v >= bounds.x and candidate_v <= bounds.y:
				score += 2.0
			else:
				score -= 3.0 * (-room / 10.0)
		if has_corner and corner_slice != null and float(side) == inside_sign:
			score += (1.5 + corner_slice.corner_severity * 40.0) * (0.5 + kart.aggression)
		if _is_lane_blocked(kart, leader, candidate_v, false):
			score -= 4.0
		score -= PREDICTED_LANE_CLOSE_WEIGHT * maxf(_pass_clearance(kart, leader) - _predicted_lane_room(kart, leader, float(side)), 0.0)
		if score > best_score or (is_equal_approx(score, best_score) and room > best_room):
			best_score = score
			best_room = room
			best_side = float(side)
	return best_side


func _pull_out_distance(kart: Kart, leader: Kart) -> float:
	var closing_speed: float = _predicted_closing_speed(kart, leader)
	if not _is_hampered(leader):
		closing_speed = minf(closing_speed, maxf(sim._defense.pace_advantage(kart, leader), 0.0) * leader.guide_speed)
	return clampf(closing_speed * RaceSimulator.SETUP_TTC_SECONDS, RaceSimulator.SETUP_DISTANCE, RaceSimulator.MAX_SETUP_DISTANCE) * sim.training.pass_reach


func _setup_abort_distance(kart: Kart, leader: Kart) -> float:
	if _is_hampered(leader):
		return RaceSimulator.SETUP_ABORT_DISTANCE
	return minf(_pull_out_distance(kart, leader) + RaceSimulator.SETUP_ABORT_MARGIN, RaceSimulator.SETUP_ABORT_DISTANCE)


func _reaches_leader_before_corner(kart: Kart, leader: Kart, time_factor: float) -> bool:
	if _is_hampered(leader) or sim._defense.pace_advantage(kart, leader) > RaceSimulator.CORNER_WAIT_MAX_ADVANTAGE:
		return true
	var corner_distance: float = _corner_distances[sim._slice_index_at_distance(kart.body_distance_along_track)]
	var speed: float = maxf(kart.velocity.length(), 1.0)
	return maxf(_body_gap_ahead(kart, leader), 0.0) * speed <= corner_distance * time_factor * sim.training.pass_reach * _lasting_closing_speed(kart, leader)


func _lasting_closing_speed(kart: Kart, leader: Kart) -> float:
	var guide: SimGuide = sim._guide
	var tow_factor: float = 1.0 + sim.config_data.slipstream_speed_bonus * sim.training.tow_gain * kart.slipstream if sim.config_data != null else 1.0
	var kart_speed: float = guide._eff_top_speed(kart) * tow_factor * guide._fuel_speed_factor(kart) * guide._tyre_speed_factor(kart)
	var leader_speed: float = guide._eff_top_speed(leader) * guide._fuel_speed_factor(leader) * guide._tyre_speed_factor(leader)
	var pace_gain: float = sim._defense.pace_advantage(kart, leader) * leader.guide_speed
	return maxf(maxf(kart_speed - leader_speed, pace_gain), 0.0)


func _is_hampered(kart: Kart) -> bool:
	return sim._is_spinning(kart) or kart.tyre_condition <= 0.0 or kart.fuel <= 0.0 or kart.surface == SurfaceType.RUNOFF or sim._active_mistake_type(kart) != int(MistakeType.NONE)


func _should_tuck_for_corner(kart: Kart, leader: Kart, body_gap: float) -> bool:
	return body_gap > RaceSimulator.CORNER_TUCK_MIN_GAP and not _reaches_leader_before_corner(kart, leader, RaceSimulator.CORNER_TUCK_TIME_FACTOR)


func _tow_lane_v(kart: Kart, leader: Kart) -> float:
	var leader_shift: float = leader.lateral_offset - sim._geometry.cruise_line_v(leader, leader.distance_along_track)
	var lane_v: float = sim._geometry.cruise_line_v(leader, kart.distance_along_track) + leader_shift
	var slice: TrackSlice = sim.get_slice_at_distance(kart.distance_along_track)
	return clampf(lane_v, slice.usable_min_v, slice.usable_max_v) if slice != null else lane_v


func _predicted_closing_speed(kart: Kart, leader: Kart) -> float:
	if not prediction_enabled:
		return maxf(kart.guide_speed - leader.guide_speed, 0.0)
	var horizon: float = RaceSimulator.SETUP_TTC_SECONDS
	var kart_speed: float = (kart.guide_speed + sim._guide.predicted_speed(kart, horizon)) * 0.5
	var leader_speed: float = (leader.guide_speed + sim._guide.predicted_speed(leader, horizon)) * 0.5
	return maxf(kart_speed - leader_speed, 0.0)


func _predicted_lane_room(kart: Kart, leader: Kart, side: float) -> float:
	if not prediction_enabled:
		return RaceSimulator.UNREACHABLE_GAP
	var gap: float = maxf(_body_gap_ahead(kart, leader), 0.0)
	var closing: float = kart.guide_speed - leader.guide_speed
	var seconds: float = 0.0
	if closing > RaceSimulator.MIN_CLOSING_SPEED and gap / closing <= LANE_PREDICT_MAX_SECONDS:
		seconds = gap / closing
	var future_distance: float = leader.body_distance_along_track + leader.guide_speed * seconds
	var future_slice: TrackSlice = sim.get_slice_at_distance(future_distance)
	if future_slice == null:
		return RaceSimulator.UNREACHABLE_GAP
	var leader_target_v: float = leader.target_v
	if leader.state == GuideState.CRUISE:
		leader_target_v = sim._geometry.cruise_line_v(leader, future_distance) + float(sim._defense_offsets.get(leader, 0.0))
	var leader_v: float = move_toward(leader.body_lateral_offset, leader_target_v, RaceSimulator.LATERAL_SPEED * seconds)
	var bounds: Vector2 = _pass_lane_bounds(future_slice, kart)
	var aim_offset: float = _pass_clearance(kart, leader) + RaceSimulator.PASS_LANE_SLACK + RaceSimulator.PASS_LANE_AIM_MARGIN
	var lane_v: float = clampf(leader_v + side * aim_offset, bounds.x, bounds.y)
	return absf(lane_v - leader_v)


func _switch_closing_side(kart: Kart, leader: Kart) -> bool:
	var side: float = kart.chosen_pass_side
	if not prediction_enabled or side == 0.0 or _body_gap_ahead(kart, leader) <= 0.0:
		return false
	var lane_slice: TrackSlice = sim.get_slice_at_distance(leader.body_distance_along_track)
	if lane_slice == null:
		return false
	var clearance: float = _pass_clearance(kart, leader)
	var lane_v: float = _pass_lane_v(kart, leader, lane_slice, side)
	var room: float = minf(absf(lane_v - leader.body_lateral_offset), _predicted_lane_room(kart, leader, side))
	if room >= clearance:
		return false
	var other_v: float = _pass_lane_v(kart, leader, lane_slice, -side)
	var other_room: float = minf(absf(other_v - leader.body_lateral_offset), _predicted_lane_room(kart, leader, -side))
	if other_room < clearance or other_room <= room + RaceSimulator.PASS_SIDE_SWITCH_HYSTERESIS:
		return false
	if _is_lane_blocked(kart, leader, other_v, false):
		return false
	kart.chosen_pass_side = -side
	return true


func _is_lane_blocked(kart: Kart, leader: Kart, lane_v: float, strictly_ahead: bool) -> bool:
	var half_width: float = kart.half_extents.y
	for other in sim.get_nearby_karts(kart, RaceSimulator.CACHED_NEARBY_WINDOW):
		if other == leader or other == kart:
			continue
		var side_clear: float = half_width + other.half_extents.y + RaceSimulator.PASS_CLEARANCE_MARGIN
		if absf(other.body_lateral_offset - lane_v) >= side_clear:
			continue
		if _is_body_ahead(other, kart):
			continue
		var gap: float = _body_gap_ahead(kart, other)
		if strictly_ahead and gap <= 0.0:
			continue
		var closing: float = kart.guide_speed - other.guide_speed
		if gap <= 0.0:
			return true
		if closing <= 0.0:
			continue
		if gap < RaceSimulator.BLOCKED_LANE_DISTANCE + closing * RaceSimulator.CHAIN_PASS_CLOSING_SECONDS:
			return true
	return false


func _distance_gap_ahead(from_kart: Kart, to_kart: Kart) -> float:
	if from_kart == null or to_kart == null or sim.lap_length <= 0.0:
		return RaceSimulator.UNREACHABLE_GAP
	return fposmod(to_kart.distance_along_track - from_kart.distance_along_track, sim.lap_length)


func _body_gap_ahead(from_kart: Kart, to_kart: Kart) -> float:
	if from_kart == null or to_kart == null or _lap_length <= 0.0:
		return RaceSimulator.UNREACHABLE_GAP
	var to_distance: float = to_kart.body_distance_along_track
	var centre_delta: float = fposmod(to_distance - from_kart.body_distance_along_track + _half_lap, _lap_length) - _half_lap
	if _slice_count > 0:
		var index: int = int(fposmod(to_distance, _lap_length) / _slice_spacing) % _slice_count
		centre_delta *= clampf(_stretch_centres[index] + _stretch_per_px[index] * (0.5 * (from_kart.body_lateral_offset + to_kart.body_lateral_offset)), TrackSlice.LANE_STRETCH_MIN, TrackSlice.LANE_STRETCH_MAX)
	return centre_delta - from_kart.half_extents.x - to_kart.half_extents.x


## Same answer as _body_gap_ahead(from_kart, to_kart) >= 0.0.
func _is_body_ahead(from_kart: Kart, to_kart: Kart) -> bool:
	if _lap_length > 0.0 and fposmod(to_kart.body_distance_along_track - from_kart.body_distance_along_track + _half_lap, _lap_length) <= _half_lap:
		return false
	return _body_gap_ahead(from_kart, to_kart) >= 0.0


func _pass_clearance(kart: Kart, leader: Kart) -> float:
	return kart.half_extents.y + leader.half_extents.y + RaceSimulator.PASS_CLEARANCE_MARGIN


func _is_body_side_clear(kart: Kart, leader: Kart) -> bool:
	return absf(kart.body_lateral_offset - leader.body_lateral_offset) >= _pass_clearance(kart, leader)


func _pass_lane_bounds(slice: TrackSlice, kart: Kart) -> Vector2:
	var painted_left: float = slice.painted_edge_left
	var painted_right: float = slice.painted_edge_right
	var bounds := Vector2(slice.usable_min_v, slice.usable_max_v)
	if painted_left < 0.0 and painted_right < 0.0:
		return bounds
	var half_width: float = kart.half_extents.y
	var config: ConfigData = sim.config_data
	var kerb: float = maxf(0.0, config.pass_kerb_allowance) if config != null else RaceSimulator.DEFAULT_PASS_KERB_ALLOWANCE
	var bend: Vector2 = slice.bend_bounds
	if painted_left >= 0.0:
		bounds.x = maxf(bend.x, -(painted_left - half_width + kerb))
	if painted_right >= 0.0:
		bounds.y = minf(bend.y, painted_right - half_width + kerb)
	return bounds


func _pass_lane_v(kart: Kart, leader: Kart, slice: TrackSlice, side: float) -> float:
	var bounds: Vector2 = _pass_lane_bounds(slice, kart)
	var lane_v: float = clampf(leader.body_lateral_offset + side * (_pass_clearance(kart, leader) + RaceSimulator.PASS_LANE_SLACK + RaceSimulator.PASS_LANE_AIM_MARGIN), bounds.x, bounds.y)
	return _lane_clear_of_others(kart, leader, lane_v, side, slice)
