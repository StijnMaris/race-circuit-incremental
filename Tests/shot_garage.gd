extends Node

const PANEL_WIDTH: float = 568.0
const TOP_BAR_HEIGHT: float = 100.0
const CARD_MARGIN: float = 140.0
const STATES_ZOOM: float = 0.6
const PATH_ZOOM: float = 0.55
const FAR_SHOT_ZOOM: float = 0.3
const SETTLE_SECONDS: float = 0.8
const REFRESH_RUNS: int = 100
const PAN_FRAMES: int = 120

var _menu: Node
var _manager: UpgradeManager
var _positions: Dictionary
var _by_id: Dictionary = {}
var _folder: String = "user://"


func _ready() -> void:
	get_tree().create_timer(60.0, true, false, true).timeout.connect(func() -> void:
		print("SHOT WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	process_mode = PROCESS_MODE_ALWAYS
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		_folder = args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_folder))
	await _open_garage()
	await _shoot_start()
	await _shoot_states()
	await _shoot_path()
	await _shoot_far()
	await _shoot_full()
	_time_refresh()
	await _time_frames()
	_time_money_changes()
	get_tree().quit()


func _open_garage() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	get_tree().paused = false
	main.get_node("MainMenu").visible = false
	main.get_node("Track").process_mode = PROCESS_MODE_DISABLED
	GameEvents.UpgradesMenuButtonPressed.emit()
	await get_tree().create_timer(0.5).timeout
	_menu = main.get_node("UpgradesMenu")
	if GameEvents.CurrencyChanged.is_connected(_menu.OnMoneyChanged):
		GameEvents.CurrencyChanged.disconnect(_menu.OnMoneyChanged)
	get_viewport().gui_disable_input = true
	_menu.set_process_input(false)
	_manager = _menu.upgradeManagerNode
	_positions = UpgradeTreeLayout.compute(_manager.GetUpgrades())
	for upgrade in _manager.GetUpgrades():
		_by_id[String(upgrade.saveID)] = upgrade


func _shoot_start() -> void:
	_clear_levels()
	_apply_situation(0)
	_menu.SelectData(_by_id["BasePayStep"])
	_frame_around_base(1.0)
	await _save("start")


func _shoot_states() -> void:
	_clear_levels()
	var base: UpgradeData = _by_id["BasePayStep"]
	_manager.levels[base] = base.maxLevel
	var money: int = _money_for_mixed_affordability()
	_apply_situation(money)
	_frame_around_base(STATES_ZOOM)
	_menu.SelectData(base)
	_print_states_in_view(money)
	await _save("states")


func _shoot_path() -> void:
	_clear_levels()
	var deepest: UpgradeData = _deepest_upgrade()
	var chain: Array[UpgradeData] = [_by_id["BasePayStep"]]
	_collect_requirements(deepest, chain)
	for upgrade in chain:
		_manager.levels[upgrade] = 1
	_apply_situation(deepest.cost_at(0))
	_menu.SelectData(deepest)
	chain.append(deepest)
	_frame(chain)
	_menu.zoom = maxf(_menu.zoom, PATH_ZOOM)
	_menu._apply_zoom()
	_center_on(Rect2(_positions[deepest] as Vector2, Vector2.ZERO).grow(CARD_MARGIN).expand((_positions[deepest] as Vector2) + Vector2(0.0, 700.0)))
	print("SHOT path selected=", deepest.saveID)
	await _save("path")


func _shoot_far() -> void:
	_mix_levels()
	var money: int = _money_for_mixed_affordability()
	_apply_situation(money)
	_menu.SelectData(_first_buyable(money))
	_menu.zoom = FAR_SHOT_ZOOM
	_menu._apply_zoom()
	_center_on(_bounds_of(_shown_upgrades()))
	print("SHOT far money=", money, " min_zoom=", snappedf(_menu._min_zoom, 0.001))
	await _save("far")
	_apply_situation(0)
	await _save("far_refreshed")


