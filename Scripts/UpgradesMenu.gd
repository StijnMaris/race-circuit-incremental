extends Control

const PANEL_WIDTH: float = 568.0
const TOP_BAR_HEIGHT: float = 100.0
const DESIGN_SIZE := Vector2(1920.0, 1080.0)
const ROOT_UPGRADE_ID: String = "BasePayStep"
const HERO_SIZE: float = 136.0
const HERO_MIN_SIZE: float = 96.0
const MIN_TEXT_SIZE: int = 16
const MIN_BUTTON_FONT_SIZE: int = 18
const VIEW_MARGIN: float = 24.0
const VIEW_MOVE_SECONDS: float = 0.45
const FAR_ZOOM: float = 0.45
var pan_limit: Vector2 = Vector2(700.0, 500.0)
var _min_zoom: float = 0.4

const KART_SPRITE_PATH: String = "res://Content/Art/f1_pixel.png"

@export var connectionsNode: GarageRopes
@export var buttonsNode: Node2D
@export var upgradeButtonScene: PackedScene
@export var upgradeManagerNode: Node
@export var trackNode: Node
@export var wallNode: ColorRect
@export var moneyLabel: Label
@export var rateLabel: Label
@export var rateTimer: Timer
@export var detailPanel: PanelContainer
@export var detailNameLabel: Label
@export var detailIcon: TextureRect
@export var unknownIcon: Texture2D
@export var detailPips: LevelPips
@export var detailStatusLabel: Label
@export var detailDescLabel: Label
@export var detailEffectHeadLabel: Label
@export var detailEffectLabel: Label
@export var detailTipLabel: Label
@export var detailTrackLabel: Label
@export var detailFlavourLabel: Label
@export var buyButton: Button
@export var closeButton: Button
@export var resetViewButton: Button
@export var zoomToNextButton: Button

var buttonMap: Dictionary = {}
var tierMap: Dictionary = {}
var _layout_positions: Dictionary = {}
var _layout_database: UpgradeDatabase = null
var current_money: int = 0
var _links: Array[Array] = []
var selected_data: UpgradeData = null

var isDraggingGroup: bool = false
var dragGrabOffset: Vector2 = Vector2.ZERO
var pan_offset: Vector2 = Vector2.ZERO
var reset_pan_offset: Vector2 = Vector2.ZERO
var zoom: float = 1.0
var _far: bool = false
var _has_been_opened: bool = false
var _view_tween: Tween = null
var _auto_zoom_click_done: bool = false

var _kart_icon: Texture2D = null
var _kart_icon_loaded: bool = false

func _ready() -> void:
	visibility_changed.connect(OnVisibilityChanged)
	GameEvents.UpgradePurchased.connect(OnUpgradePurchased)
	GameEvents.CurrencyChanged.connect(OnMoneyChanged)
	if closeButton != null:
		closeButton.pressed.connect(hide)
	if resetViewButton != null:
		resetViewButton.pressed.connect(ResetView)
	if zoomToNextButton != null:
		zoomToNextButton.pressed.connect(ZoomToNext)
	if buyButton != null:
		buyButton.pressed.connect(OnBuyButtonPressed)
	if rateTimer != null:
		rateTimer.timeout.connect(_update_rate)
	OnMoneyChanged(0)

	zoom = 1.0
	if _manager() != null:
		_compute_reset_pan()
		pan_offset = reset_pan_offset
		SpawnTree()
		_apply_zoom()
		_apply_pan()
		RefreshAll()
		_select_first_available()

	process_mode = PROCESS_MODE_INHERIT if visible else PROCESS_MODE_DISABLED

func _manager() -> UpgradeManager:
	return upgradeManagerNode as UpgradeManager

func _ensure_layout_positions() -> Dictionary:
	var manager := _manager()
	if manager == null:
		return _layout_positions
	var upgrades := manager.GetUpgrades()
	if _layout_positions.is_empty() or _layout_positions.size() != upgrades.size() or _layout_database != manager.upgradeDatabase:
		_layout_positions = UpgradeTreeLayout.compute(upgrades)
		_layout_database = manager.upgradeDatabase
		var min_x: float = INF
		var max_x: float = -INF
		var min_y: float = INF
		var max_y: float = -INF
		for pos in _layout_positions.values():
			var p: Vector2 = pos as Vector2
			min_x = minf(min_x, p.x)
			max_x = maxf(max_x, p.x)
			min_y = minf(min_y, p.y)
			max_y = maxf(max_y, p.y)
		var total_w: float = (max_x - min_x) + UpgradeNode.CARD_SIZE.x
		var total_h: float = (max_y - min_y) + UpgradeNode.CARD_SIZE.y
		var area: Vector2 = _screen_size() - Vector2(PANEL_WIDTH, TOP_BAR_HEIGHT)
		_min_zoom = clampf(minf(area.x / total_w, area.y / total_h) * 0.5, 0.1, 1.0)
	return _layout_positions

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		hide()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mouseButton := event as InputEventMouseButton
		if mouseButton.button_index == MOUSE_BUTTON_WHEEL_UP or mouseButton.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var is_over_detail: bool = detailPanel != null and detailPanel.get_global_rect().has_point(mouseButton.position)
			if mouseButton.pressed and not is_over_detail:
				_stop_view_tween()
				var old_zoom: float = zoom
				var factor: float = 1.1 if mouseButton.button_index == MOUSE_BUTTON_WHEEL_UP else (1.0 / 1.1)
				zoom = clampf(zoom * factor, _min_zoom, 1.0)
				if zoom != old_zoom:
					var board_pos: Vector2 = (mouseButton.position - pan_offset) / old_zoom
					pan_offset = mouseButton.position - board_pos * zoom
					_clamp_pan()
					_apply_zoom()
					_apply_pan()
			return
		if mouseButton.button_index == MOUSE_BUTTON_LEFT:
			if mouseButton.pressed:
				if not _is_over_chrome(mouseButton.position) and not IsOverUpgradeButton(mouseButton.position):
					_stop_view_tween()
					isDraggingGroup = true
					dragGrabOffset = mouseButton.position - pan_offset
			else:
				isDraggingGroup = false
	elif event is InputEventMouseMotion and isDraggingGroup:
		var mouseMotion := event as InputEventMouseMotion
		pan_offset = mouseMotion.position - dragGrabOffset
		_clamp_pan()
		_apply_pan()

