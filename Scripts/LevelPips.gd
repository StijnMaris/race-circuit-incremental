class_name LevelPips extends Control

const GAP: float = 6.0
const MAX_PIP_WIDTH: float = 44.0

var _level: int = 0
var _max_level: int = 0

func set_level(level: int, max_level: int) -> void:
	_level = level
	_max_level = max_level
	queue_redraw()

func _draw() -> void:
	if _max_level <= 0:
		return
	var gap: float = minf(GAP, size.x / (_max_level * 3.0))
	var width: float = minf(MAX_PIP_WIDTH, (size.x - gap * (_max_level - 1)) / _max_level)
	var left: float = (size.x - width * _max_level - gap * (_max_level - 1)) * 0.5
	for i in _max_level:
		var color: Color = get_theme_color("pip_on" if i < _level else "pip_off", &"Garage")
		draw_rect(Rect2(left + i * (width + gap), 0.0, width, size.y), color)
