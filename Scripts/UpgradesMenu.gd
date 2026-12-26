extends Control

const PANEL_WIDTH: float = 384.0
const TOP_BAR_HEIGHT: float = 84.0
const NODE_BLOCK_RADIUS: float = 96.0
const VIEW_MARGIN: float = 24.0
const VIEW_MOVE_SECONDS: float = 0.45
var pan_limit: Vector2 = Vector2(700.0, 500.0)
var _min_zoom: float = 0.4

const RACING_RED: Color = Color(0.84, 0.16, 0.16)
const LIVERY_WHITE: Color = Color(0.95, 0.94, 0.90)
const STRIPE_YELLOW: Color = Color(0.95, 0.79, 0.30)
const AFFORD_GREEN: Color = Color(0.40, 0.85, 0.45)
const CANNOT_AFFORD_RED: Color = Color(1.0, 0.45, 0.4)

const CHEQUER_SQUARE: float = 8.0

const EMBLEM_PATH: String = "TopBar/PitEmblem"
const HAZARD_STRIP_PATH: String = "DetailPanel/DetailVBox/HazardStrip"
const KERB_STRIP_PATHS := ["TopBar/KerbStrip", "DetailKerbStrip", "ScreenKerbBottom"]

const KART_SPRITE_PATH: String = "res://Content/Art/f1_pixel.png"

@export var connectionsNode: Node2D
@export var buttonsNode: Node2D
@export var upgradeButtonScene: PackedScene
@export var upgradeManagerNode: Node
@export var trackNode: Node
@export var moneyLabel: Label
@export var detailPanel: PanelContainer
@export var detailNameLabel: Label
@export var detailLevelLabel: Label
@export var detailStatusLabel: Label
@export var detailDescLabel: Label
@export var detailEffectLabel: Label
@export var detailPrereqLabel: Label
@export var detailCostLabel: Label
@export var buyButton: Button
@export var closeButton: Button
@export var resetViewButton: Button
@export var zoomToNextButton: Button

var buttonMap: Dictionary = {}
var tierMap: Dictionary = {}
var _layout_positions: Dictionary = {}
var _layout_database: UpgradeDatabase = null
var current_money: int = 0
var selected_data: UpgradeData = null

var isDraggingGroup: bool = false
var dragGrabOffset: Vector2 = Vector2.ZERO
var pan_offset: Vector2 = Vector2.ZERO
var reset_pan_offset: Vector2 = Vector2.ZERO
var zoom: float = 1.0
var _has_been_opened: bool = false
var _view_tween: Tween = null
var _auto_zoom_click_done: bool = false

var _chequer_strip: Control = null
var _chequer_square_count: int = 0
var _kart_icon: Texture2D = null
var _kart_icon_loaded: bool = false
var _track_line_texture_red: Texture2D = null
var _track_line_texture_green: Texture2D = null
var _track_line_texture_purple: Texture2D = null
var _track_under_construction_texture: Texture2D = null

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
		if DisplayServer.get_name() == "headless":
			call_deferred("_headless_zoom_click_check")

	var colorRect := get_node_or_null("ColorRect") as ColorRect
	if colorRect != null:
		colorRect.mouse_filter = Control.MOUSE_FILTER_PASS
	_build_chequer_strip()
	_apply_menu_art()
	resized.connect(_on_menu_resized)
	process_mode = PROCESS_MODE_INHERIT if visible else PROCESS_MODE_DISABLED

func _build_chequer_strip() -> void:
	var top_bar := get_node_or_null("TopBar") as Control
	if top_bar == null or _chequer_strip != null:
		return
	_chequer_strip = Control.new()
	_chequer_strip.name = "ChequerStrip"
	_chequer_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(_chequer_strip)
	_chequer_strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_chequer_strip.offset_bottom = CHEQUER_SQUARE
	_layout_chequer_squares()

func _on_menu_resized() -> void:
	_layout_chequer_squares()