func _is_over_chrome(mousePos: Vector2) -> bool:
	if mousePos.y < TOP_BAR_HEIGHT:
		return true
	if detailPanel != null and detailPanel.get_global_rect().has_point(mousePos):
		return true
	return false

func IsOverUpgradeButton(mousePos: Vector2) -> bool:
	if buttonsNode == null:
		return false
	var safe_zoom: float = zoom if zoom != 0.0 else 1.0
	var board_pos: Vector2 = (mousePos - pan_offset) / safe_zoom
	for child in buttonsNode.get_children():
		var upgradeNode := child as UpgradeNode
		if upgradeNode != null and upgradeNode.visible:
			if upgradeNode.card_rect().has_point(board_pos - upgradeNode.position):
				return true
	return false

func OnMoneyChanged(newMoney: int) -> void:
	current_money = newMoney
	if moneyLabel != null:
		moneyLabel.set_text("$%d" % newMoney)
	_update_rate()
	if visible and not buttonMap.is_empty():
		RefreshAll()

func OnVisibilityChanged() -> void:
	GameEvents.UpgradesMenuVisibilityChanged.emit(visible)
	if visible:
		process_mode = PROCESS_MODE_INHERIT
		_update_rate()
		if _manager() != null and not buttonMap.is_empty():
			_compute_reset_pan()
			var is_first_open: bool = not _has_been_opened
			if _has_been_opened:
				_clamp_pan()
			else:
				pan_offset = reset_pan_offset
				_has_been_opened = true
			_apply_zoom()
			_apply_pan()
			RefreshAll()
			if selected_data == null or int(tierMap.get(selected_data, UpgradeNode.RevealTier.HIDDEN)) == UpgradeNode.RevealTier.HIDDEN or (is_first_open and _is_maxed(selected_data)):
				_select_first_available()
	else:
		process_mode = PROCESS_MODE_DISABLED
		isDraggingGroup = false
		_stop_view_tween()

func OnUpgradePurchased(upgradeData: UpgradeData) -> void:
	RefreshAll()
	RefreshAll.call_deferred()
	if visible:
		_frame_unlocks(upgradeData)

func _cars_on_track_of(upgradeData: UpgradeData) -> int:
	return trackNode.call("cars_on_track_of", CarCard.class_of(upgradeData))

func _is_blocked(upgradeData: UpgradeData) -> bool:
	if trackNode == null or not _is_kart_purchase(upgradeData) or UpgradeNode.track_level_for(upgradeData) < 0:
		return false
	var level: int = int(_manager().levels.get(upgradeData, 0))
	return level > 0 and level < upgradeData.maxLevel and not trackNode.call("would_race", CarCard.class_of(upgradeData))

func _frame_unlocks(purchased: UpgradeData) -> void:
	var manager := _manager()
	if manager == null or not buttonMap.has(purchased):
		return
	var unlocked: Array[UpgradeData] = _unlocked_by(purchased)
	if unlocked.is_empty():
		return
	var positions: Dictionary = _ensure_layout_positions()
	var card: Rect2 = (buttonMap[purchased] as UpgradeNode).card_rect()
	var bounds := Rect2(card.position + (positions.get(purchased, purchased.editorPosition) as Vector2), card.size)
	for upgradeData in unlocked:
		bounds = bounds.merge(Rect2(card.position + (positions.get(upgradeData, upgradeData.editorPosition) as Vector2), card.size))
	_move_view_to_show(bounds)

func _unlocked_by(purchased: UpgradeData) -> Array[UpgradeData]:
	var manager := _manager()
	var owned_after: Dictionary = _build_owned_set()
	var owned_before: Dictionary = owned_after.duplicate()
	owned_before[purchased] = maxi(int(owned_before.get(purchased, 0)) - 1, 0)
	var unlocked: Array[UpgradeData] = []
	for upgradeData in manager.GetUpgrades():
		if _reveal_rank(upgradeData, owned_after, manager) > _reveal_rank(upgradeData, owned_before, manager):
			unlocked.append(upgradeData)
	return unlocked

func _reveal_rank(upgradeData: UpgradeData, owned_set: Dictionary, manager: UpgradeManager) -> int:
	match UpgradeNode.TierForOwnedSet(upgradeData, owned_set):
		UpgradeNode.RevealTier.AVAILABLE:
			return 3
		UpgradeNode.RevealTier.VISIBLE_LOCKED:
			return 2 if _group_has_owned(UpgradeTreeLayout.group_key(upgradeData), owned_set, manager) else 1
		UpgradeNode.RevealTier.MARKED:
			return 1
		_:
			return 0

