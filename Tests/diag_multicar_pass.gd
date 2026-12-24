extends Node

const WATCHDOG_SECONDS: float = 240.0
const SCENARIO_SECONDS: float = 30.0
const TIME_SCALE: float = 4.0
const STRAIGHT_COUNT: int = 3
const STRAIGHT_LENGTH: float = 507.0
const SCENARIO_DISTANCE_SCALE: float = 1.69
const STRAIGHT_CURVATURE: float = 0.006
const PASSER_SPEED: float = 150.0
const SLOW_SPEED: float = 50.0
const PASSER_CLASS: StringName = &"Formula4"
const PASSER_SHIFTS: Array[float] = [0.0, -25.0, -50.0]
const SCENARIOS: Array[Dictionary] = [
	{"name": "two_in_row", "a": Vector2(70.0, 0.0), "b": Vector2(150.0, 0.0)},
	{"name": "alongside", "a": Vector2(70.0, 0.0), "b": Vector2(70.0, 22.0)},
	{"name": "pull_out", "a": Vector2(70.0, 0.0), "b": Vector2(120.0, 24.0)},
	{"name": "decoy_side", "a": Vector2(70.0, 24.0), "b": Vector2(130.0, 0.0)},
	{"name": "decoy_side_far", "a": Vector2(60.0, -24.0), "b": Vector2(200.0, 0.0)},
	{"name": "pin_cross", "a": Vector2(70.0, 12.0), "b": Vector2(105.0, -12.0), "pin": true},
	{"name": "pin_cross_tight", "a": Vector2(70.0, -12.0), "b": Vector2(95.0, 12.0), "pin": true},
	{"name": "pin_same_line", "a": Vector2(70.0, 0.0), "b": Vector2(100.0, 0.0), "pin": true},
	{"name": "pin_second_in_lane", "a": Vector2(70.0, 0.0), "b": Vector2(110.0, 20.0), "pin": true},
	{"name": "staggered", "a": Vector2(70.0, 0.0), "b": Vector2(90.0, -22.0)},
]

var _simulator: RaceSimulator = null
var _track: Node = null
var _driving: bool = false
var _accumulator: float = 0.0
var _measuring: bool = false
var _scenario_time: float = 0.0
var _completed: int = 0
var _last_completed_time: float = 0.0
var _overlap_frames: int = 0
var _overlap_onsets: int = 0
var _overlap_active: Dictionary = {}
var _commit_to_follow: int = 0
var _setup_to_follow: int = 0
var _prev_state: int = -1
var _passer: Kart = null
var _slow_a: Kart = null
var _slow_b: Kart = null
var _trace_budget: int = 0
var _log_budget: int = 0
var _first_start: float = -1.0
var _pinned: bool = false
var _pin_a: float = 0.0
var _pin_b: float = 0.0
var _current_name: String = ""


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void:
		print("MCPASS WATCHDOG TIMEOUT")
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
	_track = _find_by_script(main, "Track.gd")
	_simulator = _track.get("simulator") as RaceSimulator
	if _simulator == null:
		print("MCPASS ERROR no simulator")
		get_tree().quit()
		return
	_simulator.set_process(false)
	_simulator.time_scale = TIME_SCALE
	_driving = true
	GameEvents.OvertakeCompleted.connect(_on_overtake_completed)
	GameEvents.IncreaseCarAmountForClass.emit(1, &"RentalKart")
	GameEvents.IncreaseCarAmountForClass.emit(1, PASSER_CLASS)
	var wait: float = 0.0
	while _simulator.karts.size() < 3 and wait < 30.0:
		await get_tree().create_timer(0.25).timeout
		wait += 0.25
	await get_tree().create_timer(2.0).timeout
	_simulator.set_mistakes_enabled(false)
	for kart in _simulator.karts:
		var class_id: StringName = kart.vehicle_class.class_id if kart.vehicle_class != null else &""
		if class_id == PASSER_CLASS:
			_passer = kart
		elif class_id == &"JunkKart":
			_slow_a = kart
		else:
			_slow_b = kart
	if _passer == null or _slow_a == null or _slow_b == null:
		print("MCPASS ERROR roster incomplete")
		get_tree().quit()
		return
	var starts: Array[float] = _find_straights()
	var curv_min: float = 1.0
	for probe in range(0, int(_simulator.lap_length), 20):
		var probe_slice: TrackSlice = _simulator.get_slice_at_distance(float(probe))
		if probe_slice != null:
			curv_min = minf(curv_min, absf(probe_slice.curvature))
	print("MCPASS lap=", _simulator.lap_length, " min_abs_curvature=", curv_min, " straights=", starts)
	_first_start = starts[0] if not starts.is_empty() else -1.0
	var totals: Dictionary = {"completed": 0, "overlap_frames": 0, "overlap_onsets": 0, "commit_to_follow": 0, "setup_to_follow": 0, "runs": 0}
	for scenario in SCENARIOS:
		var sc_completed: int = 0
		var sc_frames: int = 0
		var sc_onsets: int = 0
		var sc_c2f: int = 0
		var sc_s2f: int = 0
		var sc_time: float = 0.0
		for start in starts:
			for shift in PASSER_SHIFTS:
				await _run_scenario(scenario, start, shift)
				sc_completed += _completed
				sc_frames += _overlap_frames
				sc_onsets += _overlap_onsets
				sc_c2f += _commit_to_follow
				sc_s2f += _setup_to_follow
				sc_time += _last_completed_time
		var runs: int = starts.size() * PASSER_SHIFTS.size()
		print("MCPASS ", scenario["name"], " completed=", sc_completed, "/", 2 * runs, " overlap_onsets=", sc_onsets, " overlap_frames=", sc_frames, " commit_to_follow=", sc_c2f, " setup_to_follow=", sc_s2f, " mean_last_pass_s=", snappedf(sc_time / float(runs), 0.1))
		totals["completed"] += sc_completed
		totals["overlap_frames"] += sc_frames
		totals["overlap_onsets"] += sc_onsets
		totals["commit_to_follow"] += sc_c2f
		totals["setup_to_follow"] += sc_s2f
		totals["runs"] += runs
	print("MCPASS TOTAL ", totals)
	print("MCPASS ALL DONE")
	get_tree().quit()


