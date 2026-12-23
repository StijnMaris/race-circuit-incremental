extends Node

const WATCHDOG_SECONDS: float = 230.0
const SPAWN_LIMIT_SECONDS: float = 60.0
const MEASURE_REAL_SECONDS: float = 140.0
const SHOT_LIMIT_SECONDS: float = 60.0
const TICK_DELTA: float = 0.2
const TICKS_PER_FRAME: int = 20
const TOPUP_FLOOR: float = 50.0
const CROP_SIZE: Vector2i = Vector2i(960, 540)
const CLASS_IDS: Array[StringName] = [&"JunkKart", &"SportKart", &"MX5", &"Formula4", &"JunkKart", &"SportKart", &"MX5", &"Formula4"]

var _simulator: RaceSimulator
var _track: Node
var _in_visit: Dictionary = {}
var _visits: Dictionary = {"fuel": 0, "tyres": 0, "both": 0}
var _would_top_up: int = 0
var _other_levels: Array[float] = []
var _multi_visits: int = 0
var _max_slide: float = 0.0


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("PITVISITS WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	main.get_node("MainMenu").call("StartGame")
	_track = main.get_node("Track")
	_simulator = _track.get("simulator") as RaceSimulator
	_simulator.set_mistakes_enabled(false)
	_simulator.add_pit_bays(RaceSimulator.PIT_SERVICE_FUEL, 1)
	_simulator.add_pit_bays(RaceSimulator.PIT_SERVICE_TYRES, 1)
	_simulator.add_multi_bays(1)
	for class_id in CLASS_IDS:
		_track.call("_queue_pit_spawn", class_id)
	await _wait_for_spawns()
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		await _take_shot(args[0])
	else:
		await _measure()
	get_tree().quit()


func _wait_for_spawns() -> void:
	var start: int = Time.get_ticks_msec()
	_simulator.time_scale = 4.0
	while int(_track.call("get_pending_spawn_count")) > 0 and Time.get_ticks_msec() - start < SPAWN_LIMIT_SECONDS * 1000.0:
		await get_tree().process_frame
	_simulator.time_scale = 1.0
	print("PITVISITS karts=%d capacity=%d" % [_simulator.karts.size(), _simulator._pit.pit_capacity()])


func _measure() -> void:
	var start: int = Time.get_ticks_msec()
	var sim_seconds: float = 0.0
	while Time.get_ticks_msec() - start < MEASURE_REAL_SECONDS * 1000.0:
		for tick in range(TICKS_PER_FRAME):
			_simulator._process(TICK_DELTA)
			sim_seconds += TICK_DELTA
			_record_visits()
		await get_tree().process_frame
	_other_levels.sort()
	var single_visits: int = _other_levels.size()
	var median: float = _other_levels[single_visits / 2] if single_visits > 0 else -1.0
	print("PITVISITS service_mode=%d sim_minutes=%.0f fuel_only=%d tyres_only=%d both=%d parallel_stops=%d" % [_simulator._pit._cfg_service_mode(), sim_seconds / 60.0, _visits["fuel"], _visits["tyres"], _visits["both"], _multi_visits])
	print("PITVISITS single visits: other system median=%.0f%%, at or below %.0f%%: %d of %d" % [median, TOPUP_FLOOR, _would_top_up, single_visits])
	print("PITVISITS max slide while serviced=%.1f" % _max_slide)
	print("PITVISITS ALL DONE")


func _record_visits() -> void:
	for kart in _simulator.karts:
		var in_pit: bool = kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP
		if not in_pit:
			_in_visit.erase(kart)
			continue
		if not _in_visit.has(kart):
			_in_visit[kart] = false
			_record_entry(kart)
		if _simulator._pit._is_serviced(kart):
			_max_slide = maxf(_max_slide, absf(_simulator.lane_d(kart.body_distance_along_track) - _simulator._pit.pit_stop_lane(kart)))
		if not bool(_in_visit[kart]) and _is_parallel(kart):
			_in_visit[kart] = true
			_multi_visits += 1


func _record_entry(kart: Kart) -> void:
	var needs_fuel: bool = (kart.pit_services_needed & RaceSimulator.PIT_SERVICE_FUEL) != 0
	var needs_tyres: bool = (kart.pit_services_needed & RaceSimulator.PIT_SERVICE_TYRES) != 0
	if needs_fuel and needs_tyres:
		_visits["both"] += 1
		return
	_visits["fuel" if needs_fuel else "tyres"] += 1
	var other: float = kart.tyre_condition if needs_fuel else kart.fuel
	_other_levels.append(other)
	if other <= TOPUP_FLOOR:
		_would_top_up += 1


func _is_parallel(kart: Kart) -> bool:
	return _simulator.is_pit_service_active(kart, RaceSimulator.PIT_SERVICE_FUEL) and _simulator.is_pit_service_active(kart, RaceSimulator.PIT_SERVICE_TYRES)


func _take_shot(path: String) -> void:
	(_track.get("debug_drawer") as Node2D).visible = true
	for kart in _simulator.karts:
		kart.fuel = 15.0
		kart.tyre_condition = 15.0
	_simulator.time_scale = 2.0
	var start: int = Time.get_ticks_msec()
	var parallel_kart: Kart = null
	while parallel_kart == null and Time.get_ticks_msec() - start < SHOT_LIMIT_SECONDS * 1000.0:
		await get_tree().process_frame
		for kart in _simulator.karts:
			if _is_parallel(kart):
				parallel_kart = kart
	if parallel_kart == null:
		print("PITVISITS SHOT no parallel stop seen")
		return
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var center := Vector2i(get_viewport().get_screen_transform() * parallel_kart.get_global_transform_with_canvas().origin)
	var origin: Vector2i = (center - CROP_SIZE / 2).clamp(Vector2i.ZERO, (image.get_size() - CROP_SIZE).max(Vector2i.ZERO))
	image.get_region(Rect2i(origin, CROP_SIZE)).save_png(path)
	print("PITVISITS SHOT saved image=", image.get_size())
