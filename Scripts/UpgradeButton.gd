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

const INK := Color(0.07, 0.07, 0.08)
const ASPHALT := Color(0.17, 0.18, 0.20)
const ASPHALT_RAISED := Color(0.24, 0.25, 0.28)
const ASPHALT_DEEP := Color(0.11, 0.115, 0.13)
const RACING_RED := Color(0.84, 0.16, 0.16)
const RED_SHADE := Color(0.58, 0.09, 0.10)
const LIVERY_WHITE := Color(0.95, 0.94, 0.90)
const MUTED_TEXT := Color(0.62, 0.64, 0.67)
const STRIPE_YELLOW := Color(0.95, 0.79, 0.30)
const AFFORD_GREEN := Color(0.40, 0.85, 0.45)
const SHADOW := Color(0, 0, 0, 0.5)

const TrackScript := preload("res://Scripts/Track.gd")
const TRACK_TAG_FONT: FontFile = preload("res://Resources/UI/fonts/Silkscreen-Bold.ttf")
const TRACK_NAMES: Array[String] = ["Kart Track", "Club Track", "GP Track"]
const TRACK_SHORT_NAMES: Array[String] = ["KART", "CLUB", "GP"]
const TRACK_COLORS: Array[Color] = [Color(0.95, 0.79, 0.30), Color(0.36, 0.70, 0.95), Color(0.95, 0.45, 0.40)]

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
var _track_tag: Label = null

@export var kartIcon: Texture2D

@export_group("internals")
@export var upgradeNameNode: Label
@export var upgradeLevelNode: Label
@export var textureButtonNode: TextureButton
@export var costNode: Label
@export var backgroundNode: Panel
@export var questionNode: Label
@export var iconPlateNode: Panel

func _ready() -> void:
	set_notify_transform(true)
	if textureButtonNode != null:
		textureButtonNode.mouse_entered.connect(_on_mouse_entered)
		textureButtonNode.mouse_exited.connect(_on_mouse_exited)
	_apply_icon_plate_style()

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
	var render_tier: int = tier
	if not cluster_owned and tier == RevealTier.VISIBLE_LOCKED:
		render_tier = RevealTier.MARKED
	visible = tier != RevealTier.HIDDEN
	modulate = Color.WHITE
	if upgradeData == null or textureButtonNode == null or upgradeNameNode == null or upgradeLevelNode == null or costNode == null:
		_previous_tier = tier
		_apply_style()
		return
	match render_tier:
		RevealTier.AVAILABLE:
			if questionNode != null:
				questionNode.visible = false
			textureButtonNode.visible = true
			textureButtonNode.texture_normal = _icon_for(upgradeData)
			upgradeNameNode.set_text(upgradeData.displayName)
			upgradeNameNode.add_theme_color_override("font_color", LIVERY_WHITE)
			if button_level >= upgradeData.maxLevel:
				upgradeLevelNode.set_text("%d/%d" % [button_level, upgradeData.maxLevel])
				costNode.set_text("MAX")
				costNode.add_theme_color_override("font_color", STRIPE_YELLOW)
				textureButtonNode.set_self_modulate(STRIPE_YELLOW)
			else:
				upgradeLevelNode.set_text("%d/%d" % [button_level, upgradeData.maxLevel])
				costNode.set_text("$%d" % upgradeData.baseCost)
				costNode.add_theme_color_override("font_color", AFFORD_GREEN if can_afford else RACING_RED)
				textureButtonNode.set_self_modulate(LIVERY_WHITE if can_afford else MUTED_TEXT)
			upgradeLevelNode.add_theme_color_override("font_color", LIVERY_WHITE)
		RevealTier.VISIBLE_LOCKED:
			if questionNode != null:
				questionNode.visible = false
			textureButtonNode.visible = true
			textureButtonNode.texture_normal = _icon_for(upgradeData)
			textureButtonNode.set_self_modulate(MUTED_TEXT)
			upgradeNameNode.set_text(upgradeData.displayName)
			upgradeNameNode.add_theme_color_override("font_color", MUTED_TEXT)
			upgradeLevelNode.set_text("%d/%d" % [button_level, upgradeData.maxLevel])
			upgradeLevelNode.add_theme_color_override("font_color", MUTED_TEXT)
			costNode.set_text("$%d" % upgradeData.baseCost)
			costNode.add_theme_color_override("font_color", MUTED_TEXT)
		RevealTier.MARKED:
			textureButtonNode.visible = false
			modulate = Color(0.7, 0.7, 0.7, 0.85)
			if questionNode != null:
				questionNode.visible = true
				questionNode.text = "?"
				questionNode.add_theme_color_override("font_color", MUTED_TEXT)
			upgradeNameNode.set_text("???")
			upgradeNameNode.add_theme_color_override("font_color", MUTED_TEXT)
			upgradeLevelNode.set_text("")
			costNode.set_text("")
		RevealTier.HIDDEN:
			pass
	_update_track_tag(render_tier)
	_apply_style()
	_previous_tier = tier
	if old_tier in [RevealTier.HIDDEN, RevealTier.MARKED] and tier not in [RevealTier.HIDDEN, RevealTier.MARKED]:
		TriggerRevealFlare()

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
	var shown: bool = track_level >= 0 and render_tier != RevealTier.MARKED and render_tier != RevealTier.HIDDEN
	if _track_tag == null:
		if not shown:
			return
		_track_tag = _make_track_tag(track_level)
		textureButtonNode.get_parent().add_child(_track_tag)
	_track_tag.visible = shown

