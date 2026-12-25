extends Node

const WATCHDOG_SECONDS: float = 280.0
const WINDOW_SIM_SECONDS: float = 300.0
const TIME_SCALE: float = 4.0
const WORST_LINE_LIMIT: int = 8
const SAMPLE_LIMIT: int = 30
const CLEAR_SLOW_LINE_LIMIT: int = 40
const SAMPLE_INTERVAL_SECONDS: float = 3.0
const LEASH_FULL_DISTANCE: float = 70.0
const LEASH_PAUSE_DISTANCE: float = 95.0
const LEASH_RAMP_LENGTH: float = 25.0
const SAMPLED_EPISODES: int = 2
const SPAWN_CLASSES: Array[StringName] = [&"JunkKart", &"RentalKart", &"RentalKart", &"SportKart", &"GT4", &"Formula4"]
const TRACKED_STATES: Array[int] = [
	GameEnums.GuideState.FOLLOW,
	GameEnums.GuideState.PASS_SETUP,
	GameEnums.GuideState.PASS_COMMIT,
]

var _simulator: RaceSimulator = null
var _driving: bool = false
var _accumulator: float = 0.0
var _measuring: bool = false
var _sim_time: float = 0.0
var _open: Dictionary = {}
var _done: Array[Dictionary] = []
var _completed_this_step: Dictionary = {}
var _frame_acc: Dictionary = {}
var _prev_state: Dictionary = {}
var _prev_side: Dictionary = {}
var _transitions: Dictionary = {}
var _setup_lat_speeds: Array[float] = []
var _leash_frames: int = 0
var _leash_active_frames: int = 0
var _leash_factor_sum: float = 0.0
var _clear_slow_frames: int = 0
var _clear_slow_leash_frames: int = 0
var _leash_by_state: Dictionary = {}
var _prev_capped: Dictionary = {}
var _cap_toggles: int = 0
var _cap_tracked_seconds: float = 0.0
var _clear_slow_lines: Array[String] = []
var _clear_slow_last: Dictionary = {}
var _overlap_frames: int = 0
var _overlap_onsets: int = 0
var _overlap_active: Dictionary = {}
var _third_frames: int = 0
var _third_onsets: int = 0
var _third_active: Dictionary = {}
var _third_by_state: Dictionary = {}
var _third_by_rel: Dictionary = {}
var _third_lines: int = 0


