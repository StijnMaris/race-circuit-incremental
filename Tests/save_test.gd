extends Node

const TEST_DIR: String = "user://save_test"
const MAIN_SCENE: PackedScene = preload("res://Scenes/main.tscn")

var _main: Node
var _failures: int = 0
var _checks: int = 0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	get_tree().create_timer(150.0, true, false, true).timeout.connect(func() -> void:
		print("SAVE WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")

func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		print("SAVE FAIL: ", label)

func _wait_frames(count: int = 2) -> void:
	for i in count:
		await get_tree().process_frame

func _boot(slot: int = 0) -> void:
	if _main != null:
		_main.free()
		_main = null
	get_tree().paused = false
	SaveManager.pending_slot = slot
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	await _wait_frames()

func _node(path: String) -> Node:
	return _main.get_node(path)

func _manager() -> UpgradeManager:
	return _node("UpgradesMenu").upgradeManagerNode as UpgradeManager

func _upgrade(save_id: String) -> UpgradeData:
	for data in _manager().upgradeDatabase.upgrades:
		if String(data.saveID) == save_id:
			return data
	return null

func _buy_everything() -> void:
	GameEvents.CheatAddCurrency.emit(1000000000)
	var bought: bool = true
	while bought:
		bought = false
		for data in _manager().upgradeDatabase.upgrades:
			if int(_manager().levels[data]) < data.maxLevel and _manager().isUnlocked(data):
				GameEvents.UpgradeRequested.emit(data)
				bought = true

func _kart_classes() -> Dictionary:
	var counts: Dictionary = {}
	var track: Node = _node("Track")
	for kart in track.simulator.karts:
		var class_id: StringName = kart.vehicle_class.class_id
		counts[class_id] = int(counts.get(class_id, 0)) + 1
	for class_id in track._pending_pit_spawn_classes:
		counts[class_id] = int(counts.get(class_id, 0)) + 1
	return counts

func _pace() -> Dictionary:
	var track: Node = _node("Track")
	var kart: Kart = track.simulator.karts[0]
	var values: Dictionary = {
		"top_speed": snappedf(kart.top_speed, 0.001),
		"speed_multiplier": snappedf(kart.speed_multiplier, 0.00001),
		"capacity": track.get_field_capacity(),
		"income": _manager().currentIncomePerLap,
	}
	for class_id in track._class_speed_multipliers:
		values[class_id] = snappedf(float(track._class_speed_multipliers[class_id]), 0.00001)
	return values

func _file_text(slot: int) -> String:
	return FileAccess.get_file_as_string(SaveManager.slot_path(slot))

func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _clear_test_dir() -> void:
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	for file_name in DirAccess.get_files_at(TEST_DIR):
		DirAccess.remove_absolute(TEST_DIR.path_join(file_name))

func _real_saves() -> Dictionary:
	var contents: Dictionary = {}
	for slot in range(1, SaveManager.SLOT_COUNT + 1):
		var path: String = "user://save_%d.cfg" % slot
		contents[slot] = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	return contents

func _run() -> void:
	var real_before: Dictionary = _real_saves()
	SaveManager.save_dir = TEST_DIR
	_clear_test_dir()

	await _boot(1)
	_check("test load leaves saving off", not _node("SaveManager").is_enabled())
	_node("SaveManager").save_now()
	_check("nothing written while off", DirAccess.get_files_at(TEST_DIR).is_empty())

	SaveManager.force_enabled = true
	await _test_menu_flow()
	await _test_round_trip()
	await _test_copy_and_backup()
	await _test_old_kits()
	await _test_bad_files()
	await _test_active_slot_removed()

	_check("real saves untouched", _real_saves() == real_before)
	_clear_test_dir()
	print("SAVE checks=", _checks, " failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)

func _test_menu_flow() -> void:
	await _boot()
	var main_menu: Node = _node("MainMenu")
	var slots: Node = _node("SaveSlotsMenu")
	main_menu.playButton.pressed.emit()
	_check("play opens slot screen", slots.visible and not main_menu.visible)
	var picked: Array[int] = []
	_node("SaveManager").reload_requested.connect(func() -> void: picked.append(SaveManager.pending_slot))
	slots.slot_list.get_node("Slot1/Play").pressed.emit()
	_check("new game asks for a reload with the slot", picked == [1])
	await _boot(SaveManager.pending_slot)
	_check("new game starts the race", not get_tree().paused and not _node("MainMenu").visible)
	_check("new game writes its slot", SaveManager.read_slot(1)["state"] == SaveManager.SlotState.USED)
	_node("MainMenu").OpenMenu()
	_check("change save shown when paused", _node("MainMenu").changeSaveButton.visible)
	_check("play reads Resume", _node("MainMenu").playButton.text == "Resume")

func _test_round_trip() -> void:
	await _boot(1)
	GameEvents.CheatAddCurrency.emit(100000)
	for save_id in ["BuyNextJunk", "BuyNextJunk"]:
		GameEvents.UpgradeRequested.emit(_upgrade(save_id))
	_node("Track").OnSwitchTrackButtonPressed()
	await _wait_frames()
	var circuit: String = _node("Track").get_circuit_name()
	var money: int = _node("Economy").currentMoney
	var levels: Dictionary = _manager().export_levels()
	var data: Dictionary = SaveManager.read_slot(1)["data"]
	_check("purchase and circuit switch saved", data["upgrades"] == levels and data["circuit"] == circuit)
	_check("kart count saved", data["kart_count"] == 1 + _manager().bought_kart_count())
	_node("SaveManager").save_now()
	await _boot(1)
	_check("money restored", _node("Economy").currentMoney >= money and _node("Economy").currentMoney < money + 50)
	_check("levels restored", _manager().export_levels() == levels)
	_check("circuit restored", _node("Track").get_circuit_name() == circuit)
	var expected: int = 1 + _manager().bought_kart_count()
	Engine.time_scale = 8.0
	while _node("Track").get_pending_spawn_count() > 0:
		await get_tree().process_frame
	Engine.time_scale = 1.0
	_check("karts leave the pits", _node("Track").simulator.karts.size() == expected)

	_buy_everything()
	await _wait_frames()
	var full_levels: Dictionary = _manager().export_levels()
	var classes: Dictionary = _kart_classes()
	var pace: Dictionary = _pace()
	_node("SaveManager").save_now()
	await _boot(1)
	_check("full tree restored", _manager().export_levels() == full_levels)
	_check("kart classes match", _kart_classes() == classes)
	_check("speed, capacity and income match", _pace() == pace)
	_check("slots 2 and 3 untouched", SaveManager.read_slot(2)["state"] == SaveManager.SlotState.EMPTY and SaveManager.read_slot(3)["state"] == SaveManager.SlotState.EMPTY)

func _test_copy_and_backup() -> void:
	_check("copy succeeds", SaveManager.copy_slot(1, 2))
	_check("copy matches", SaveManager.read_slot(2)["data"] == SaveManager.read_slot(1)["data"])
	var copy_text: String = _file_text(2)
	GameEvents.CheatAddCurrency.emit(777)
	_node("SaveManager").save_now()
	_check("later saves leave the copy alone", _file_text(2) == copy_text)
	_node("SaveManager").save_now()
	var backup_money: int = SaveManager.read_slot(1)["data"]["money"]
	_write_text(SaveManager.slot_path(1), "not a save [[[")
	var saved: Dictionary = SaveManager.read_slot(1)
	_check("broken save falls back to backup", saved["state"] == SaveManager.SlotState.USED and saved["data"]["money"] == backup_money)
	_write_text(SaveManager.slot_path(1) + ".bak", "")
	_check("two broken files are damaged", SaveManager.read_slot(1)["state"] == SaveManager.SlotState.DAMAGED)
	_check("damaged slot cannot be copied over", not SaveManager.copy_slot(2, 1))
	SaveManager.delete_slot(1)
	_check("damaged slot can be deleted", SaveManager.read_slot(1)["state"] == SaveManager.SlotState.EMPTY)

func _test_bad_files() -> void:
	SaveManager.write_slot(3, {"version": 1, "money": 5, "circuit": "Nowhere", "upgrades": {"Nope": 3, "BuyNextJunk": 99}})
	await _boot(3)
	_check("unknown upgrade skipped", _manager().export_levels() == {"BuyNextJunk": _upgrade("BuyNextJunk").maxLevel})
	_check("unknown circuit keeps default", _node("Track").get_circuit_name() == _node("Track").trackNames[0])
	_check("money restored with unknown entries", _node("Economy").currentMoney >= 5)

	_write_text(SaveManager.slot_path(3), "[save]\nversion=99\nsomething_new=true\n")
	var newer_text: String = _file_text(3)
	_check("newer save detected", SaveManager.read_slot(3)["state"] == SaveManager.SlotState.TOO_NEW)
	_node("SaveManager").save_now()
	SaveManager.copy_slot(2, 3)
	SaveManager.delete_slot(3)
	await _boot(3)
	_node("SaveManager").save_now()
	_check("newer save not changed", _file_text(3) == newer_text)
	_check("newer save not played", SaveManager.active_slot == 0)

func _test_old_kits() -> void:
	var upgrades: Dictionary = {"BasePayStep": 1, "ClubTrack": 1, "GPTrack": 1}
	for car: String in ["Junk", "Rental", "Sport", "MX5", "S2000", "GT4", "Formula4", "Super", "GT3", "LMP2", "Hypercar", "Formula2", "MP4", "Formula1"]:
		upgrades["BuyNext" + car] = 1
		upgrades[car + "Power"] = 1
		upgrades[car + "Corner"] = 1
	SaveManager.write_slot(3, {"version": 1, "money": 5, "circuit": "Mugello", "upgrades": upgrades})
	await _boot(3)
	var levels: Dictionary = _manager().export_levels()
	var parts: int = 0
	for data in _manager().upgradeDatabase.upgrades:
		if CarParts.is_part(data) and int(_manager().levels[data]) > 0:
			parts += 1
			_check("%s starts at tier 1" % data.saveID, int(_manager().levels[data]) == 1)
			_check("%s is reachable" % data.saveID, _manager().isUnlocked(data))
	_check("kits became parts", parts >= 14 * 4)
	for save_id: String in upgrades:
		if save_id.ends_with("Power") or save_id.ends_with("Corner"):
			_check("%s is gone" % save_id, not levels.has(save_id))
		else:
			_check("%s is kept" % save_id, int(levels.get(save_id, 0)) == 1)
	_check("money is kept", _node("Economy").currentMoney >= 5 and _node("Economy").currentMoney < 100)
	_node("SaveManager").save_now()
	_check("saved as version 2", SaveManager.read_slot(3)["data"]["version"] == 2)
	SaveManager.delete_slot(3)

func _test_active_slot_removed() -> void:
	await _boot(2)
	var main_menu: Node = _node("MainMenu")
	var slots: Node = _node("SaveSlotsMenu")
	main_menu.OpenMenu()
	main_menu.changeSaveButton.pressed.emit()
	slots.slot_list.get_node("Slot2/Delete").pressed.emit()
	_check("delete asks first", slots.confirm_layer.visible and SaveManager.read_slot(2)["state"] == SaveManager.SlotState.USED)
	slots.confirm_yes_button.pressed.emit()
	slots.back_button.pressed.emit()
	_node("SaveManager").save_now()
	_check("deleted slot is not saved again", SaveManager.read_slot(2)["state"] == SaveManager.SlotState.EMPTY)
	_check("menu offers Play after losing the slot", main_menu.visible and main_menu.playButton.text == "Play")
