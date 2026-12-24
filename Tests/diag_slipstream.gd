extends Node

const WATCHDOG_SECONDS: float = 280.0
const SIM_SECONDS: float = 240.0
const STEPS_PER_FRAME: int = 600
const DEFAULT_FIELD: String = "S2000,GT4"
const SIMILAR_PACE: float = 0.15
const CHASE_GAP: float = 220.0
const FAR_GAP: float = 60.0
const OFF_LINE_DISTANCE: float = 8.0
const TOW_MIN: float = 0.15
const NEAR_CORNER_SECONDS: float = 1.5
const OUTCOME_SECONDS: float = 4.0
const BLAME_STEPS: int = 18

var _simulator: RaceSimulator = null
var _overtakes: int = 0
var _similar_overtakes: int = 0
var _contact_starts: int = 0
var _rear_contacts: int = 0
var _touching: Dictionary = {}
var _contact_states: Dictionary = {}
var _lateral_history: Dictionary = {}
var _blame: Dictionary = {}
var _travelled: float = 0.0
var _previous_states: Dictionary = {}
var _setup_gaps: Array[float] = []
var _commit_starts: int = 0
var _setup_seconds: float = 0.0
var _chase_seconds: float = 0.0
var _tow_seconds: float = 0.0
var _tow_sum: float = 0.0
var _far_seconds: float = 0.0
var _far_off_line_seconds: float = 0.0
var _wasted_seconds: float = 0.0
var _sim_time: float = 0.0
var _pull_outs: Array[Dictionary] = []
var _near: Dictionary = {"count": 0, "ahead": 0, "lost": 0.0}
var _clear: Dictionary = {"count": 0, "ahead": 0, "lost": 0.0}


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("TOWDIAG WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _argument(key: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(key + "="):
			return argument.trim_prefix(key + "=")
	return fallback


func _run() -> void:
	var seed_value: int = int(_argument("seed", "1"))
	seed(seed_value)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	_simulator = _find(main, "Track.gd").get("simulator") as RaceSimulator
	_simulator.set_mistakes_enabled(false)
	var karts_per_class: int = int(_argument("per_class", "3"))
	var class_ids: PackedStringArray = _argument("field", DEFAULT_FIELD).split(",")
	for class_id in class_ids:
		GameEvents.IncreaseCarAmountForClass.emit(karts_per_class, StringName(class_id))
	var wanted: int = class_ids.size() * karts_per_class + 1
	var frames: int = 0
	while _simulator.karts.size() < wanted and frames < 3600:
		await get_tree().process_frame
		frames += 1
	_simulator.set_process(false)
	seed(seed_value)
	for kart in _simulator.karts:
		kart.roll_driver_traits()
	GameEvents.OvertakeCompleted.connect(_on_overtake_completed)
	for step in range(int(SIM_SECONDS / RaceSimulator.FIXED_DT)):
		_simulator._step_guide(RaceSimulator.FIXED_DT)
		_simulator._step_body(RaceSimulator.FIXED_DT)
		_measure()
		_sim_time += RaceSimulator.FIXED_DT
		_close_pull_outs()
		_simulator._resolve_bumps()
		if step % STEPS_PER_FRAME == 0:
			await get_tree().process_frame
	_setup_gaps.sort()
	var median_gap: float = _setup_gaps[_setup_gaps.size() / 2] if not _setup_gaps.is_empty() else 0.0
	print("TOWDIAG field=%s seed=%d karts=%d laps=%.2f overtakes=%d similar=%d contacts=%d rear=%d | setups=%d median_gap=%.0f commits=%d setup_s=%.0f | chase_s=%.0f tow_share=%.2f tow_mean=%.2f far_off_line=%.2f wasted=%.2f | near=%d near_ahead=%d near_lost_s=%.2f clear=%d clear_ahead=%d clear_lost_s=%.2f contact_states=%s blame=%s" % [
		",".join(class_ids), seed_value, _simulator.karts.size(), _travelled / _simulator.lap_length, _overtakes, _similar_overtakes, _contact_starts, _rear_contacts,
		_setup_gaps.size(), median_gap, _commit_starts, _setup_seconds,
		_chase_seconds, _tow_seconds / maxf(_chase_seconds, 0.01), _tow_sum / maxf(_chase_seconds, 0.01), _far_off_line_seconds / maxf(_far_seconds, 0.01), _wasted_seconds / maxf(_far_seconds, 0.01),
		_near["count"], _near["ahead"], float(_near["lost"]) / maxf(_near["count"], 1.0), _clear["count"], _clear["ahead"], float(_clear["lost"]) / maxf(_clear["count"], 1.0), _contact_states, _blame])
	get_tree().quit()


func _is_similar(kart: Kart, leader: Kart) -> bool:
	return absf(_simulator._defense.pace_advantage(kart, leader)) <= SIMILAR_PACE


func _on_overtake_completed(passing: Node2D, passed: Node2D) -> void:
	_overtakes += 1
	_similar_overtakes += int(_is_similar(passing as Kart, passed as Kart))


func _measure() -> void:
	var karts: Array[Kart] = _simulator.karts
	for index in range(karts.size()):
		var kart: Kart = karts[index]
		var history: Array = _lateral_history.get_or_add(kart, [])
		history.append(kart.body_lateral_offset)
		if history.size() > BLAME_STEPS:
			history.pop_front()
		_travelled += kart.velocity.length() * RaceSimulator.FIXED_DT
		_measure_chase(kart)
		for other_index in range(index + 1, karts.size()):
			var key: Vector2i = Vector2i(index, other_index)
			var contact: Dictionary = _simulator._kart_box_overlap(kart, karts[other_index])
			if not bool(contact["overlap"]):
				_touching.erase(key)
			elif not _touching.has(key):
				_touching[key] = true
				_contact_starts += 1
				_count_contact(kart, karts[other_index])
				if absf((contact["normal"] as Vector2).dot(Vector2.from_angle(kart.heading))) > 0.7:
					_rear_contacts += 1
				else:
					_blame_side_contact(kart, karts[other_index])


func _count_contact(first: Kart, second: Kart) -> void:
	var names: Array = [GameEnums.GuideState.find_key(first.state), GameEnums.GuideState.find_key(second.state)]
	names.sort()
	var pair: String = "/".join(names)
	_contact_states[pair] = int(_contact_states.get(pair, 0)) + 1


func _blame_side_contact(first: Kart, second: Kart) -> void:
	var toward_second: float = signf(second.body_lateral_offset - first.body_lateral_offset)
	var first_move: float = _lateral_move(first) * toward_second
	var second_move: float = -_lateral_move(second) * toward_second
	var mover: Kart = first if first_move >= second_move else second
	var other: Kart = second if mover == first else first
	var label: String = "%s>%s" % [GameEnums.GuideState.find_key(mover.state), GameEnums.GuideState.find_key(other.state)]
	_blame[label] = int(_blame.get(label, 0)) + 1


func _lateral_move(kart: Kart) -> float:
	var history: Array = _lateral_history.get(kart, [])
	return kart.body_lateral_offset - float(history[0]) if not history.is_empty() else 0.0


func _measure_chase(kart: Kart) -> void:
	var previous: int = int(_previous_states.get(kart, -1))
	_previous_states[kart] = kart.state
	if not _simulator._is_racing_state(kart.state):
		return
	var leader: Kart = kart.pass_target if is_instance_valid(kart.pass_target) else _nearest_ahead(kart)
	if leader == null or not _simulator._is_racing_state(leader.state) or not _is_similar(kart, leader):
		return
	var gap: float = _simulator._body_gap_ahead(kart, leader)
	if kart.state == GameEnums.GuideState.PASS_SETUP:
		_setup_seconds += RaceSimulator.FIXED_DT
		if previous != kart.state:
			_setup_gaps.append(gap)
			_open_pull_out(kart, leader)
	if kart.state == GameEnums.GuideState.PASS_COMMIT and previous != kart.state:
		_commit_starts += 1
	if gap <= 0.0 or gap > CHASE_GAP:
		return
	_chase_seconds += RaceSimulator.FIXED_DT
	_tow_sum += kart.slipstream * RaceSimulator.FIXED_DT
	if kart.slipstream >= TOW_MIN:
		_tow_seconds += RaceSimulator.FIXED_DT
	if gap > FAR_GAP:
		_far_seconds += RaceSimulator.FIXED_DT
		if absf(kart.body_lateral_offset - _simulator.cruise_line_v(kart, kart.body_distance_along_track)) > OFF_LINE_DISTANCE:
			_far_off_line_seconds += RaceSimulator.FIXED_DT
			if kart.slipstream < TOW_MIN:
				_wasted_seconds += RaceSimulator.FIXED_DT


func _open_pull_out(kart: Kart, leader: Kart) -> void:
	for pull_out in _pull_outs:
		if pull_out["kart"] == kart and pull_out["leader"] == leader:
			return
	var speed: float = maxf(kart.velocity.length(), 1.0)
	_pull_outs.append({"kart": kart, "leader": leader, "until": _sim_time + OUTCOME_SECONDS, "gap": _time_gap(kart, leader), "near": _corner_distance(kart) / speed < NEAR_CORNER_SECONDS})


func _close_pull_outs() -> void:
	while not _pull_outs.is_empty() and float(_pull_outs[0]["until"]) <= _sim_time:
		var pull_out: Dictionary = _pull_outs.pop_front()
		var kart: Kart = pull_out["kart"]
		var leader: Kart = pull_out["leader"]
		if not _simulator._is_racing_state(kart.state) or not _simulator._is_racing_state(leader.state):
			continue
		var bucket: Dictionary = _near if bool(pull_out["near"]) else _clear
		bucket["count"] += 1
		bucket["ahead"] += int(_time_gap(kart, leader) < 0.0)
		bucket["lost"] += _time_gap(kart, leader) - float(pull_out["gap"])


func _time_gap(kart: Kart, leader: Kart) -> float:
	return _simulator._nearest_lap_delta(kart.body_distance_along_track, leader.body_distance_along_track) / maxf(leader.velocity.length(), 20.0)


func _corner_distance(kart: Kart) -> float:
	var count: int = _simulator.slices.size()
	var here: int = _simulator._slice_index_at_distance(kart.body_distance_along_track)
	for step in range(count):
		if _simulator.slices[(here + step) % count].corner_severity >= SimDefense.CORNER_SEVERITY_MIN:
			return float(step) * _simulator.slice_spacing
	return INF


func _nearest_ahead(kart: Kart) -> Kart:
	var best: Kart = null
	var best_gap: float = CHASE_GAP
	for other in _simulator.karts:
		if other == kart:
			continue
		var gap: float = _simulator._body_gap_ahead(kart, other)
		if gap > 0.0 and gap < best_gap:
			best = other
			best_gap = gap
	return best


func _find(node: Node, script_name: String) -> Node:
	var script: Script = node.get_script()
	if script != null and script.resource_path.ends_with(script_name):
		return node
	for child in node.get_children():
		var found: Node = _find(child, script_name)
		if found != null:
			return found
	return null