func _layout_chequer_squares() -> void:
	if _chequer_strip == null:
		return
	var strip_width: float = size.x
	if strip_width <= 0.0:
		strip_width = get_viewport_rect().size.x
	var count: int = int(ceil(strip_width / CHEQUER_SQUARE))
	if count == _chequer_square_count:
		return
	_chequer_square_count = count
	for child in _chequer_strip.get_children():
		_chequer_strip.remove_child(child)
		child.queue_free()
	for i in range(count):
		var square := ColorRect.new()
		square.mouse_filter = Control.MOUSE_FILTER_IGNORE
		square.position = Vector2(float(i) * CHEQUER_SQUARE, 0.0)
		square.size = Vector2(CHEQUER_SQUARE, CHEQUER_SQUARE)
		square.color = LIVERY_WHITE if i % 2 == 0 else RACING_RED
		_chequer_strip.add_child(square)

func _apply_menu_art() -> void:
	var emblem := get_node_or_null(EMBLEM_PATH) as TextureRect
	if emblem != null:
		emblem.texture = MenuArt.pit_building_region()
		emblem.visible = emblem.texture != null
	var kerb_texture: Texture2D = MenuArt.kerb_dash_texture()
	for path in KERB_STRIP_PATHS:
		var kerb_strip := get_node_or_null(path) as TextureRect
		if kerb_strip != null:
			kerb_strip.texture = kerb_texture
			kerb_strip.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var hazard_strip := get_node_or_null(HAZARD_STRIP_PATH) as TextureRect
	if hazard_strip != null:
		hazard_strip.texture = MenuArt.hazard_tile()
		hazard_strip.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var title_label := get_node_or_null("TitleLabel") as Label
	if title_label != null:
		_fit_title_label(title_label)

