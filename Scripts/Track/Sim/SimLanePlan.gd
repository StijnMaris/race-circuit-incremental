class_name SimLanePlan
extends RefCounted

const GuideState = GameEnums.GuideState

const MAX_OBSTACLES_AHEAD: int = 8
const MAX_OBSTACLES_BEHIND: int = 2
const LANE_CANDIDATES: int = 25
const REACTION_SECONDS: float = 0.3
const MIN_HORIZON_SECONDS: float = 1.0
const MAX_HORIZON_SECONDS: float = 4.0
const TRAJECTORY_DT: float = 0.05
const BODY_LATERAL_RATE_PER_SPEED: float = 0.3
const BODY_LATERAL_RATE_MIN: float = 28.0
const BODY_LATERAL_DEAD_TIME: float = 0.04
const PLAN_EVERY_TICKS: int = 3
const BRAKE_SAFETY_GAP: float = 1.0
const UNREACHABLE_MARGIN: float = 0.001
const SCAN_BLOCK: int = 8
const LANE_CHANGE_COST: float = 1.0
const PREFERRED_LANE_COST: float = 0.3
const COMFORT_MARGIN: float = 8.0
const COMFORT_COST: float = 2.0

var sim: RaceSimulator
var enabled: bool = true
var plans: Dictionary = {}
var _tick: int = 0
var _trajectories: Dictionary = {}
var _target_speeds := PackedFloat64Array()
var _order_distances := PackedFloat64Array()
var _order_half_lengths := PackedFloat64Array()
var collect_failure_details: bool = false


func _init(owner: RaceSimulator) -> void:
	sim = owner


func cache_track() -> void:
	_target_speeds.resize(sim.slices.size())
	for index in range(sim.slices.size()):
		_target_speeds[index] = sim.slices[index].target_speed


func clear() -> void:
	plans.clear()


func update_all(ordered: Array[Kart]) -> void:
	_tick += 1
	_trajectories.clear()
	for kart in plans.keys():
		if kart == null or not is_instance_valid(kart) or not sim.karts.has(kart):
			plans.erase(kart)
	if not enabled:
		plans.clear()
		return
	_cache_order(ordered)
	for index in range(ordered.size()):
		var kart: Kart = ordered[index]
		if kart == null or not _plans_for_state(kart):
			plans.erase(kart)
			continue
		if (_tick + index) % PLAN_EVERY_TICKS != 0 and plans.has(kart):
			continue
		var horizon: float = horizon_seconds(kart)
		var obstacles: Array[Dictionary] = _collect_obstacles(kart, ordered, index, horizon)
		if obstacles.is_empty():
			plans.erase(kart)
		else:
			plans[kart] = _plan_around(kart, obstacles, horizon)


func _cache_order(ordered: Array[Kart]) -> void:
	var count: int = ordered.size()
	_order_distances.resize(count)
	_order_half_lengths.resize(count)
	for index in range(count):
		var kart: Kart = ordered[index]
		_order_distances[index] = kart.body_distance_along_track
		_order_half_lengths[index] = kart.half_extents.x


func plan_for(kart: Kart, ordered: Array[Kart], index: int) -> Dictionary:
	_cache_order(ordered)
	var horizon: float = horizon_seconds(kart)
	return _plan_around(kart, _collect_obstacles(kart, ordered, index, horizon), horizon)


## Keeps the unrounded end speed, so a longer horizon carries on exactly where a shorter one stopped.


