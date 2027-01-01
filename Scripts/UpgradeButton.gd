class_name UpgradeNode extends Node2D

signal DataChanged
signal NodeHovered(node)
signal NodePressed(node)

enum RevealTier {
	AVAILABLE,
	VISIBLE_LOCKED,
	MARKED,
	HIDDEN
}

enum Look {
	UNKNOWN,
	MAXED,
	POOR,
	BUY,
	BLOCKED
}

const CARD_SIZE := Vector2(216, 244)
const ICON_RECT := Rect2(64, 83, 88, 88)
const FAR_ICON_RECT := Rect2(23, 37, 170, 170)
const SHADOW_OFFSET := Vector2(8.0, 10.0)
const DONE_SHADOW_OFFSET := Vector2(4.0, 5.0)
const SHADOW_TINT := Color(0, 0, 0, 0.47)
const DONE_SHADOW_TINT := Color(0, 0, 0, 0.4)
const DONE_TINT := Color(0.88, 0.88, 0.88)
const PLUS_SIZE := Vector2(18.0, 18.0)
const PLUS_GAP: float = 8.0
const TICK_SIZE := Vector2(27.0, 21.0)
const TICK_GAP: float = 10.0
const PIN_TIP := Vector2(7.0 / 64.0, 1.0)
const PIP_SIZE := Vector2(18.0, 6.0)
const PIPS_MAX_WIDTH: float = 180.0
const HOVER_TINT := Color(1.12, 1.12, 1.12)
const UNKNOWN_NAME := Color(0.137, 0.157, 0.184)
const BAND_FONT_SIZE: int = 25
const SMALL_BAND_FONT_SIZE: int = 21
const MIN_NAME_FONT_SIZE: int = 16
const NAME_LINES: int = 2

const ACCENT := Color(0.9, 0.07, 0.1)
const CLASS_HUE_START: float = 0.55
const CLASS_HUE_STEP: float = 0.618

const TrackScript := preload("res://Scripts/Track.gd")
const TRACK_NAMES: Array[String] = ["Kart Track", "Club Track", "GP Track"]
const TRACK_SHORT_NAMES: Array[String] = ["KART", "CLUB", "GP"]

const PALETTE_BG := Color(0.101960786, 0.11372549, 0.13333334, 1.0)
const PALETTE_SURFACE := Color(0.13725491, 0.14901961, 0.1764706, 1.0)
const PALETTE_TEXT := Color(0.9098039, 0.9019608, 0.8745098, 1.0)
const PALETTE_TEXT_DIM := Color(0.6039216, 0.627451, 0.65882355, 1.0)
const PALETTE_AMBER := Color(0.8784314, 0.6392157, 0.23529412, 1.0)
const PALETTE_TEAL := Color(0.23529412, 0.78431374, 0.7529412, 1.0)
const PALETTE_YELLOW := Color(0.9490196, 0.7882353, 0.29803923, 1.0)
const PALETTE_RED := Color(0.8784314, 0.3137255, 0.3137255, 1.0)

var upgradeData: UpgradeData
var tier: int = RevealTier.HIDDEN
var level: int = 0
var can_afford: bool = false
var is_blocked: bool = false
var is_hovered: bool = false
var is_selected: bool = false

var cluster_owned: bool = false

var _previous_tier: int = RevealTier.HIDDEN
var _shown_content := Vector4i(-1, -1, -1, -1)
var _flare_tween: Tween = null
var _look: Look = Look.UNKNOWN
var _card_style: StringName = &"CardLocked"
var _shows_tag: bool = false
var _far: bool = false
var _fitted_name: String = ""

@export var kartIcon: Texture2D

@export_group("internals")
@export var upgradeNameNode: Label
@export var pipsNode: LevelPips
@export var textureButtonNode: TextureButton
@export var costNode: Label
@export var cardNode: Control
@export var faceNode: Control
@export var shadowNode: Panel
@export var backgroundNode: Panel
@export var stripeNode: ColorRect
@export var bandNode: Panel
@export var fillNode: ColorRect
@export var pinNode: TextureRect
@export var buyMarkNode: Polygon2D
@export var doneMarkNode: Polygon2D
@export var farPlusNode: Polygon2D
@export var farTickNode: Polygon2D
@export var trackTagNode: Label
@export var questionNode: TextureRect
@export var bracketsNode: CornerBrackets
@export var hitboxNode: Button
@export var pinRed: Texture2D
@export var pinGreen: Texture2D
@export var pinBrown: Texture2D
@export var pinGrey: Texture2D
@export var poorMaterial: Material