func _fit_title_label(title_label: Label) -> void:
	var title_font: Font = title_label.get_theme_font("font")
	if title_font == null:
		return
	var font_size: int = title_label.get_theme_font_size("font_size")
	var text_width: float = ceilf(title_font.get_string_size(title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	if text_width > 0.0:
		title_label.offset_right = title_label.offset_left + text_width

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
		var total_w: float = (max_x - min_x) + 192.0
		var total_h: float = (max_y - min_y) + 192.0
		_min_zoom = clampf(minf(896.0 / total_w, 720.0 / total_h) * 0.5, 0.1, 1.0)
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
			if mouseButton.pressed:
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
	if closeButton != null and closeButton.get_global_rect().has_point(mousePos):
		return true
	if resetViewButton != null and resetViewButton.get_global_rect().has_point(mousePos):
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
			var center: Vector2 = upgradeNode.position
			if (board_pos - center).length() <= NODE_BLOCK_RADIUS:
				return true
	return false

func OnMoneyChanged(newMoney: int) -> void:
	current_money = newMoney
	if moneyLabel != null:
		moneyLabel.set_text("Money: $%d" % newMoney)
	if visible and not buttonMap.is_empty():
		RefreshAll()

func OnVisibilityChanged() -> void:
	GameEvents.UpgradesMenuVisibilityChanged.emit(visible)
	if visible:
		process_mode = PROCESS_MODE_INHERIT
		if _manager() != null and not buttonMap.is_empty():
			_compute_reset_pan()
			if _has_been_opened:
				_clamp_pan()
			else:
				pan_offset = reset_pan_offset
				_has_been_opened = true
			_apply_zoom()
			_apply_pan()
			RefreshAll()
			if selected_data == null or int(tierMap.get(selected_data, UpgradeNode.RevealTier.HIDDEN)) == UpgradeNode.RevealTier.HIDDEN:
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

func _frame_unlocks(purchased: UpgradeData) -> void:
	var manager := _manager()
	if manager == null or not buttonMap.has(purchased):
		return
	var unlocked: Array[UpgradeData] = _unlocked_by(purchased)
	if unlocked.is_empty():
		return
	var positions: Dictionary = _ensure_layout_positions()
	var bounds := Rect2(positions.get(purchased, purchased.editorPosition) as Vector2, Vector2.ZERO)
	for upgradeData in unlocked:
		bounds = bounds.expand(positions.get(upgradeData, upgradeData.editorPosition) as Vector2)
	_move_view_to_show(bounds.grow(NODE_BLOCK_RADIUS))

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
			upgradeNode.UpdateVisuals(int(tierMap.get(upgradeData, UpgradeNode.RevealTier.HIDDEN)), lvl, current_money >= upgradeData.baseCost)
			if trackNode != null and UpgradeNode.track_level_for(upgradeData) >= 0:
				upgradeNode.set_track_use(_cars_on_track_of(upgradeData), trackNode.call("get_field_capacity"))
	GenerateConnections()
	_refresh_selection_highlight()
	RefreshDetailPanel()

func GenerateConnections() -> void:
	var manager := _manager()
	if manager == null or connectionsNode == null:
		return
	for child in connectionsNode.get_children():
		connectionsNode.remove_child(child)
		child.free()
	if _track_line_texture_red == null:
		_track_line_texture_red = MenuArt.track_line_texture(Color(1.0, 0.15, 0.15))
	if _track_line_texture_green == null:
		_track_line_texture_green = MenuArt.track_line_texture(Color(0.2, 0.8, 0.35))
	if _track_under_construction_texture == null:
		_track_under_construction_texture = MenuArt.track_under_construction_texture()
	if _track_line_texture_purple == null:
		_track_line_texture_purple = MenuArt.track_line_texture(Color(0.6, 0.3, 0.9))
	var line_owned: Color = Color(1.0, 1.0, 1.0, 1.0)
	var line_available: Color = Color(1.0, 1.0, 1.0, 1.0)
	var line_locked: Color = Color(1.0, 1.0, 1.0, 1.0)
	var line_marked: Color = Color(1.0, 1.0, 1.0, 1.0)
	var positions: Dictionary = _ensure_layout_positions()
	var owned_set: Dictionary = _build_owned_set()
	var base_pay: UpgradeData = null
	for entry in manager.GetUpgrades():
		var candidate := entry as UpgradeData
		if candidate != null and String(candidate.saveID) == "BasePayStep":
			base_pay = candidate
			break
	for upgradeData in manager.GetUpgrades():
		var tier: int = int(tierMap.get(upgradeData, UpgradeNode.RevealTier.HIDDEN))
		if tier == UpgradeNode.RevealTier.HIDDEN:
			continue
		var renders_marked: bool = (tier == UpgradeNode.RevealTier.MARKED) or (tier == UpgradeNode.RevealTier.VISIBLE_LOCKED and not _group_has_owned(UpgradeTreeLayout.group_key(upgradeData), owned_set, manager))
		var track_texture: Texture2D
		var line_width: float
		var child_level: int = int(manager.levels.get(upgradeData, 0))
		if renders_marked:
			track_texture = _track_under_construction_texture
			line_width = 16.0
		elif tier == UpgradeNode.RevealTier.VISIBLE_LOCKED:
			track_texture = _track_line_texture_red
			line_width = 20.0
		else:
			var already_owned: bool = child_level > 0
			var affordable: bool = already_owned or (current_money >= upgradeData.baseCost)
			track_texture = _track_line_texture_green if affordable else _track_line_texture_red
			line_width = 22.0
		var prerequisites: Array = upgradeData.prerequisites.duplicate()
		if base_pay != null and upgradeData != base_pay and prerequisites.is_empty():
			prerequisites.append(base_pay)
		for prerequisiteData in prerequisites:
			var prereq_level: int = int(manager.levels.get(prerequisiteData, 0))
			var both_maxed: bool = (child_level >= upgradeData.maxLevel) and (prereq_level >= prerequisiteData.maxLevel) and (upgradeData.maxLevel > 0) and (prerequisiteData.maxLevel > 0)
			var this_texture: Texture2D = track_texture
			var this_width: float = line_width
			if both_maxed and not renders_marked:
				this_texture = _track_line_texture_purple
				this_width = 22.0
			var line := Line2D.new()
			line.add_point(positions.get(prerequisiteData, prerequisiteData.editorPosition) as Vector2)
			line.add_point(positions.get(upgradeData, upgradeData.editorPosition) as Vector2)
			line.texture = this_texture
			line.texture_mode = Line2D.LINE_TEXTURE_TILE
			line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			line.width = this_width
			var prereqLevel: int = int(manager.levels.get(prerequisiteData, 0))
			if tier == UpgradeNode.RevealTier.AVAILABLE and prereqLevel > 0:
				line.default_color = line_owned
			elif tier == UpgradeNode.RevealTier.AVAILABLE:
				line.default_color = line_available
			elif tier == UpgradeNode.RevealTier.VISIBLE_LOCKED:
				line.default_color = line_locked
			else:
				line.default_color = line_marked
			connectionsNode.add_child(line)

	var lit_color: Color = Color(1.0, 1.0, 1.0, 1.0)
	for upgradeData in manager.GetUpgrades():
		var child_tier: int = int(tierMap.get(upgradeData, UpgradeNode.RevealTier.HIDDEN))
		var child_renders_marked: bool = (child_tier == UpgradeNode.RevealTier.MARKED) or (child_tier == UpgradeNode.RevealTier.VISIBLE_LOCKED and not _group_has_owned(UpgradeTreeLayout.group_key(upgradeData), owned_set, manager))
		if child_tier == UpgradeNode.RevealTier.HIDDEN or child_renders_marked:
			continue
		var child_level: int = int(manager.levels.get(upgradeData, 0))
		var is_frontier: bool = (child_tier == UpgradeNode.RevealTier.AVAILABLE) or (child_level > 0)
		if not is_frontier:
			continue
		var child_owned: bool = int(manager.levels.get(upgradeData, 0)) > 0
		var child_affordable: bool = child_owned or (current_money >= upgradeData.baseCost)
		var lit_texture: Texture2D = _track_line_texture_green if child_affordable else _track_line_texture_red
		var child_maxed: bool = child_level >= upgradeData.maxLevel and upgradeData.maxLevel > 0
		var prerequisites: Array = upgradeData.prerequisites.duplicate()
		if base_pay != null and upgradeData != base_pay and prerequisites.is_empty():
			prerequisites.append(base_pay)
		for prerequisiteData in prerequisites:
			var prereq_level: int = int(manager.levels.get(prerequisiteData, 0))
			var prereq_maxed: bool = prereq_level >= prerequisiteData.maxLevel and prerequisiteData.maxLevel > 0
			if child_maxed and prereq_maxed:
				lit_texture = _track_line_texture_purple
				break
		for prerequisiteData in prerequisites:
			var prereq_tier: int = int(tierMap.get(prerequisiteData, UpgradeNode.RevealTier.HIDDEN))
			if prereq_tier == UpgradeNode.RevealTier.HIDDEN:
				continue
			var lit_line := Line2D.new()
			lit_line.add_point(positions.get(prerequisiteData, prerequisiteData.editorPosition) as Vector2)
			lit_line.add_point(positions.get(upgradeData, upgradeData.editorPosition) as Vector2)
			lit_line.width = 26.0
			lit_line.default_color = lit_color
			lit_line.texture = lit_texture
			lit_line.texture_mode = Line2D.LINE_TEXTURE_TILE
			lit_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			connectionsNode.add_child(lit_line)

func SelectData(upgradeData: UpgradeData) -> void:
	selected_data = upgradeData
	_refresh_selection_highlight()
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
	var fallback: UpgradeData = null
	for upgradeData in manager.GetUpgrades():
		var tier: int = int(tierMap.get(upgradeData, UpgradeNode.RevealTier.HIDDEN))
		if tier == UpgradeNode.RevealTier.HIDDEN:
			continue
		if fallback == null:
			fallback = upgradeData
		var lvl: int = int(manager.levels.get(upgradeData, 0))
		if tier == UpgradeNode.RevealTier.AVAILABLE and lvl < upgradeData.maxLevel:
			SelectData(upgradeData)
			return
	SelectData(fallback)

func OnNodeHovered(node: UpgradeNode) -> void:
	if isDraggingGroup:
		return
	if node != null and node.upgradeData != null:
		SelectData(node.upgradeData)

func OnNodePressed(node: UpgradeNode) -> void:
	if node != null and node.upgradeData != null:
		SelectData(node.upgradeData)
		if zoom <= _min_zoom + 0.001:
			print("SMOKE zoom click_ok=1")

func OnBuyButtonPressed() -> void:
	if selected_data != null:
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
		if current_money >= upgradeData.baseCost:
			affordable.append(upgradeData)
	var candidates: Array = affordable if not affordable.is_empty() else buyable
	if candidates.is_empty():
		for upgradeData in manager.GetUpgrades():
			var upgradeNode := buttonMap.get(upgradeData) as UpgradeNode
			if upgradeNode != null and upgradeNode.visible:
				candidates.append(upgradeData)
	if candidates.is_empty():
		return
	var viewport_size: Vector2 = get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		viewport_size = Vector2(1920.0, 1080.0)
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
	pan_limit = Vector2(maxf(1200.0, (max_pos.x - min_pos.x + 192.0) * 0.9), maxf(900.0, (max_pos.y - min_pos.y + 192.0) * 0.9))
	var viewport_size: Vector2 = get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		viewport_size = Vector2(1920.0, 1080.0)
	var target: Vector2 = Vector2((viewport_size.x - PANEL_WIDTH) * 0.5, (TOP_BAR_HEIGHT + viewport_size.y) * 0.5)
	reset_pan_offset = target - bounds_center * zoom

func _apply_pan() -> void:
	if buttonsNode != null:
		buttonsNode.position = pan_offset
	if connectionsNode != null:
		connectionsNode.position = pan_offset

func _apply_zoom() -> void:
	var clamped: float = clampf(zoom, _min_zoom, 1.0)
	zoom = clamped
	var s: Vector2 = Vector2(zoom, zoom)
	if buttonsNode != null:
		buttonsNode.scale = s
	if connectionsNode != null:
		connectionsNode.scale = s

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
		detailNameLabel.set_text("Select an upgrade")
		detailLevelLabel.set_text("")
		detailStatusLabel.set_text("Hover or click a part to see its details.")
		detailStatusLabel.add_theme_color_override("font_color", UpgradeNode.PALETTE_TEXT_DIM)
		detailDescLabel.set_text("")
		detailEffectLabel.set_text("")
		detailPrereqLabel.set_text("")
		detailCostLabel.set_text("")
		if buyButton != null:
			buyButton.disabled = true
			buyButton.set_text("Fit part")
		return

	var tier: int = int(tierMap.get(selected_data, UpgradeNode.RevealTier.HIDDEN))
	var lvl: int = int(manager.levels.get(selected_data, 0))
	var maxed: bool = lvl >= selected_data.maxLevel

	if tier == UpgradeNode.RevealTier.MARKED or tier == UpgradeNode.RevealTier.HIDDEN:
		detailNameLabel.set_text("???")
		detailLevelLabel.set_text("")
		detailStatusLabel.set_text("Not yet revealed")
		detailStatusLabel.add_theme_color_override("font_color", UpgradeNode.PALETTE_TEXT_DIM)
		detailDescLabel.set_text("This upgrade is still hidden. Buy the upgrades before it to reveal what it does.")
		detailEffectLabel.set_text("")
		detailCostLabel.set_text("")
		detailPrereqLabel.set_text(_reveal_hint_text(selected_data))
		if buyButton != null:
			buyButton.disabled = true
			buyButton.set_text("Not revealed")
		return

	detailNameLabel.set_text(selected_data.displayName)
	detailLevelLabel.set_text("Level %d / %d" % [lvl, selected_data.maxLevel])
	var earnings: String = _earnings_text(selected_data, maxed)
	var description: String = selected_data.description
	var track_level: int = UpgradeNode.track_level_for(selected_data)
	if track_level >= 0:
		description += "\nRaces on: " + UpgradeNode.TRACK_NAMES[track_level]
		if trackNode != null:
			var used: int = _cars_on_track_of(selected_data)
			var limit: int = trackNode.call("get_field_capacity")
			description += "\nCars there: %d of %d%s" % [used, limit, " (full)" if used >= limit else ""]
	if not earnings.is_empty():
		description += "\n\n" + earnings
	detailDescLabel.set_text(description)
	if _is_kart_purchase(selected_data):
		var stats: String = CarCard.stats_text(selected_data)
		var unlocks: String = _format_effects(selected_data)
		detailEffectLabel.set_text(stats if not stats.is_empty() else unlocks)
	else:
		detailEffectLabel.set_text(_format_effects(selected_data))
	detailPrereqLabel.set_text(_prereq_text(selected_data) + "\n" + _cluster_summary_text(selected_data))
	var afford: bool = current_money >= selected_data.baseCost
	if maxed:
		detailCostLabel.set_text("Cost: MAXED")
	else:
		detailCostLabel.set_text("Cost: $%d" % selected_data.baseCost)
	detailCostLabel.add_theme_color_override("font_color", STRIPE_YELLOW)

	if buyButton != null:
		if maxed:
			buyButton.disabled = true
			buyButton.set_text("Maxed out")
		elif tier == UpgradeNode.RevealTier.VISIBLE_LOCKED:
			buyButton.disabled = true
			buyButton.set_text("Locked")
		elif afford:
			buyButton.disabled = false
			buyButton.set_text("%s - $%d" % [_buy_verb(selected_data), selected_data.baseCost])
		else:
			buyButton.disabled = true
			buyButton.set_text("Need $%d more" % (selected_data.baseCost - current_money))

	if maxed:
		detailStatusLabel.set_text("Maxed out - this upgrade is complete.")
		detailStatusLabel.add_theme_color_override("font_color", STRIPE_YELLOW)
	elif tier == UpgradeNode.RevealTier.VISIBLE_LOCKED:
		var blocker := _first_unowned_prereq(selected_data)
		if blocker != null:
			detailStatusLabel.set_text("Locked - buy %s first." % blocker.displayName.trim_prefix("Buy "))
		else:
			detailStatusLabel.set_text("Locked - buy its prerequisites first.")
		detailStatusLabel.add_theme_color_override("font_color", CANNOT_AFFORD_RED)
	elif afford:
		detailStatusLabel.set_text("Available - you can afford this.")
		detailStatusLabel.add_theme_color_override("font_color", AFFORD_GREEN)
	else:
		detailStatusLabel.set_text("Available - you need $%d more." % (selected_data.baseCost - current_money))
		detailStatusLabel.add_theme_color_override("font_color", CANNOT_AFFORD_RED)

func _earnings_text(upgradeData: UpgradeData, maxed: bool) -> String:
	var manager := _manager()
	if trackNode == null or manager == null:
		return ""
	var owned: Array[StringName] = trackNode.call("owned_class_ids")
	var tier: int = manager.currentIncomePerLap
	if _is_kart_purchase(upgradeData):
		var has_room: bool = trackNode.call("has_room_for_class", CarCard.class_of(upgradeData))
		return CarCard.kart_earnings_text(upgradeData, owned, tier, has_room, maxed)
	for effect in upgradeData.effects:
		if effect.attributeType == GameEnums.AttributeType.INCOME_PER_LAP:
			return CarCard.income_upgrade_text(owned, tier, 0 if maxed else int(effect.valuePerLevel))
	return ""

func _first_unowned_prereq(upgradeData: UpgradeData) -> UpgradeData:
	var manager := _manager()
	if manager == null:
		return null
	for prerequisite in upgradeData.prerequisites:
		if int(manager.levels.get(prerequisite, 0)) <= 0:
			return prerequisite
	return null

func _prereq_text(upgradeData: UpgradeData) -> String:
	var manager := _manager()
	if manager == null:
		return ""
	if upgradeData.prerequisites.is_empty():
		return "Requires: nothing - available from the start"
	var parts: Array[String] = []
	for prerequisite in upgradeData.prerequisites:
		var pTier: int = int(tierMap.get(prerequisite, UpgradeNode.RevealTier.HIDDEN))
		if pTier == UpgradeNode.RevealTier.MARKED or pTier == UpgradeNode.RevealTier.HIDDEN:
			parts.append("???")
		else:
			var pLvl: int = int(manager.levels.get(prerequisite, 0))
			parts.append("%s (Lv %d/%d)" % [prerequisite.displayName, pLvl, prerequisite.maxLevel])
	return "Requires: " + ", ".join(parts)

func _cluster_summary_text(upgradeData: UpgradeData) -> String:
	var manager := _manager()
	if upgradeData == null or manager == null:
		return ""
	var key: StringName = UpgradeTreeLayout.group_key(upgradeData)
	var siblings: Array = []
	for ud in manager.GetUpgrades():
		if UpgradeTreeLayout.group_key(ud as UpgradeData) == key:
			siblings.append(ud)
	siblings.sort_custom(func(a, b):
		return String((a as UpgradeData).saveID) < String((b as UpgradeData).saveID)
	)
	var lines: Array[String] = []
	lines.append("Cluster: %s" % String(key))
	for ud in siblings:
		var node_data := ud as UpgradeData
		if node_data == null:
			continue
		var tier: int = int(tierMap.get(node_data, UpgradeNode.RevealTier.HIDDEN))
		if tier == UpgradeNode.RevealTier.MARKED or tier == UpgradeNode.RevealTier.HIDDEN:
			continue
		var lvl: int = int(manager.levels.get(node_data, 0))
		var status: String = "Lv %d/%d" % [lvl, node_data.maxLevel]
		if lvl >= node_data.maxLevel:
			status = "MAXED"
		lines.append("- %s (%s)" % [node_data.displayName, status])
	return "\n".join(lines)

func _reveal_hint_text(upgradeData: UpgradeData) -> String:
	for prerequisite in upgradeData.prerequisites:
		var pTier: int = int(tierMap.get(prerequisite, UpgradeNode.RevealTier.HIDDEN))
		if pTier != UpgradeNode.RevealTier.MARKED and pTier != UpgradeNode.RevealTier.HIDDEN:
			return "Buy %s to reveal it." % prerequisite.displayName.trim_prefix("Buy ")
	return "Buy the previous upgrade to reveal it."

func _format_effects(upgradeData: UpgradeData) -> String:
	var parts: Array[String] = []
	for effect in upgradeData.effects:
		if effect.attributeType == GameEnums.AttributeType.CLUB_TRACK:
			parts.append("Opens the club track")
			continue
		if effect.attributeType == GameEnums.AttributeType.GP_TRACK:
			parts.append("Opens the GP track")
			continue
		if effect.attributeType >= GameEnums.AttributeType.DRIVER_CONSISTENCY:
			parts.append(_format_driver_effect(effect))
			continue
		parts.append(_format_car_effect(effect))
	return ", ".join(parts)

func _format_car_effect(effect: UpgradeEffect) -> String:
	var value: String = _format_number(effect.valuePerLevel)
	match effect.attributeType:
		GameEnums.AttributeType.CAR_SPEED:
			return "+%s%% top speed" % value
		GameEnums.AttributeType.CAR_ACCELERATION:
			return "+%s%% acceleration" % value
		GameEnums.AttributeType.CAR_BRAKING:
			return "+%s%% braking" % value
		GameEnums.AttributeType.CAR_GRIP:
			return "+%s%% grip" % value
		GameEnums.AttributeType.CAR_AMOUNT:
			return "+%s car" % value
		GameEnums.AttributeType.INCOME_PER_LAP:
			return "Adds %s%% of the starting lap pay" % _format_number(effect.valuePerLevel * 100.0)
		GameEnums.AttributeType.PIT_FUEL_BAYS:
			return "+%s fuel box, or 25%% shorter fuel stops if there is no room" % value
		GameEnums.AttributeType.PIT_TYRE_BAYS:
			return "+%s tyre box, or 25%% shorter tyre stops if there is no room" % value
		GameEnums.AttributeType.PIT_FUEL_SERVICE_TIME:
			return "Fuel stops %s%% shorter" % _format_number(-effect.valuePerLevel)
		GameEnums.AttributeType.PIT_TYRE_SERVICE_TIME:
			return "Tyre stops %s%% shorter" % _format_number(-effect.valuePerLevel)
		GameEnums.AttributeType.PIT_MULTI_BAYS:
			return "Front tyre box also refuels"
		GameEnums.AttributeType.FIELD_CAPACITY:
			return "+%s cars allowed on each track" % value
	return ""

func _format_driver_effect(effect: UpgradeEffect) -> String:
	var template: String = ""
	match effect.attributeType:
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
	return template % _format_number(effect.valuePerLevel)

func _format_number(value: float) -> String:
	if value == snappedf(value, 1.0):
		return str(int(value))
	return str(snappedf(value, 0.01))

func _headless_zoom_click_check() -> void:
	if buttonMap.is_empty():
		return
	var first_node: UpgradeNode = null
	for upgradeData in buttonMap.keys():
		var n := buttonMap[upgradeData] as UpgradeNode
		if n != null and n.visible:
			first_node = n
			break
	if first_node != null:
		OnNodePressed(first_node)