func _plan_around(kart: Kart, obstacles: Array[Dictionary], horizon: float) -> Dictionary:
	var plan: Dictionary = {
		"obstacles": obstacles,
		"groups": [],
		"path": [],
		"feasible": true,
		"lane_v": kart.target_v,
		"brake_cap": INF,
		"blocker": null,
		"horizon": horizon,
	}
	if obstacles.is_empty():
		return plan
	var groups: Array[Dictionary] = _group_obstacles(obstacles)
	plan["groups"] = groups
	var slice: TrackSlice = sim.get_slice_at_distance(kart.body_distance_along_track)
	if slice == null:
		return plan
	var lanes: PackedFloat32Array = _lane_grid(kart, slice)
	if lanes.is_empty():
		return plan
	var preferred_v: float = kart.target_v if _is_pass_state(kart) else sim.cruise_line_v(kart, kart.distance_along_track)
	var solved: Dictionary = _solve(kart, groups, lanes, preferred_v)
	plan["feasible"] = bool(solved["feasible"])
	if bool(solved["feasible"]):
		var chosen: PackedFloat32Array = solved["lanes"]
		var path: Array[Dictionary] = [{"d": kart.body_distance_along_track, "v": kart.body_lateral_offset}]
		for group_index in range(groups.size()):
			var first: Dictionary = (groups[group_index]["obstacles"] as Array)[0]
			var other: Kart = first["kart"]
			path.append({"d": other.body_distance_along_track, "v": chosen[group_index]})
		plan["path"] = path
		plan["lane_v"] = chosen[0]
	else:
		var blocker_group: Dictionary = groups[int(solved["failed_group"])]
		var blocker: Dictionary = (blocker_group["obstacles"] as Array)[0]
		plan["fail"] = solved["fail"]
		plan["blocker"] = blocker["kart"]
		plan["brake_cap"] = _brake_cap(kart, blocker)
	return plan


func horizon_seconds(kart: Kart) -> float:
	var speed: float = kart.guide_speed
	var braking: float = maxf(kart.braking * kart.braking_multiplier, 1.0)
	var brake_time: float = speed / (2.0 * braking)
	var lane_width: float = 2.0 * (kart.half_extents.y * 2.0 + RaceSimulator.PASS_CLEARANCE_MARGIN)
	var steer_time: float = lane_width / maxf(BODY_LATERAL_RATE_PER_SPEED * speed, BODY_LATERAL_RATE_MIN)
	return clampf(maxf(brake_time, steer_time) + REACTION_SECONDS, MIN_HORIZON_SECONDS, MAX_HORIZON_SECONDS)


func _lateral_rate(speed: float) -> float:
	return maxf(BODY_LATERAL_RATE_PER_SPEED * speed, BODY_LATERAL_RATE_MIN)


func _plans_for_state(kart: Kart) -> bool:
	match kart.state:
		GuideState.CRUISE, GuideState.REJOIN_LINE, GuideState.FOLLOW, GuideState.PASS_SETUP, GuideState.PASS_COMMIT:
			return true
	return false


func _is_pass_state(kart: Kart) -> bool:
	return kart.state == GuideState.FOLLOW or kart.state == GuideState.PASS_SETUP or kart.state == GuideState.PASS_COMMIT


func _trajectory(kart: Kart, horizon: float) -> Dictionary:
	var steps: int = int(ceilf(horizon / TRAJECTORY_DT))
	var cached: Dictionary = _trajectories.get(kart, {})
	var distances := PackedFloat32Array()
	var speeds := PackedFloat32Array()
	var speed: float = kart.guide_speed
	var travelled: float = 0.0
	var first_step: int = 1
	if cached.is_empty():
		distances.resize(steps + 1)
		speeds.resize(steps + 1)
		distances[0] = 0.0
		speeds[0] = speed
	else:
		distances = cached["s"]
		first_step = distances.size()
		if first_step >= steps + 1:
			return cached
		speeds = cached["v"]
		speed = cached["end_speed"]
		travelled = distances[first_step - 1]
		distances.resize(steps + 1)
		speeds.resize(steps + 1)
	var top: float = kart.step_top_speed * kart.form_factor * kart.boost_multiplier
	var speed_step: float = kart.step_acceleration * sim._guide._slipstream_accel_factor(kart) * kart.boost_multiplier * kart.step_tyre_factor * TRAJECTORY_DT
	var condition: float = kart.step_fuel_factor * kart.step_tyre_factor
	var grip_scale: float = kart.step_grip_scale
	var corner_factor: float = kart.corner_speed_factor
	var confidence: float = kart.corner_confidence * kart.form_factor
	var boost: float = kart.boost_multiplier
	var origin: float = kart.body_distance_along_track
	var lap_length: float = sim.lap_length
	var spacing: float = sim.slice_spacing
	var slice_count: int = _target_speeds.size()
	for step in range(first_step, steps + 1):
		var probe: float = clampf(speed * RaceSimulator.LOOKAHEAD_TIME_FACTOR, RaceSimulator.LOOKAHEAD_MIN_DISTANCE, RaceSimulator.LOOKAHEAD_MAX_DISTANCE)
		var slice_index: int = int(fposmod(origin + travelled + RaceSimulator.GUIDE_LEAD_DISTANCE + probe, lap_length) / spacing) % slice_count
		speed = move_toward(speed, minf(top, _target_speeds[slice_index] * grip_scale * corner_factor * confidence * boost) * condition, speed_step)
		speeds[step] = speed
		distances[step] = travelled + speed * TRAJECTORY_DT
		travelled = distances[step]
	var result: Dictionary = {"s": distances, "v": speeds, "end_speed": speed}
	_trajectories[kart] = result
	return result


