extends Node

const TEST_DIR: String = "user://garage_test"

var _failures: int = 0
var _main: Node


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	get_tree().create_timer(55.0, true, false, true).timeout.connect(func() -> void:
		print("GARAGE WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")


func _run() -> void:
	SaveManager.save_dir = TEST_DIR
	SaveManager.force_enabled = true
	await _test_first_open_after_loading()
	await _test_first_open_of_a_new_game()
	SaveManager.delete_slot(1)
	print("GARAGE DONE failures=%d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _test_first_open_after_loading() -> void:
	SaveManager.write_slot(1, {"version": 2, "money": 40, "circuit": "Mugello", "upgrades": {"BasePayStep": 1, "BuyNextJunk": 5, "BuyNextRental": 1}})
	await _boot(1)
	var menu: Control = _main.get_node("UpgradesMenu")
	menu.show()
	await get_tree().process_frame
	_check("a loaded game opens on a card you can still buy: %s" % menu.selected_data.saveID, _can_buy(menu, menu.selected_data))

	var maxed: UpgradeData = _upgrade(menu, "BasePayStep")
	menu.SelectData(maxed)
	menu.hide()
	menu.show()
	await get_tree().process_frame
	_check("later openings keep the card you were on", menu.selected_data == maxed)


func _test_first_open_of_a_new_game() -> void:
	SaveManager.delete_slot(1)
	await _boot(1)
	var menu: Control = _main.get_node("UpgradesMenu")
	menu.show()
	await get_tree().process_frame
	_check("a new game opens on Better Base Pay: %s" % menu.selected_data.saveID, menu.selected_data == _upgrade(menu, "BasePayStep"))


func _can_buy(menu: Control, upgrade: UpgradeData) -> bool:
	var level: int = int(menu._manager().levels[upgrade])
	return menu._manager().isUnlocked(upgrade) and level < upgrade.maxLevel and menu.current_money >= upgrade.cost_at(level) and not menu._is_blocked(upgrade)


func _upgrade(menu: Control, save_id: String) -> UpgradeData:
	for upgrade in menu._manager().GetUpgrades():
		if String(upgrade.saveID) == save_id:
			return upgrade
	return null


func _boot(slot: int) -> void:
	if _main != null:
		_main.free()
	get_tree().paused = false
	SaveManager.pending_slot = slot
	_main = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().process_frame


func _check(label: String, passed: bool) -> void:
	if not passed:
		_failures += 1
		print("GARAGE FAIL ", label)