func _shoot_full() -> void:
	for upgrade in _manager.GetUpgrades():
		_manager.levels[upgrade] = upgrade.maxLevel
	_apply_situation(1000000)
	_menu.SelectData(_by_id["BasePayStep"])
	_menu.zoom = 0.0
	_menu._apply_zoom()
	_center_on(_bounds_of(_manager.GetUpgrades()))
	await _save("full")


func _mix_levels() -> void:
	_clear_levels()
	var base: UpgradeData = _by_id["BasePayStep"]
	_manager.levels[base] = base.maxLevel
	for step in 3:
		var index: int = 0
		for upgrade in _manager.GetUpgrades():
			if _manager.levels[upgrade] == 0 and _tier_of(upgrade) == UpgradeNode.RevealTier.AVAILABLE:
				if index % 2 == 0:
					_manager.levels[upgrade] = upgrade.maxLevel
				index += 1


func _first_buyable(money: int) -> UpgradeData:
	for upgrade in _manager.GetUpgrades():
		var level: int = int(_manager.levels[upgrade])
		if level < upgrade.maxLevel and _tier_of(upgrade) == UpgradeNode.RevealTier.AVAILABLE and money >= upgrade.cost_at(level):
			return upgrade
	return _by_id["BasePayStep"]


func _shown_upgrades() -> Array[UpgradeData]:
	var shown: Array[UpgradeData] = []
	for upgrade in _manager.GetUpgrades():
		if _tier_of(upgrade) != UpgradeNode.RevealTier.HIDDEN:
			shown.append(upgrade)
	return shown


func _time_money_changes() -> void:
	for upgrade in _manager.GetUpgrades():
		_manager.levels[upgrade] = 1
	_menu.OnMoneyChanged(0)
	var started: int = Time.get_ticks_usec()
	for run in REFRESH_RUNS:
		_menu.OnMoneyChanged(1000000 if run % 2 == 0 else 0)
	var flipping_ms: float = float(Time.get_ticks_usec() - started) / 1000.0 / REFRESH_RUNS
	_menu.OnMoneyChanged(1)
	started = Time.get_ticks_usec()
	for run in REFRESH_RUNS:
		_menu.OnMoneyChanged(1 + run % 2)
	var steady_ms: float = float(Time.get_ticks_usec() - started) / 1000.0 / REFRESH_RUNS
	print("SHOT money change all_shown flipping_ms=", snappedf(flipping_ms, 0.001), " steady_ms=", snappedf(steady_ms, 0.001))

func _clear_levels() -> void:
	for upgrade in _manager.GetUpgrades():
		_manager.levels[upgrade] = 0


func _apply_situation(money: int) -> void:
	_menu.OnMoneyChanged(money)
	_menu.RefreshAll()


func _money_for_mixed_affordability() -> int:
	var costs: Array[int] = []
	for upgrade in _manager.GetUpgrades():
		var level: int = int(_manager.levels[upgrade])
		if level < upgrade.maxLevel and _tier_of(upgrade) == UpgradeNode.RevealTier.AVAILABLE:
			costs.append(upgrade.cost_at(level))
	if costs.is_empty():
		return 0
	costs.sort()
	var median: int = costs[(costs.size() - 1) / 2]
	return median if median < costs.back() else costs.front()


func _tier_of(upgrade: UpgradeData) -> int:
	return UpgradeNode.TierForOwnedSet(upgrade, _manager.levels)