func _move_view_to_show(bounds: Rect2) -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	var area := Rect2(0.0, TOP_BAR_HEIGHT, viewport_size.x - PANEL_WIDTH, viewport_size.y - TOP_BAR_HEIGHT).grow(-VIEW_MARGIN)
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return
	if area.encloses(Rect2(pan_offset + bounds.position * zoom, bounds.size * zoom)):
		return
	var fit_zoom: float = minf(area.size.x / bounds.size.x, area.size.y / bounds.size.y)
	var target_zoom: float = clampf(minf(zoom, fit_zoom), _min_zoom, 1.0)
	var board_center: Vector2 = (area.get_center() - pan_offset) / zoom
	var target_pan: Vector2 = area.get_center() - board_center * target_zoom
	var lowest_pan: Vector2 = area.position - bounds.position * target_zoom
	var highest_pan: Vector2 = area.end - bounds.end * target_zoom
	for axis in 2:
		if lowest_pan[axis] <= highest_pan[axis]:
			target_pan[axis] = clampf(target_pan[axis], lowest_pan[axis], highest_pan[axis])
		else:
			target_pan[axis] = (lowest_pan[axis] + highest_pan[axis]) * 0.5
	_stop_view_tween()
	_view_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_view_tween.tween_method(_blend_view.bind(pan_offset, target_pan, zoom, target_zoom), 0.0, 1.0, VIEW_MOVE_SECONDS)

func _blend_view(weight: float, from_pan: Vector2, to_pan: Vector2, from_zoom: float, to_zoom: float) -> void:
	zoom = lerpf(from_zoom, to_zoom, weight)
	pan_offset = from_pan.lerp(to_pan, weight)
	_apply_zoom()
	_apply_pan()

func _stop_view_tween() -> void:
	if _view_tween != null:
		_view_tween.kill()
		_view_tween = null

func SpawnTree() -> void:
	var manager := _manager()
	if manager == null:
		return
	var positions: Dictionary = _ensure_layout_positions()
	for upgradeData in manager.GetUpgrades():
		var buttonNode = upgradeButtonScene.instantiate()
		buttonNode.position = positions.get(upgradeData, upgradeData.editorPosition) as Vector2
		buttonNode.upgradeData = upgradeData
		buttonMap[upgradeData] = buttonNode
		var upgradeNode := buttonNode as UpgradeNode
		if upgradeNode != null:
			upgradeNode.kartIcon = _kart_icon_resource_for(upgradeData)
		buttonsNode.add_child(buttonNode)
		if upgradeNode != null:
			upgradeNode.NodeHovered.connect(OnNodeHovered)
			upgradeNode.NodePressed.connect(OnNodePressed)

func ComputeTier(upgradeData: UpgradeData) -> int:
	var owned_set: Dictionary = _build_owned_set()
	return UpgradeNode.TierForOwnedSet(upgradeData, owned_set)

func _build_owned_set() -> Dictionary:
	var manager := _manager()
	if manager == null:
		return {}
	return manager.levels

func _group_has_owned(group_key: StringName, owned_set: Dictionary, manager: UpgradeManager) -> bool:
	if manager == null:
		return false
	for upgradeData in manager.GetUpgrades():
		if UpgradeTreeLayout.group_key(upgradeData) != group_key:
			continue
		var lvl: int = 0
		if owned_set.has(upgradeData):
			var value = owned_set.get(upgradeData, 0)
			if value is bool:
				lvl = 1 if bool(value) else 0
			else:
				lvl = int(value)
		if lvl > 0:
			return true
	return false

func RefreshAll() -> void:
	var manager := _manager()
	if manager == null:
		return
	var owned_set: Dictionary = _build_owned_set()
	tierMap.clear()
	for upgradeData in manager.GetUpgrades():
		var tier: int = UpgradeNode.TierForOwnedSet(upgradeData, owned_set)
		tierMap[upgradeData] = tier
	for upgradeData in manager.GetUpgrades():
		var upgradeNode := buttonMap.get(upgradeData) as UpgradeNode
		if upgradeNode != null:
			var key: StringName = UpgradeTreeLayout.group_key(upgradeData)
			var has_owned: bool = _group_has_owned(key, owned_set, manager)
			upgradeNode.SetClusterOwned(has_owned)
	for upgradeData in manager.GetUpgrades():
		var upgradeNode := buttonMap.get(upgradeData) as UpgradeNode
		if upgradeNode != null:
			var lvl: int = int(manager.levels.get(upgradeData, 0))
			upgradeNode.UpdateVisuals(int(tierMap.get(upgradeData, UpgradeNode.RevealTier.HIDDEN)), lvl, current_money >= _cost_of(upgradeData), _is_blocked(upgradeData))
			if trackNode != null and UpgradeNode.track_level_for(upgradeData) >= 0:
				upgradeNode.set_track_use(_cars_on_track_of(upgradeData), trackNode.call("get_field_capacity"))
			if lvl < upgradeData.maxLevel:
				var cost: int = upgradeData.cost_at(lvl)
				upgradeNode.set_progress(float(current_money) / cost if cost > 0 else 1.0)
	_build_ropes()
	_refresh_selection_highlight()
	_refresh_ropes()
	RefreshDetailPanel()

func _requirements(upgradeData: UpgradeData) -> Array[UpgradeData]:
	var found: Array[UpgradeData] = []
	found.assign(upgradeData.prerequisites)
	if found.is_empty() and String(upgradeData.saveID) != ROOT_UPGRADE_ID:
		for candidate in _manager().GetUpgrades():
			if String(candidate.saveID) == ROOT_UPGRADE_ID:
				found.append(candidate)
				break
	return found

