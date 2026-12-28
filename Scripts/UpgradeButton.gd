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

const ACCENT := Color(0.9, 0.07, 0.1)
const CLASS_HUE_START: float = 0.55
const CLASS_HUE_STEP: float = 0.618
const LOCKED_TINT := Color(0.62, 0.66, 0.74)
const LOCKED_CONTENT := Color(1.0, 1.0, 1.0, 0.5)
const BLANK_TEXT := Color(0.25, 0.27, 0.3)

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
var is_hovered: bool = false
var is_selected: bool = false

var cluster_owned: bool = false

var _previous_tier: int = RevealTier.HIDDEN
var _flare_tween: Tween = null
var _card_home: Vector2 = Vector2.ZERO

@export var kartIcon: Texture2D

@export_group("internals")
@export var upgradeNameNode: Label
@export var upgradeLevelNode: Label
@export var textureButtonNode: TextureButton
@export var costNode: Label
@export var cardNode: Control
@export var backgroundNode: Panel
@export var paperNode: TextureRect
@export var borderNode: Panel
@export var stripeNode: ColorRect
@export var pinNode: TextureRect
@export var stampNode: TextureRect
@export var trackTagNode: Label
@export var questionNode: Label

func _ready() -> void:
	set_notify_transform(true)
	_card_home = cardNode.position
	textureButtonNode.mouse_entered.connect(_on_mouse_entered)
	textureButtonNode.mouse_exited.connect(_on_mouse_exited)

func _on_pressed() -> void:
	if Engine.is_editor_hint():
		return
	NodePressed.emit(self)
	if tier != RevealTier.AVAILABLE:
		return
	if upgradeData == null:
		return
	if level >= upgradeData.maxLevel:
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

func UpdateVisuals(new_tier: int, button_level: int, afford: bool) -> void:
	var old_tier: int = _previous_tier
	tier = new_tier
	level = button_level
	can_afford = afford
	if not is_node_ready():
		return
	visible = tier != RevealTier.HIDDEN
	if upgradeData != null:
		_show_content(_render_tier())
	_apply_style()
	_previous_tier = tier
	if old_tier in [RevealTier.HIDDEN, RevealTier.MARKED] and tier not in [RevealTier.HIDDEN, RevealTier.MARKED]:
		TriggerRevealFlare()

func _render_tier() -> int:
	if not cluster_owned and tier == RevealTier.VISIBLE_LOCKED:
		return RevealTier.MARKED
	return tier

func _show_content(render_tier: int) -> void:
	var blank: bool = render_tier == RevealTier.MARKED
	var locked: bool = render_tier == RevealTier.VISIBLE_LOCKED
	var maxed: bool = render_tier == RevealTier.AVAILABLE and level >= upgradeData.maxLevel
	var content_tint: Color = LOCKED_CONTENT if locked else Color.WHITE

	questionNode.visible = blank
	textureButtonNode.visible = not blank
	stripeNode.visible = not blank
	paperNode.visible = not blank
	stampNode.visible = maxed

	paperNode.self_modulate = LOCKED_TINT if locked else Color.WHITE
	for content: CanvasItem in [upgradeNameNode, textureButtonNode, stripeNode, upgradeLevelNode]:
		content.modulate = content_tint

	if blank:
		upgradeNameNode.text = "???"
		upgradeNameNode.add_theme_color_override("font_color", BLANK_TEXT)
		upgradeLevelNode.text = ""
		costNode.text = ""
	else:
		upgradeNameNode.text = upgradeData.displayName
		upgradeNameNode.remove_theme_color_override("font_color")
		textureButtonNode.texture_normal = _icon_for(upgradeData)
		stripeNode.color = class_color_for(upgradeData)
		upgradeLevelNode.text = "%d/%d" % [level, upgradeData.maxLevel]
		costNode.text = "MAXED" if maxed else "$%d" % upgradeData.cost_at(level)
		costNode.add_theme_color_override("font_color", _price_color(locked, maxed))
	_update_track_tag(render_tier)

func _price_color(locked: bool, maxed: bool) -> Color:
	var color_name: StringName = &"price"
	if locked:
		color_name = &"price_locked"
	elif not can_afford and not maxed:
		color_name = &"price_poor"
	return costNode.get_theme_color(color_name, &"Garage")

static func track_level_for(data: UpgradeData) -> int:
	if data == null:
		return -1
	for effect in data.effects:
		if effect.attributeType != GameEnums.AttributeType.CAR_AMOUNT:
			continue
		if effect.targetClassId == &"" or TrackScript.KART_TRACK_CLASSES.has(effect.targetClassId):
			return TrackScript.KART_LEVEL
		if TrackScript.CLUB_TRACK_CLASSES.has(effect.targetClassId):
			return TrackScript.CLUB_LEVEL
		return TrackScript.GP_LEVEL
	return -1

func _update_track_tag(render_tier: int) -> void:
	var track_level: int = track_level_for(upgradeData)
	trackTagNode.visible = track_level >= 0 and render_tier != RevealTier.MARKED and render_tier != RevealTier.HIDDEN
	if trackTagNode.visible and trackTagNode.text.is_empty():
		trackTagNode.text = TRACK_SHORT_NAMES[track_level]

func set_track_use(used: int, limit: int) -> void:
	var short_name: String = TRACK_SHORT_NAMES[track_level_for(upgradeData)]
	trackTagNode.text = "%s FULL" % short_name if used >= limit else "%s %d/%d" % [short_name, used, limit]

func _apply_style() -> void:
	if cardNode == null or not is_node_ready():
		return
	var lifted: bool = is_selected or is_hovered
	var lift: float = cardNode.get_theme_constant(&"card_lift", &"Garage") if lifted else 0.0
	cardNode.position = _card_home - Vector2(0.0, lift)
	if _render_tier() == RevealTier.MARKED:
		backgroundNode.theme_type_variation = &"CardBlank"
	else:
		backgroundNode.theme_type_variation = &"CardLifted" if lifted else &"CardBack"
	borderNode.theme_type_variation = &"CardSelected" if lifted else &"CardBorder"

func pin_offset() -> Vector2:
	return _card_home + pinNode.position + pinNode.size * 0.5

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
	var steps: int = UpgradeTreeLayout._steps_away(upgrade, owned)
	if steps > 1 and not UpgradeTreeLayout.has_any_owned(owned):
		return RevealTier.HIDDEN
	return UpgradeTreeLayout.tier_for_steps(steps)

func _notification(notificationType):
	if notificationType == NOTIFICATION_TRANSFORM_CHANGED:
		DataChanged.emit()