func _find_straights() -> Array[float]:
	var result: Array[float] = []
	var lap: float = _simulator.lap_length
	var d: float = 338.0
	while d < lap - STRAIGHT_LENGTH and result.size() < STRAIGHT_COUNT:
		var straight: bool = true
		var probe: float = 0.0
		while probe <= STRAIGHT_LENGTH:
			var slice: TrackSlice = _simulator.get_slice_at_distance(d + probe)
			if slice == null or absf(slice.curvature) > STRAIGHT_CURVATURE:
				straight = false
				break
			probe += 20.0
		if straight:
			result.append(d)
			d += lap / float(STRAIGHT_COUNT + 1)
		else:
			d += 20.0
	return result


func _apply_pins() -> void:
	for kart in _simulator.karts:
		kart.fuel = 100.0
		kart.tyre_condition = 100.0
	if not _pinned:
		return
	_pin_kart(_slow_a, _pin_a)
	_pin_kart(_slow_b, _pin_b)


func _pin_kart(kart: Kart, lateral: float) -> void:
	kart.lateral_offset = lateral
	kart.target_v = lateral
	kart.guide_world_pos = _simulator._world_pos_at(kart.distance_along_track, lateral)


func _teleport(kart: Kart, distance: float, lateral: float, speed: float) -> void:
	kart.distance_along_track = distance
	kart.lateral_offset = lateral
	kart.target_v = lateral
	kart.state = GameEnums.GuideState.CRUISE
	kart.pass_target = null
	kart.chosen_pass_side = 0.0
	kart.guide_speed = speed
	_simulator._pass_commit_elapsed.erase(kart)
	_track.call("_place_kart_at_guide", kart)
	kart.velocity = Vector2.from_angle(kart.heading) * speed


func _run_scenario(scenario: Dictionary, start: float, shift: float) -> void:
	_measuring = false
	_current_name = scenario["name"]
	_pinned = bool(scenario.get("pin", false))
	_log_budget = 14 if shift == 0.0 and start == _first_start else 0
	var slow_a: Vector2 = scenario["a"]
	var slow_b: Vector2 = scenario["b"]
	for kart in _simulator.karts:
		if kart != _passer and kart != _slow_a and kart != _slow_b:
			_teleport(kart, start + _simulator.lap_length * 0.5, 0.0, SLOW_SPEED)
	_teleport(_passer, start + shift * SCENARIO_DISTANCE_SCALE, 0.0, PASSER_SPEED)
	_teleport(_slow_a, start + slow_a.x * SCENARIO_DISTANCE_SCALE, slow_a.y, SLOW_SPEED)
	_teleport(_slow_b, start + slow_b.x * SCENARIO_DISTANCE_SCALE, slow_b.y, SLOW_SPEED)
	_pin_a = slow_a.y
	_pin_b = slow_b.y
	_completed = 0
	_last_completed_time = 0.0
	_overlap_frames = 0
	_overlap_onsets = 0
	_overlap_active.clear()
	_commit_to_follow = 0
	_setup_to_follow = 0
	_prev_state = int(_passer.state)
	_scenario_time = 0.0
	_measuring = true
	while _scenario_time < SCENARIO_SECONDS:
		await get_tree().process_frame
	_measuring = false