func _build_ropes() -> void:
	var manager := _manager()
	if manager == null or connectionsNode == null or connectionsNode.has_ropes():
		return
	_links.clear()
	var positions: Dictionary = _ensure_layout_positions()
	for upgradeData in manager.GetUpgrades():
		var to_node := buttonMap.get(upgradeData) as UpgradeNode
		if to_node == null:
			continue
		var to_position := positions.get(upgradeData, upgradeData.editorPosition) as Vector2
		for requirement in _requirements(upgradeData):
			var from_node := buttonMap.get(requirement) as UpgradeNode
			if from_node == null:
				continue
			var from_position := positions.get(requirement, requirement.editorPosition) as Vector2
			connectionsNode.add_rope(requirement, upgradeData, from_position + from_node.rope_offset(to_position - from_position), to_position + UpgradeNode.edge_offset(from_position - to_position))
			_links.append([requirement, upgradeData])

func _selected_path() -> Dictionary:
	var path: Dictionary = {}
	if selected_data == null or _manager() == null:
		return path
	var pending: Array[UpgradeData] = [selected_data]
	while not pending.is_empty():
		var upgradeData: UpgradeData = pending.pop_back()
		if path.has(upgradeData):
			continue
		path[upgradeData] = true
		pending.append_array(_requirements(upgradeData))
	return path

func _refresh_ropes() -> void:
	if connectionsNode == null:
		return
	var path: Dictionary = _selected_path()
	for link in _links:
		var from: UpgradeData = link[0]
		var to: UpgradeData = link[1]
		var from_tier: int = int(tierMap.get(from, UpgradeNode.RevealTier.HIDDEN))
		var to_tier: int = int(tierMap.get(to, UpgradeNode.RevealTier.HIDDEN))
		var state := GarageRopes.RopeState.OPEN
		if from_tier == UpgradeNode.RevealTier.HIDDEN or to_tier == UpgradeNode.RevealTier.HIDDEN:
			state = GarageRopes.RopeState.HIDDEN
		elif path.has(to):
			state = GarageRopes.RopeState.PATH
		elif to_tier != UpgradeNode.RevealTier.AVAILABLE:
			state = GarageRopes.RopeState.LOCKED
		elif int(_manager().levels.get(to, 0)) >= to.maxLevel:
			state = GarageRopes.RopeState.SPENT
		elif current_money >= _cost_of(to):
			state = GarageRopes.RopeState.BUY
		connectionsNode.set_state(from, to, state)

func SelectData(upgradeData: UpgradeData) -> void:
	selected_data = upgradeData
	_refresh_selection_highlight()
	_refresh_ropes()
	RefreshDetailPanel()

func _refresh_selection_highlight() -> void:
	for data in buttonMap.keys():
		var upgradeNode := buttonMap[data] as UpgradeNode
		if upgradeNode != null:
			upgradeNode.SetSelected(data == selected_data)

func _select_first_available() -> void:
	var manager := _manager()
	if manager == null:
		return
	var best: UpgradeData = null
	var best_rank: int = 0
	for upgradeData in manager.GetUpgrades():
		var rank: int = _selection_rank(upgradeData)
		if rank > best_rank:
			best = upgradeData
			best_rank = rank
	SelectData(best)

func _selection_rank(upgradeData: UpgradeData) -> int:
	var tier: int = int(tierMap.get(upgradeData, UpgradeNode.RevealTier.HIDDEN))
	if tier == UpgradeNode.RevealTier.HIDDEN:
		return 0
	if tier != UpgradeNode.RevealTier.AVAILABLE or _is_maxed(upgradeData):
		return 1
	return 3 if current_money >= _cost_of(upgradeData) and not _is_blocked(upgradeData) else 2

func _is_maxed(upgradeData: UpgradeData) -> bool:
	return int(_manager().levels.get(upgradeData, 0)) >= upgradeData.maxLevel

func OnNodeHovered(node: UpgradeNode) -> void:
	if isDraggingGroup:
		return
	if node != null and node.upgradeData != null:
		SelectData(node.upgradeData)

func OnNodePressed(node: UpgradeNode) -> void:
	if node != null and node.upgradeData != null:
		SelectData(node.upgradeData)

func OnBuyButtonPressed() -> void:
	if selected_data != null and not _is_blocked(selected_data):
		GameEvents.UpgradeRequested.emit(selected_data)

func ResetView() -> void:
	_stop_view_tween()
	_compute_reset_pan()
	pan_offset = reset_pan_offset
	_apply_pan()

func ZoomToNext() -> void:
	var manager := _manager()
	if manager == null:
		return
	_ensure_layout_positions()
	var affordable: Array = []
	var buyable: Array = []
	for upgradeData in manager.GetUpgrades():
		var tier: int = int(tierMap.get(upgradeData, UpgradeNode.RevealTier.HIDDEN))
		if tier == UpgradeNode.RevealTier.HIDDEN or tier == UpgradeNode.RevealTier.MARKED:
			continue
		var upgradeNode := buttonMap.get(upgradeData) as UpgradeNode
		if upgradeNode == null or not upgradeNode.visible:
			continue
		var lvl: int = int(manager.levels.get(upgradeData, 0))
		if lvl >= upgradeData.maxLevel:
			continue
		buyable.append(upgradeData)
		if current_money >= _cost_of(upgradeData):
			affordable.append(upgradeData)
	var candidates: Array = affordable if not affordable.is_empty() else buyable
	if candidates.is_empty():
		for upgradeData in manager.GetUpgrades():
			var upgradeNode := buttonMap.get(upgradeData) as UpgradeNode
			if upgradeNode != null and upgradeNode.visible:
				candidates.append(upgradeData)
	if candidates.is_empty():
		return
	var viewport_size: Vector2 = _screen_size()
	var target: Vector2 = Vector2((viewport_size.x - PANEL_WIDTH) * 0.5, (TOP_BAR_HEIGHT + viewport_size.y) * 0.5)
	var safe_zoom: float = zoom if zoom != 0.0 else 1.0
	var center_board: Vector2 = (target - pan_offset) / safe_zoom
	var best_data: UpgradeData = null
	var best_dist: float = INF
	for upgradeData in candidates:
		var pos: Vector2 = _layout_positions.get(upgradeData, upgradeData.editorPosition) as Vector2
		var d: float = pos.distance_to(center_board)
		if d < best_dist:
			best_dist = d
			best_data = upgradeData
	if best_data == null:
		return
	var node_pos: Vector2 = _layout_positions.get(best_data, best_data.editorPosition) as Vector2
	_stop_view_tween()
	zoom = 1.0
	_apply_zoom()
	pan_offset = target - node_pos * zoom
	_apply_pan()

