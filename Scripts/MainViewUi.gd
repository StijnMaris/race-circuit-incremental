extends Control

const STATS_POLL_INTERVAL: float = 0.25
const MONEY_FLASH_DURATION: float = 0.8
const TRACK_NAMES: Array[String] = ["Kart track", "Club track", "GP track"]

const INK: Color = Color(0.07, 0.07, 0.08)
const LIVERY_WHITE: Color = Color(0.95, 0.94, 0.90)
const RACING_RED: Color = Color(0.84, 0.16, 0.16)
const STRIPE_YELLOW: Color = Color(0.95, 0.79, 0.30)

const CHEQUER_BLOCK_SIZE: float = 8.0
const CHEQUER_LEFT_INSET: float = 4.0
const CHEQUER_TOP_INSET: float = 2.0

@export var moneyLabel: Label
@export var lapsLabel: Label
@export var incomeLabel: Label
@export var carsLabel: Label
@export var boostBar: ProgressBar
@export var boostValueLabel: Label

@onready var dev_panel: PanelContainer = $DevPanel
@onready var follow_info_panel: FollowInfoPanel = $FollowInfoPanel
@onready var stats_panel: Control = get_node_or_null("TopLeftPanel") as Control
@onready var hint_panel: Control = get_node_or_null("HintPanel") as Control
@onready var settings_button: Control = get_node_or_null("SettingsButton") as Control

@onready var upgrades_button: Control = get_node_or_null("UpgradesButton") as Control
@onready var kart_upgrades_button: Control = get_node_or_null("KartUpgradesButton") as Control
@onready var club_upgrades_button: Control = get_node_or_null("ClubUpgradesButton") as Control
@onready var track_view_button: Button = get_node_or_null("TrackViewButton") as Button

var _garage_homes: Dictionary = {}
var _garage_scales: Dictionary = {}
var track_node: Node = null
var _hint_label: Label = null
var _chequer_strip: Control = null
var _default_hint_text: String = ""
var laps: int = 0
var poll_time: float = 0.0
var last_boost_text: String = ""
var last_car_count: int = -1
var _popup_layer: Control = null
var _money_flash_tween: Tween = null

func _ready() -> void:
	for garage in _garages():
		_garage_homes[garage] = garage.position
		_garage_scales[garage] = garage.scale
		_limit_clicks_to_art(garage as TextureButton)
	GameEvents.CurrencyChanged.connect(OnMoneyChanged)
	GameEvents.LapCompleted.connect(OnLapCompleted)
	GameEvents.IncomePerLapChanged.connect(OnIncomePerLapChanged)
	if get_parent() != null:
		track_node = get_parent().get_node_or_null("Track")
	_hint_label = get_node_or_null("HintPanel/HintLabel") as Label
	if _hint_label != null:
		_default_hint_text = _hint_label.text
	if track_node != null:
		var cinematic_camera: Variant = track_node.get("cinematic_camera")
		if cinematic_camera != null and cinematic_camera is Object:
			if cinematic_camera.has_signal("mode_changed"):
				cinematic_camera.connect("mode_changed", Callable(self, "_on_cinematic_mode_changed"))
	OnMoneyChanged(0)
	OnIncomePerLapChanged(1)
	_update_laps_label()
	_update_car_count()
	_build_chequer_strip()
	_build_popup_layer()
	GameEvents.PassBonusPaid.connect(OnPassBonusPaid)
	GameEvents.LapPayPaid.connect(_show_pay)
	GameEvents.UpgradesMenuVisibilityChanged.connect(OnUpgradesMenuVisibilityChanged)
	GameEvents.TrackViewChanged.connect(_update_track_view_button)
	_update_track_view_button()
	_pin_garage_to_world()

func _garages() -> Array[Control]:
	var found: Array[Control] = []
	for garage: Control in [upgrades_button, kart_upgrades_button, club_upgrades_button]:
		if garage != null:
			found.append(garage)
	return found

func _limit_clicks_to_art(button: TextureButton) -> void:
	if button == null or button.texture_normal == null:
		return
	var image: Image = button.texture_normal.get_image()
	if image.is_compressed():
		image.decompress()
	var mask := BitMap.new()
	mask.create_from_image_alpha(image)
	button.texture_click_mask = mask

func _update_track_view_button() -> void:
	if track_view_button == null or track_node == null:
		return
	var has_more_tracks: bool = track_node.kart_track != null and track_node.get_open_level() > 0
	track_view_button.visible = has_more_tracks and (stats_panel == null or stats_panel.visible)
	if has_more_tracks:
		track_view_button.text = TRACK_NAMES[track_node.get_next_view_level()]

func OnTrackViewButtonPressed() -> void:
	track_node.toggle_track_view()

func OnUpgradesMenuVisibilityChanged(is_open: bool) -> void:
	var hud_visible: bool = not is_open
	if follow_info_panel != null:
		follow_info_panel.set_suppressed(is_open)
	if stats_panel != null:
		stats_panel.visible = hud_visible
	if _chequer_strip != null:
		_chequer_strip.visible = hud_visible
	if _popup_layer != null:
		_popup_layer.visible = hud_visible
	if hint_panel != null:
		hint_panel.visible = hud_visible
	if settings_button != null:
		settings_button.visible = hud_visible
	_update_track_view_button()

