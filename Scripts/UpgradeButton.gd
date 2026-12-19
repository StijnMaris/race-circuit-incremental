class_name UpgradeNode extends Node2D

signal DataChanged
signal NodeHovered(node)
signal NodePressed(node)

# Reveal tiers, driven by distance from the buyable frontier (see UpgradesMenu):
# AVAILABLE        prerequisites owned, can be bought (or is maxed out)
# VISIBLE_LOCKED   shown in full, but its prerequisite is not bought yet
# MARKED           only a "?" placeholder - name, icon and cost stay hidden
# HIDDEN           not drawn at all
enum RevealTier {
	AVAILABLE,
	VISIBLE_LOCKED,
	MARKED,
	HIDDEN
}

# "Kart livery" palette from the UI style spec (chunky bodywork, INK outlines,
# hard shadow). The card chrome below uses these. The PALETTE_* block that
# follows is still read by UpgradesMenu.gd / MenuArt.gd, so it stays until
# those are moved over.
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

# Shared garage palette - the single source for the upgrade tree's colours.
# Values mirror Resources/UI/RaceTheme.tres (graphite surface, off-white text,
# marshal yellow, rental amber, sport teal); UpgradesMenu.gd reads these too
# instead of keeping a second palette.
const PALETTE_BG := Color(0.101960786, 0.11372549, 0.13333334, 1.0) # #1a1d22
const PALETTE_SURFACE := Color(0.13725491, 0.14901961, 0.1764706, 1.0) # #23262d
const PALETTE_TEXT := Color(0.9098039, 0.9019608, 0.8745098, 1.0) # #e8e6df
const PALETTE_TEXT_DIM := Color(0.6039216, 0.627451, 0.65882355, 1.0) # #9aa0a8
const PALETTE_AMBER := Color(0.8784314, 0.6392157, 0.23529412, 1.0) # #e0a33c
const PALETTE_TEAL := Color(0.23529412, 0.78431374, 0.7529412, 1.0) # #3cc8c0
const PALETTE_YELLOW := Color(0.9490196, 0.7882353, 0.29803923, 1.0) # #f2c94c
const PALETTE_RED := Color(0.8784314, 0.3137255, 0.3137255, 1.0) # #e05050

var upgradeData: UpgradeData
var tier: int = RevealTier.HIDDEN
var level: int = 0
var can_afford: bool = false
var is_hovered: bool = false
var is_selected: bool = false

# Whether this node's group (cluster) has at least one owned node. When false,
# locked nodes in the group render as a silhouette (MARKED) instead of the
# full VISIBLE_LOCKED preview. Set by the menu via SetClusterOwned().
var cluster_owned: bool = false

# Tracks the previous tier so the refresh path can fire a reveal flare on a
# hidden/marked -> visible transition.
var _previous_tier: int = RevealTier.HIDDEN
var _flare_tween: Tween = null

# Kart sprite shown instead of the SVG part icon on kart purchases
# (CAR_AMOUNT upgrades). Assigned by UpgradesMenu when the tile is spawned;
# stays null when the local sprite file is missing, keeping the SVG icon.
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
	# Only the available tier can be bought. Other tiers just select the node;
	# the detail panel explains what has to be bought first.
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
	# In an unowned cluster, locked nodes render as a silhouette (MARKED)
	# instead of the full VISIBLE_LOCKED preview. The stored tier keeps the
	# menu's value so the menu can still reason about lock state.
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
			# Silhouette: desaturated, "?" affordance, tier colour muted.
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
	_apply_style()
	_previous_tier = tier
	# Reveal flare when a node transitions from hidden/marked to visible.
	if old_tier in [RevealTier.HIDDEN, RevealTier.MARKED] and tier not in [RevealTier.HIDDEN, RevealTier.MARKED]:
		TriggerRevealFlare()

func _apply_style() -> void:
	if backgroundNode == null:
		return
	var maxed: bool = upgradeData != null and level >= upgradeData.maxLevel
	# Effective tier for styling: unowned clusters downgrade locked nodes to
	# the muted silhouette (MARKED) look.
	var render_tier: int = tier
	if not cluster_owned and tier == RevealTier.VISIBLE_LOCKED:
		render_tier = RevealTier.MARKED
	# Bodywork mapping: buyable cards are asphalt panels, locked/unknown cards
	# are recessed (deep asphalt), maxed cards wear the red livery plate.
	var bg: Color = ASPHALT
	match render_tier:
		RevealTier.AVAILABLE:
			bg = RACING_RED if maxed else ASPHALT
		RevealTier.VISIBLE_LOCKED, RevealTier.MARKED, RevealTier.HIDDEN:
			bg = ASPHALT_DEEP
	if is_hovered and not maxed:
		bg = ASPHALT_RAISED
	# Selected / hovered cards swap the INK outline for the yellow stripe so the
	# focused card reads without moving any pixels.
	var border: Color = STRIPE_YELLOW if (is_selected or is_hovered) else INK
	backgroundNode.add_theme_stylebox_override("panel", _make_card_style(bg, border))

# Card chrome from the style spec: INK outline 3 (6 on the base), 4px stepped
# corners, crisp edges and a hard 4x4 offset shadow. Children are absolutely
# positioned in the scene, so the thicker base border does not move them.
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

# Dark inset plate behind the icon: deep asphalt recess with a thin INK
# outline, stepped corners and no shadow.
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

# Kart purchases (a CAR_AMOUNT effect adds a kart to the field) show the kart
# sprite when it is available; every other upgrade keeps its SVG part icon.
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

# Sets whether this node's cluster has at least one owned node, and re-renders.
# The menu (Session 2.1/2.4) is expected to call this with the cluster's
# ownership state before/while refreshing tiles.
func SetClusterOwned(value: bool) -> void:
	if cluster_owned == value:
		return
	cluster_owned = value
	if is_node_ready():
		UpdateVisuals(tier, level, can_afford)

# Small reveal flare (scale pulse) used when a node transitions from
# hidden/marked to visible. Triggered from the refresh path (UpdateVisuals);
# the menu may also call it directly.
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

# Helper for callers (e.g. the menu) that want to derive a tier from an
# explicit owned set using UpgradeTreeLayout instead of the menu's implicit
# _steps_away(upgradeData, {}).
static func TierForOwnedSet(upgrade: UpgradeData, owned: Dictionary) -> int:
	if upgrade == null:
		return RevealTier.HIDDEN
	var steps: int = UpgradeTreeLayout._steps_away(upgrade, owned)
	return UpgradeTreeLayout.tier_for_steps(steps)

func _with_alpha(color: Color, alpha: float) -> Color:
	var result := color
	result.a = alpha
	return result

func _notification(notificationType):
	if notificationType == NOTIFICATION_TRANSFORM_CHANGED:
		DataChanged.emit()