func _make_track_tag(track_level: int) -> Label:
	var tag := Label.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.position = Vector2(10.0, 117.0)
	tag.size = Vector2(156.0, 24.0)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag.add_theme_font_override("font", TRACK_TAG_FONT)
	tag.add_theme_font_size_override("font_size", 16)
	tag.add_theme_color_override("font_color", INK)
	tag.add_theme_constant_override("outline_size", 0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = TRACK_COLORS[track_level]
	fill.set_corner_radius_all(4)
	tag.add_theme_stylebox_override("normal", fill)
	tag.text = TRACK_NAMES[track_level].to_upper()
	return tag

func set_track_use(used: int, limit: int) -> void:
	if _track_tag == null:
		return
	var short_name: String = TRACK_SHORT_NAMES[track_level_for(upgradeData)]
	_track_tag.text = "%s FULL" % short_name if used >= limit else "%s %d/%d" % [short_name, used, limit]

func _apply_style() -> void:
	if backgroundNode == null:
		return
	var maxed: bool = upgradeData != null and level >= upgradeData.maxLevel
	var render_tier: int = tier
	if not cluster_owned and tier == RevealTier.VISIBLE_LOCKED:
		render_tier = RevealTier.MARKED
	var bg: Color = ASPHALT
	match render_tier:
		RevealTier.AVAILABLE:
			bg = RACING_RED if maxed else ASPHALT
		RevealTier.VISIBLE_LOCKED, RevealTier.MARKED, RevealTier.HIDDEN:
			bg = ASPHALT_DEEP
	if is_hovered and not maxed:
		bg = ASPHALT_RAISED
	var border: Color = STRIPE_YELLOW if (is_selected or is_hovered) else INK
	backgroundNode.add_theme_stylebox_override("panel", _make_card_style(bg, border))

func _make_card_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(3)
	style.border_width_bottom = 6
	style.set_corner_radius_all(4)
	style.anti_aliasing = false
	style.shadow_color = SHADOW
	style.shadow_size = 1
	style.shadow_offset = Vector2(4, 4)
	return style

func _apply_icon_plate_style() -> void:
	if iconPlateNode == null:
		return
	var style := StyleBoxFlat.new()
	style.bg_color = ASPHALT_DEEP
	style.border_color = INK
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.anti_aliasing = false
	style.shadow_size = 0
	iconPlateNode.add_theme_stylebox_override("panel", style)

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

func _with_alpha(color: Color, alpha: float) -> Color:
	var result := color
	result.a = alpha
	return result

func _notification(notificationType):
	if notificationType == NOTIFICATION_TRANSFORM_CHANGED:
		DataChanged.emit()