func _print_states_in_view(money: int) -> void:
	var counts: Dictionary = {"can_buy": 0, "cant_afford": 0, "maxed": 0, "locked": 0, "unknown": 0}
	var area: Rect2 = _view_area()
	for upgrade in _manager.GetUpgrades():
		var screen: Vector2 = _menu.pan_offset + (_positions[upgrade] as Vector2) * _menu.zoom
		var tier: int = _tier_of(upgrade)
		if tier == UpgradeNode.RevealTier.HIDDEN or not area.has_point(screen):
			continue
		var level: int = int(_manager.levels[upgrade])
		var state: String = "unknown"
		if tier == UpgradeNode.RevealTier.VISIBLE_LOCKED:
			state = "locked"
		elif tier == UpgradeNode.RevealTier.AVAILABLE:
			if level >= upgrade.maxLevel:
				state = "maxed"
			else:
				state = "can_buy" if money >= upgrade.cost_at(level) else "cant_afford"
		counts[state] += 1
	print("SHOT states money=", money, " in_view=", counts)


func _deepest_upgrade() -> UpgradeData:
	var deepest: UpgradeData = _by_id["BasePayStep"]
	for upgrade in _manager.GetUpgrades():
		if (_positions[upgrade] as Vector2).y < (_positions[deepest] as Vector2).y:
			deepest = upgrade
	return deepest


func _collect_requirements(upgrade: UpgradeData, found: Array[UpgradeData]) -> void:
	for requirement in upgrade.prerequisites:
		if not found.has(requirement):
			found.append(requirement)
			_collect_requirements(requirement, found)


func _view_area() -> Rect2:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	return Rect2(0.0, TOP_BAR_HEIGHT, viewport_size.x - PANEL_WIDTH, viewport_size.y - TOP_BAR_HEIGHT)


func _bounds_of(upgrades: Array[UpgradeData]) -> Rect2:
	var bounds := Rect2(_positions[upgrades[0]] as Vector2, Vector2.ZERO)
	for upgrade in upgrades:
		bounds = bounds.expand(_positions[upgrade] as Vector2)
	return bounds.grow(CARD_MARGIN)


func _frame(upgrades: Array[UpgradeData]) -> void:
	var bounds: Rect2 = _bounds_of(upgrades)
	var area: Rect2 = _view_area()
	_menu.zoom = minf(1.0, minf(area.size.x / bounds.size.x, area.size.y / bounds.size.y))
	_menu._apply_zoom()
	_center_on(bounds)


func _center_on(bounds: Rect2) -> void:
	_menu.pan_offset = _view_area().get_center() - bounds.get_center() * _menu.zoom
	_menu._apply_pan()


func _frame_around_base(wanted_zoom: float) -> void:
	_menu.zoom = wanted_zoom
	_menu._apply_zoom()
	var area: Rect2 = _view_area()
	var anchor := Vector2(area.get_center().x, area.end.y - CARD_MARGIN * _menu.zoom - 40.0)
	_menu.pan_offset = anchor - (_positions[_by_id["BasePayStep"]] as Vector2) * _menu.zoom
	_menu._apply_pan()


func _save(shot_name: String) -> void:
	await get_tree().create_timer(SETTLE_SECONDS).timeout
	await RenderingServer.frame_post_draw
	var path: String = _folder.path_join("garage_%s.png" % shot_name)
	var error: Error = get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", shot_name, " zoom=", snappedf(_menu.zoom, 0.001), " err=", error, " path=", ProjectSettings.globalize_path(path))


func _time_refresh() -> void:
	var started: int = Time.get_ticks_usec()
	for run in REFRESH_RUNS:
		_menu.RefreshAll()
	var average_ms: float = float(Time.get_ticks_usec() - started) / 1000.0 / REFRESH_RUNS
	print("SHOT RefreshAll avg_ms=", snappedf(average_ms, 0.001))


func _time_frames() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var home: Vector2 = _menu.pan_offset
	for frame in 10:
		await get_tree().process_frame
	var started: int = Time.get_ticks_usec()
	for frame in PAN_FRAMES:
		_menu.pan_offset = home + Vector2.from_angle(TAU * frame / PAN_FRAMES) * 200.0
		_menu._apply_pan()
		await get_tree().process_frame
	var average_ms: float = float(Time.get_ticks_usec() - started) / 1000.0 / PAN_FRAMES
	print("SHOT frame avg_ms=", snappedf(average_ms, 0.001))
