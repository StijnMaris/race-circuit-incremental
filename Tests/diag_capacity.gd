extends Node

const WATCHDOG_SECONDS: float = 120.0
const UPGRADE_DATABASE_PATH: String = "res://Resources/UpgradeDatabase.tres"


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("CAPACITY WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	var main_menu: Node = _find_by_script(main, "MainMenu.gd")
	if main_menu != null and main_menu is CanvasItem:
		(main_menu as CanvasItem).visible = false
	var upgrades_menu: Node = main.get_node_or_null("UpgradesMenu")
	if upgrades_menu != null and upgrades_menu is CanvasItem:
		(upgrades_menu as CanvasItem).visible = false
	var track: Node = _find_by_script(main, "Track.gd")
	if track == null:
		_fail("track not found")
		return
	var simulator: Node = track.get("simulator")
	if simulator == null:
		_fail("simulator not found")
		return
	simulator.call("set_mistakes_enabled", false)
	var database: UpgradeDatabase = load(UPGRADE_DATABASE_PATH) as UpgradeDatabase
	if database == null:
		_fail("could not load UpgradeDatabase")
		return
	var cap12: UpgradeData = _find_upgrade(database, "VenueCapacity12")
	var cap16: UpgradeData = _find_upgrade(database, "VenueCapacity16")
	var cap20: UpgradeData = _find_upgrade(database, "VenueCapacity20")
	if cap12 == null or cap16 == null or cap20 == null:
		_fail("capacity upgrades missing from database")
		return

	var base_cap: int = int(track.call("get_field_capacity"))
	if base_cap != 8:
		_fail("base cap expected 8, got %d" % base_cap)
		return

	GameEvents.IncreaseCarAmount.emit(10)
	await _wait_for_kart_count(simulator, 8, 30.0)
	await _wait_seconds(1.5)
	var gated_karts: int = (simulator.get("karts") as Array).size()
	var gated_pending: int = int(track.call("get_pending_spawn_count"))
	if gated_karts != 8 or gated_pending <= 0:
		_fail("gated field expected 8 karts and pending spawns, got karts=%d pending=%d" % [gated_karts, gated_pending])
		return

	GameEvents.CheatAddCurrency.emit(10000)
	GameEvents.UpgradeRequested.emit(_find_upgrade(database, "BasePayStep"))
	GameEvents.UpgradeRequested.emit(cap12)
	var cap_after_12: int = int(track.call("get_field_capacity"))
	if cap_after_12 != 12:
		_fail("cap after VenueCapacity12 expected 12, got %d" % cap_after_12)
		return
	await _wait_for_pending_zero(track, 30.0)
	await _wait_seconds(1.5)
	var karts_after_12: int = (simulator.get("karts") as Array).size()
	var pending_after_12: int = int(track.call("get_pending_spawn_count"))
	if pending_after_12 != 0:
		_fail("pending after VenueCapacity12 expected 0, got %d" % pending_after_12)
		return
	if karts_after_12 < 12:
		GameEvents.IncreaseCarAmount.emit(12 - karts_after_12)
		await _wait_for_kart_count(simulator, 12, 30.0)
		await _wait_seconds(1.0)
		karts_after_12 = (simulator.get("karts") as Array).size()
		pending_after_12 = int(track.call("get_pending_spawn_count"))
	if karts_after_12 != 12 or pending_after_12 != 0:
		_fail("field after VenueCapacity12 expected 12 karts and no pending, got karts=%d pending=%d" % [karts_after_12, pending_after_12])
		return

	GameEvents.UpgradeRequested.emit(cap16)
	var cap_after_16: int = int(track.call("get_field_capacity"))
	if cap_after_16 != 16:
		_fail("cap after VenueCapacity16 expected 16, got %d" % cap_after_16)
		return
	GameEvents.UpgradeRequested.emit(cap20)
	var cap_after_20: int = int(track.call("get_field_capacity"))
	if cap_after_20 != 20:
		_fail("cap after VenueCapacity20 expected 20, got %d" % cap_after_20)
		return

	print("CAPACITY base_cap=%d caps=%d,%d,%d gated_karts=%d gated_pending=%d karts=%d pending=%d" % [base_cap, cap_after_12, cap_after_16, cap_after_20, gated_karts, gated_pending, karts_after_12, pending_after_12])
	get_tree().quit()


func _wait_for_kart_count(simulator: Node, count: int, timeout: float) -> void:
	var deadline: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while (simulator.get("karts") as Array).size() < count and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _wait_for_pending_zero(track: Node, timeout: float) -> void:
	var deadline: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while int(track.call("get_pending_spawn_count")) > 0 and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _wait_seconds(seconds: float) -> void:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _fail(message: String) -> void:
	print("CAPACITY FAIL: %s" % message)
	get_tree().quit(1)


func _find_upgrade(database: UpgradeDatabase, save_id: String) -> UpgradeData:
	for upgrade in database.upgrades:
		if upgrade != null and String(upgrade.saveID) == save_id:
			return upgrade
	return null


func _find_by_script(node: Node, script_name: String) -> Node:
	var script: Script = node.get_script() as Script
	if script != null and script.resource_path.ends_with(script_name):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, script_name)
		if found != null:
			return found
	return null
