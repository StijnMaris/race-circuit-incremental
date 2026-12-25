extends Node

const TRACK_SCRIPT: Script = preload("res://Scripts/Track.gd")
const MAIN_SCENE: PackedScene = preload("res://Scenes/main.tscn")
const TEST_DIR: String = "user://nested_tracks_test"
const KART_CLASSES: Array[StringName] = [&"JunkKart", &"RentalKart", &"SportKart"]
const KART_SPAWNS_IN_RACE: int = 1
const CLUB_SPAWNS_IN_RACE: int = 7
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
	get_tree().create_timer(200.0, true, false, true).timeout.connect(func() -> void:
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
	var track_name: String = "club" if kart.get_parent() == _track().simulator else "kart"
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


func _classes_on_right_track() -> bool:
	for kart in _track().simulator.karts:
		if KART_CLASSES.has(kart.vehicle_class.class_id):
			return false
	for kart in _track().kart_track.simulator.karts:
		if not KART_CLASSES.has(kart.vehicle_class.class_id):
			return false
	return true


func _run() -> void:
	SaveManager.save_dir = TEST_DIR
	SaveManager.force_enabled = true
	TRACK_SCRIPT.set("force_nested_tracks", true)
	SaveManager.delete_slot(1)
	SaveManager.delete_slot(2)
	await _boot(1)
	await _test_start()
	await _test_unlock()
	await _test_long_run()
	await _test_saves()
	SaveManager.delete_slot(1)
	SaveManager.delete_slot(2)
	print("NESTED checks=", _checks, " failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _test_start() -> void:
	var track: Node = _track()
	await _wait(3.0)
	_check("first kart is on the kart track", track.kart_track.simulator.karts.size() == 1 and track.simulator.karts.is_empty())
	_check("club track hidden", not track.world_track_image.visible and not track.is_club_open())
	_check("view is zoomed in", track.world_root.scale.x > 3.0)
	_check("first upgrade costs 1", _upgrade("BasePayStep").baseCost == 1)
	_check("no view button yet", not _main.get_node("MainViewUI/TrackViewButton").visible)
	track.toggle_track_view()
	_check("cannot leave the kart track yet", track.is_viewing_kart_track())
	print("NESTED kart lap=", snappedf(track.kart_track.simulator.lap_length, 1.0), " paid length kart=", snappedf(track.kart_track.simulator.authored_lap_length, 1.0), " club=", snappedf(track.simulator.authored_lap_length, 1.0), " home zoom=", snappedf(track.world_root.scale.x, 0.01))
	await _shot("1_start")


func _test_unlock() -> void:
	var track: Node = _track()
	GameEvents.CheatAddCurrency.emit(100000)
	_buy("BuyNextMX5")
	_buy("BasePayStep")
	_buy("BuyNextJunk", 2)
	_buy("BuyNextRental", 2)
	_buy("BuyNextSport", 2)
	for save_id in ["BuyNextSuper", "BuyNextMX5", "BuyNextFormula4"]:
		_buy(save_id)
		_check(save_id + " needs the club track", int(_manager().levels[_upgrade(save_id)]) == 0)
	await _wait(5.0)
	await _shot("2_kart_field")
	_buy("ClubTrack")
	_check("club track opened", track.is_club_open())
	for step in 3:
		await _wait(0.8)
		await _shot("3_zoom_%d" % step)
	await _wait(1.5)
	_check("zoomed out to the whole club track", track.world_root.scale == Vector2.ONE and track.world_root.position == Vector2.ZERO)
	_check("one MX-5 came with it", track.simulator.karts.size() == 1 and track.simulator.karts[0].vehicle_class.class_id == &"MX5")
	_check("kart track keeps its karts", track.kart_track.simulator.karts.size() == 7)
	_check("view button shown", _main.get_node("MainViewUI/TrackViewButton").visible)
	await _shot("4_club")
	track.toggle_track_view()
	await _wait(1.2)
	_check("zooms back in", track.world_root.scale.x > 3.0)
	track.cinematic_camera.enter(track.kart_track.simulator.karts[0])
	await _wait(1.2)
	var kart: Kart = track.kart_track.simulator.karts[0]
	var on_screen: Vector2 = kart.get_global_transform_with_canvas().origin
	_check("follow camera keeps a kart-track kart centred", on_screen.distance_to(Vector2(960.0, 540.0)) < 200.0)
	await _shot("5_follow")
	track.cinematic_camera.exit()
	track.toggle_track_view()
	await _wait(1.2)
	_check("back at the club view", track.world_root.scale == Vector2.ONE)


func _test_long_run() -> void:
	var track: Node = _track()
	for save_id in ["BuyNextJunk", "BuyNextRental", "BuyNextSport"]:
		_buy(save_id, 4)
	_buy("BuyNextSuper", 2)
	_buy("BuyNextMX5", 6)
	_buy("BuyNextS2000", 3)
	_laps.clear()
	_pay.clear()
	_pit_stops.clear()
	for sim in track._simulators():
		sim.time_scale = 4.0
	await _wait(75.0)
	_check("each track has its own limit", track.kart_track.simulator.karts.size() == 8 and track.simulator.karts.size() == 8)
	_check("each class on its own track", _classes_on_right_track())
	_check("Super Karts race on the club track", track.simulator.karts.any(func(kart: Kart) -> bool: return kart.vehicle_class.class_id == &"SuperKart"))
	_check("laps on both tracks", int(_laps.get("kart", 0)) > 8 and int(_laps.get("club", 0)) > 8)
	_check("pay from both tracks", int(_pay.get("kart", 0)) > 0 and int(_pay.get("club", 0)) > 0)
	_check("pit stops on both tracks", int(_pit_stops.get("kart", 0)) > KART_SPAWNS_IN_RACE and int(_pit_stops.get("club", 0)) > CLUB_SPAWNS_IN_RACE)
	print("NESTED 300 s race: laps=", _laps, " pay=", _pay, " left pits=", _pit_stops, " waiting=", track.get_pending_spawn_count())
	await _shot("6_full")
	for sim in track._simulators():
		sim.time_scale = 1.0
	_print_step_cost(8)
	while track.simulator.karts.size() < 20:
		track._spawn_kart(false, &"MX5")
	while track.kart_track.simulator.karts.size() < 20:
		track._spawn_kart(false, &"SportKart")
	_print_step_cost(20)


func _print_step_cost(kart_count: int) -> void:
	var costs: PackedStringArray = []
	for sim in _track()._simulators():
		var started: int = Time.get_ticks_usec()
		for step in COST_STEPS:
			sim._process(RaceSimulator.FIXED_DT)
		costs.append("%.2f ms" % (float(Time.get_ticks_usec() - started) / 1000.0 / float(COST_STEPS)))
	print("NESTED cost per frame with ", kart_count, " karts per track: kart track ", costs[0], ", club ", costs[1])


func _test_saves() -> void:
	_main.get_node("SaveManager").save_now()
	await _boot(1)
	_check("club track still open after loading", _track().is_club_open() and _track().world_track_image.visible)
	_check("no replayed zoom after loading", _track().world_root.scale == Vector2.ONE)
	SaveManager.write_slot(2, {"version": 1, "money": 5, "circuit": "Spa", "upgrades": {"BasePayStep": 1, "BuyNextJunk": 1, "BuyNextRental": 1, "BuyNextSport": 1, "BuyNextMX5": 2}})
	await _boot(2)
	_check("old save with an MX-5 opens the club track", _track().is_club_open() and _track().get_circuit_name() == "Mugello")
