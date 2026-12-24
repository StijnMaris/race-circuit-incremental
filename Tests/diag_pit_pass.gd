extends Node

const WATCHDOG_SECONDS: float = 300.0
const SIM_SECONDS: float = 400.0
const TIME_SCALE: float = 4.0
const FRAME_DT: float = 1.0 / 60.0
const FORCE_PIT_INTERVAL: float = 12.0
const ZONE_BEFORE: float = 350.0
const ZONE_AFTER: float = 60.0
const SPAWN_CLASSES: Array[StringName] = [&"JunkKart", &"RentalKart", &"RentalKart", &"SportKart", &"GT4", &"Formula4"]

const INCIDENT_GAP_SECONDS: float = 1.0

var _simulator: RaceSimulator = null
var _driving: bool = false
var _accumulator: float = 0.0
var _sim_time: float = 0.0
var _force_timer: float = 0.0
var _force_index: int = 0
var _in_contact: Dictionary = {}
var _pit_entries: int = 0
var _zone_pass_starts: int = 0
var _zone_contacts: int = 0
var _all_contacts: int = 0
var _contact_kinds: Dictionary = {}
var _prev_states: Dictionary = {}
var _commit_info: Dictionary = {}
var _all_kinds: Dictionary = {}
var _contact_lines: int = 0
var _last_touch: Dictionary = {}
var _incidents: Dictionary = {}


func _ready() -> void:
	seed(20261220)
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void:
		print("PITPASS WATCHDOG TIMEOUT")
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
		print("PITPASS ERROR no simulator")
		get_tree().quit()
		return
	_simulator.set_process(false)
	_simulator.time_scale = TIME_SCALE
	_simulator.set_mistakes_enabled(false)
	_driving = true
	await _wait_frames(30)
	for class_id in SPAWN_CLASSES.slice(1):
		GameEvents.IncreaseCarAmountForClass.emit(1, class_id)
	var spawn_frames: int = 0
	while _simulator.karts.size() < SPAWN_CLASSES.size() and spawn_frames < 1800:
		await _wait_frames(15)
		spawn_frames += 15
	await _wait_frames(120)
	_sim_time = 0.0
	var started: bool = true
	print("PITPASS start karts=", _simulator.karts.size(), " lap=", snappedf(_simulator.lap_length, 0.1), " lockout=", RaceSimulator.PIT_PASS_LOCKOUT_DISTANCE, " mistakes=", _simulator.mistakes_enabled, " overtaking=", _simulator.overtaking_enabled, " started=", started)
	while _sim_time < SIM_SECONDS:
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
		_simulator._resolve_bumps()
		_sim_time += RaceSimulator.FIXED_DT
		_force_pit(RaceSimulator.FIXED_DT)
		_measure()
		_accumulator -= RaceSimulator.FIXED_DT
		steps += 1
	if steps >= RaceSimulator.MAX_STEPS_PER_FRAME and _accumulator >= RaceSimulator.FIXED_DT:
		_accumulator = fposmod(_accumulator, RaceSimulator.FIXED_DT)


func _force_pit(delta_time: float) -> void:
	_force_timer += delta_time
	if _force_timer < FORCE_PIT_INTERVAL or _simulator.karts.is_empty():
		return
	_force_timer = 0.0
	var kart: Kart = _simulator.karts[_force_index % _simulator.karts.size()]
	_force_index += 1
	if kart != null and _simulator._is_racing_state(kart.state):
		kart.fuel = 1.0


func _in_zone(kart: Kart) -> bool:
	var lane_start: float = _simulator._pit.pit_lane_start()
	var rel: float = fposmod(kart.distance_along_track - (lane_start - ZONE_BEFORE), _simulator.lap_length)
	return rel <= ZONE_BEFORE + ZONE_AFTER


func _is_pass_state(state: int) -> bool:
	return state == GameEnums.GuideState.PASS_SETUP or state == GameEnums.GuideState.PASS_COMMIT


func _state_name(value: int) -> String:
	var key: Variant = GameEnums.GuideState.find_key(value)
	return str(key) if key != null else str(value)