func _collect_obstacles(kart: Kart, ordered: Array[Kart], index: int, horizon: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var count: int = ordered.size()
	var lap_length: float = sim.lap_length
	if count < 2 or lap_length <= 0.0:
		return result
	var ahead_count: int = mini(MAX_OBSTACLES_AHEAD, count - 1)
	var behind_count: int = mini(MAX_OBSTACLES_BEHIND, count - 1 - ahead_count)
	var half_length: float = kart.half_extents.x
	var half_lap: float = lap_length * 0.5
	var from_distance: float = kart.body_distance_along_track
	var own_s := PackedFloat32Array()
	var own_v := PackedFloat32Array()
	var look_range: float = maxf(kart.guide_speed, 1.0) * horizon
	var steps: int = int(ceilf(horizon / TRAJECTORY_DT))
	for candidate in range(ahead_count + behind_count):
		var offset: int = candidate + 1 if candidate < ahead_count else count - 1 - (candidate - ahead_count)
		var other_index: int = (index + offset) % count
		var centre_delta: float = fposmod(_order_distances[other_index] - from_distance + half_lap, lap_length) - half_lap
		var half_sum: float = half_length + _order_half_lengths[other_index]
		var gap: float = centre_delta - half_sum
		if gap > look_range or gap <= -2.0 * half_sum:
			continue
		var other: Kart = ordered[other_index]
		if other.elevation_layer != kart.elevation_layer or other.state == GuideState.PIT_STOP:
			continue
		if own_s.is_empty():
			var own: Dictionary = _trajectory(kart, horizon)
			own_s = own["s"]
			own_v = own["v"]
		if gap - own_s[steps] > UNREACHABLE_MARGIN:
			continue
		var other_traj: Dictionary = _trajectory(other, horizon)
		var other_s: PackedFloat32Array = other_traj["s"]
		var enter_step: int = _first_step_within(centre_delta, half_sum, other_s, own_s, 0, steps, 0.0)
		if enter_step < 0:
			continue
		var exit_step: int = _first_step_within(centre_delta, half_sum, other_s, own_s, enter_step, steps, -2.0 * half_sum)
		if exit_step == 0:
			continue
		if exit_step < 0:
			exit_step = steps
		var other_v: PackedFloat32Array = other_traj["v"]
		var enter_time: float = float(enter_step) * TRAJECTORY_DT
		var exit_time: float = float(exit_step) * TRAJECTORY_DT
		result.append({
			"kart": other,
			"gap": gap,
			"closing": own_v[enter_step] - other_v[enter_step],
			"speed": own_v[enter_step],
			"enter": enter_time,
			"exit": exit_time,
			"v": _predicted_lateral(other, (enter_time + exit_time) * 0.5),
			"clearance": sim._overtaking._pass_clearance(kart, other),
		})
	if result.size() > 1:
		result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["enter"]) < float(b["enter"]))
	return result


