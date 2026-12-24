extends Node

const WATCHDOG_SECONDS: float = 200.0
const SIM_SECONDS: float = 240.0
const STEPS_PER_FRAME: int = 600
const DEFAULT_FIELD: String = "RentalKart,SportKart"
const STUCK_GAP: float = 60.0
const REAL_CORNER_SEVERITY: float = 0.008
const VISIBLE_OFFSET: float = 3.0

var _simulator: RaceSimulator = null
var _overtakes: int = 0
var _same_class_overtakes: int = 0
var _contact_starts: int = 0
var _rear_contacts: int = 0
var _straight_overtakes: int = 0
var _similar_overtakes: int = 0
var _similar_straight_overtakes: int = 0
var _start_corner_distances: Array[int] = []
var _far_seconds: float = 0.0
var _defending_seconds: float = 0.0
var _touching: Dictionary = {}
var _stuck_seconds: float = 0.0
var _travelled: float = 0.0
var _moves: int = 0
var _move_advantages: Array[float] = []
var _max_offset: float = 0.0
var _side_flips: int = 0
var _open_moves: Dictionary = {}
var _peak_offsets: Array[float] = []
var _peak_body_shifts: Array[float] = []
var _move_durations: Array[float] = []
var _last_sides: Dictionary = {}
var _was_defending: Dictionary = {}
var _attack_target: Dictionary = {}
var _last_attackers: Dictionary = {}
var _attack_advantages: Dictionary = {}


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("DEFDIAG WATCHDOG TIMEOUT")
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
	var defense_on: bool = _argument("defense", "on") == "on"
	seed(seed_value)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	var track: Node = _find(main, "Track.gd")
	_simulator = track.get("simulator") as RaceSimulator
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
	var defense: Object = _simulator.get("_defense") as Object
	if defense != null:
		defense.set("enabled", defense_on)
		if _argument("limit", "") != "":
			_simulator.config_data.defense_max_speed_advantage = float(_argument("limit", ""))
	_simulator.set_mistakes_enabled(_argument("mistakes", "off") == "on")
	_simulator.set_overtaking_enabled(_argument("overtaking", "on") == "on")
	GameEvents.OvertakeCompleted.connect(_on_overtake_completed)
	var steps: int = int(SIM_SECONDS / RaceSimulator.FIXED_DT)
	for step in range(steps):
		_simulator._step_guide(RaceSimulator.FIXED_DT)
		_simulator._step_body(RaceSimulator.FIXED_DT)
		_measure(defense)
		_simulator._resolve_bumps()
		if step % STEPS_PER_FRAME == 0:
			await get_tree().process_frame
	var mean_advantage: float = 0.0
	var top_advantage: float = 0.0
	for advantage in _move_advantages:
		mean_advantage += advantage / float(_move_advantages.size())
		top_advantage = maxf(top_advantage, advantage)
	print("DEFDIAG seed=%d defense=%s karts=%d overtakes=%d same_class=%d contacts=%d stuck_s=%.0f laps=%.2f moves=%d max_offset=%.1f side_flips=%d advantage_mean=%.3f advantage_max=%.3f" % [seed_value, ("on" if defense_on else "off") if defense != null else "old", _simulator.karts.size(), _overtakes, _same_class_overtakes, _contact_starts, _stuck_seconds, _travelled / _simulator.lap_length, _moves, _max_offset, _side_flips, mean_advantage, top_advantage])
	print("DEFDIAG overtaking=", _simulator.overtaking_enabled, " mistakes=", _simulator.mistakes_enabled, " rear_contacts=", _rear_contacts)
	print("DEFDIAG corners start_px=", _start_corner_distances, " defending_s=%.1f far_from_corner_s=%.1f" % [_defending_seconds, _far_seconds])
	var straight_slices: int = 0
	for slice in _simulator.slices:
		straight_slices += int(slice.corner_severity < REAL_CORNER_SEVERITY)
	print("DEFDIAG where all=%d straight=%d similar=%d similar_straight=%d straight_share_of_track=%.2f" % [_overtakes, _straight_overtakes, _similar_overtakes, _similar_straight_overtakes, float(straight_slices) / _simulator.slices.size()])
	print("DEFDIAG peak_offset=", _peak_offsets, " peak_body=", _peak_body_shifts, " seconds=", _move_durations, " kart_width=", snappedf(_simulator._kart_half_extents(_simulator.karts[_simulator.karts.size() - 1]).y * 2.0, 0.1))
	if _argument("pairs", "off") == "on":
		for pair: String in _attack_advantages:
			_attack_advantages[pair].sort()
			print("DEFDIAG attacks ", pair, " ", _attack_advantages[pair])
	get_tree().quit()


func _same_class(first: Kart, second: Kart) -> bool:
	return first.vehicle_class != null and second.vehicle_class != null and first.vehicle_class.class_id == second.vehicle_class.class_id


