extends Node

const WATCHDOG_SECONDS: float = 240.0
const WINDOW_SIM_SECONDS: float = 150.0
const TIME_SCALE: float = 4.0
const FRAME_DT: float = 1.0 / 60.0
const DETAIL_LINE_LIMIT: int = 40
const SPAWN_CLASSES: Array[StringName] = [&"JunkKart", &"RentalKart", &"RentalKart", &"SportKart", &"GT4", &"Formula4"]

var _simulator: RaceSimulator = null
var _driving: bool = false
var _accumulator: float = 0.0
var _window_label: String = ""
var _window_sim_time: float = 0.0
var _stats: Dictionary = {}
var _reason_hist: Dictionary = {}
var _detail_lines: int = 0
var _completed_this_step: Dictionary = {}
var _no_lane_widths: Array[float] = []
var _no_lane_pair_widths: Array[float] = []
var _setup_entry_time: Dictionary = {}
var _completion_body_gaps: Array[float] = []
var _completion_bad_body: int = 0
var _completion_vs_spinning: int = 0
var _body_stats: Dictionary = {}
var _in_contact: Dictionary = {}
var _contact_lines: int = 0
const CONTACT_LINE_LIMIT: int = 40
var _commit_start_time: Dictionary = {}
var _commit_detail_lines: int = 0
const COMMIT_DETAIL_LIMIT: int = 24
var _setup_trace_bucket: Dictionary = {}
var _setup_trace_lines: int = 0
const SETUP_TRACE_SECONDS: float = 3.0
const SETUP_TRACE_LIMIT: int = 40