## Skips whole blocks that cannot reach the threshold; this relies on travelled distances never decreasing.
func _first_step_within(centre_delta: float, half_sum: float, other_s: PackedFloat32Array, own_s: PackedFloat32Array, from_step: int, last_step: int, threshold: float) -> int:
	var step: int = from_step
	while step <= last_step:
		var block_end: int = mini(step + SCAN_BLOCK - 1, last_step)
		if centre_delta + other_s[step] - own_s[block_end] - half_sum > threshold + UNREACHABLE_MARGIN:
			step = block_end + 1
			continue
		while step <= block_end:
			if centre_delta + other_s[step] - own_s[step] - half_sum <= threshold:
				return step
			step += 1
	return -1


func _predicted_lateral(other: Kart, seconds: float) -> float:
	var future_distance: float = other.body_distance_along_track + other.guide_speed * seconds
	var target_v: float = other.target_v
	if other.state == GuideState.CRUISE:
		target_v = sim.cruise_line_v(other, future_distance) + float(sim._defense_offsets.get(other, 0.0))
	return move_toward(other.body_lateral_offset, target_v, _lateral_rate(other.guide_speed) * maxf(seconds - BODY_LATERAL_DEAD_TIME, 0.0))


func _group_obstacles(obstacles: Array[Dictionary]) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	for obstacle in obstacles:
		if not groups.is_empty() and float(obstacle["enter"]) < float(groups[groups.size() - 1]["exit"]):
			var last: Dictionary = groups[groups.size() - 1]
			(last["obstacles"] as Array).append(obstacle)
			last["exit"] = maxf(float(last["exit"]), float(obstacle["exit"]))
		else:
			groups.append({"enter": float(obstacle["enter"]), "exit": float(obstacle["exit"]), "speed": float(obstacle["speed"]), "obstacles": [obstacle]})
	return groups


func _lane_grid(kart: Kart, slice: TrackSlice) -> PackedFloat32Array:
	var bounds: Vector2 = sim._overtaking._pass_lane_bounds(slice, kart)
	var lanes := PackedFloat32Array()
	if bounds.y <= bounds.x:
		return lanes
	for lane_index in range(LANE_CANDIDATES):
		lanes.append(lerpf(bounds.x, bounds.y, float(lane_index) / float(LANE_CANDIDATES - 1)))
	lanes.append(clampf(kart.body_lateral_offset, bounds.x, bounds.y))
	lanes.sort()
	return lanes


func _free_lanes(kart: Kart, group: Dictionary, lanes: PackedFloat32Array, preferred_v: float) -> Array:
	var obstacles: Array = group["obstacles"]
	var laterals := PackedFloat64Array()
	var clearances := PackedFloat64Array()
	for obstacle: Dictionary in obstacles:
		laterals.append(obstacle["v"])
		clearances.append(obstacle["clearance"])
	var other: Kart = (obstacles[0] as Dictionary)["kart"]
	var slice: TrackSlice = sim.get_slice_at_distance(other.body_distance_along_track)
	var bounds := Vector2(-INF, INF)
	if slice != null:
		bounds = sim._overtaking._pass_lane_bounds(slice, kart)
	var indices := PackedInt32Array()
	var preferences := PackedFloat64Array()
	for lane_index in range(lanes.size()):
		var lane_v: float = lanes[lane_index]
		if lane_v < bounds.x or lane_v > bounds.y:
			continue
		var is_free: bool = true
		var tightest: float = 0.0
		for obstacle_index in range(laterals.size()):
			var separation: float = absf(lane_v - laterals[obstacle_index])
			if separation < clearances[obstacle_index]:
				is_free = false
				break
			tightest = maxf(tightest, clearances[obstacle_index] + COMFORT_MARGIN - separation)
		if is_free:
			indices.append(lane_index)
			preferences.append(absf(lane_v - preferred_v) * PREFERRED_LANE_COST + tightest * COMFORT_COST)
	return [indices, preferences]