func _ready() -> void:
	set_notify_transform(true)
	fillNode.color = fillNode.get_theme_color(&"band_fill", &"Garage")
	hitboxNode.mouse_entered.connect(_on_mouse_entered)
	hitboxNode.mouse_exited.connect(_on_mouse_exited)

func _on_pressed() -> void:
	if Engine.is_editor_hint():
		return
	NodePressed.emit(self)
	if tier != RevealTier.AVAILABLE:
		return
	if upgradeData == null:
		return
	if level >= upgradeData.maxLevel or is_blocked:
		return
	GameEvents.UpgradeRequested.emit(upgradeData)

func _on_mouse_entered() -> void:
	is_hovered = true
	NodeHovered.emit(self)
	_apply_style()

func _on_mouse_exited() -> void:
	is_hovered = false
	_apply_style()

func SetSelected(value: bool) -> void:
	if is_selected == value:
		return
	is_selected = value
	_apply_style()

func UpdateVisuals(new_tier: int, button_level: int, afford: bool, blocked: bool = false) -> void:
	var old_tier: int = _previous_tier
	tier = new_tier
	level = button_level
	can_afford = afford
	is_blocked = blocked
	if not is_node_ready():
		return
	visible = tier != RevealTier.HIDDEN
	if upgradeData != null:
		_show_content(_render_tier())
	_apply_style()
	_previous_tier = tier
	if old_tier in [RevealTier.HIDDEN, RevealTier.MARKED] and tier not in [RevealTier.HIDDEN, RevealTier.MARKED]:
		TriggerRevealFlare()

func set_progress(ratio: float) -> void:
	fillNode.anchor_right = clampf(ratio, 0.0, 1.0)

func _render_tier() -> int:
	if not cluster_owned and tier == RevealTier.VISIBLE_LOCKED:
		return RevealTier.MARKED
	return tier

func _show_content(render_tier: int) -> void:
	var content := Vector4i(render_tier, level, int(can_afford), int(is_blocked))
	if content == _shown_content:
		return
	_shown_content = content
	_look = _look_for(render_tier)
	var unknown: bool = _look == Look.UNKNOWN

	textureButtonNode.texture_normal = _icon_for(upgradeData)
	textureButtonNode.material = poorMaterial if _look in [Look.POOR, Look.BLOCKED] else null
	stripeNode.color = class_color_for(upgradeData)
	fillNode.visible = _look == Look.POOR

	_show_name()
	_show_pips()
	match _look:
		Look.UNKNOWN:
			_show_state(&"CardLocked", &"BandLocked", &"band_locked", "UNKNOWN", pinGrey)
		Look.MAXED:
			_show_state(&"CardMax", &"BandMax", &"band_max", "MAX", pinBrown)
		Look.POOR:
			_show_state(&"CardNormal", &"BandPoor", &"band_poor", "$%d" % upgradeData.cost_at(level), pinRed)
		Look.BLOCKED:
			_show_state(&"CardNormal", &"BandPoor", &"band_poor", "NO ROOM", pinRed)
		Look.BUY:
			_show_state(&"CardBuy", &"BandBuy", &"band_buy", "BUY $%d" % upgradeData.cost_at(level), pinGreen)
	_fit_band(unknown)
	_update_track_tag(render_tier)
	_apply_distance()

func _look_for(render_tier: int) -> Look:
	if render_tier == RevealTier.MARKED or render_tier == RevealTier.VISIBLE_LOCKED:
		return Look.UNKNOWN
	if level >= upgradeData.maxLevel:
		return Look.MAXED
	if is_blocked:
		return Look.BLOCKED
	return Look.BUY if can_afford else Look.POOR

func set_far(value: bool) -> void:
	if _far == value:
		return
	_far = value
	if is_node_ready() and upgradeData != null:
		_apply_distance()