func _ready() -> void:
	seed(20261220)
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void:
		print("PASSDIAG WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _wait_frames(count: int) -> void:
	for frame_index in range(count):
		await get_tree().process_frame


func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null


func _run() -> void:
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	var track: Node = _find_by_script(main, "Track.gd")
	_simulator = track.get("simulator") as RaceSimulator
	if _simulator == null:
		print("PASSDIAG ERROR no simulator")
		get_tree().quit()
		return
	_simulator.set_process(false)
	_simulator.time_scale = TIME_SCALE
	_simulator.set_mistakes_enabled(false)
	_driving = true
	await _wait_frames(30)
	GameEvents.OvertakeCompleted.connect(_on_overtake_completed)
	print("PASSDIAG start track_index=", track.get("_current_track_index"), " procedural=", track.get("_procedural_active"), " lap=", snappedf(_simulator.lap_length, 0.1), " kart_width_scale=", snappedf(_simulator.kart_width_scale, 0.001), " mistakes=", _simulator.mistakes_enabled, " overtaking=", _simulator.overtaking_enabled, " time_scale=", TIME_SCALE)
	_print_usable_width_profile()
	for class_id in SPAWN_CLASSES.slice(1):
		GameEvents.IncreaseCarAmountForClass.emit(1, class_id)
	var spawn_frames: int = 0
	while _simulator.karts.size() < SPAWN_CLASSES.size() and spawn_frames < 1800:
		await _wait_frames(15)
		spawn_frames += 15
	await _wait_frames(120)
	var roster: Array[String] = []
	for kart in _simulator.karts:
		roster.append(_kart_name(kart))
	print("PASSDIAG roster=", roster)
	for kart in _simulator.karts:
		print("PASSDIAG fingerprint ", _kart_name(kart), " d=", snappedf(kart.distance_along_track, 0.01), " cc=", snappedf(kart.corner_confidence, 0.0001), " agg=", snappedf(kart.aggression, 0.0001))

	_simulator.set_mistakes_enabled(false)
	print("PASSDIAG mistakes ", _simulator.mistakes_enabled, " overtaking ", _simulator.overtaking_enabled)
	_begin_window("no_mistakes")
	while _window_sim_time < WINDOW_SIM_SECONDS:
		await get_tree().process_frame
	_end_window()
	print("PASSDIAG ALL DONE")
	get_tree().quit()


func _process(delta: float) -> void:
	if not _driving or _simulator == null:
		return
	_accumulator += FRAME_DT * _simulator.time_scale
	var steps: int = 0
	while _accumulator >= RaceSimulator.FIXED_DT and steps < RaceSimulator.MAX_STEPS_PER_FRAME:
		var snaps: Dictionary = _snapshot()
		_completed_this_step.clear()
		_simulator._step_guide(RaceSimulator.FIXED_DT)
		_simulator._step_body(RaceSimulator.FIXED_DT)
		if _window_label != "":
			_measure_pass_bodies()
		_simulator._resolve_bumps()
		if _window_label != "":
			_window_sim_time += RaceSimulator.FIXED_DT
			_analyse_step(snaps)
		_accumulator -= RaceSimulator.FIXED_DT
		steps += 1
	if steps >= RaceSimulator.MAX_STEPS_PER_FRAME and _accumulator >= RaceSimulator.FIXED_DT:
		_accumulator = fposmod(_accumulator, RaceSimulator.FIXED_DT)


func _on_overtake_completed(passing: Node2D, passed: Node2D) -> void:
	_completed_this_step[passing] = passed
	if _window_label == "":
		return
	var passer: Kart = passing as Kart
	var victim: Kart = passed as Kart
	if passer == null or victim == null:
		return
	var lap: float = _simulator.lap_length
	var body_gap: float = fposmod(passer.body_distance_along_track - victim.body_distance_along_track, lap)
	if body_gap > lap * 0.5:
		body_gap -= lap
	_completion_body_gaps.append(body_gap)
	if body_gap <= 0.0:
		_completion_bad_body += 1
	if _simulator._is_spinning(victim):
		_completion_vs_spinning += 1


func _snapshot() -> Dictionary:
	var snaps: Dictionary = {}
	for kart in _simulator.karts:
		if kart == null:
			continue
		var target: Kart = null
		if kart.pass_target != null and is_instance_valid(kart.pass_target):
			target = kart.pass_target
		snaps[kart] = {
			"state": int(kart.state),
			"target": target,
			"side": kart.chosen_pass_side,
			"d": kart.distance_along_track,
			"v": kart.lateral_offset,
			"body_v": kart.body_lateral_offset,
			"body_d": kart.body_distance_along_track,
			"speed": kart.guide_speed,
			"spinning": _simulator._is_spinning(kart),
		}
	return snaps


func _state_name(value: int) -> String:
	var key: Variant = GameEnums.GuideState.find_key(value)
	return str(key) if key != null else str(value)


func _kart_name(kart: Kart) -> String:
	var index: int = _simulator.karts.find(kart)
	var class_text: String = "none" if kart.vehicle_class == null else String(kart.vehicle_class.class_id)
	return "%d:%s" % [index, class_text]


func _kart_stats(kart: Kart) -> Dictionary:
	if not _stats.has(kart):
		_stats[kart] = {
			"follow_to_setup": 0,
			"follow_to_setup_wreck": 0,
			"setup_to_follow": {},
			"setup_to_commit": 0,
			"commit_completed": 0,
			"commit_timeout": 0,
			"commit_fell_behind": 0,
			"commit_side_switch": 0,
			"commit_lane_blocked": 0,
			"commit_other": 0,
			"setup_wait": {},
			"min_setup_gap": 1e9,
			"max_setup_time": 0.0,
			"setup_time": 0.0,
			"follow_time": 0.0,
			"commit_time": 0.0,
			"other_transitions": {},
		}
	return _stats[kart]


func _bump(dict: Dictionary, key: String) -> void:
	dict[key] = int(dict.get(key, 0)) + 1


func _begin_window(label: String) -> void:
	_window_label = label
	_window_sim_time = 0.0
	_stats.clear()
	_reason_hist.clear()
	_detail_lines = 0
	_commit_start_time.clear()
	_setup_entry_time.clear()
	_commit_detail_lines = 0
	_setup_trace_bucket.clear()
	_setup_trace_lines = 0
	_no_lane_widths.clear()
	_no_lane_pair_widths.clear()
	_completion_body_gaps.clear()
	_completion_bad_body = 0
	_completion_vs_spinning = 0
	_body_stats.clear()
	_in_contact.clear()
	_contact_lines = 0
	print("PASSDIAG window=", label, " begin karts=", _simulator.karts.size(), " mistakes=", _simulator.mistakes_enabled, " overtaking=", _simulator.overtaking_enabled)


func _analyse_step(snaps: Dictionary) -> void:
	var lap: float = _simulator.lap_length
	for kart in _simulator.karts:
		if kart == null or not snaps.has(kart):
			continue
		var snap: Dictionary = snaps[kart]
		var before: int = int(snap["state"])
		var after: int = int(kart.state)
		var stats: Dictionary = _kart_stats(kart)
		var target: Kart = snap["target"] as Kart
		if before == GameEnums.GuideState.PASS_SETUP:
			stats["setup_time"] = float(stats["setup_time"]) + RaceSimulator.FIXED_DT
			if not _setup_entry_time.has(kart):
				_setup_entry_time[kart] = _window_sim_time - RaceSimulator.FIXED_DT
			if after != GameEnums.GuideState.PASS_SETUP:
				stats["max_setup_time"] = maxf(float(stats["max_setup_time"]), _window_sim_time - float(_setup_entry_time[kart]))
				_setup_entry_time.erase(kart)
			if target != null and snaps.has(target):
				var setup_gap: float = fposmod(float(snaps[target]["d"]) - float(snap["d"]), lap)
				stats["min_setup_gap"] = minf(float(stats["min_setup_gap"]), setup_gap)
			if after == GameEnums.GuideState.PASS_SETUP:
				_bump(stats["setup_wait"], _setup_wait_reason(kart))
				_trace_long_setup(kart)
		elif before == GameEnums.GuideState.FOLLOW:
			stats["follow_time"] = float(stats["follow_time"]) + RaceSimulator.FIXED_DT
		elif before == GameEnums.GuideState.PASS_COMMIT:
			stats["commit_time"] = float(stats["commit_time"]) + RaceSimulator.FIXED_DT
		if before == after:
			continue
		if before == GameEnums.GuideState.FOLLOW and after == GameEnums.GuideState.PASS_SETUP:
			var new_target: Kart = kart.pass_target
			if new_target != null and snaps.has(new_target) and bool(snaps[new_target]["spinning"]):
				stats["follow_to_setup_wreck"] = int(stats["follow_to_setup_wreck"]) + 1
			else:
				stats["follow_to_setup"] = int(stats["follow_to_setup"]) + 1
		elif before == GameEnums.GuideState.PASS_SETUP and after == GameEnums.GuideState.FOLLOW:
			var reason: String = _setup_abort_reason(kart, snap, snaps)
			_bump(stats["setup_to_follow"], reason)
			_bump(_reason_hist, reason)
		elif before == GameEnums.GuideState.PASS_SETUP and after == GameEnums.GuideState.PASS_COMMIT:
			stats["setup_to_commit"] = int(stats["setup_to_commit"]) + 1
			_commit_start_time[kart] = _window_sim_time
		elif before == GameEnums.GuideState.PASS_COMMIT:
			if _completed_this_step.has(kart):
				stats["commit_completed"] = int(stats["commit_completed"]) + 1
			elif after == GameEnums.GuideState.PASS_SETUP:
				if not is_equal_approx(float(snap["side"]), kart.chosen_pass_side):
					stats["commit_side_switch"] = int(stats["commit_side_switch"]) + 1
					_print_commit_bounce(kart, snap, snaps, "side_switch")
				else:
					stats["commit_lane_blocked"] = int(stats["commit_lane_blocked"]) + 1
					_print_commit_bounce(kart, snap, snaps, "lane_blocked")
			elif after == GameEnums.GuideState.FOLLOW:
				stats["commit_fell_behind"] = int(stats["commit_fell_behind"]) + 1
				_print_commit_fell_behind(kart, snap, snaps)
			elif after == GameEnums.GuideState.REJOIN_LINE or after == GameEnums.GuideState.CRUISE:
				stats["commit_timeout"] = int(stats["commit_timeout"]) + 1
			else:
				stats["commit_other"] = int(stats["commit_other"]) + 1
				_bump(stats["other_transitions"], "%s->%s" % [_state_name(before), _state_name(after)])
		else:
			_bump(stats["other_transitions"], "%s->%s" % [_state_name(before), _state_name(after)])


func _commit_elapsed(kart: Kart) -> float:
	return _window_sim_time - float(_commit_start_time.get(kart, _window_sim_time))


func _print_commit_bounce(kart: Kart, snap: Dictionary, snaps: Dictionary, reason: String) -> void:
	if _commit_detail_lines >= COMMIT_DETAIL_LIMIT:
		return
	var leader: Kart = kart.pass_target if kart.pass_target != null and is_instance_valid(kart.pass_target) else null
	if leader == null or not snaps.has(leader):
		return
	_commit_detail_lines += 1
	var centre_gap: float = _simulator._nearest_lap_delta(leader.body_distance_along_track, kart.body_distance_along_track)
	var nose_tail_gap: float = _simulator._body_gap_ahead(kart, leader)
	var blocker_text: String = "none"
	var lane_v: float = kart.target_v
	for other in _simulator.get_nearby_karts(kart, 5):
		if other == null or other == kart or other == leader or other.elevation_layer != kart.elevation_layer:
			continue
		var half_width: float = _simulator._kart_half_extents(kart).y
		var side_clear: float = half_width + _simulator._kart_half_extents(other).y + RaceSimulator.PASS_CLEARANCE_MARGIN
		if absf(other.body_lateral_offset - lane_v) >= side_clear:
			continue
		var gap_other: float = _simulator._body_gap_ahead(kart, other)
		if gap_other <= -30.0:
			continue
		blocker_text = "%s nose_tail=%.1f lat_to_lane=%.1f v=%.0f state=%s" % [_kart_name(other), gap_other, absf(other.body_lateral_offset - lane_v), other.velocity.length(), _state_name(int(other.state))]
		break
	print("PASSDIAG ", _window_label, " t=%.2f %s t_in_commit=%.2f kart=%s leader=%s centre_gap=%.1f nose_tail_gap=%.1f side=%+.0f->%+.0f target_v=%.1f leader_body_v=%.1f blocker[%s] speed=%.0f leader_speed=%.0f guide_speed=%.0f" % [_window_sim_time, reason, _commit_elapsed(kart), _kart_name(kart), _kart_name(leader), centre_gap, nose_tail_gap, float(snap["side"]), kart.chosen_pass_side, kart.target_v, leader.body_lateral_offset, blocker_text, kart.velocity.length(), leader.velocity.length(), kart.guide_speed])


func _print_commit_fell_behind(kart: Kart, snap: Dictionary, snaps: Dictionary) -> void:
	if _commit_detail_lines >= COMMIT_DETAIL_LIMIT:
		return
	var leader: Kart = kart.pass_target if kart.pass_target != null and is_instance_valid(kart.pass_target) else null
	if leader == null or not snaps.has(leader):
		return
	_commit_detail_lines += 1
	var body_gap: float = _simulator._body_gap_ahead(kart, leader)
	var body_sep: float = absf(kart.body_lateral_offset - leader.body_lateral_offset)
	var clearance: float = _simulator._pass_clearance(kart, leader)
	print("PASSDIAG ", _window_label, " t=%.2f fell_behind t_in_commit=%.2f kart=%s leader=%s body_gap=%.1f body_sep=%.1f clearance=%.1f cap_released=%s leader_state=%s speed=%.0f leader_speed=%.0f guide_speed=%.0f leader_guide_speed=%.0f guide_gap=%.1f side=%+.0f" % [_window_sim_time, _commit_elapsed(kart), _kart_name(kart), _kart_name(leader), body_gap, body_sep, clearance, str(_simulator._cap_released.get(kart, false)), _state_name(int(leader.state)), kart.velocity.length(), leader.velocity.length(), kart.guide_speed, leader.guide_speed, _signed_gap(leader.distance_along_track, kart.distance_along_track), kart.chosen_pass_side])


func _trace_long_setup(kart: Kart) -> void:
	if not _setup_entry_time.has(kart):
		return
	var elapsed: float = _window_sim_time - float(_setup_entry_time[kart])
	if elapsed < SETUP_TRACE_SECONDS or _setup_trace_lines >= SETUP_TRACE_LIMIT:
		return
	var bucket: int = int(elapsed)
	if int(_setup_trace_bucket.get(kart, -1)) == bucket:
		return
	_setup_trace_bucket[kart] = bucket
	var leader: Kart = kart.pass_target if kart.pass_target != null and is_instance_valid(kart.pass_target) else null
	if leader == null:
		return
	_setup_trace_lines += 1
	var gap: float = _simulator._body_gap_ahead(kart, leader)
	var sep: float = absf(kart.body_lateral_offset - leader.body_lateral_offset)
	var clearance: float = _simulator._pass_clearance(kart, leader)
	var room: float = 0.0
	var lane_slice: TrackSlice = _simulator.get_slice_at_distance(leader.body_distance_along_track)
	if lane_slice != null:
		var lane_v: float = _simulator._overtaking._pass_lane_v(kart, leader, lane_slice, kart.chosen_pass_side)
		room = minf(absf(lane_v - leader.body_lateral_offset), _simulator._overtaking._predicted_lane_room(kart, leader, kart.chosen_pass_side))
	print("PASSDIAG ", _window_label, " t=%.2f SETUP_STALL elapsed=%.1f kart=%s leader=%s(%s) reason=%s gap=%.1f body_sep=%.1f clearance=%.1f room=%.1f side=%+.0f guide_v=%.1f target_v=%.1f leader_body_v=%.1f guide_sep=%.1f cap_desired=%.0f speed=%.0f leader_speed=%.0f guide_speed=%.0f leader_guide_speed=%.0f" % [_window_sim_time, elapsed, _kart_name(kart), _kart_name(leader), _state_name(int(leader.state)), _setup_wait_reason(kart), gap, sep, clearance, room, kart.chosen_pass_side, kart.lateral_offset, kart.target_v, leader.body_lateral_offset, absf(kart.lateral_offset - leader.lateral_offset), _simulator._desired_speed(kart), kart.velocity.length(), leader.velocity.length(), kart.guide_speed, leader.guide_speed])


func _setup_wait_reason(kart: Kart) -> String:
	var leader: Kart = kart.pass_target if kart.pass_target != null and is_instance_valid(kart.pass_target) else null
	if leader == null:
		return "no_target"
	var reasons: Array[String] = []
	var gap: float = _simulator._body_gap_ahead(kart, leader)
	if gap >= RaceSimulator.COMMIT_DISTANCE:
		reasons.append("gap")
	if not _simulator._overtaking._is_body_side_clear(kart, leader):
		reasons.append("not_clear")
	if _simulator._overtaking._pit_blocks_pass(kart):
		reasons.append("pit")
	var side: float = kart.chosen_pass_side
	var lane_slice: TrackSlice = _simulator.get_slice_at_distance(leader.body_distance_along_track)
	if lane_slice == null:
		reasons.append("no_slice")
	else:
		var clearance: float = _simulator._pass_clearance(kart, leader)
		var lane_v: float = _simulator._overtaking._pass_lane_v(kart, leader, lane_slice, side)
		var room: float = minf(absf(lane_v - leader.body_lateral_offset), _simulator._overtaking._predicted_lane_room(kart, leader, side))
		if room < clearance:
			reasons.append("room")
		if _simulator._overtaking._is_lane_blocked(kart, leader, lane_v, false):
			reasons.append("blocked")
	if reasons.is_empty():
		return "other"
	return "+".join(reasons)


func _setup_abort_reason(kart: Kart, snap: Dictionary, snaps: Dictionary) -> String:
	var target: Kart = snap["target"] as Kart
	if target == null or not snaps.has(target):
		return "no_target"
	var tsnap: Dictionary = snaps[target]
	var centre_delta: float = _signed_gap(float(tsnap["body_d"]), float(snap["body_d"]))
	var gap: float = centre_delta - _simulator._kart_half_extents(kart).x - _simulator._kart_half_extents(target).x
	var reason: String = "other"
	var detail: String = ""
	var abort_distance: float = _simulator._overtaking._setup_abort_distance(kart, target)
	if gap > abort_distance:
		reason = "gap_abort"
		detail = " body_gap=%.1f abort_at=%.1f" % [gap, abort_distance]
	elif _simulator._overtaking._should_tuck_for_corner(kart, target, gap):
		reason = "corner_tuck"
		detail = " body_gap=%.1f" % gap
	elif _simulator.get_slice_at_distance(float(tsnap["body_d"])) == null:
		reason = "no_slice"
	else:
		detail = " body_gap=%.1f" % gap
	if _detail_lines < DETAIL_LINE_LIMIT:
		_detail_lines += 1
		print("PASSDIAG ", _window_label, " t=%.2f" % _window_sim_time, " SETUP->FOLLOW kart=", _kart_name(kart), " leader=", _kart_name(target), " reason=", reason, detail, " kart_v=%.1f speed=%.0f leader_speed=%.0f" % [float(snap["v"]), float(snap["speed"]), float(tsnap["speed"])])
	return reason


func _end_window() -> void:
	print("PASSDIAG window=", _window_label, " end sim_seconds=", snappedf(_window_sim_time, 0.01))
	for kart in _simulator.karts:
		if kart == null or not _stats.has(kart):
			continue
		var stats: Dictionary = _stats[kart]
		var min_gap: float = float(stats["min_setup_gap"])
		var min_gap_text: String = "n/a" if min_gap > 1e8 else "%.1f" % min_gap
		print("PASSDIAG ", _window_label, " kart=", _kart_name(kart), " FOLLOW->SETUP=", stats["follow_to_setup"], " (+wreck_swerve=", stats["follow_to_setup_wreck"], ") SETUP->FOLLOW=", stats["setup_to_follow"], " SETUP->COMMIT=", stats["setup_to_commit"], " COMMIT->REJOIN completed=", stats["commit_completed"], " timeout=", stats["commit_timeout"], " COMMIT->FOLLOW fell_behind=", stats["commit_fell_behind"], " commit_other=", stats["commit_other"], " commit->SETUP(side_switch=", stats["commit_side_switch"], " lane_blocked=", stats["commit_lane_blocked"], ") setup_wait_frames=", stats["setup_wait"], " min_gap_in_SETUP=", min_gap_text, " max_setup=", snappedf(float(stats["max_setup_time"]), 0.01), " commit_needs<", RaceSimulator.COMMIT_DISTANCE, " time FOLLOW=%.1f SETUP=%.1f COMMIT=%.1f" % [float(stats["follow_time"]), float(stats["setup_time"]), float(stats["commit_time"])], " other=", stats["other_transitions"])
	print("PASSDIAG ", _window_label, " reason_histogram=", _reason_hist)
	for kart in _simulator.karts:
		if kart == null or kart.pass_target == null or not is_instance_valid(kart.pass_target):
			continue
		var leader: Kart = kart.pass_target
		var guide_gap: float = _simulator._distance_gap_ahead(kart, leader)
		var body_gap: float = _simulator._body_gap_ahead(kart, leader)
		print("PASSDIAG ", _window_label, " END_GAPS kart=%s state=%s leader=%s(%s) guide_gap=%.1f body_nose_tail_gap=%.1f guide_sep=%.1f body_sep=%.1f clearance=%.1f speed=%.0f leader_speed=%.0f guide_speed=%.0f leader_guide_speed=%.0f" % [_kart_name(kart), _state_name(int(kart.state)), _kart_name(leader), _state_name(int(leader.state)), guide_gap, body_gap, absf(kart.lateral_offset - leader.lateral_offset), absf(kart.body_lateral_offset - leader.body_lateral_offset), _simulator._pass_clearance(kart, leader), kart.velocity.length(), leader.velocity.length(), kart.guide_speed, leader.guide_speed])
	if not _no_lane_widths.is_empty():
		var w_min: float = 1e9
		var w_max: float = -1e9
		var w_sum: float = 0.0
		for width in _no_lane_widths:
			w_min = minf(w_min, width)
			w_max = maxf(w_max, width)
			w_sum += width
		print("PASSDIAG ", _window_label, " no_lane usable_width min=%.1f mean=%.1f max=%.1f pair_width=%.1f need_usable_width>=~%.1f (leader centred)" % [w_min, w_sum / float(_no_lane_widths.size()), w_max, _no_lane_pair_widths[0], 2.0 * (_no_lane_pair_widths[0] + RaceSimulator.PASS_CLEARANCE_MARGIN)])
	var bad_text: String = ""
	if not _completion_body_gaps.is_empty():
		var g_min: float = 1e9
		for body_gap in _completion_body_gaps:
			g_min = minf(g_min, body_gap)
		bad_text = " min_body_gap=%.1f" % g_min
	print("PASSDIAG ", _window_label, " OvertakeCompleted=", _completion_body_gaps.size(), " body_not_ahead=", _completion_bad_body, " vs_spinning_kart=", _completion_vs_spinning, bad_text)
	_print_body_stats()
	_window_label = ""


func _print_usable_width_profile() -> void:
	var pair_width: float = 2.0 * 12.0 * _simulator.kart_width_scale
	var required_sep: float = pair_width + RaceSimulator.PASS_CLEARANCE_MARGIN
	var need: float = 2.0 * required_sep
	var w_min: float = 1e9
	var w_max: float = -1e9
	var w_sum: float = 0.0
	var below: int = 0
	for slice in _simulator.slices:
		var width: float = slice.usable_max_v - slice.usable_min_v
		w_min = minf(w_min, width)
		w_max = maxf(w_max, width)
		w_sum += width
		if width < need:
			below += 1
	var count: int = maxi(_simulator.slices.size(), 1)
	print("PASSDIAG track usable_width min=%.1f mean=%.1f max=%.1f slices=%d pair_width(r12)=%.1f required_sep=%.1f slices_narrower_than_2x_required=%d" % [w_min, w_sum / float(count), w_max, _simulator.slices.size(), pair_width, required_sep, below])
	var widest: float = 0.0
	var widest_id: String = ""
	var dir: DirAccess = DirAccess.open("res://Resources/Vehicles")
	if dir != null:
		for file_name in dir.get_files():
			if not file_name.ends_with(".tres"):
				continue
			var data: VehicleClassData = load("res://Resources/Vehicles/" + file_name) as VehicleClassData
			if data != null and data.body_width * _simulator.kart_width_scale > widest:
				widest = data.body_width * _simulator.kart_width_scale
				widest_id = file_name
	var p_min: float = 1e9
	var p_max: float = -1e9
	var p_sum: float = 0.0
	var hl_min: float = 1e9
	var hr_min: float = 1e9
	var fit_two: int = 0
	var fit_two_margin: int = 0
	for slice in _simulator.slices:
		var painted: float = slice.width_left + slice.width_right
		p_min = minf(p_min, painted)
		p_max = maxf(p_max, painted)
		p_sum += painted
		hl_min = minf(hl_min, slice.width_left)
		hr_min = minf(hr_min, slice.width_right)
		if painted >= 2.0 * widest:
			fit_two += 1
		if painted - 2.0 * RaceSimulator.EDGE_MARGIN >= 2.0 * widest:
			fit_two_margin += 1
	print("PASSDIAG track painted_width min=%.1f mean=%.1f max=%.1f width_left_min=%.1f width_right_min=%.1f widest_kart=%s width=%.1f two_widest=%.1f slices_fit_two=%d/%d fit_two_inside_kerbs(EDGE_MARGIN=%.1f)=%d" % [p_min, p_sum / float(count), p_max, hl_min, hr_min, widest_id, widest, 2.0 * widest, fit_two, _simulator.slices.size(), RaceSimulator.EDGE_MARGIN, fit_two_margin])
	var s0: TrackSlice = _simulator.slices[0]
	print("PASSDIAG track slice0 width_left=%.1f width_right=%.1f usable=[%.1f,%.1f]" % [s0.width_left, s0.width_right, s0.usable_min_v, s0.usable_max_v])


func _signed_gap(ahead_d: float, behind_d: float) -> float:
	var lap: float = _simulator.lap_length
	var g: float = fposmod(ahead_d - behind_d, lap)
	if g > lap * 0.5:
		g -= lap
	return g


func _body_bucket(state_name: String) -> Dictionary:
	if not _body_stats.has(state_name):
		_body_stats[state_name] = {
			"frames": 0, "contact_frames": 0, "contact_starts": 0,
			"gsep": 0.0, "bsep": 0.0, "lag_lat": 0.0, "lag_along": 0.0, "max_lag_lat": 0.0,
			"guide_ok_body_not": 0, "guide_ok": 0,
			"aim_err": 0.0, "avoid_lat": 0.0,
			"c_gsep": 0.0, "c_bsep": 0.0, "c_bgap": 0.0, "c_ggap": 0.0, "c_lag_lat": 0.0, "c_lag_along": 0.0,
			"c_rear": 0, "c_side": 0, "c_target_ok": 0,
			"c_bgap_min": 1e9, "c_bgap_max": -1e9,
		}
	return _body_stats[state_name]


func _lateral_of_point(kart: Kart, point: Vector2) -> float:
	var count: int = _simulator.slices.size()
	var centre: int = _simulator._slice_index_at_distance(kart.body_distance_along_track)
	var reach: int = int(ceilf(60.0 / maxf(_simulator.slice_spacing, 1.0)))
	var best: TrackSlice = null
	var best_d: float = 0.0
	for offset in range(-2, reach + 1):
		var candidate: TrackSlice = _simulator.slices[posmod(centre + offset, count)]
		var d: float = point.distance_squared_to(candidate.center_pos)
		if best == null or d < best_d:
			best = candidate
			best_d = d
	return (point - best.center_pos).dot(best.normal)


func _measure_pass_bodies() -> void:
	for kart in _simulator.karts:
		if kart == null:
			continue
		var st: int = int(kart.state)
		if st != GameEnums.GuideState.PASS_SETUP and st != GameEnums.GuideState.PASS_COMMIT and st != GameEnums.GuideState.FOLLOW:
			_in_contact.erase(kart)
			continue
		if kart.pass_target == null or not is_instance_valid(kart.pass_target):
			_in_contact.erase(kart)
			continue
		var leader: Kart = kart.pass_target
		var bucket: Dictionary = _body_bucket(_state_name(st))
		var pair_width: float = _simulator._pair_width(kart, leader)
		var required: float = _simulator._pass_clearance(kart, leader)
		var gsep: float = absf(kart.lateral_offset - leader.lateral_offset)
		var bsep: float = absf(kart.body_lateral_offset - leader.body_lateral_offset)
		var bgap: float = _signed_gap(leader.body_distance_along_track, kart.body_distance_along_track)
		var ggap: float = _signed_gap(leader.distance_along_track, kart.distance_along_track)
		var lag_lat: float = absf(kart.body_lateral_offset - kart.lateral_offset)
		var lag_along: float = _signed_gap(kart.distance_along_track, kart.body_distance_along_track)
		var aim_lat: float = _lateral_of_point(kart, kart.steer_target_pos)
		var body_slice: TrackSlice = _simulator._nearest_local_slice(kart)
		var avoid: Vector2 = Vector2.ZERO
		for other in _simulator.get_nearby_karts(kart, 5):
			if other == null or other == kart or other.elevation_layer != kart.elevation_layer:
				continue
			var nd: float = kart.position.distance_to(other.position)
			if nd >= RaceSimulator.AVOIDANCE_DISTANCE or nd <= 0.01:
				continue
			avoid += (kart.position - other.position) / nd * (RaceSimulator.AVOIDANCE_DISTANCE - nd) * RaceSimulator.AVOIDANCE_STRENGTH
		var avoid_lat: float = avoid.dot(body_slice.normal) if body_slice != null else 0.0
		bucket["frames"] = int(bucket["frames"]) + 1
		bucket["gsep"] = float(bucket["gsep"]) + gsep
		bucket["bsep"] = float(bucket["bsep"]) + bsep
		bucket["lag_lat"] = float(bucket["lag_lat"]) + lag_lat
		bucket["lag_along"] = float(bucket["lag_along"]) + lag_along
		bucket["max_lag_lat"] = maxf(float(bucket["max_lag_lat"]), lag_lat)
		bucket["aim_err"] = float(bucket["aim_err"]) + absf(aim_lat - kart.lateral_offset)
		var leader_lag: float = absf(leader.lateral_offset - leader.body_lateral_offset)
		bucket["leader_lag"] = float(bucket.get("leader_lag", 0.0)) + leader_lag
		var half_len_sum: float = _simulator._kart_half_extents(kart).x + _simulator._kart_half_extents(leader).x
		if absf(bgap) < half_len_sum:
			bucket["alongside"] = int(bucket.get("alongside", 0)) + 1
			bucket["alongside_bsep"] = float(bucket.get("alongside_bsep", 0.0)) + bsep
			bucket["alongside_gsep"] = float(bucket.get("alongside_gsep", 0.0)) + gsep
			if bsep < pair_width:
				bucket["alongside_tight"] = int(bucket.get("alongside_tight", 0)) + 1
			if gsep < pair_width:
				bucket["alongside_guide_tight"] = int(bucket.get("alongside_guide_tight", 0)) + 1
		bucket["avoid_lat"] = float(bucket["avoid_lat"]) + absf(avoid_lat)
		if gsep >= required:
			bucket["guide_ok"] = int(bucket["guide_ok"]) + 1
			if bsep < required:
				bucket["guide_ok_body_not"] = int(bucket["guide_ok_body_not"]) + 1
		var contact: Dictionary = _simulator._kart_box_overlap(kart, leader)
		var touching: bool = bool(contact["overlap"])
		if not touching:
			_in_contact.erase(kart)
			continue
		bucket["contact_frames"] = int(bucket["contact_frames"]) + 1
		if _in_contact.has(kart):
			continue
		_in_contact[kart] = true
		bucket["contact_starts"] = int(bucket["contact_starts"]) + 1
		bucket["c_gsep"] = float(bucket["c_gsep"]) + gsep
		bucket["c_bsep"] = float(bucket["c_bsep"]) + bsep
		bucket["c_bgap"] = float(bucket["c_bgap"]) + bgap
		bucket["c_ggap"] = float(bucket["c_ggap"]) + ggap
		bucket["c_lag_lat"] = float(bucket["c_lag_lat"]) + lag_lat
		bucket["c_lag_along"] = float(bucket["c_lag_along"]) + lag_along
		bucket["c_bgap_min"] = minf(float(bucket["c_bgap_min"]), bgap)
		bucket["c_bgap_max"] = maxf(float(bucket["c_bgap_max"]), bgap)
		if gsep >= required:
			bucket["c_target_ok"] = int(bucket["c_target_ok"]) + 1
		var normal: Vector2 = contact["normal"]
		var along_dot: float = absf(normal.dot(body_slice.forward)) if body_slice != null else 0.0
		var kind: String = "rear" if along_dot > 0.7 else "side"
		bucket["c_rear" if kind == "rear" else "c_side"] = int(bucket["c_" + kind]) + 1
		if _contact_lines >= CONTACT_LINE_LIMIT:
			continue
		_contact_lines += 1
		var leader_slice: TrackSlice = _simulator._nearest_local_slice(leader)
		var lat_vel: float = kart.velocity.dot(body_slice.normal) if body_slice != null else 0.0
		var ps: String = "n/a" if body_slice == null else "slice=%d usable=[%.1f,%.1f] wl=%.1f wr=%.1f curv=%.4f" % [body_slice.index, body_slice.usable_min_v, body_slice.usable_max_v, body_slice.width_left, body_slice.width_right, body_slice.curvature]
		var ls: String = "n/a" if leader_slice == null else "slice=%d usable=[%.1f,%.1f] wl=%.1f wr=%.1f" % [leader_slice.index, leader_slice.usable_min_v, leader_slice.usable_max_v, leader_slice.width_left, leader_slice.width_right]
		var leader_slice_forward: Vector2 = body_slice.forward if body_slice != null else Vector2.RIGHT
		var leader_body_slice: TrackSlice = _simulator._nearest_local_slice(leader)
		var leader_forward: Vector2 = leader_body_slice.forward if leader_body_slice != null else Vector2.RIGHT
		var yaw_p: float = rad_to_deg(wrapf(kart.heading - leader_slice_forward.angle(), -PI, PI))
		var yaw_l: float = rad_to_deg(wrapf(leader.heading - leader_forward.angle(), -PI, PI))
		var euclid_along: float = (leader.position - kart.position).dot(leader_slice_forward)
		var desired_now: float = _simulator._desired_speed(kart)
		var cap_now: bool = _simulator._guide._follow_cap_applies(kart, leader)
		print("PASSDIAG ", _window_label, " t=%.2f CONTACT %s kind=%s kart=%s leader=%s(%s) side=%+.0f guide_sep=%.1f body_sep=%.1f required=%.1f pair_w=%.1f body_gap=%.1f guide_gap=%.1f | passer v=%.1f target_v=%.1f body_v=%.1f aim_v=%.1f avoid_lat=%.1f lat_vel=%.1f lag_lat=%.1f lag_along=%.1f speed=%.0f guide_speed=%.0f | leader v=%.1f body_v=%.1f speed=%.0f | depth=%.1f yaw_p=%.1f yaw_l=%.1f euclid_along=%.1f desired=%.0f cap_now=%s released=%s brake=%.0f | P[%s] L[%s]" % [_window_sim_time, _state_name(st), kind, _kart_name(kart), _kart_name(leader), _state_name(int(leader.state)), kart.chosen_pass_side, gsep, bsep, required, pair_width, bgap, ggap, kart.lateral_offset, kart.target_v, kart.body_lateral_offset, aim_lat, avoid_lat, lat_vel, lag_lat, lag_along, kart.velocity.length(), kart.guide_speed, leader.lateral_offset, leader.body_lateral_offset, leader.velocity.length(), float(contact["depth"]), yaw_p, yaw_l, euclid_along, desired_now, str(cap_now), str(_simulator._cap_released.get(kart, false)), _simulator._guide._eff_braking(kart), ps, ls])


func _print_body_stats() -> void:
	for state_name in _body_stats.keys():
		var b: Dictionary = _body_stats[state_name]
		var n: float = maxf(float(b["frames"]), 1.0)
		var c: float = maxf(float(b["contact_starts"]), 1.0)
		print("PASSDIAG ", _window_label, " BODY %s frames=%d contact_frames=%d contact_starts=%d (rear=%d side=%d, guide_sep_ok_at_start=%d) | mean guide_sep=%.1f body_sep=%.1f lag_lat=%.1f (max %.1f) lag_along=%.1f aim_err=%.1f avoid_lat=%.1f | guide_ok_frames=%d of_which_body_sep<required=%d | at contact mean guide_sep=%.1f body_sep=%.1f body_gap=%.1f [%.1f..%.1f] guide_gap=%.1f lag_lat=%.1f lag_along=%.1f" % [state_name, int(b["frames"]), int(b["contact_frames"]), int(b["contact_starts"]), int(b["c_rear"]), int(b["c_side"]), int(b["c_target_ok"]), float(b["gsep"]) / n, float(b["bsep"]) / n, float(b["lag_lat"]) / n, float(b["max_lag_lat"]), float(b["lag_along"]) / n, float(b["aim_err"]) / n, float(b["avoid_lat"]) / n, int(b["guide_ok"]), int(b["guide_ok_body_not"]), float(b["c_gsep"]) / c, float(b["c_bsep"]) / c, float(b["c_bgap"]) / c, float(b["c_bgap_min"]), float(b["c_bgap_max"]), float(b["c_ggap"]) / c, float(b["c_lag_lat"]) / c, float(b["c_lag_along"]) / c])
		var a: float = maxf(float(b.get("alongside", 0)), 1.0)
		print("PASSDIAG ", _window_label, " BODY2 %s mean leader_guide_vs_body_lat=%.1f | alongside_frames=%d mean guide_sep=%.1f body_sep=%.1f body_sep<pair_width=%d guide_sep<pair_width=%d" % [state_name, float(b.get("leader_lag", 0.0)) / n, int(b.get("alongside", 0)), float(b.get("alongside_gsep", 0.0)) / a, float(b.get("alongside_bsep", 0.0)) / a, int(b.get("alongside_tight", 0)), int(b.get("alongside_guide_tight", 0))])