func _ready() -> void:
	seed(20261220)
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void:
		print("SLOWDIAG WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	await get_tree().create_timer(0.5).timeout
	var track: Node = _find_by_script(main, "Track.gd")
	_simulator = track.get("simulator") as RaceSimulator
	if _simulator == null:
		print("SLOWDIAG ERROR no simulator")
		get_tree().quit()
		return
	_simulator.set_process(false)
	_simulator.time_scale = TIME_SCALE
	_driving = true
	GameEvents.OvertakeCompleted.connect(func(passing: Node2D, passed: Node2D) -> void: _completed_this_step[passing] = passed)
	for class_id in SPAWN_CLASSES.slice(1):
		GameEvents.IncreaseCarAmountForClass.emit(1, class_id)
	var spawn_wait: float = 0.0
	while _simulator.karts.size() < SPAWN_CLASSES.size() and spawn_wait < 30.0:
		await get_tree().create_timer(0.25).timeout
		spawn_wait += 0.25
	await get_tree().create_timer(2.0).timeout
	_simulator.set_mistakes_enabled(false)
	var roster: Array[String] = []
	for kart in _simulator.karts:
		roster.append(_kart_name(kart))
	print("SLOWDIAG start roster=", roster, " scale=", snappedf(_simulator.kart_width_scale, 0.001), " sim_seconds=", WINDOW_SIM_SECONDS)
	_measuring = true
	while _sim_time < WINDOW_SIM_SECONDS:
		await get_tree().process_frame
	_measuring = false
	for kart in _open.keys():
		_close_episode(kart, "window_end")
	_print_report()
	print("SLOWDIAG ALL DONE")
	get_tree().quit()


func _process(delta: float) -> void:
	if not _driving or _simulator == null:
		return
	_accumulator += delta * _simulator.time_scale
	var steps: int = 0
	while _accumulator >= RaceSimulator.FIXED_DT and steps < RaceSimulator.MAX_STEPS_PER_FRAME:
		_completed_this_step.clear()
		_simulator._step_guide(RaceSimulator.FIXED_DT)
		_simulator._step_body(RaceSimulator.FIXED_DT)
		if _measuring:
			_count_overlaps()
		_simulator._resolve_bumps()
		if _measuring:
			_sim_time += RaceSimulator.FIXED_DT
			_observe(RaceSimulator.FIXED_DT)
		_accumulator -= RaceSimulator.FIXED_DT
		steps += 1
	if steps >= RaceSimulator.MAX_STEPS_PER_FRAME and _accumulator >= RaceSimulator.FIXED_DT:
		_accumulator = fposmod(_accumulator, RaceSimulator.FIXED_DT)


func _count_overlaps() -> void:
	for kart in _simulator.karts:
		if kart == null or kart.pass_target == null or not is_instance_valid(kart.pass_target):
			continue
		var leader: Kart = kart.pass_target
		var half_k: Vector2 = _simulator._kart_half_extents(kart)
		var half_l: Vector2 = _simulator._kart_half_extents(leader)
		var along: float = absf(_simulator._nearest_lap_delta(kart.body_distance_along_track, leader.body_distance_along_track))
		var across: float = absf(kart.body_lateral_offset - leader.body_lateral_offset)
		var overlapping: bool = along < half_k.x + half_l.x and across < half_k.y + half_l.y
		if overlapping:
			_overlap_frames += 1
			if not _overlap_active.get(kart, false):
				_overlap_onsets += 1
		_overlap_active[kart] = overlapping
	_count_third_kart_overlaps()


func _count_third_kart_overlaps() -> void:
	for kart in _simulator.karts:
		if kart == null or kart.state == GameEnums.GuideState.CRUISE:
			continue
		if kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP or kart.state == GameEnums.GuideState.PIT_EXIT:
			continue
		var half_k: Vector2 = _simulator._kart_half_extents(kart)
		for other in _simulator.karts:
			if other == null or other == kart or other == kart.pass_target:
				continue
			var half_o: Vector2 = _simulator._kart_half_extents(other)
			var along: float = absf(_simulator._nearest_lap_delta(kart.body_distance_along_track, other.body_distance_along_track))
			var across: float = absf(kart.body_lateral_offset - other.body_lateral_offset)
			var overlapping: bool = along < half_k.x + half_o.x and across < half_k.y + half_o.y
			var key: String = str(kart.get_instance_id()) + ":" + str(other.get_instance_id())
			if overlapping:
				_third_frames += 1
				if not _third_active.get(key, false):
					_third_onsets += 1
					var state_name: String = str(GameEnums.GuideState.keys()[kart.state])
					_third_by_state[state_name] = int(_third_by_state.get(state_name, 0)) + 1
					var rel: float = _simulator._nearest_lap_delta(kart.body_distance_along_track, other.body_distance_along_track)
					var rel_name: String = "ahead" if rel > half_k.x else ("behind" if rel < -half_k.x else "alongside")
					_third_by_rel[rel_name] = int(_third_by_rel.get(rel_name, 0)) + 1
					if _third_lines < 14:
						_third_lines += 1
						var leader_gap: float = 9999.0
						if kart.pass_target != null and is_instance_valid(kart.pass_target):
							leader_gap = _simulator._nearest_lap_delta(kart.pass_target.body_distance_along_track, other.body_distance_along_track)
						print("SLOWDIAG third ", state_name, " ", _kart_name(kart), " hit ", _kart_name(other), "(", other.state, ") rel=", snappedf(rel, 1.0), " ", rel_name, " other_vs_leader=", snappedf(leader_gap, 1.0), " lat k/o=", snappedf(kart.body_lateral_offset, 1.0), "/", snappedf(other.body_lateral_offset, 1.0), " side=", kart.chosen_pass_side, " tgt=", kart.pass_target != null)
			_third_active[key] = overlapping


func _kart_name(kart: Kart) -> String:
	var index: int = _simulator.karts.find(kart)
	var class_text: String = "none" if kart.vehicle_class == null else String(kart.vehicle_class.class_id)
	return "%d:%s" % [index, class_text]


func _class_text(kart: Kart) -> String:
	return "none" if kart.vehicle_class == null else String(kart.vehicle_class.class_id)


func _state_name(value: int) -> String:
	var key: Variant = GameEnums.GuideState.find_key(value)
	return str(key) if key != null else str(value)


func _observe(dt: float) -> void:
	for kart in _simulator.karts:
		if kart == null:
			continue
		var leader: Kart = null
		if kart.pass_target != null and is_instance_valid(kart.pass_target):
			leader = kart.pass_target
		var tracked: bool = leader != null and TRACKED_STATES.has(int(kart.state))
		_count_transitions(kart, tracked)
		_sample_leash(kart)
		if _open.has(kart):
			var episode: Dictionary = _open[kart]
			if not tracked:
				var reason: String = "completed" if _completed_this_step.has(kart) else _state_name(int(kart.state))
				_close_episode(kart, reason)
			elif episode["leader"] != leader:
				_close_episode(kart, "target_changed")
		if tracked and not _open.has(kart):
			_open_episode(kart, leader)
		if tracked:
			_update_episode(kart, leader, dt)


func _sample_leash(kart: Kart) -> void:
	var key: String = _state_name(int(kart.state))
	if not _leash_by_state.has(key):
		_leash_by_state[key] = {"frames": 0.0, "factor": 0.0, "dist": 0.0, "active": 0.0, "guide_v": 0.0, "body_v": 0.0, "lead": 0.0}
	var entry: Dictionary = _leash_by_state[key]
	var distance: float = kart.position.distance_to(_simulator.get_guide_world_pos(kart))
	var factor: float = 1.0
	if distance > LEASH_FULL_DISTANCE:
		factor = clampf((LEASH_PAUSE_DISTANCE - distance) / LEASH_RAMP_LENGTH, 0.0, 1.0)
	entry["frames"] += 1.0
	entry["factor"] += factor
	entry["dist"] += distance
	entry["guide_v"] += kart.guide_speed
	entry["body_v"] += kart.velocity.length()
	entry["lead"] += _simulator._nearest_lap_delta(kart.body_distance_along_track, kart.distance_along_track)
	if factor < 0.99:
		entry["active"] += 1.0


func _count_transitions(kart: Kart, tracked: bool) -> void:
	var state_now: int = int(kart.state) if tracked else -1
	var side_now: float = kart.chosen_pass_side if tracked else 0.0
	if _prev_state.has(kart):
		var state_before: int = int(_prev_state[kart])
		if state_before != state_now and state_before != -1 and state_now != -1:
			var key: String = "%s->%s" % [_state_name(state_before), _state_name(state_now)]
			_transitions[key] = int(_transitions.get(key, 0)) + 1
		if state_before == GameEnums.GuideState.PASS_COMMIT and state_now == -1 and not _completed_this_step.has(kart):
			_transitions["COMMIT->left_tracking_not_completed"] = int(_transitions.get("COMMIT->left_tracking_not_completed", 0)) + 1
		if state_before == state_now and state_now == GameEnums.GuideState.PASS_SETUP and float(_prev_side[kart]) != side_now and float(_prev_side[kart]) != 0.0:
			_transitions["side_flip_inside_SETUP"] = int(_transitions.get("side_flip_inside_SETUP", 0)) + 1
	_prev_state[kart] = state_now
	_prev_side[kart] = side_now


func _open_episode(kart: Kart, leader: Kart) -> void:
	_open[kart] = {
		"kart": kart,
		"leader": leader,
		"pair": "%s>%s" % [_class_text(kart), _class_text(leader)],
		"t0": _sim_time,
		"dur": 0.0,
		"state_time": {},
		"cap_time": 0.0,
		"loss": 0.0,
		"straight_time": 0.0,
		"blockers": {},
		"bands": {},
		"samples": [],
		"start_straight": _is_straight(kart),
		"end_reason": "",
	}


func _is_straight(kart: Kart) -> bool:
	var here: TrackSlice = _simulator._slice_at_offset(kart, 0.0)
	var ahead: TrackSlice = _simulator._slice_at_offset(kart, RaceSimulator.CORNER_SCORE_SLICE_OFFSET_DISTANCE)
	if here == null or ahead == null:
		return false
	return absf(here.curvature) <= RaceSimulator.CORNER_CURVATURE_EPSILON and absf(ahead.curvature) <= RaceSimulator.CORNER_CURVATURE_EPSILON


func _log_clear_slow(kart: Kart, leader: Kart, free_speed: float) -> void:
	if _clear_slow_lines.size() >= CLEAR_SLOW_LINE_LIMIT:
		return
	var last: float = float(_clear_slow_last.get(kart, -10.0))
	if _sim_time - last < 0.5:
		return
	_clear_slow_last[kart] = _sim_time
	var here: TrackSlice = _simulator._slice_at_offset(kart, 0.0)
	_clear_slow_lines.append("t=%.1f %s>%s %s curv=%.4f kb_v=%.0f kg_v=%.0f desired=%.0f free=%.0f top=%.0f leader_b_v=%.0f body_gap=%.0f bsep=%.1f req=%.1f lat_v=%.1f surface=%s" % [
		_sim_time, _kart_name(kart), _kart_name(leader), _state_name(int(kart.state)),
		0.0 if here == null else here.curvature,
		kart.velocity.length(), kart.guide_speed, _simulator._desired_speed(kart), free_speed, _simulator._eff_top_speed(kart),
		leader.velocity.length(), _simulator._body_gap_ahead(kart, leader),
		absf(kart.body_lateral_offset - leader.body_lateral_offset), _simulator._pass_clearance(kart, leader),
		kart.lateral_offset, str(kart.surface),
	])


func _curvature_band(curvature: float) -> String:
	if curvature < 0.001:
		return "a_lt0.001"
	if curvature < 0.004:
		return "b_0.001-0.004"
	if curvature < 0.01:
		return "c_0.004-0.01"
	return "d_ge0.01"


func _free_speed(kart: Kart) -> float:
	var free: float = _simulator._eff_top_speed(kart)
	var lookahead: TrackSlice = _simulator._lookahead_slice(kart)
	if lookahead != null:
		var grip_scale: float = sqrt(clampf(_simulator._eff_grip(kart) / RaceSimulator.REFERENCE_GRIP_STAT, 0.5, 2.0))
		free = minf(free, lookahead.target_speed * grip_scale * kart.corner_speed_factor * kart.corner_confidence * kart.form_factor * kart.boost_multiplier)
	return free


func _cap_active(kart: Kart, leader: Kart) -> bool:
	return _simulator._follow_cap_applies(kart, leader)


func _blocker_reason(kart: Kart, leader: Kart) -> String:
	var required: float = _simulator._pass_clearance(kart, leader)
	var guide_sep: float = absf(kart.lateral_offset - leader.lateral_offset)
	var body_sep: float = absf(kart.body_lateral_offset - leader.body_lateral_offset)
	var body_gap: float = _simulator._body_gap_ahead(kart, leader)
	match int(kart.state):
		GameEnums.GuideState.FOLLOW:
			var gap_too_big: bool = body_gap >= _simulator._overtaking._pull_out_distance(kart, leader)
			var overlaps: bool = absf(kart.lateral_offset - leader.lateral_offset) < _simulator._pair_width(kart, leader) * RaceSimulator.LATERAL_OVERLAP_FACTOR
			if gap_too_big and not overlaps:
				return "follow_gap_big_and_not_aligned"
			if gap_too_big:
				return "follow_gap_over_pull_out"
			if not overlaps:
				return "follow_not_laterally_aligned"
			if not _simulator._overtaking._reaches_leader_before_corner(kart, leader, 1.0):
				return "follow_waiting_for_corner"
			return "follow_ready_next_tick"
		GameEnums.GuideState.PASS_SETUP:
			if guide_sep < required:
				return "setup_guide_lane_not_reached"
			if body_sep < required:
				return "setup_body_lagging_guide"
			return "setup_clear_not_committed"
		_:
			if body_sep < required:
				return "commit_body_not_clear"
			return "commit_clear"


func _update_episode(kart: Kart, leader: Kart, dt: float) -> void:
	var episode: Dictionary = _open[kart]
	episode["dur"] += dt
	var state_name: String = _state_name(int(kart.state))
	var state_time: Dictionary = episode["state_time"]
	state_time[state_name] = float(state_time.get(state_name, 0.0)) + dt
	if _is_straight(kart):
		episode["straight_time"] += dt
	var here: TrackSlice = _simulator._slice_at_offset(kart, 0.0)
	if here != null:
		var band: String = _curvature_band(absf(here.curvature))
		var bands: Dictionary = episode["bands"]
		bands[band] = float(bands.get(band, 0.0)) + dt
	var capped: bool = _cap_active(kart, leader)
	if _prev_capped.has(kart) and bool(_prev_capped[kart]) != capped and int(kart.state) != GameEnums.GuideState.FOLLOW:
		_cap_toggles += 1
	_prev_capped[kart] = capped
	_cap_tracked_seconds += dt
	var category: String = "not_capped_" + state_name
	if capped:
		episode["cap_time"] += dt
		category = _blocker_reason(kart, leader)
		var blockers: Dictionary = episode["blockers"]
		blockers[category] = float(blockers.get(category, 0.0)) + dt
	var free_speed: float = _free_speed(kart)
	episode["loss"] += maxf(free_speed - kart.velocity.length(), 0.0) * dt
	var ratio: float = clampf(kart.velocity.length() / maxf(free_speed, 1.0), 0.0, 1.5)
	episode["ratio_sum"] = float(episode.get("ratio_sum", 0.0)) + ratio * dt
	episode["min_ratio"] = minf(float(episode.get("min_ratio", 9.0)), ratio)
	if int(kart.state) == GameEnums.GuideState.PASS_SETUP:
		episode["setup_ratio_sum"] = float(episode.get("setup_ratio_sum", 0.0)) + ratio * dt
		episode["setup_time"] = float(episode.get("setup_time", 0.0)) + dt
	_record_frame(episode, kart, leader, category, free_speed, dt)


func _record_frame(episode: Dictionary, kart: Kart, leader: Kart, category: String, free_speed: float, dt: float) -> void:
	var lap: float = _simulator.lap_length
	if category.begins_with("not_capped_") and not category.ends_with("FOLLOW") and kart.velocity.length() < free_speed * 0.85:
		category = "clear_but_slow_" + _state_name(int(kart.state))
		_log_clear_slow(kart, leader, free_speed)
	var guide_gap: float = fposmod(leader.distance_along_track - kart.distance_along_track, lap)
	var body_gap: float = _simulator._body_gap_ahead(kart, leader)
	var leader_body_speed: float = leader.velocity.length()
	var cap_speed: float = leader_body_speed + clampf(body_gap - RaceSimulator.FOLLOW_CAP_MIN_GAP, -RaceSimulator.FOLLOW_CAP_MAX_EXTRA_GAP, RaceSimulator.FOLLOW_CAP_MAX_EXTRA_GAP) * RaceSimulator.FOLLOW_CAP_RATE
	var guide_sep: float = absf(kart.lateral_offset - leader.lateral_offset)
	var body_sep: float = absf(kart.body_lateral_offset - leader.body_lateral_offset)
	var guide_gap_rate: float = 0.0
	var body_gap_rate: float = 0.0
	var guide_lat_speed: float = 0.0
	var leader_lat_speed: float = 0.0
	if episode.has("prev_guide_gap"):
		guide_gap_rate = (guide_gap - float(episode["prev_guide_gap"])) / dt
		body_gap_rate = (body_gap - float(episode["prev_body_gap"])) / dt
		guide_lat_speed = absf(kart.lateral_offset - float(episode["prev_lat"])) / dt
		leader_lat_speed = absf(leader.lateral_offset - float(episode["prev_leader_lat"])) / dt
	episode["prev_leader_lat"] = leader.lateral_offset
	episode["prev_guide_gap"] = guide_gap
	episode["prev_body_gap"] = body_gap
	episode["prev_lat"] = kart.lateral_offset
	var leash_distance: float = kart.position.distance_to(_simulator.get_guide_world_pos(kart))
	var leash_factor: float = 1.0
	if leash_distance > LEASH_FULL_DISTANCE:
		leash_factor = clampf((LEASH_PAUSE_DISTANCE - leash_distance) / LEASH_RAMP_LENGTH, 0.0, 1.0)
	var metrics: Dictionary = {
		"leash_dist": leash_distance,
		"leash_factor": leash_factor,
		"kart_guide_v": kart.guide_speed,
		"kart_body_v": kart.velocity.length(),
		"leader_guide_v": leader.guide_speed,
		"leader_body_v": leader_body_speed,
		"free_v": free_speed,
		"desired_v": _simulator._desired_speed(kart),
		"cap_v": cap_speed,
		"guide_gap": guide_gap,
		"body_gap": body_gap,
		"guide_gap_rate": guide_gap_rate,
		"body_gap_rate": body_gap_rate,
		"kart_guide_lead": _simulator._nearest_lap_delta(kart.body_distance_along_track, kart.distance_along_track),
		"leader_guide_lead": _simulator._nearest_lap_delta(leader.body_distance_along_track, leader.distance_along_track),
		"lane_err": absf(kart.lateral_offset - kart.target_v),
		"guide_lat_speed": guide_lat_speed,
		"leader_lat_speed": leader_lat_speed,
		"body_lat_lag": absf(kart.body_lateral_offset - kart.lateral_offset),
		"guide_sep": guide_sep,
		"body_sep": body_sep,
		"required_sep": _simulator._pass_clearance(kart, leader),
	}
	if int(kart.state) == GameEnums.GuideState.PASS_SETUP:
		_setup_lat_speeds.append(guide_lat_speed)
	if int(kart.state) != GameEnums.GuideState.FOLLOW:
		_leash_frames += 1
		if leash_factor < 0.99:
			_leash_active_frames += 1
			_leash_factor_sum += leash_factor
		if category.begins_with("clear_but_slow_"):
			_clear_slow_frames += 1
			if leash_factor < 0.99:
				_clear_slow_leash_frames += 1
	if not _frame_acc.has(category):
		_frame_acc[category] = {"_t": 0.0}
	var entry: Dictionary = _frame_acc[category]
	entry["_t"] = float(entry["_t"]) + dt
	for key in metrics.keys():
		entry[key] = float(entry.get(key, 0.0)) + float(metrics[key]) * dt
	var second: int = int(float(episode["dur"]) / SAMPLE_INTERVAL_SECONDS) * int(SAMPLE_INTERVAL_SECONDS)
	if second != int(episode.get("last_sample_second", -1)):
		episode["last_sample_second"] = second
		var samples: Array = episode["samples"]
		if samples.size() < SAMPLE_LIMIT:
			var here: TrackSlice = _simulator._slice_at_offset(kart, 0.0)
			var lane_slice: TrackSlice = _simulator._slice_at_offset(leader, RaceSimulator.LANE_SCORE_SLICE_OFFSET_DISTANCE)
			var lane_v: float = 0.0
			var bounds: Vector2 = Vector2.ZERO
			if lane_slice != null:
				lane_v = _simulator._pass_lane_v(kart, leader, lane_slice, kart.chosen_pass_side)
				bounds = _simulator._pass_lane_bounds(lane_slice, kart)
			samples.append("t+%ds %s cat=%s curv=%.4f side=%+.0f lat=%.1f tgt_v=%.1f lane_v=%.1f bounds=[%.1f,%.1f] leader_lat=%.1f gg=%.0f(%+.0f/s) bg=%.0f(%+.0f/s) kg_v=%.0f kb_v=%.0f lg_v=%.0f lb_v=%.0f free=%.0f des=%.0f cap=%.0f lane_err=%.1f gsep=%.1f bsep=%.1f req=%.1f" % [
				second, _state_name(int(kart.state)), category, 0.0 if here == null else here.curvature,
				kart.chosen_pass_side, kart.lateral_offset, kart.target_v, lane_v, bounds.x, bounds.y, leader.lateral_offset,
				guide_gap, guide_gap_rate, body_gap, body_gap_rate,
				kart.guide_speed, kart.velocity.length(), leader.guide_speed, leader_body_speed, free_speed, _simulator._desired_speed(kart), cap_speed,
				absf(kart.lateral_offset - kart.target_v), guide_sep, body_sep, _simulator._pass_clearance(kart, leader),
			])


func _close_episode(kart: Kart, reason: String) -> void:
	var episode: Dictionary = _open[kart]
	episode["end_reason"] = reason
	_open.erase(kart)
	_done.append(episode)


func _percentile(values: Array[float], fraction: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	return sorted[mini(int(floor(fraction * float(sorted.size() - 1) + 0.5)), sorted.size() - 1)]


func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for value in values:
		total += value
	return total / float(values.size())


func _print_report() -> void:
	print("SLOWDIAG episodes=", _done.size())
	var by_pair: Dictionary = {}
	var by_terrain: Dictionary = {"straight": [], "corner": []}
	for episode in _done:
		var pair: String = episode["pair"]
		if not by_pair.has(pair):
			by_pair[pair] = []
		(by_pair[pair] as Array).append(episode)
		var terrain: String = "straight" if bool(episode["start_straight"]) else "corner"
		(by_terrain[terrain] as Array).append(episode)
	_print_group("ALL", _done)
	for pair in by_pair.keys():
		_print_group("pair " + String(pair), by_pair[pair])
	for terrain in by_terrain.keys():
		_print_group("start_on_" + String(terrain), by_terrain[terrain])
	var blocker_totals: Dictionary = {}
	var state_totals: Dictionary = {}
	for episode in _done:
		for key in (episode["blockers"] as Dictionary).keys():
			blocker_totals[key] = float(blocker_totals.get(key, 0.0)) + float(episode["blockers"][key])
		for key in (episode["state_time"] as Dictionary).keys():
			state_totals[key] = float(state_totals.get(key, 0.0)) + float(episode["state_time"][key])
	var band_totals: Dictionary = {}
	for episode in _done:
		for key in (episode["bands"] as Dictionary).keys():
			band_totals[key] = float(band_totals.get(key, 0.0)) + float(episode["bands"][key])
	var track_bands: Dictionary = {}
	for slice in _simulator.slices:
		var band: String = _curvature_band(absf(slice.curvature))
		track_bands[band] = int(track_bands.get(band, 0)) + 1
	print("SLOWDIAG track_slices_by_curvature_band=", track_bands)
	print("SLOWDIAG episode_seconds_by_curvature_band=", _rounded(band_totals))
	print("SLOWDIAG leash setup_or_commit_frames=%d leash_active=%d (%.1f%%) mean_factor_when_active=%.2f | clear_but_slow_frames=%d of_which_leash_active=%d (%.0f%%)" % [
		_leash_frames, _leash_active_frames, 100.0 * float(_leash_active_frames) / maxf(float(_leash_frames), 1.0),
		_leash_factor_sum / maxf(float(_leash_active_frames), 1.0),
		_clear_slow_frames, _clear_slow_leash_frames, 100.0 * float(_clear_slow_leash_frames) / maxf(float(_clear_slow_frames), 1.0),
	])
	for state_key in _leash_by_state.keys():
		var entry: Dictionary = _leash_by_state[state_key]
		var frames: float = maxf(float(entry["frames"]), 1.0)
		print("SLOWDIAG leash_by_state %s frames=%d active=%.0f%% mean_factor=%.2f mean_dist=%.0f guide_v=%.0f body_v=%.0f guide_lead_along=%.0f" % [
			state_key, int(entry["frames"]), 100.0 * float(entry["active"]) / frames, float(entry["factor"]) / frames,
			float(entry["dist"]) / frames, float(entry["guide_v"]) / frames, float(entry["body_v"]) / frames, float(entry["lead"]) / frames,
		])
	print("SLOWDIAG cap_toggles=%d tracked_kart_seconds=%.0f per_kart_second=%.3f" % [_cap_toggles, _cap_tracked_seconds, float(_cap_toggles) / maxf(_cap_tracked_seconds, 1.0)])
	print("SLOWDIAG transitions=", _transitions)
	print("SLOWDIAG box_overlap onsets=", _overlap_onsets, " frames=", _overlap_frames)
	print("SLOWDIAG third_kart_overlap onsets=", _third_onsets, " frames=", _third_frames, " by_state=", _third_by_state, " by_rel=", _third_by_rel)
	print("SLOWDIAG setup_guide_lat_speed mean=%.0f p90=%.0f p99=%.0f max=%.0f frames=%d" % [_mean(_setup_lat_speeds), _percentile(_setup_lat_speeds, 0.9), _percentile(_setup_lat_speeds, 0.99), _percentile(_setup_lat_speeds, 1.0), _setup_lat_speeds.size()])
	print("SLOWDIAG total_state_seconds=", _rounded(state_totals))
	print("SLOWDIAG total_cap_blocker_seconds=", _rounded(blocker_totals))
	for category in _frame_acc.keys():
		var entry: Dictionary = _frame_acc[category]
		var total: float = float(entry["_t"])
		if total < 0.5:
			continue
		var means: Dictionary = {}
		for key in entry.keys():
			if key != "_t":
				means[key] = snappedf(float(entry[key]) / total, 0.1)
		print("SLOWDIAG mean_by_category %s seconds=%.1f %s" % [category, total, means])
	var longest: Array[Dictionary] = _done.duplicate()
	longest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dur"]) > float(b["dur"]))
	for i in mini(SAMPLED_EPISODES, longest.size()):
		var episode: Dictionary = longest[i]
		print("SLOWDIAG longest_episode %s>%s t0=%.1f dur=%.1f end=%s" % [_kart_name(episode["kart"]), _kart_name(episode["leader"]), float(episode["t0"]), float(episode["dur"]), String(episode["end_reason"])])
		for line in episode["samples"]:
			print("SLOWDIAG   ", line)
	var worst: Array[Dictionary] = _done.duplicate()
	worst.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["loss"]) > float(b["loss"]))
	for i in mini(WORST_LINE_LIMIT, worst.size()):
		var episode: Dictionary = worst[i]
		print("SLOWDIAG worst t0=%.1f %s>%s dur=%.1f loss=%.0fpx cap=%.1f straight=%.1f end=%s bands=%s states=%s blockers=%s" % [
			float(episode["t0"]),
			_kart_name(episode["kart"]), _kart_name(episode["leader"]),
			float(episode["dur"]), float(episode["loss"]), float(episode["cap_time"]), float(episode["straight_time"]),
			String(episode["end_reason"]), _rounded(episode["bands"]), _rounded(episode["state_time"]), _rounded(episode["blockers"]),
		])


