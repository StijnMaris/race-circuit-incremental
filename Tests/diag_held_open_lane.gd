extends Node

const WATCHDOG_SECONDS: float = 240.0
const WINDOW_SIM_SECONDS: float = 300.0
const TIME_SCALE: float = 4.0
const FRAME_DT: float = 1.0 / 60.0
const SPEED_MARGIN: float = 2.0
const HARD_CONTACT_SPEED: float = 40.0
const EXAMPLE_LIMIT: int = 14
const RECENT_SWITCH_SECONDS: float = 3.0
const SPAWN_CLASSES: Array[StringName] = [&"JunkKart", &"JunkKart", &"JunkKart", &"MP4_4", &"MP4_4"]

var _simulator: RaceSimulator = null
var _driving: bool = false
var _accumulator: float = 0.0
var _sim_time: float = 0.0
var _held_seconds: Dictionary = {}
var _held_gap_sum: Dictionary = {}
var _total_held: float = 0.0
var _total_follow: float = 0.0
var _passes: int = 0
var _prediction: bool = true
var _release: bool = true
var _in_contact: Dictionary = {}
var _contacts: int = 0
var _contact_rel_speed_sum: float = 0.0
var _contact_max_depth: float = 0.0
var _contact_hard: int = 0
var _seed: int = 20261220
var _last_side: Dictionary = {}
var _last_target: Dictionary = {}
var _last_switch_time: Dictionary = {}
var _switches: int = 0
var _switch_by_state: Dictionary = {}
var _flip_backs: int = 0
var _cannot_catch_switches: int = 0
var _switch_lines: int = 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seed="):
			_seed = int(arg.substr(5))
		elif arg == "pred=0":
			_prediction = false
		elif arg == "rel=0":
			_release = false
	seed(_seed)
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void:
		print("HELDDIAG WATCHDOG TIMEOUT")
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
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	var track: Node = _find_by_script(main, "Track.gd")
	_simulator = track.get("simulator") as RaceSimulator
	if _simulator == null:
		print("HELDDIAG ERROR no simulator")
		get_tree().quit()
		return
	_simulator.set_process(false)
	_simulator._overtaking.prediction_enabled = _prediction
	_simulator._guide.early_cap_release = _release
	_simulator.time_scale = TIME_SCALE
	_simulator.set_mistakes_enabled(false)
	_driving = true
	await _wait_frames(30)
	GameEvents.OvertakeCompleted.connect(func(_a: Kart, _b: Kart) -> void: _passes += 1)
	for class_id in SPAWN_CLASSES.slice(1):
		GameEvents.IncreaseCarAmountForClass.emit(1, class_id)
	var spawn_frames: int = 0
	while _simulator.karts.size() < SPAWN_CLASSES.size() and spawn_frames < 1800:
		await _wait_frames(15)
		spawn_frames += 15
	await _wait_frames(120)
	_sim_time = 0.0
	_held_seconds.clear()
	_passes = 0
	_last_side.clear()
	_last_target.clear()
	_last_switch_time.clear()
	_in_contact.clear()
	_contacts = 0
	_contact_rel_speed_sum = 0.0
	_contact_max_depth = 0.0
	_contact_hard = 0
	while _sim_time < WINDOW_SIM_SECONDS:
		await get_tree().process_frame
	_print_summary()
	get_tree().quit()


func _process(_delta: float) -> void:
	if not _driving or _simulator == null:
		return
	_accumulator += FRAME_DT * _simulator.time_scale
	var steps: int = 0
	while _accumulator >= RaceSimulator.FIXED_DT and steps < RaceSimulator.MAX_STEPS_PER_FRAME:
		_simulator._step_guide(RaceSimulator.FIXED_DT)
		_simulator._step_body(RaceSimulator.FIXED_DT)
		if _sim_time > 0.0:
			_measure_contacts()
		_simulator._resolve_bumps()
		_sim_time += RaceSimulator.FIXED_DT
		_measure()
		_accumulator -= RaceSimulator.FIXED_DT
		steps += 1
	if steps >= RaceSimulator.MAX_STEPS_PER_FRAME and _accumulator >= RaceSimulator.FIXED_DT:
		_accumulator = fposmod(_accumulator, RaceSimulator.FIXED_DT)


func _measure_contacts() -> void:
	var now: Dictionary = {}
	for kart_a in _simulator.karts:
		if kart_a == null:
			continue
		for kart_b in _simulator.get_nearby_karts(kart_a, 5):
			if kart_b == null or kart_b.get_instance_id() <= kart_a.get_instance_id() or kart_b.elevation_layer != kart_a.elevation_layer:
				continue
			var contact: Dictionary = _simulator._kart_box_overlap(kart_a, kart_b)
			if not bool(contact["overlap"]):
				continue
			var pair_key: String = "%d_%d" % [kart_a.get_instance_id(), kart_b.get_instance_id()]
			now[pair_key] = true
			var depth: float = float(contact["depth"])
			_contact_max_depth = maxf(_contact_max_depth, depth)
			if not _in_contact.has(pair_key):
				_contacts += 1
				var rel_speed: float = (kart_a.velocity - kart_b.velocity).length()
				_contact_rel_speed_sum += rel_speed
				if rel_speed > HARD_CONTACT_SPEED:
					_contact_hard += 1
	_in_contact = now

func _lane_room(kart: Kart, leader: Kart, side: float) -> float:
	var lane_slice: TrackSlice = _simulator.get_slice_at_distance(leader.body_distance_along_track)
	if lane_slice == null:
		return 0.0
	var lane_v: float = _simulator._overtaking._pass_lane_v(kart, leader, lane_slice, side)
	return absf(lane_v - leader.body_lateral_offset)


