extends Control

const STATS_POLL_INTERVAL: float = 0.25
const MONEY_FLASH_DURATION: float = 0.8
const TRACK_NAMES: Array[String] = ["Kart track", "Club track", "GP track"]

const MONEY_TEXT: Color = Color.WHITE
const MONEY_FLASH: Color = Color(0.9, 0.07, 0.1)
const MONEY_FONT_SIZE: int = 42
const STAT_FONT_SIZE: int = 28
const STAT_SUFFIX_FONT_SIZE: int = 18
const STAT_SUFFIX_COLOR: String = "#9aa4b2"
const BOOST_VALUE_COLOR: String = "#ffd04a"
const PIT_HINT_TEXT: String = "A kart is in the pits!\nClick it when the rings meet to send it straight out"
const GAUGE_EMPTY_FILL: float = 0.065
const GAUGE_FULL_FILL: float = 0.935

@export var moneyLabel: Label
@export var incomeLabel: RichTextLabel
@export var carsLabel: RichTextLabel
@export var boostFill: Control
@export var boostValueLabel: RichTextLabel

@onready var dev_panel: PanelContainer = $DevPanel
@onready var follow_info_panel: FollowInfoPanel = $FollowInfoPanel
@onready var stats_panel: Control = get_node_or_null("StatsBar") as Control
@onready var hint_panel: Control = get_node_or_null("HintPanel") as Control
@onready var goal_panel: GoalPanel = get_node_or_null("GoalPanel") as GoalPanel
@onready var settings_button: Control = get_node_or_null("SettingsButton") as Control
@onready var boost_gauge: Control = get_node_or_null("BoostGauge") as Control

@onready var upgrades_button: Control = get_node_or_null("UpgradesButton") as Control
@onready var kart_upgrades_button: Control = get_node_or_null("KartUpgradesButton") as Control
@onready var club_upgrades_button: Control = get_node_or_null("ClubUpgradesButton") as Control
@onready var track_view_button: Button = get_node_or_null("TrackViewButton") as Button

var _garage_homes: Dictionary = {}
var _garage_scales: Dictionary = {}
var track_node: Node = null
var _economy: Economy = null
var _hint_label: Label = null
var _default_hint_text: String = ""
var _follow_hint_text: String = ""
var _pit_tap_learned: bool = false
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
	if get_parent() != null:
		_economy = get_parent().get_node_or_null("Economy") as Economy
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
	_update_income_label()
	_update_car_count()
	_build_popup_layer()
	GameEvents.PassBonusPaid.connect(OnPassBonusPaid)
	GameEvents.LapPayPaid.connect(_show_pay)
	GameEvents.PitPayPaid.connect(_show_pay)
	GameEvents.PitTapResolved.connect(_on_pit_tap_resolved)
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
	if _popup_layer != null:
		_popup_layer.visible = hud_visible
	if hint_panel != null:
		hint_panel.visible = hud_visible
	if goal_panel != null:
		goal_panel.set_suppressed(is_open)
	if settings_button != null:
		settings_button.visible = hud_visible
	if boost_gauge != null:
		boost_gauge.visible = hud_visible
	_update_track_view_button()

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
		_update_income_label()
		_update_hint()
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
		var text: String = "$%d" % newMoney
		var font: Font = moneyLabel.get_theme_font("font")
		moneyLabel.add_theme_font_size_override("font_size", _fitted_size(_text_width(font, text, MONEY_FONT_SIZE), MONEY_FONT_SIZE, moneyLabel.size.x))
		moneyLabel.set_text(text)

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
	moneyLabel.add_theme_color_override("font_color", MONEY_FLASH)
	_money_flash_tween = create_tween()
	_money_flash_tween.tween_property(moneyLabel, "theme_override_colors/font_color", MONEY_TEXT, MONEY_FLASH_DURATION).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

func _text_width(font: Font, text: String, font_size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

func _fitted_size(width: float, font_size: int, available: float) -> int:
	if width <= available or available <= 0.0:
		return font_size
	return floori(font_size * available / width)

func _set_stat(label: RichTextLabel, value: String, suffix: String) -> void:
	var font: Font = label.get_theme_font("normal_font")
	var width: float = _text_width(font, value, STAT_FONT_SIZE) + _text_width(font, suffix, STAT_SUFFIX_FONT_SIZE)
	var value_size: int = _fitted_size(width, STAT_FONT_SIZE, label.size.x)
	var suffix_size: int = floori(float(STAT_SUFFIX_FONT_SIZE * value_size) / STAT_FONT_SIZE)
	label.text = "[font_size=%d]%s[/font_size][font_size=%d][color=%s]%s[/color][/font_size]" % [value_size, value, suffix_size, STAT_SUFFIX_COLOR, suffix]

func _update_income_label() -> void:
	if incomeLabel != null and _economy != null:
		_set_stat(incomeLabel, CarCard.money(_economy.income_per_minute()), "/MIN")

func _update_car_count() -> void:
	if carsLabel == null or track_node == null:
		return
	var count: int = track_node.get_kart_count()
	if count != last_car_count:
		last_car_count = count
		_set_stat(carsLabel, "%d" % count, " KARTS")

func _update_boost_meter() -> void:
	if boostFill == null or track_node == null:
		return
	var frac: float = track_node.get_boost_charge()
	boostFill.size.x = (boostFill.get_parent() as Control).size.x * lerpf(GAUGE_EMPTY_FILL, GAUGE_FULL_FILL, frac)
	if boostValueLabel != null:
		var text: String = "BOOST  [color=%s]%s[/color]" % [BOOST_VALUE_COLOR, _boost_state_text(frac)]
		if text != last_boost_text:
			last_boost_text = text
			boostValueLabel.text = text

func _boost_state_text(charge: float) -> String:
	if track_node.is_boosting():
		return "X%.2f" % float(track_node.get("_current_boost_multiplier"))
	return "READY" if charge >= 1.0 else "%d%%" % floori(charge * 100.0)

func _on_pit_tap_resolved(_vehicle: Node2D, perfect: bool) -> void:
	_pit_tap_learned = _pit_tap_learned or perfect

func _update_hint() -> void:
	if _hint_label == null:
		return
	var text: String = _default_hint_text
	if not _follow_hint_text.is_empty():
		text = _follow_hint_text
	elif not _pit_tap_learned and track_node != null and track_node.has_kart_in_pits():
		text = PIT_HINT_TEXT
	if _hint_label.text != text:
		_hint_label.text = text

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
		_follow_hint_text = "Following: %s - Esc to exit" % class_id
	else:
		_follow_hint_text = ""
	_update_hint()

func OnUpgradesButtonPressed() -> void:
	GameEvents.UpgradesMenuButtonPressed.emit()

func OnMenuButtonPressed() -> void:
	GameEvents.MainMenuButtonPressed.emit()