func _on_overtake_completed(passing: Node2D, passed: Node2D) -> void:
	_overtakes += 1
	var on_straight: bool = _corner_distance(passing as Kart, 1) > 0.0
	var similar: bool = _simulator._defense.pace_advantage(passing as Kart, passed as Kart) <= _simulator.config_data.defense_max_speed_advantage
	_straight_overtakes += int(on_straight)
	_similar_overtakes += int(similar)
	_similar_straight_overtakes += int(on_straight and similar)
	if _same_class(passing as Kart, passed as Kart):
		_same_class_overtakes += 1


func _measure(defense: Object) -> void:
	var karts: Array[Kart] = _simulator.karts
	for index in range(karts.size()):
		var kart: Kart = karts[index]
		_travelled += kart.velocity.length() * RaceSimulator.FIXED_DT
		_measure_defender(kart, defense)
		var target: Kart = kart.pass_target if is_instance_valid(kart.pass_target) else null
		if target != null and kart.state != GameEnums.GuideState.PASS_COMMIT:
			var gap: float = _simulator._body_gap_ahead(kart, target)
			if gap > 0.0 and gap < STUCK_GAP:
				_stuck_seconds += RaceSimulator.FIXED_DT
		for other_index in range(index + 1, karts.size()):
			var key: Vector2i = Vector2i(index, other_index)
			if not bool(_simulator._kart_box_overlap(kart, karts[other_index])["overlap"]):
				_touching.erase(key)
			elif not _touching.has(key):
				_touching[key] = true
				_contact_starts += 1
				var normal: Vector2 = _simulator._kart_box_overlap(kart, karts[other_index])["normal"]
				if absf(normal.dot(Vector2.from_angle(kart.heading))) > 0.7:
					_rear_contacts += 1


func _measure_defender(kart: Kart, defense: Object) -> void:
	var offset: float = float(_simulator._defense_offsets.get(kart, 0.0))
	_max_offset = maxf(_max_offset, absf(offset))
	var defending: bool = not is_zero_approx(offset)
	_track_move_size(kart, offset, defending)
	if absf(offset) > VISIBLE_OFFSET:
		_defending_seconds += RaceSimulator.FIXED_DT
		if minf(_corner_distance(kart, 1), _corner_distance(kart, -1)) > 220.0:
			_far_seconds += RaceSimulator.FIXED_DT
	var attacker: Kart = defense.call("attacker_of", kart) as Kart if defense != null else null
	if attacker != null and attacker != _last_attackers.get(kart):
		_move_advantages.append(float(defense.call("pace_advantage", attacker, kart)))
	_last_attackers[kart] = attacker
	if defending and not _was_defending.get(kart, false):
		_moves += 1
		_start_corner_distances.append(int(_corner_distance(kart, 1)))
		_last_sides[kart] = signf(offset)
	elif defending and signf(offset) != float(_last_sides[kart]):
		_side_flips += 1
		_last_sides[kart] = signf(offset)
	_was_defending[kart] = defending
	var target: Kart = kart.pass_target if kart.state == GameEnums.GuideState.PASS_SETUP and is_instance_valid(kart.pass_target) else null
	if target != null and target != _attack_target.get(kart) and defense != null:
		var pair: String = "%s>%s" % [kart.vehicle_class.class_id, target.vehicle_class.class_id]
		if not _attack_advantages.has(pair):
			_attack_advantages[pair] = []
		_attack_advantages[pair].append(snappedf(float(defense.call("speed_advantage", kart, target)), 0.01))
	_attack_target[kart] = target


func _track_move_size(kart: Kart, offset: float, defending: bool) -> void:
	if defending:
		if not _open_moves.has(kart):
			_open_moves[kart] = {"offset": 0.0, "body": 0.0, "seconds": 0.0}
		var move: Dictionary = _open_moves[kart]
		var body_shift: float = (kart.body_lateral_offset - _simulator.cruise_line_v(kart, kart.body_distance_along_track)) * signf(offset)
		move["offset"] = maxf(move["offset"], absf(offset))
		move["body"] = maxf(move["body"], body_shift)
		move["seconds"] += RaceSimulator.FIXED_DT
	elif _open_moves.has(kart):
		_peak_offsets.append(snappedf(_open_moves[kart]["offset"], 0.1))
		_peak_body_shifts.append(snappedf(_open_moves[kart]["body"], 0.1))
		_move_durations.append(snappedf(_open_moves[kart]["seconds"], 0.1))
		_open_moves.erase(kart)


func _corner_distance(kart: Kart, direction: int) -> float:
	var count: int = _simulator.slices.size()
	var here: int = _simulator._slice_index_at_distance(kart.distance_along_track)
	for step in range(count):
		if _simulator.slices[posmod(here + step * direction, count)].corner_severity >= REAL_CORNER_SEVERITY:
			return float(step) * _simulator.slice_spacing
	return INF


func _find(node: Node, script_name: String) -> Node:
	var script: Script = node.get_script()
	if script != null and script.resource_path.ends_with(script_name):
		return node
	for child in node.get_children():
		var found: Node = _find(child, script_name)
		if found != null:
			return found
	return null