func _lane_open(kart: Kart, leader: Kart, side: float) -> bool:
	var lane_slice: TrackSlice = _simulator.get_slice_at_distance(leader.body_distance_along_track)
	if lane_slice == null:
		return false
	var lane_v: float = _simulator._overtaking._pass_lane_v(kart, leader, lane_slice, side)
	return _lane_room(kart, leader, side) >= _simulator._pass_clearance(kart, leader) and not _simulator._overtaking._is_lane_blocked(kart, leader, lane_v, false)


func _track_switches(kart: Kart, leader: Kart, state_name: String, body_gap: float) -> void:
	var side: float = kart.chosen_pass_side
	var previous_target: Kart = _last_target.get(kart, null)
	var previous_side: float = float(_last_side.get(kart, 0.0))
	if previous_target == leader and side != 0.0 and previous_side != 0.0 and side != previous_side:
		var can_catch: bool = _simulator._guide._eff_top_speed(kart) > leader.velocity.length() + SPEED_MARGIN
		if not can_catch:
			_cannot_catch_switches += 1
			_last_side[kart] = side
			_last_target[kart] = leader
			return
		_switches += 1
		_switch_by_state[state_name] = int(_switch_by_state.get(state_name, 0)) + 1
		var since_last: float = _sim_time - float(_last_switch_time.get(kart, -99.0))
		if since_last < RECENT_SWITCH_SECONDS:
			_flip_backs += 1
		_last_switch_time[kart] = _sim_time
		if _switch_lines < EXAMPLE_LIMIT:
			_switch_lines += 1
			var clearance: float = _simulator._pass_clearance(kart, leader)
			print("HELDDIAG switch t=", snappedf(_sim_time, 0.1), " now=", state_name, " ", previous_side, "->", side, " gap=", snappedf(body_gap, 0.1), " dv=", snappedf(kart.velocity.length() - leader.velocity.length(), 0.1), " clearance=", snappedf(clearance, 0.1), " old_side_room=", snappedf(_lane_room(kart, leader, previous_side), 1.0), "/pred=", snappedf(_simulator._overtaking._predicted_lane_room(kart, leader, previous_side), 1.0), " new_side_room=", snappedf(_lane_room(kart, leader, side), 1.0), "/pred=", snappedf(_simulator._overtaking._predicted_lane_room(kart, leader, side), 1.0), " since_last=", snappedf(since_last, 0.1))
	if side != 0.0:
		_last_side[kart] = side
	_last_target[kart] = leader


func _cause(kart: Kart, leader: Kart, state_name: String) -> String:
	if state_name == "FOLLOW":
		return "follow_no_side_chosen"
	var side: float = kart.chosen_pass_side
	var chosen_open: bool = _lane_open(kart, leader, side)
	var other_open: bool = _lane_open(kart, leader, -side)
	if _sim_time - float(_last_switch_time.get(kart, -99.0)) < RECENT_SWITCH_SECONDS:
		return "just_switched_side"
	if not chosen_open and other_open:
		return "chosen_lane_closed_other_open"
	if not chosen_open and not other_open:
		return "both_lanes_closed"
	var separation: float = absf(kart.body_lateral_offset - leader.body_lateral_offset)
	if separation < _simulator._pass_clearance(kart, leader):
		return "moving_sideways_to_open_lane"
	return "clear_of_leader_but_still_held"


func _measure() -> void:
	var dt: float = RaceSimulator.FIXED_DT
	for kart in _simulator.karts:
		if kart == null or kart.pass_target == null or not is_instance_valid(kart.pass_target):
			continue
		var s: int = kart.state
		if s != GameEnums.GuideState.FOLLOW and s != GameEnums.GuideState.PASS_SETUP and s != GameEnums.GuideState.PASS_COMMIT:
			continue
		var leader: Kart = kart.pass_target
		var state_name: String = GameEnums.GuideState.keys()[s]
		var body_gap: float = _simulator._body_gap_ahead(kart, leader)
		_total_follow += dt
		_track_switches(kart, leader, state_name, body_gap)
		if body_gap >= RaceSimulator.FOLLOW_CAP_DISTANCE or body_gap < 0.0:
			continue
		var faster: bool = _simulator._guide._eff_top_speed(kart) > leader.velocity.length() + SPEED_MARGIN
		var held: bool = kart.velocity.length() <= leader.velocity.length() + SPEED_MARGIN
		if not (faster and held):
			continue
		var key: String = "%s / %s" % [state_name, _cause(kart, leader, state_name)]
		_held_seconds[key] = float(_held_seconds.get(key, 0.0)) + dt
		_held_gap_sum[key] = float(_held_gap_sum.get(key, 0.0)) + body_gap * dt
		_total_held += dt


func _print_summary() -> void:
	print("HELDDIAG RESULT seed=", _seed, " pred=", _prediction, " rel=", _release, " passes=", _passes, " follow_s=", snappedf(_total_follow, 0.1), " held_s=", snappedf(_total_held, 0.1), " switches=", _switches, " flip_backs=", _flip_backs, " contacts=", _contacts, " hard_contacts=", _contact_hard, " mean_rel_speed=", snappedf(_contact_rel_speed_sum / maxf(float(_contacts), 1.0), 0.1), " max_depth=", snappedf(_contact_max_depth, 0.1), " slower_kart_switches=", _cannot_catch_switches, " switches_by_state=", _switch_by_state)
	var keys: Array = _held_seconds.keys()
	keys.sort()
	for key in keys:
		var seconds: float = float(_held_seconds[key])
		print("HELDDIAG held ", key, " seconds=", snappedf(seconds, 0.1), " mean_gap=", snappedf(float(_held_gap_sum[key]) / maxf(seconds, 0.001), 0.1))
