class_name CornerBrackets extends Control

const LENGTH: float = 36.0
const THICKNESS: float = 6.0
const FRAME_WIDTH: float = 20.0
const FRAME_GROW: float = 3.0
const COLOR := Color(0.302, 0.953, 1.0)

var framed: bool = false:
	set(value):
		if framed == value:
			return
		framed = value
		queue_redraw()


func _draw() -> void:
	if framed:
		draw_rect(Rect2(Vector2.ZERO, size).grow(FRAME_GROW), COLOR, false, FRAME_WIDTH)
		return
	for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
		_draw_arm(corner, Vector2(LENGTH, THICKNESS))
		_draw_arm(corner, Vector2(THICKNESS, LENGTH))


func _draw_arm(corner: Vector2, arm: Vector2) -> void:
	draw_rect(Rect2(corner * (size - arm), arm), COLOR)