func _compute_reset_pan() -> void:
	var manager := _manager()
	if manager == null:
		return
	var upgrades := manager.GetUpgrades()
	if upgrades.is_empty():
		reset_pan_offset = Vector2.ZERO
		return
	var positions: Dictionary = _ensure_layout_positions()
	var first_pos: Vector2 = positions.get(upgrades[0], upgrades[0].editorPosition) as Vector2
	var min_pos: Vector2 = first_pos
	var max_pos: Vector2 = min_pos
	for upgradeData in upgrades:
		var pos: Vector2 = positions.get(upgradeData, upgradeData.editorPosition) as Vector2
		min_pos.x = minf(min_pos.x, pos.x)
		min_pos.y = minf(min_pos.y, pos.y)
		max_pos.x = maxf(max_pos.x, pos.x)
		max_pos.y = maxf(max_pos.y, pos.y)
	var bounds_center: Vector2 = UpgradeTreeLayout.TREE_CENTER
	pan_limit = Vector2(maxf(1200.0, (max_pos.x - min_pos.x + UpgradeNode.CARD_SIZE.x) * 0.9), maxf(900.0, (max_pos.y - min_pos.y + UpgradeNode.CARD_SIZE.y) * 0.9))
	var viewport_size: Vector2 = _screen_size()
	var target: Vector2 = Vector2((viewport_size.x - PANEL_WIDTH) * 0.5, (TOP_BAR_HEIGHT + viewport_size.y) * 0.5)
	reset_pan_offset = target - bounds_center * zoom

func _apply_pan() -> void:
	if buttonsNode != null:
		buttonsNode.position = pan_offset
	if connectionsNode != null:
		connectionsNode.position = pan_offset
	_update_wall()

func _update_wall() -> void:
	if wallNode == null:
		return
	var wall_material := wallNode.material as ShaderMaterial
	wall_material.set_shader_parameter(&"pan", pan_offset)
	wall_material.set_shader_parameter(&"zoom", zoom)
	var screen: Vector2 = _screen_size()
	wall_material.set_shader_parameter(&"light_center", Vector2((screen.x - PANEL_WIDTH) * 0.5, (screen.y + TOP_BAR_HEIGHT) * 0.5))

func _screen_size() -> Vector2:
	var viewport_size: Vector2 = get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return DESIGN_SIZE
	return viewport_size

func _update_rate() -> void:
	if rateLabel == null:
		return
	var economy := get_node_or_null(^"../Economy") as Economy
	rateLabel.visible = economy != null
	if economy != null:
		rateLabel.set_text("+%s/min" % CarCard.money(economy.income_per_minute()))

func _apply_zoom() -> void:
	var clamped: float = clampf(zoom, _min_zoom, 1.0)
	zoom = clamped
	var s: Vector2 = Vector2(zoom, zoom)
	if buttonsNode != null:
		buttonsNode.scale = s
	if connectionsNode != null:
		connectionsNode.scale = s
		connectionsNode.set_zoom(zoom)
	_apply_far()
	_update_wall()

func _apply_far() -> void:
	var far: bool = zoom < FAR_ZOOM
	if far == _far:
		return
	_far = far
	for node: UpgradeNode in buttonMap.values():
		node.set_far(far)

func _clamp_pan() -> void:
	pan_offset.x = clampf(pan_offset.x, reset_pan_offset.x - pan_limit.x, reset_pan_offset.x + pan_limit.x)
	pan_offset.y = clampf(pan_offset.y, reset_pan_offset.y - pan_limit.y, reset_pan_offset.y + pan_limit.y)

func _is_kart_purchase(upgradeData: UpgradeData) -> bool:
	for effect in upgradeData.effects:
		if effect.attributeType == GameEnums.AttributeType.CAR_AMOUNT:
			return true
	return false

func _buy_verb(upgradeData: UpgradeData) -> String:
	for effect in upgradeData.effects:
		if effect.attributeType in [GameEnums.AttributeType.CLUB_TRACK, GameEnums.AttributeType.GP_TRACK]:
			return "Open track"
	return "Hire kart" if _is_kart_purchase(upgradeData) else "Fit part"

func _kart_icon_resource() -> Texture2D:
	if not _kart_icon_loaded:
		_kart_icon_loaded = true
		if ResourceLoader.exists(KART_SPRITE_PATH):
			_kart_icon = load(KART_SPRITE_PATH) as Texture2D
	return _kart_icon