func _process(delta: float) -> void:
	if not _driving or _simulator == null:
		return
	_accumulator += delta * _simulator.time_scale
	var steps: int = 0
	while _accumulator >= RaceSimulator.FIXED_DT and steps < RaceSimulator.MAX_STEPS_PER_FRAME:
		_simulator._step_guide(RaceSimulator.FIXED_DT)
		_apply_pins()
		_simulator._step_body(RaceSimulator.FIXED_DT)
		if _measuring:
			_measure()
		_simulator._resolve_bumps()
		if _measuring:
			_scenario_time += RaceSimulator.FIXED_DT
		_accumulator -= RaceSimulator.FIXED_DT
		steps += 1
	if steps >= RaceSimulator.MAX_STEPS_PER_FRAME and _accumulator >= RaceSimulator.FIXED_DT:
		_accumulator = fposmod(_accumulator, RaceSimulator.FIXED_DT)


func _measure() -> void:
	if int(_scenario_time * 60.0) % 120 == 0 and _trace_budget > 0:
		_trace_budget -= 1
		print("MCPASS trace t=", snappedf(_scenario_time, 0.1), " P d=", snappedf(_passer.body_distance_along_track, 1.0), " lat=", snappedf(_passer.body_lateral_offset, 0.1), " spd=", snappedf(_passer.velocity.length(), 1.0), " st=", _passer.state, " | A d=", snappedf(_slow_a.body_distance_along_track, 1.0), " lat=", snappedf(_slow_a.body_lateral_offset, 0.1), " spd=", snappedf(_slow_a.velocity.length(), 1.0), " | B d=", snappedf(_slow_b.body_distance_along_track, 1.0), " lat=", snappedf(_slow_b.body_lateral_offset, 0.1), " spd=", snappedf(_slow_b.velocity.length(), 1.0))
	var state: int = int(_passer.state)
	if state != _prev_state and _log_budget > 0:
		_log_budget -= 1
		var target_name: String = "none"
		if _passer.pass_target == _slow_a:
			target_name = "A"
		elif _passer.pass_target == _slow_b:
			target_name = "B"
		print("MCPASS ", _current_name, " t=", snappedf(_scenario_time, 0.1), " ", GameEnums.GuideState.keys()[_prev_state], "->", GameEnums.GuideState.keys()[state], " tgt=", target_name, " side=", _passer.chosen_pass_side, " P(d,lat)=", snappedf(_passer.body_distance_along_track, 1.0), ",", snappedf(_passer.body_lateral_offset, 0.1), " A=", snappedf(_slow_a.body_distance_along_track, 1.0), ",", snappedf(_slow_a.body_lateral_offset, 0.1), " B=", snappedf(_slow_b.body_distance_along_track, 1.0), ",", snappedf(_slow_b.body_lateral_offset, 0.1))
	if state == GameEnums.GuideState.FOLLOW:
		if _prev_state == GameEnums.GuideState.PASS_COMMIT:
			_commit_to_follow += 1
		elif _prev_state == GameEnums.GuideState.PASS_SETUP:
			_setup_to_follow += 1
	_prev_state = state
	var group: Array[Kart] = [_passer, _slow_a, _slow_b]
	for i in range(group.size()):
		for j in range(i + 1, group.size()):
			if i != 0:
				continue
			var a: Kart = group[i]
			var b: Kart = group[j]
			var along: float = absf(_simulator._nearest_lap_delta(a.body_distance_along_track, b.body_distance_along_track))
			var side: float = absf(a.body_lateral_offset - b.body_lateral_offset)
			var overlapping: bool = along < _simulator._kart_half_extents(a).x + _simulator._kart_half_extents(b).x and side < _simulator._kart_half_extents(a).y + _simulator._kart_half_extents(b).y
			var key: int = i * 10 + j
			if overlapping:
				_overlap_frames += 1
				if not _overlap_active.get(key, false):
					_overlap_onsets += 1
			_overlap_active[key] = overlapping


func _on_overtake_completed(passing: Node2D, _passed: Node2D) -> void:
	if _measuring and passing == _passer:
		_completed += 1
		_last_completed_time = _scenario_time
