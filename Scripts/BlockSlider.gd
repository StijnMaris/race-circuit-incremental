class_name BlockSlider
extends HSlider

const BLOCK_COUNT: int = 10
const BLOCK_GAP: float = 5.0
const FILLED_COLOR: Color = Color("#e8244c")
const EMPTY_COLOR: Color = Color("#2a303a")


func _ready() -> void:
	for style_name: String in ["slider", "grabber_area", "grabber_area_highlight"]:
		add_theme_stylebox_override(style_name, StyleBoxEmpty.new())
	var no_grabber := PlaceholderTexture2D.new()
	no_grabber.size = Vector2.ZERO
	for icon_name: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		add_theme_icon_override(icon_name, no_grabber)
	value_changed.connect(func(_value: float) -> void: queue_redraw())


func _draw() -> void:
	var block_width: float = (size.x - BLOCK_GAP * (BLOCK_COUNT - 1)) / BLOCK_COUNT
	var filled: int = roundi(ratio * BLOCK_COUNT)
	for index in BLOCK_COUNT:
		var block := Rect2(index * (block_width + BLOCK_GAP), 0.0, block_width, size.y)
		draw_rect(block, FILLED_COLOR if index < filled else EMPTY_COLOR)