func _kart_icon_resource_for(upgradeData: UpgradeData) -> Texture2D:
	if upgradeData == null or not _is_kart_purchase(upgradeData):
		return null
	for effect in upgradeData.effects:
		if effect.attributeType != GameEnums.AttributeType.CAR_AMOUNT:
			continue
		if effect.targetClassId == &"":
			continue
		var path: String = "res://Resources/Karts/" + str(effect.targetClassId) + ".png"
		if ResourceLoader.exists(path):
			var texture: Texture2D = load(path) as Texture2D
			if texture != null:
				return texture
	return _kart_icon_resource()

func RefreshDetailPanel() -> void:
	if detailNameLabel == null:
		return
	var manager := _manager()
	if selected_data == null or manager == null:
		_show_unrevealed("Select an upgrade", "Hover or click a blueprint to see its details.", "")
		return

	var tier: int = int(tierMap.get(selected_data, UpgradeNode.RevealTier.HIDDEN))
	if tier != UpgradeNode.RevealTier.AVAILABLE:
		_show_unrevealed("???", "Buy the upgrades leading here to find out.", _reveal_hint_text(selected_data))
		return

	var lvl: int = int(manager.levels.get(selected_data, 0))
	var maxed: bool = lvl >= selected_data.maxLevel
	detailNameLabel.set_text(selected_data.displayName)
	detailIcon.texture = (buttonMap[selected_data] as UpgradeNode).textureButtonNode.texture_normal
	detailPips.visible = true
	detailPips.set_level(lvl, selected_data.maxLevel)
	_set_optional(detailDescLabel, selected_data.description)
	_set_optional(detailFlavourLabel, _flavour_text(selected_data))
	_show_effects(selected_data, maxed)
	_set_optional(detailTrackLabel, _track_text(selected_data))
	_refresh_status(maxed)
	_fit_panel()

func _show_unrevealed(title: String, description: String, hint: String) -> void:
	detailNameLabel.set_text(title)
	detailIcon.texture = unknownIcon
	detailPips.visible = false
	_set_optional(detailDescLabel, description)
	_effect_box().visible = false
	_set_optional(detailTrackLabel, "")
	_set_optional(detailFlavourLabel, "")
	_set_status(&"StatusLocked", hint)
	if buyButton != null:
		buyButton.disabled = true
		buyButton.set_text("???")
	_fit_panel()

func _set_optional(label: Label, text: String) -> void:
	label.set_text(text)
	label.visible = not text.is_empty()

func _effect_box() -> Control:
	return detailEffectLabel.get_parent().get_parent().get_parent() as Control

func _show_effects(upgradeData: UpgradeData, maxed: bool) -> void:
	var head: String = _effect_head(upgradeData, maxed)
	var rule: String = _format_effects(upgradeData, upgradeData.maxLevel if maxed else 1)
	if _is_kart_purchase(upgradeData):
		var stats: String = CarCard.stats_text(upgradeData).replace(":\n", ": ").replace("\n", ", ")
		if not stats.is_empty():
			rule += "\n" + stats
		if not maxed and trackNode != null and not trackNode.call("has_room_for_class", CarCard.class_of(upgradeData)):
			rule += "\n" + _full_track_text(upgradeData)
	if CarParts.is_part(upgradeData):
		rule = "%s\n%s" % [upgradeData.tierNames[_shown_tier(upgradeData)], rule]
	var tip: String = _tip_text(upgradeData)
	detailEffectHeadLabel.set_text(head)
	detailEffectLabel.set_text(rule)
	detailTipLabel.set_text(tip)
	(detailTipLabel.get_parent() as Control).visible = not tip.is_empty()
	_effect_box().visible = not rule.is_empty()

func _effect_head(upgradeData: UpgradeData, maxed: bool) -> String:
	if CarParts.is_part(upgradeData):
		var tiers: int = upgradeData.tierNames.size()
		return "Fitted: tier %d of %d" % [tiers, tiers] if maxed else "Tier %d of %d" % [_shown_tier(upgradeData) + 1, tiers]
	if maxed:
		return "You have"
	return "Effect" if upgradeData.maxLevel == 1 else "Each level"

func _flavour_text(upgradeData: UpgradeData) -> String:
	return upgradeData.tierTexts[_shown_tier(upgradeData)] if CarParts.is_part(upgradeData) else ""

func _shown_tier(upgradeData: UpgradeData) -> int:
	return mini(int(_manager().levels.get(upgradeData, 0)), upgradeData.tierNames.size() - 1)

func _full_track_text(upgradeData: UpgradeData) -> String:
	if trackNode.call("would_race", CarCard.class_of(upgradeData)):
		return "Track is full: takes the place of your slowest car"
	return "Track is full of better cars: this one has to wait"

func _tip_text(upgradeData: UpgradeData) -> String:
	if _is_kart_purchase(upgradeData):
		return ""
	for effect in upgradeData.effects:
		match effect.attributeType:
			GameEnums.AttributeType.LAP_PAY, GameEnums.AttributeType.INCOME_PER_LAP:
				return "More cars, faster laps"
			GameEnums.AttributeType.PASS_PAY:
				return "A full track"
			GameEnums.AttributeType.PIT_STOP_PAY:
				return "Lap pay upgrades"
			GameEnums.AttributeType.PERFECT_STOP_PAY:
				return "Quick fingers"
			GameEnums.AttributeType.CAR_SPEED, GameEnums.AttributeType.CAR_ACCELERATION, GameEnums.AttributeType.CAR_BRAKING, GameEnums.AttributeType.CAR_GRIP, GameEnums.AttributeType.CAR_TYRE_LIFE, GameEnums.AttributeType.CAR_FUEL_RANGE:
				if effect.targetClassId != &"":
					return "Owning more of that car"
	return ""