func _build_chequer_strip() -> void:
	var panel: Control = stats_panel
	if panel == null:
		return
	var block_count: int = int(floor((panel.size.x - 2.0 * CHEQUER_LEFT_INSET) / CHEQUER_BLOCK_SIZE))
	if block_count <= 0:
		return
	var strip: HBoxContainer = HBoxContainer.new()
	strip.name = "ChequerStrip"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation", 0)
	strip.position = panel.position + Vector2(CHEQUER_LEFT_INSET, CHEQUER_TOP_INSET)
	strip.size = Vector2(block_count * CHEQUER_BLOCK_SIZE, CHEQUER_BLOCK_SIZE)
	for i in block_count:
		var square: ColorRect = ColorRect.new()
		square.mouse_filter = Control.MOUSE_FILTER_IGNORE
		square.custom_minimum_size = Vector2(CHEQUER_BLOCK_SIZE, CHEQUER_BLOCK_SIZE)
		square.size = square.custom_minimum_size
		square.color = RACING_RED if i % 2 == 0 else LIVERY_WHITE
		strip.add_child(square)
	add_child(strip)
	_chequer_strip = strip

func _unhandled_input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_F1 and dev_panel != null:
		dev_panel.visible = not dev_panel.visible

func _process(delta: float) -> void:
	poll_time += delta
	if poll_time >= STATS_POLL_INTERVAL:
		poll_time = 0.0
		_update_car_count()
	_update_boost_meter()
	_pin_garage_to_world()

func _pin_garage_to_world() -> void:
	if track_node == null:
		return
	var world_root := track_node.get("world_root") as Node2D
	if world_root == null:
		return
	for garage in _garages():
		garage.position = world_root.position + _garage_homes[garage] * world_root.scale
		garage.scale = _garage_scales[garage] * world_root.scale
	_fade_garage(upgrades_button, track_node.GP_LEVEL)
	_fade_garage(club_upgrades_button, track_node.CLUB_LEVEL)
	if club_upgrades_button != null and track_node.club_track == null:
		club_upgrades_button.visible = false
	if kart_upgrades_button != null:
		kart_upgrades_button.visible = track_node.kart_track != null

func _fade_garage(garage: Control, level: int) -> void:
	if garage != null:
		garage.modulate.a = track_node.get_level_alpha(level)
		garage.visible = garage.modulate.a > 0.0

func _set_garage_clickable(clickable: bool) -> void:
	for garage in _garages():
		garage.mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_IGNORE
		var hover_sign := garage.get_node_or_null("HoverSign") as Control
		if hover_sign != null and not clickable:
			hover_sign.hide()

func OnMoneyChanged(newMoney: int) -> void:
	if moneyLabel != null:
		moneyLabel.set_text("Earnings: $%d" % newMoney)

func OnPassBonusPaid(passing_vehicle: Node2D, _passed_vehicle: Node2D, amount: int) -> void:
	_show_pay(passing_vehicle, amount)

func _show_pay(vehicle: Node2D, amount: int) -> void:
	_flash_money_label()
	if _popup_layer == null or not _popup_layer.visible:
		return
	var popup := PassPayPopup.new()
	popup.setup(vehicle, amount)
	_popup_layer.add_child(popup)

func _build_popup_layer() -> void:
	_popup_layer = Control.new()
	_popup_layer.name = "PassPayPopups"
	_popup_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_popup_layer)

func _flash_money_label() -> void:
	if moneyLabel == null:
		return
	if _money_flash_tween != null:
		_money_flash_tween.kill()
	moneyLabel.add_theme_color_override("font_color", PassPayPopup.TEXT_COLOR)
	_money_flash_tween = create_tween()
	_money_flash_tween.tween_property(moneyLabel, "theme_override_colors/font_color", STRIPE_YELLOW, MONEY_FLASH_DURATION).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

func OnLapCompleted(_vehicle: Node2D) -> void:
	laps += 1
	_update_laps_label()

func _update_laps_label() -> void:
	if lapsLabel != null:
		lapsLabel.set_text("Laps: %d" % laps)

func OnIncomePerLapChanged(amount: int) -> void:
	if incomeLabel != null:
		incomeLabel.set_text("Per lap: $%d" % amount)

func _update_car_count() -> void:
	if carsLabel == null or track_node == null:
		return
	var count: int = track_node.get_kart_count()
	if count != last_car_count:
		last_car_count = count
		carsLabel.set_text("Karts: %d" % count)

func _update_boost_meter() -> void:
	if boostBar == null or track_node == null:
		return
	var value: float = float(track_node.get("_current_boost_multiplier"))
	var max_value: float = 2.0
	var config = track_node.get("configData")
	if config != null:
		max_value = maxf(1.0, float(config.get("boost_max_multiplier")))
	var frac: float = 0.0
	if max_value > 1.0:
		frac = clampf((value - 1.0) / (max_value - 1.0), 0.0, 1.0)
	boostBar.value = frac * 100.0
	if boostValueLabel != null:
		var text: String = "Field boost x%.2f" % value
		if text != last_boost_text:
			last_boost_text = text
			boostValueLabel.set_text(text)

func _on_cinematic_mode_changed(active: bool, focus: Variant) -> void:
	_set_garage_clickable(not active)
	if follow_info_panel != null:
		follow_info_panel.set_target(focus as Kart if active else null)
	if active:
		var class_id: String = ""
		if focus != null and focus is Object:
			var vc: Variant = focus.get("vehicle_class")
			if vc != null:
				class_id = str(vc.get("class_id"))
		if _hint_label != null:
			_hint_label.text = "Following: %s - Esc to exit" % class_id
	else:
		if _hint_label != null:
			_hint_label.text = _default_hint_text

func OnUpgradesButtonPressed() -> void:
	GameEvents.UpgradesMenuButtonPressed.emit()

func OnSettingsButtonPressed() -> void:
	GameEvents.SettingsMenuButtonPressed.emit()