func _apply_distance() -> void:
	var unknown: bool = _look == Look.UNKNOWN
	upgradeNameNode.visible = not _far
	bandNode.visible = not _far
	pinNode.visible = not _far
	pipsNode.visible = not _far and not unknown
	stripeNode.visible = not _far and not unknown
	trackTagNode.visible = not _far and _shows_tag
	textureButtonNode.visible = not unknown and (not _far or _look in [Look.POOR, Look.BLOCKED])
	questionNode.visible = unknown
	var icon_rect: Rect2 = FAR_ICON_RECT if _far else ICON_RECT
	textureButtonNode.position = icon_rect.position
	textureButtonNode.size = icon_rect.size
	questionNode.position = icon_rect.position
	questionNode.size = icon_rect.size
	farPlusNode.visible = _far and _look == Look.BUY
	farTickNode.visible = _far and _look == Look.MAXED
	var style: StringName = &"CardFarBuy" if _far and _look == Look.BUY else _card_style
	backgroundNode.theme_type_variation = style
	shadowNode.theme_type_variation = style
	bracketsNode.framed = _far

func _show_name() -> void:
	upgradeNameNode.begin_bulk_theme_override()
	upgradeNameNode.text = "???" if _look == Look.UNKNOWN else upgradeData.displayName
	upgradeNameNode.remove_theme_color_override("font_color")
	upgradeNameNode.remove_theme_color_override("font_shadow_color")
	match _look:
		Look.UNKNOWN:
			upgradeNameNode.add_theme_color_override("font_color", UNKNOWN_NAME)
			upgradeNameNode.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		Look.MAXED:
			upgradeNameNode.add_theme_color_override("font_color", upgradeNameNode.get_theme_color(&"name_max", &"Garage"))
			upgradeNameNode.add_theme_color_override("font_shadow_color", upgradeNameNode.get_theme_color(&"name_max_shadow", &"Garage"))
		Look.POOR, Look.BLOCKED:
			upgradeNameNode.add_theme_color_override("font_color", upgradeNameNode.get_theme_color(&"price_locked", &"Garage"))
	upgradeNameNode.end_bulk_theme_override()
	_fit_name()

func _fit_name() -> void:
	if upgradeNameNode.text == _fitted_name:
		return
	_fitted_name = upgradeNameNode.text
	upgradeNameNode.remove_theme_font_size_override("font_size")
	var font_size: int = upgradeNameNode.get_theme_font_size("font_size")
	while font_size > MIN_NAME_FONT_SIZE and not _name_fits(font_size):
		font_size -= 1
		upgradeNameNode.add_theme_font_size_override("font_size", font_size)

func _name_fits(font_size: int) -> bool:
	var font: Font = upgradeNameNode.get_theme_font("font")
	for word in upgradeNameNode.text.to_upper().split(" "):
		if font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > upgradeNameNode.size.x:
			return false
	return upgradeNameNode.get_line_count() <= NAME_LINES

