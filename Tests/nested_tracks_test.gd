extends Node

const TRACK_SCRIPT: Script = preload("res://Scripts/Track.gd")
const MAIN_SCENE: PackedScene = preload("res://Scenes/main.tscn")
const TEST_DIR: String = "user://nested_tracks_test"
const COST_STEPS: int = 600

var _main: Node
var _checks: int = 0
var _failures: int = 0
var _shot_dir: String = ""
var _laps: Dictionary = {}
var _pay: Dictionary = {}
var _pit_stops: Dictionary = {}


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	get_tree().create_timer(220.0, true, false, true).timeout.connect(func() -> void:
		print("NESTED WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_shot_dir = args[0] if args.size() > 0 else ""
	GameEvents.LapCompleted.connect(func(kart: Node2D) -> void: _count(_laps, kart, 1))
	GameEvents.LapPayPaid.connect(func(kart: Node2D, amount: int) -> void: _count(_pay, kart, amount))
	GameEvents.VehicleMergedFromPit.connect(func(kart: Node2D) -> void: _count(_pit_stops, kart, 1))
	call_deferred("_run")


func _count(totals: Dictionary, kart: Node2D, amount: int) -> void:
	var track_name: String = "gp"
	if kart.get_parent() == _track().kart_track.simulator:
		track_name = "kart"
	elif kart.get_parent() == _track().club_track.simulator:
		track_name = "club"
	totals[track_name] = int(totals.get(track_name, 0)) + amount


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		print("NESTED FAIL: ", label)


func _track() -> Node:
	return _main.get_node("Track")


func _manager() -> UpgradeManager:
	return _main.get_node("UpgradesMenu").upgradeManagerNode as UpgradeManager


func _upgrade(save_id: String) -> UpgradeData:
	for data in _manager().upgradeDatabase.upgrades:
		if String(data.saveID) == save_id:
			return data
	return null


func _buy(save_id: String, times: int = 1) -> void:
	for i in times:
		GameEvents.UpgradeRequested.emit(_upgrade(save_id))


func _level(save_id: String) -> int:
	return int(_manager().levels[_upgrade(save_id)])


func _boot(slot: int) -> void:
	if _main != null:
		_main.free()
	get_tree().paused = false
	SaveManager.pending_slot = slot
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	if _shot_dir == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_shot_dir.path_join(shot_name + ".png"))


func _classes(sim: RaceSimulator) -> Array:
	return sim.karts.map(func(kart: Kart) -> StringName: return kart.vehicle_class.class_id)


func _only(sim: RaceSimulator, allowed: Array) -> bool:
	return _classes(sim).all(func(class_id: StringName) -> bool: return allowed.has(class_id))


func _run() -> void:
	SaveManager.save_dir = TEST_DIR
	SaveManager.force_enabled = true
	TRACK_SCRIPT.set("force_nested_tracks", true)
	SaveManager.delete_slot(1)
	SaveManager.delete_slot(2)
	await _boot(1)
	await _test_start()
	await _test_club_unlock()
	await _test_gp_unlock()
	await _test_long_run()
	await _test_saves()
	SaveManager.delete_slot(1)
	SaveManager.delete_slot(2)
	print("NESTED checks=", _checks, " failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _thread_orders() -> Array:
	return _track()._simulators().map(func(sim: RaceSimulator) -> int: return sim.process_thread_group_order)


func _test_start() -> void:
	var track: Node = _track()
	await _wait(3.0)
	_check("tracks take turns just after loading", _thread_orders() == [-1, -2, -3])
	_check("first kart is on the kart track", track.kart_track.simulator.karts.size() == 1 and track.club_track.simulator.karts.is_empty())
	_check("outer tracks hidden", not track.world_track_image.visible and not track.club_track.visible)
	_check("view is zoomed in", track.world_root.scale.x > 7.0)
	_check("no view button yet", not _main.get_node("MainViewUI/TrackViewButton").visible)
	track.toggle_track_view()
	_check("cannot leave the kart track yet", track.get_view_level() == track.KART_LEVEL)
	print("NESTED paid lap length kart=", snappedf(track.kart_track.simulator.authored_lap_length, 1.0), " club=", snappedf(track.club_track.simulator.authored_lap_length, 1.0), " gp=", snappedf(track.simulator.authored_lap_length, 1.0))
	await _shot("1_start")


func _test_club_unlock() -> void:
	var track: Node = _track()
	GameEvents.CheatAddCurrency.emit(100000)
	_buy("BuyNextMX5")
	_buy("BasePayStep")
	_buy("BuyNextJunk", 2)
	_buy("BuyNextRental", 2)
	_buy("BuyNextSport", 2)
	for save_id in ["BuyNextSuper", "BuyNextMX5", "BuyNextFormula4", "GPTrack"]:
		_buy(save_id)
		_check(save_id + " needs the club track", _level(save_id) == 0)
	await _wait(5.0)
	await _shot("2_kart_field")
	_buy("ClubTrack")
	await _wait(5.0)
	_check("tracks run side by side once warmed up", _thread_orders() == [-1, -1, -1])
	_check("club track opened", track.club_track.visible and not track.world_track_image.visible)
	_check("zoomed out to the club track", track.get_view_level() == track.CLUB_LEVEL and track.world_root.scale.x > 2.0 and track.world_root.scale.x < 7.0)
	_check("one MX-5 came with it", _classes(track.club_track.simulator) == [&"MX5"])
	_check("view button shown", _main.get_node("MainViewUI/TrackViewButton").visible)
	await _shot("3_club")
	track.toggle_track_view()
	await _wait(1.5)
	_check("zooms back to karts", track.world_root.scale.x > 7.0)
	track.toggle_track_view()
	await _wait(1.5)
	track.cinematic_camera.enter(track.club_track.simulator.karts[0])
	await _wait(1.5)
	var on_screen: Vector2 = track.club_track.simulator.karts[0].get_global_transform_with_canvas().origin
	_check("follow camera keeps a club kart centred", on_screen.distance_to(Vector2(960.0, 540.0)) < 200.0)
	await _shot("4_follow")
	track.cinematic_camera.exit()


func _test_gp_unlock() -> void:
	var track: Node = _track()
	for save_id in ["BuyNextGT3", "BuyNextFormula2"]:
		_buy(save_id)
		_check(save_id + " needs the GP track", _level(save_id) == 0)
	_buy("BuyNextFormula4")
	_buy("GPTrack")
	await _wait(6.0)
	_check("zoomed out to the GP track", track.world_root.scale == Vector2.ONE and track.world_root.position == Vector2.ZERO)
	_check("one GT3 came with it", _classes(track.simulator) == [&"GT3"])
	await _shot("5_gp")


func _test_long_run() -> void:
	var track: Node = _track()
	for save_id in ["BuyNextJunk", "BuyNextRental", "BuyNextSport"]:
		_buy(save_id, 4)
	_buy("BuyNextSuper", 2)
	_buy("BuyNextMX5", 6)
	_buy("BuyNextGT3", 3)
	_buy("BuyNextFormula2", 3)
	_laps.clear()
	_pay.clear()
	_pit_stops.clear()
	for sim in track._simulators():
		sim.time_scale = 4.0
	await _wait(75.0)
	_check("each class on its own track", _only(track.kart_track.simulator, track.KART_TRACK_CLASSES) and _only(track.club_track.simulator, track.CLUB_TRACK_CLASSES) and _only(track.simulator, [&"GT3", &"Formula2"]))
	for track_name in ["kart", "club", "gp"]:
		_check("laps, pay and pit stops on " + track_name, int(_laps.get(track_name, 0)) > 8 and int(_pay.get(track_name, 0)) > 0 and int(_pit_stops.get(track_name, 0)) > 1)
	print("NESTED 300 s race: laps=", _laps, " pay=", _pay, " left pits=", _pit_stops, " waiting=", track.get_pending_spawn_count())
	await _shot("6_full")
	for save_id in ["GPTrack", "ClubTrack"]:
		_check(save_id + " bought once", _level(save_id) == 1)
	track.toggle_track_view()
	await _wait(1.5)
	await _shot("7_club_full")
	for sim in track._simulators():
		sim.time_scale = 1.0
	var costs: PackedStringArray = []
	for sim in track._simulators():
		var started: int = Time.get_ticks_usec()
		for step in COST_STEPS:
			sim._process(RaceSimulator.FIXED_DT)
		costs.append("%.2f ms (%d karts)" % [float(Time.get_ticks_usec() - started) / 1000.0 / float(COST_STEPS), sim.karts.size()])
	print("NESTED cost per frame kart, club, gp: ", ", ".join(costs))


func _test_saves() -> void:
	_main.get_node("SaveManager").save_now()
	await _boot(1)
	_check("GP track still open after loading", _track().get_open_level() == _track().GP_LEVEL and _track().world_track_image.visible and _track().club_track.visible)
	_check("no replayed zoom after loading", _track().world_root.scale == Vector2.ONE)
	SaveManager.write_slot(2, {"version": 1, "money": 5, "circuit": "Spa", "upgrades": {"BasePayStep": 1, "BuyNextJunk": 1, "BuyNextRental": 1, "BuyNextSport": 1, "BuyNextMX5": 2, "BuyNextGT3": 1}})
	await _boot(2)
	_check("old save with a GT3 opens every track", _track().get_open_level() == _track().GP_LEVEL and _track().get_circuit_name() == "Mugello")