func _track_text(upgradeData: UpgradeData) -> String:
	var track_level: int = UpgradeNode.track_level_for(upgradeData)
	if track_level < 0:
		return ""
	var track_name: String = UpgradeNode.TRACK_NAMES[track_level]
	if trackNode == null:
		return "Races on: " + track_name
	var used: int = _cars_on_track_of(upgradeData)
	var limit: int = trackNode.call("get_field_capacity")
	return "%s: %d of %d cars%s" % [track_name, used, limit, " (full)" if used >= limit else ""]

func _set_status(style: StringName, text: String) -> void:
	detailStatusLabel.theme_type_variation = style
	_set_optional(detailStatusLabel, text)

func _refresh_status(maxed: bool) -> void:
	if buyButton == null:
		return
	var cost: int = _cost_of(selected_data)
	var blocked: bool = _is_blocked(selected_data)
	buyButton.disabled = maxed or blocked or current_money < cost
	if maxed:
		_set_status(&"StatusMax", "Fully upgraded")
		buyButton.set_text("MAX")
	elif blocked:
		_set_status(&"StatusPoor", _blocked_text(selected_data))
		buyButton.set_text("NO ROOM")
	elif current_money >= cost:
		_set_status(&"StatusBuy", "You can buy this")
		buyButton.set_text("%s - $%d" % [_buy_verb(selected_data), cost])
	else:
		_set_status(&"StatusPoor", "$%d more needed" % (cost - current_money))
		buyButton.set_text("$%d" % cost)

func _blocked_text(upgradeData: UpgradeData) -> String:
	var class_id: StringName = CarCard.class_of(upgradeData)
	var tiers: int = CarParts.tiers_needed(class_id, _manager().GetUpgrades(), _manager().levels, Callable(trackNode, "would_race_with_stat_bonus"))
	if tiers == 0:
		return "Make room for more cars first"
	return "Needs %d more part tier%s to race" % [tiers, "" if tiers == 1 else "s"]

func _panel_content_size() -> Vector2:
	var style: StyleBox = detailPanel.get_theme_stylebox(&"panel")
	var outer := Vector2(detailPanel.offset_right - detailPanel.offset_left, detailPanel.offset_bottom - detailPanel.offset_top)
	return outer - style.get_minimum_size()

func _fit_panel() -> void:
	if detailPanel == null or buyButton == null:
		return
	var area: Vector2 = _panel_content_size()
	_fit_button_text(area.x)
	detailIcon.custom_minimum_size.y = HERO_SIZE
	var texts: Array[Label] = [detailDescLabel, detailEffectLabel, detailTipLabel, detailFlavourLabel]
	for label in texts:
		label.remove_theme_font_size_override(&"font_size")
	var excess: float = _panel_content_height(area.x) - area.y
	detailIcon.custom_minimum_size.y = clampf(HERO_SIZE - excess, HERO_MIN_SIZE, HERO_SIZE)
	var shrunk: bool = true
	while shrunk and _panel_content_height(area.x) > area.y:
		shrunk = false
		for label in texts:
			var font_size: int = label.get_theme_font_size(&"font_size")
			if font_size > MIN_TEXT_SIZE:
				label.add_theme_font_size_override(&"font_size", font_size - 1)
				shrunk = true