func _measure() -> void:
	for kart in _simulator.karts:
		if kart == null:
			continue
		var prev: int = int(_prev_states.get(kart, kart.state))
		var now: int = int(kart.state)
		if prev != now:
			if now == GameEnums.GuideState.PIT_ENTRY:
				_pit_entries += 1
			if now == GameEnums.GuideState.PASS_COMMIT:
				_commit_info[kart] = {"t": _sim_time, "d": kart.distance_along_track}
			if now == GameEnums.GuideState.PASS_COMMIT and _in_zone(kart):
				_zone_pass_starts += 1
		_prev_states[kart] = now
	var count: int = _simulator.karts.size()
	for i in range(count):
		var a: Kart = _simulator.karts[i]
		if a == null:
			continue
		for j in range(i + 1, count):
			var b: Kart = _simulator.karts[j]
			if b == null or a.elevation_layer != b.elevation_layer:
				continue
			var key: String = "%d-%d" % [i, j]
			var touching: bool = bool(_simulator._kart_box_overlap(a, b)["overlap"])
			if not touching:
				_in_contact.erase(key)
				continue
			if _sim_time - float(_last_touch.get(key, -INF)) > INCIDENT_GAP_SECONDS:
				var incident: String = "%s/%s" % [_state_name(int(a.state)), _state_name(int(b.state))]
				_incidents[incident] = int(_incidents.get(incident, 0)) + 1
				print("PITPASS incident t=%.1f %s %s d=%.0f lat=%.0f/%.0f" % [_sim_time, key, incident, a.body_distance_along_track, a.body_lateral_offset, b.body_lateral_offset])
			_last_touch[key] = _sim_time
			if _in_contact.has(key):
				continue
			_in_contact[key] = true
			_all_contacts += 1
			var all_key: String = "%s/%s %s" % [_state_name(int(a.state)), _state_name(int(b.state)), "zone" if (_in_zone(a) or _in_zone(b)) else "away"]
			_all_kinds[all_key] = int(_all_kinds.get(all_key, 0)) + 1
			var pit_related: bool = a.state == GameEnums.GuideState.PIT_ENTRY or b.state == GameEnums.GuideState.PIT_ENTRY
			if (_in_zone(a) or _in_zone(b)) and (pit_related or _is_pass_state(a.state) or _is_pass_state(b.state)):
				_zone_contacts += 1
				var kind: String = "%s/%s" % [_state_name(int(a.state)), _state_name(int(b.state))]
				_contact_kinds[kind] = int(_contact_kinds.get(kind, 0)) + 1
				if _contact_lines < 20 and (_is_pass_state(a.state) or _is_pass_state(b.state)):
					_contact_lines += 1
					var passer: Kart = a if _is_pass_state(a.state) else b
					var other: Kart = b if passer == a else a
					var info: Dictionary = _commit_info.get(passer, {})
					var lane_start: float = _simulator._pit.pit_lane_start()
					print("PITPASS CONTACT t=%.1f passer=%d(%s) other=%d(%s) passer_to_lane_start=%.0f other_to_lane_start=%.0f commit_age=%.1f commit_to_lane_start=%.0f passer_will_pit=%s other_will_pit=%s passer_fuel=%.0f other_fuel=%.0f" % [_sim_time, _simulator.karts.find(passer), _state_name(int(passer.state)), _simulator.karts.find(other), _state_name(int(other.state)), fposmod(lane_start - passer.distance_along_track, _simulator.lap_length), fposmod(lane_start - other.distance_along_track, _simulator.lap_length), _sim_time - float(info.get("t", _sim_time)), fposmod(lane_start - float(info.get("d", 0.0)), _simulator.lap_length), _simulator._will_pit_soon(passer, 600.0), _simulator._will_pit_soon(other, 600.0), passer.fuel, other.fuel])


func _print_summary() -> void:
	print("PITPASS incidents ", _incidents)
	print("PITPASS summary sim_seconds=", snappedf(_sim_time, 0.1), " pit_entries=", _pit_entries, " zone_pass_commits=", _zone_pass_starts, " zone_pit_pass_contacts=", _zone_contacts, " all_contacts=", _all_contacts, " kinds=", _contact_kinds)
	var rows: Array = _all_kinds.keys()
	rows.sort_custom(func(x: String, y: String) -> bool: return int(_all_kinds[x]) > int(_all_kinds[y]))
	for row in rows.slice(0, 8):
		print("PITPASS all_contacts ", row, " = ", _all_kinds[row])