func _reach(speed: float, seconds: float) -> float:
	return _lateral_rate(speed) * maxf(seconds - BODY_LATERAL_DEAD_TIME, 0.0)


func _solve(kart: Kart, groups: Array[Dictionary], lanes: PackedFloat32Array, preferred_v: float) -> Dictionary:
	var lane_count: int = lanes.size()
	var group_count: int = groups.size()
	var body_v: float = kart.body_lateral_offset
	var previous_cost := PackedFloat32Array()
	previous_cost.resize(lane_count)
	var previous_open := PackedInt32Array()
	var parents: Array[PackedInt32Array] = []
	var previous_exit: float = 0.0
	for group_index in range(group_count):
		var group: Dictionary = groups[group_index]
		var reach: float = _reach(float(group["speed"]), float(group["enter"]) - previous_exit)
		var cost := PackedFloat32Array()
		cost.resize(lane_count)
		cost.fill(INF)
		var parent := PackedInt32Array()
		parent.resize(lane_count)
		parent.fill(-1)
		var open := PackedInt32Array()
		var free: Array = _free_lanes(kart, group, lanes, preferred_v)
		var free_indices: PackedInt32Array = free[0]
		var preferences: PackedFloat64Array = free[1]
		for free_index in range(free_indices.size()):
			var lane_index: int = free_indices[free_index]
			var lane_v: float = lanes[lane_index]
			if group_index == 0:
				var first_shift: float = absf(lane_v - body_v)
				if first_shift <= reach + 0.01:
					cost[lane_index] = first_shift * LANE_CHANGE_COST + preferences[free_index]
					open.append(lane_index)
				continue
			var best: float = INF
			var best_parent: int = -1
			for from_index in previous_open:
				var shift: float = absf(lane_v - lanes[from_index])
				if shift > reach + 0.01:
					continue
				var total: float = previous_cost[from_index] + shift * LANE_CHANGE_COST
				if total < best:
					best = total
					best_parent = from_index
			if best_parent >= 0:
				cost[lane_index] = best + preferences[free_index]
				parent[lane_index] = best_parent
				open.append(lane_index)
		if open.is_empty():
			var details: Dictionary = {}
			if collect_failure_details:
				details = _failure_reason(kart, group, lanes, free_indices, previous_open, reach, group_index)
			return {"feasible": false, "failed_group": group_index, "fail": details}
		parents.append(parent)
		previous_cost = cost
		previous_open = open
		previous_exit = float(group["exit"])
	var best_end: int = 0
	for lane_index in range(lane_count):
		if previous_cost[lane_index] < previous_cost[best_end]:
			best_end = lane_index
	var chosen := PackedFloat32Array()
	chosen.resize(group_count)
	var cursor: int = best_end
	for group_index in range(group_count - 1, -1, -1):
		chosen[group_index] = lanes[cursor]
		cursor = parents[group_index][cursor]
	return {"feasible": true, "lanes": chosen}


func _failure_reason(kart: Kart, group: Dictionary, lanes: PackedFloat32Array, free_indices: PackedInt32Array, previous_open: PackedInt32Array, reach: float, group_index: int) -> Dictionary:
	var need: float = INF
	for lane_index in free_indices:
		if group_index == 0:
			need = minf(need, absf(lanes[lane_index] - kart.body_lateral_offset))
			continue
		for from_index in previous_open:
			need = minf(need, absf(lanes[lane_index] - lanes[from_index]))
	return {"reason": "blocked" if free_indices.is_empty() else "reach", "group": group_index, "obstacles": (group["obstacles"] as Array).size(), "free_lanes": free_indices.size(), "need": need, "have": reach}


func _brake_cap(kart: Kart, blocker: Dictionary) -> float:
	var other: Kart = blocker["kart"]
	var braking: float = maxf(sim._guide._eff_braking(kart), 1.0)
	var usable_gap: float = maxf(float(blocker["gap"]) - BRAKE_SAFETY_GAP, 0.0)
	return other.guide_speed + sqrt(2.0 * braking * usable_gap)