func _fit_band(unknown: bool) -> void:
	var mark: Polygon2D = null
	var mark_size := Vector2.ZERO
	var gap: float = 0.0
	if _look == Look.BUY:
		mark = buyMarkNode
		mark_size = PLUS_SIZE
		gap = PLUS_GAP
	elif _look == Look.MAXED:
		mark = doneMarkNode
		mark_size = TICK_SIZE
		gap = TICK_GAP
	var mark_width: float = mark_size.x + gap
	var font: Font = costNode.get_theme_font("font")
	var width: float = font.get_string_size(costNode.text, HORIZONTAL_ALIGNMENT_LEFT, -1, BAND_FONT_SIZE).x
	var font_size: int = SMALL_BAND_FONT_SIZE if unknown or width + mark_width > bandNode.size.x else BAND_FONT_SIZE
	costNode.add_theme_font_size_override("font_size", font_size)
	costNode.offset_left = mark_width
	buyMarkNode.visible = mark == buyMarkNode
	doneMarkNode.visible = mark == doneMarkNode
	if mark != null:
		width = font.get_string_size(costNode.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		mark.position = ((bandNode.size - Vector2(mark_width + width, mark_size.y)) * 0.5).floor()

func _show_pips() -> void:
	var max_level: int = upgradeData.maxLevel
	var width: float = minf(PIPS_MAX_WIDTH, max_level * PIP_SIZE.x + (max_level - 1) * LevelPips.GAP)
	pipsNode.position.x = (CARD_SIZE.x - width) * 0.5
	pipsNode.size = Vector2(width, PIP_SIZE.y + 4.0)
	pipsNode.set_level(level, max_level)

func _show_state(card_style: StringName, band_style: StringName, text_color: StringName, band_text: String, pin: Texture2D) -> void:
	_card_style = card_style
	bandNode.theme_type_variation = band_style
	costNode.text = band_text
	costNode.add_theme_color_override("font_color", costNode.get_theme_color(text_color, &"Garage"))
	pinNode.texture = pin

static func track_level_for(data: UpgradeData) -> int:
	if data == null:
		return -1
	for effect in data.effects:
		if effect.attributeType != GameEnums.AttributeType.CAR_AMOUNT:
			continue
		return track_level_of_class(effect.targetClassId)
	return -1

static func track_level_of_class(class_id: StringName) -> int:
	if class_id == &"" or TrackScript.KART_TRACK_CLASSES.has(class_id):
		return TrackScript.KART_LEVEL
	if TrackScript.CLUB_TRACK_CLASSES.has(class_id):
		return TrackScript.CLUB_LEVEL
	return TrackScript.GP_LEVEL

func _update_track_tag(render_tier: int) -> void:
	var track_level: int = track_level_for(upgradeData)
	_shows_tag = track_level >= 0 and render_tier == RevealTier.AVAILABLE
	if _shows_tag and trackTagNode.text.is_empty():
		trackTagNode.text = TRACK_SHORT_NAMES[track_level]

func set_track_use(used: int, limit: int) -> void:
	var short_name: String = TRACK_SHORT_NAMES[track_level_for(upgradeData)]
	trackTagNode.text = "%s FULL" % short_name if is_blocked else "%s %d/%d" % [short_name, used, limit]

func _apply_style() -> void:
	if cardNode == null or not is_node_ready():
		return
	var done: bool = _look == Look.MAXED
	bracketsNode.visible = is_selected
	faceNode.modulate = DONE_TINT if done else (HOVER_TINT if is_hovered else Color.WHITE)
	shadowNode.position = DONE_SHADOW_OFFSET if done else SHADOW_OFFSET
	shadowNode.self_modulate = DONE_SHADOW_TINT if done else SHADOW_TINT

func card_rect() -> Rect2:
	return Rect2(-CARD_SIZE * 0.5, CARD_SIZE)

static func edge_offset(toward: Vector2) -> Vector2:
	var half: Vector2 = CARD_SIZE * 0.5
	if absf(toward.y) > half.y:
		return Vector2(0.0, signf(toward.y) * half.y)
	return Vector2(signf(toward.x) * half.x, 0.0)

func rope_offset(toward: Vector2) -> Vector2:
	return pin_offset() if toward.y < -CARD_SIZE.y * 0.5 else edge_offset(toward)

func pin_offset() -> Vector2:
	return cardNode.position + pinNode.position + pinNode.size * PIN_TIP

static func class_color_for(data: UpgradeData) -> Color:
	var index: int = UpgradeTreeLayout.GROUP_PROGRESSION.find(String(UpgradeTreeLayout.group_key(data)))
	if index < 0:
		return ACCENT
	return Color.from_hsv(fposmod(CLASS_HUE_START + index * CLASS_HUE_STEP, 1.0), 0.55, 1.0)

func _icon_for(data: UpgradeData) -> Texture2D:
	if kartIcon != null and _is_kart_purchase(data):
		return kartIcon
	return data.icon

func _is_kart_purchase(data: UpgradeData) -> bool:
	if data == null:
		return false
	for effect in data.effects:
		if effect.attributeType == GameEnums.AttributeType.CAR_AMOUNT:
			return true
	return false

func SetClusterOwned(value: bool) -> void:
	if cluster_owned == value:
		return
	cluster_owned = value
	if is_node_ready():
		UpdateVisuals(tier, level, can_afford)

func TriggerRevealFlare() -> void:
	if not is_node_ready():
		return
	if _flare_tween != null and is_instance_valid(_flare_tween):
		_flare_tween.kill()
	scale = Vector2.ONE
	_flare_tween = create_tween()
	_flare_tween.tween_property(self, "scale", Vector2(1.12, 1.12), 0.12)
	_flare_tween.tween_property(self, "scale", Vector2.ONE, 0.18)

func RevealFlare() -> void:
	TriggerRevealFlare()

static func TierForOwnedSet(upgrade: UpgradeData, owned: Dictionary) -> int:
	if upgrade == null:
		return RevealTier.HIDDEN
	return UpgradeTreeLayout.tier_for_steps(UpgradeTreeLayout._steps_away(upgrade, owned))

func _notification(notificationType):
	if notificationType == NOTIFICATION_TRANSFORM_CHANGED:
		DataChanged.emit()
