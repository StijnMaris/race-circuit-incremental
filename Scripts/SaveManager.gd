class_name SaveManager extends Node

signal reload_requested

enum SlotState { EMPTY, USED, DAMAGED, TOO_NEW }

const VERSION: int = 2
const SLOT_COUNT: int = 3
const AUTOSAVE_MSEC: int = 120000
const SECTION: String = "save"

static var save_dir: String = "user://"
static var force_enabled: bool = false
static var active_slot: int = 0
static var pending_slot: int = 0

@export var economy: Economy
@export var track: Node
@export var upgrades_menu: Control
@export var main_menu: Control

var _enabled: bool = false
var _dirty: bool = false
var _last_save_msec: int = 0

static func slot_path(slot: int) -> String:
	return save_dir.path_join("save_%d.cfg" % slot)

static func read_slot(slot: int) -> Dictionary:
	var path: String = slot_path(slot)
	var found: bool = false
	for candidate: String in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		found = true
		var data: Dictionary = _read_file(candidate)
		if data.is_empty():
			continue
		if candidate != path:
			push_warning("SaveManager: %s is missing or unreadable, using its backup" % path)
		var state: SlotState = SlotState.TOO_NEW if data["version"] > VERSION else SlotState.USED
		return {"state": state, "data": data}
	return {"state": SlotState.DAMAGED if found else SlotState.EMPTY, "data": {}}

static func write_slot(slot: int, data: Dictionary) -> Error:
	if read_slot(slot)["state"] == SlotState.TOO_NEW:
		return ERR_UNAVAILABLE
	var path: String = slot_path(slot)
	var config := ConfigFile.new()
	for key: String in data:
		config.set_value(SECTION, key, data[key])
	DirAccess.make_dir_recursive_absolute(save_dir)
	var error: Error = config.save(path + ".tmp")
	if error != OK:
		return error
	if FileAccess.file_exists(path) and not _read_file(path).is_empty():
		error = DirAccess.rename_absolute(path, path + ".bak")
		if error != OK:
			return error
	return DirAccess.rename_absolute(path + ".tmp", path)

static func delete_slot(slot: int) -> void:
	if read_slot(slot)["state"] == SlotState.TOO_NEW:
		return
	var path: String = slot_path(slot)
	for candidate: String in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)

static func copy_slot(from_slot: int, to_slot: int) -> bool:
	var source: Dictionary = read_slot(from_slot)
	var target_state: SlotState = read_slot(to_slot)["state"]
	if from_slot == to_slot or source["state"] != SlotState.USED:
		return false
	if target_state != SlotState.EMPTY and target_state != SlotState.USED:
		return false
	return write_slot(to_slot, source["data"]) == OK

static func _read_file(path: String) -> Dictionary:
	var config := ConfigFile.new()
	if config.load(path) != OK or not config.has_section(SECTION):
		return {}
	var data: Dictionary = {}
	for key: String in config.get_section_keys(SECTION):
		data[key] = config.get_value(SECTION, key)
	if not data.get("version") is int:
		return {}
	if data["version"] <= VERSION and not (data.get("money") is int and data.get("upgrades") is Dictionary):
		return {}
	return data

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var slot: int = pending_slot
	pending_slot = 0
	active_slot = 0
	_enabled = force_enabled or get_tree().current_scene == get_parent()
	if not _enabled:
		return
	GameEvents.UpgradePurchased.connect(_on_upgrade_purchased)
	GameEvents.CircuitSwitched.connect(_mark_dirty)
	if slot > 0:
		_load_slot(slot)

func _process(_delta: float) -> void:
	if _dirty or Time.get_ticks_msec() - _last_save_msec >= AUTOSAVE_MSEC:
		save_now()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_now()

func is_enabled() -> bool:
	return _enabled

func pick_slot(slot: int) -> void:
	pending_slot = slot
	if get_tree().current_scene == get_parent():
		get_tree().reload_current_scene.call_deferred()
	else:
		reload_requested.emit()

func save_now() -> void:
	if not _enabled or active_slot == 0:
		return
	_dirty = false
	_last_save_msec = Time.get_ticks_msec()
	var error: Error = write_slot(active_slot, _collect())
	if error != OK:
		push_warning("SaveManager: could not save slot %d (error %d)" % [active_slot, error])

func _collect() -> Dictionary:
	var manager: UpgradeManager = _upgrade_manager()
	return {
		"version": VERSION,
		"money": economy.currentMoney,
		"circuit": track.get_circuit_name(),
		"upgrades": manager.export_levels(),
		"kart_count": 1 + manager.bought_kart_count(),
		"saved_at": int(Time.get_unix_time_from_system()),
	}

func _load_slot(slot: int) -> void:
	var saved: Dictionary = read_slot(slot)
	if saved["state"] != SlotState.EMPTY and saved["state"] != SlotState.USED:
		return
	var data: Dictionary = saved["data"]
	if not data.is_empty():
		track.restore_circuit(str(data.get("circuit", "")))
		var levels: Dictionary = CarParts.convert_kits(data["upgrades"], _upgrade_manager().GetUpgrades())
		_upgrade_manager().restore_levels(_with_needed_tracks(levels))
		track.finish_track_reveal()
		economy.restore_money(data["money"])
	active_slot = slot
	_last_save_msec = Time.get_ticks_msec()
	if data.is_empty():
		save_now()
	main_menu.StartGame()

func _with_needed_tracks(saved_levels: Dictionary) -> Dictionary:
	var levels: Dictionary = saved_levels.duplicate()
	for gp_car: String in ["BuyNextGT3", "BuyNextFormula2", "BuyNextMP4", "BuyNextFormula1", "BuyNextLMP2", "BuyNextHypercar"]:
		if int(levels.get(gp_car, 0)) > 0:
			levels["GPTrack"] = 1
	for club_car: String in ["BuyNextSuper", "BuyNextMX5", "BuyNextFormula4", "GPTrack"]:
		if int(levels.get(club_car, 0)) > 0:
			levels["ClubTrack"] = 1
	return levels

func _upgrade_manager() -> UpgradeManager:
	return upgrades_menu.upgradeManagerNode as UpgradeManager

func _on_upgrade_purchased(_upgrade_data: UpgradeData) -> void:
	_mark_dirty()

func _mark_dirty() -> void:
	_dirty = true
