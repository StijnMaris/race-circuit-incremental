class_name PassPayPopup
extends Label

const POPUP_FONT: FontFile = preload("res://Resources/UI/fonts/Silkscreen-Bold.ttf")
const FONT_SIZE: int = 24
const OUTLINE_SIZE: int = 8
const TEXT_COLOR: Color = Color(0.45, 1.0, 0.4)
const OUTLINE_COLOR: Color = Color(0.07, 0.07, 0.08)
const DURATION: float = 1.2
const FADE_DURATION: float = 0.4
const START_OFFSET_Y: float = -22.0
const RISE_DISTANCE: float = 36.0

var _vehicle: Node2D
var _anchor: Vector2 = Vector2.ZERO
var _rise: float = 0.0


func setup(vehicle: Node2D, amount: int) -> void:
	_vehicle = vehicle
	text = "+$%d" % amount


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_override("font", POPUP_FONT)
	add_theme_font_size_override("font_size", FONT_SIZE)
	add_theme_color_override("font_color", TEXT_COLOR)
	add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	add_theme_constant_override("outline_size", OUTLINE_SIZE)
	reset_size()
	_update_position()
	var tween: Tween = create_tween()
	tween.tween_property(self, "_rise", RISE_DISTANCE, DURATION).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(self, "modulate:a", 0.0, FADE_DURATION).set_delay(DURATION - FADE_DURATION)
	tween.tween_callback(queue_free)


func _process(_delta: float) -> void:
	_update_position()


func _update_position() -> void:
	if is_instance_valid(_vehicle) and _vehicle.is_inside_tree():
		var parent_item := get_parent() as CanvasItem
		_anchor = parent_item.get_global_transform_with_canvas().affine_inverse() * _vehicle.get_global_transform_with_canvas().origin
	position = _anchor + Vector2(-size.x * 0.5, START_OFFSET_Y - size.y - _rise)