func _print_group(label: String, episodes: Array) -> void:
	var durations: Array[float] = []
	var losses: Array[float] = []
	var cap_times: Array[float] = []
	var completed: int = 0
	var blockers: Dictionary = {}
	var states: Dictionary = {}
	var ratio_sum: float = 0.0
	var dur_sum: float = 0.0
	var setup_ratio_sum: float = 0.0
	var setup_time: float = 0.0
	var min_ratios: Array[float] = []
	for episode in episodes:
		ratio_sum += float(episode.get("ratio_sum", 0.0))
		dur_sum += float(episode["dur"])
		setup_ratio_sum += float(episode.get("setup_ratio_sum", 0.0))
		setup_time += float(episode.get("setup_time", 0.0))
		min_ratios.append(float(episode.get("min_ratio", 1.0)))
		durations.append(float(episode["dur"]))
		losses.append(float(episode["loss"]))
		cap_times.append(float(episode["cap_time"]))
		if String(episode["end_reason"]) == "completed":
			completed += 1
		for key in (episode["blockers"] as Dictionary).keys():
			blockers[key] = float(blockers.get(key, 0.0)) + float(episode["blockers"][key])
		for key in (episode["state_time"] as Dictionary).keys():
			states[key] = float(states.get(key, 0.0)) + float(episode["state_time"][key])
	print("SLOWDIAG speed_ratio %s n=%d all_states=%.2f setup_only=%.2f min_per_episode mean=%.2f p10=%.2f lowest=%.2f" % [
		label, episodes.size(), ratio_sum / maxf(dur_sum, 0.001), setup_ratio_sum / maxf(setup_time, 0.001),
		_mean(min_ratios), _percentile(min_ratios, 0.1), _percentile(min_ratios, 0.0),
	])
	print("SLOWDIAG %s n=%d completed=%d dur mean=%.1f p50=%.1f p90=%.1f max=%.1f | loss mean=%.0fpx max=%.0fpx | cap mean=%.1fs | states=%s | blockers=%s" % [
		label, episodes.size(), completed,
		_mean(durations), _percentile(durations, 0.5), _percentile(durations, 0.9), _percentile(durations, 1.0),
		_mean(losses), _percentile(losses, 1.0), _mean(cap_times), _rounded(states), _rounded(blockers),
	])


func _rounded(source: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in source.keys():
		result[key] = snappedf(float(source[key]), 0.1)
	return result