func _fit_button_text(width: float) -> void:
	buyButton.remove_theme_font_size_override(&"font_size")
	var room: float = width - buyButton.get_theme_stylebox(&"normal").get_minimum_size().x
	var font: Font = buyButton.get_theme_font(&"font")
	var font_size: int = buyButton.get_theme_font_size(&"font_size")
	while font_size > MIN_BUTTON_FONT_SIZE and font.get_string_size(buyButton.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
		font_size -= 1
		buyButton.add_theme_font_size_override(&"font_size", font_size)

func _panel_content_height(width: float) -> float:
	return _control_height(buyButton.get_parent() as Control, width)

func _control_height(control: Control, width: float) -> float:
	if control is Label:
		return _label_height(control as Label, width)
	if control is PanelContainer:
		var padding: Vector2 = control.get_theme_stylebox(&"panel").get_minimum_size()
		return _control_height(control.get_child(0) as Control, width - padding.x) + padding.y
	if not control is VBoxContainer:
		return control.get_combined_minimum_size().y
	var height: float = 0.0
	var shown: int = 0
	for child in control.get_children():
		var item := child as Control
		if not item.visible:
			continue
		shown += 1
		height += _control_height(item, width)
	return height + control.get_theme_constant(&"separation") * maxi(shown - 1, 0)
func _label_height(label: Label, width: float) -> float:
	label.size.x = width
	label.get_line_count()
	return label.get_minimum_size().y

func _cost_of(upgradeData: UpgradeData) -> int:
	return upgradeData.cost_at(int(_manager().levels.get(upgradeData, 0)))

func _reveal_hint_text(upgradeData: UpgradeData) -> String:
	var names: Array[String] = []
	for requirement in _requirements(upgradeData):
		if int(_manager().levels.get(requirement, 0)) > 0:
			continue
		if int(tierMap.get(requirement, UpgradeNode.RevealTier.HIDDEN)) != UpgradeNode.RevealTier.AVAILABLE:
			return "Not discovered yet"
		names.append(requirement.displayName.trim_prefix("Buy "))
	if names.is_empty():
		return "Not discovered yet"
	return "Buy %s to reveal" % " and ".join(names)

func _format_effects(upgradeData: UpgradeData, levels: int) -> String:
	var parts: Array[String] = []
	for effect in upgradeData.effects:
		if effect.attributeType == GameEnums.AttributeType.CLUB_TRACK:
			parts.append("Opens the club track")
			continue
		if effect.attributeType == GameEnums.AttributeType.GP_TRACK:
			parts.append("Opens the GP track")
			continue
		var value: float = effect.valuePerLevel * levels
		if effect.attributeType in [GameEnums.AttributeType.CAR_TYRE_LIFE, GameEnums.AttributeType.CAR_FUEL_RANGE]:
			parts.append(_format_car_effect(effect.attributeType, value))
			continue
		if effect.attributeType >= GameEnums.AttributeType.LAP_PAY:
			parts.append(_format_income_effect(effect.attributeType, value))
			continue
		if effect.attributeType >= GameEnums.AttributeType.DRIVER_CONSISTENCY:
			parts.append(_format_driver_effect(effect.attributeType, value))
			continue
		parts.append(_format_car_effect(effect.attributeType, value))
	return ", ".join(parts)
func _format_car_effect(type: GameEnums.AttributeType, amount: float) -> String:
	var value: String = _format_number(amount)
	match type:
		GameEnums.AttributeType.CAR_SPEED:
			return "+%s%% top speed" % value
		GameEnums.AttributeType.CAR_ACCELERATION:
			return "+%s%% acceleration" % value
		GameEnums.AttributeType.CAR_BRAKING:
			return "+%s%% braking" % value
		GameEnums.AttributeType.CAR_GRIP:
			return "+%s%% grip" % value
		GameEnums.AttributeType.CAR_TYRE_LIFE:
			return "+%s%% tyre life" % value
		GameEnums.AttributeType.CAR_FUEL_RANGE:
			return "+%s%% fuel range" % value
		GameEnums.AttributeType.CAR_AMOUNT:
			return "+%s %s" % [value, "car" if amount == 1.0 else "cars"]
		GameEnums.AttributeType.INCOME_PER_LAP:
			return "Adds %s%% of the starting lap pay" % _format_number(amount * 100.0)
		GameEnums.AttributeType.PIT_FUEL_BAYS:
			return "+%s fuel box, or 25%% shorter fuel stops if there is no room" % value
		GameEnums.AttributeType.PIT_TYRE_BAYS:
			return "+%s tyre box, or 25%% shorter tyre stops if there is no room" % value
		GameEnums.AttributeType.PIT_FUEL_SERVICE_TIME:
			return "Fuel stops %s%% shorter" % _format_number(-amount)
		GameEnums.AttributeType.PIT_TYRE_SERVICE_TIME:
			return "Tyre stops %s%% shorter" % _format_number(-amount)
		GameEnums.AttributeType.PIT_MULTI_BAYS:
			return "Front tyre box also refuels"
		GameEnums.AttributeType.FIELD_CAPACITY:
			return "+%s cars allowed on each track" % value
	return ""

func _format_income_effect(type: GameEnums.AttributeType, amount: float) -> String:
	var value: String = _format_number(amount)
	match type:
		GameEnums.AttributeType.LAP_PAY:
			return "+%s%% lap pay" % value
		GameEnums.AttributeType.PASS_PAY:
			return "+$%s per overtake" % value
		GameEnums.AttributeType.PIT_STOP_PAY:
			return "Pit stops pay %s%% of the lap pay since the last stop" % value
		GameEnums.AttributeType.PERFECT_STOP_PAY:
			return "+$%s per perfect stop" % value
	return ""

func _format_driver_effect(type: GameEnums.AttributeType, amount: float) -> String:
	var template: String = ""
	match type:
		GameEnums.AttributeType.DRIVER_CONSISTENCY:
			template = "Consistency %s%% closer to perfect"
		GameEnums.AttributeType.DRIVER_WEIGHT:
			template = "Drivers %s kg lighter"
		GameEnums.AttributeType.DRIVER_THROTTLE:
			template = "+%s%% throttle skill"
		GameEnums.AttributeType.DRIVER_CORNER_SPEED:
			template = "+%s%% corner speed"
		GameEnums.AttributeType.DRIVER_BRAKING_POINT:
			template = "Brakes %s%% later"
		GameEnums.AttributeType.DRIVER_SLIDE_CONTROL:
			template = "%s%% fewer slides and spins"
		GameEnums.AttributeType.DRIVER_BRAKE_CONTROL:
			template = "%s%% fewer locked brakes and deep entries"
		GameEnums.AttributeType.DRIVER_AWARENESS:
			template = "%s%% lower chance of joining a spin"
		GameEnums.AttributeType.DRIVER_SPIN_RECOVERY:
			template = "Spins %s%% shorter"
		GameEnums.AttributeType.DRIVER_SLIPSTREAM:
			template = "+%s%% slipstream skill"
		GameEnums.AttributeType.DRIVER_AGGRESSION:
			template = "Tries passes from %s%% further back"
		GameEnums.AttributeType.DRIVER_SLINGSHOT:
			template = "+%s%% speed gain in a tow"
		GameEnums.AttributeType.DRIVER_TYRE_CARE:
			template = "Tyres last %s%% longer"
		GameEnums.AttributeType.DRIVER_FUEL_SAVING:
			template = "A tank lasts %s%% longer"
		GameEnums.AttributeType.DRIVER_PIT_LANE:
			template = "+%s%% pit lane speed"
		_:
			return ""
	return template % _format_number(amount)

func _format_number(value: float) -> String:
	if value == snappedf(value, 1.0):
		return str(int(value))
	return str(snappedf(value, 0.01))
