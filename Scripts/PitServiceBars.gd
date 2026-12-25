class_name PitServiceBars
extends Node2D

const BAR_WIDTH: float = 34.0
const BAR_HEIGHT: float = 5.0
const BAR_GAP: float = 3.0
const BAR_OFFSET_Y: float = -28.0
const BAR_BACKGROUND: Color = Color(0.0, 0.0, 0.0, 0.75)
const FUEL_COLOR: Color = Color(1.0, 0.65, 0.15, 1.0)
const TYRE_COLOR: Color = Color(0.35, 0.85, 1.0, 1.0)

var _simulator: RaceSimulator


func setup(simulator: RaceSimulator) -> void:
	_simulator = simulator


func _ready() -> void:
	z_index = 95
	z_as_relative = false


func _process(_delta: float) -> void:
	if _simulator != null:
		queue_redraw()


func _draw() -> void:
	if _simulator == null:
		return
	for kart in _simulator.karts:
		if kart == null or not is_instance_valid(kart):
			continue
		var fuel_active: bool = _simulator.is_pit_service_active(kart, RaceSimulator.PIT_SERVICE_FUEL)
		var tyre_active: bool = _simulator.is_pit_service_active(kart, RaceSimulator.PIT_SERVICE_TYRES)
		if not fuel_active and not tyre_active:
			continue
		var bar_index: int = 0
		if fuel_active:
			_draw_service_bar(kart, RaceSimulator.PIT_SERVICE_FUEL, FUEL_COLOR, bar_index)
			bar_index += 1
		if tyre_active:
			_draw_service_bar(kart, RaceSimulator.PIT_SERVICE_TYRES, TYRE_COLOR, bar_index)


func _draw_service_bar(kart: Kart, service_bit: int, color: Color, bar_index: int) -> void:
	var progress: float = clampf(_simulator.get_pit_service_progress(kart, service_bit), 0.0, 1.0)
	var offset: Vector2 = Vector2(-BAR_WIDTH * 0.5, BAR_OFFSET_Y - float(bar_index) * (BAR_HEIGHT + BAR_GAP))
	draw_set_transform(kart.position, -global_rotation)
	var background_rect := Rect2(offset, Vector2(BAR_WIDTH, BAR_HEIGHT))
	draw_rect(background_rect, BAR_BACKGROUND, true)
	var fill_width: float = maxf(0.0, (BAR_WIDTH - 2.0) * progress)
	if fill_width > 0.0:
		var fill_rect := Rect2(background_rect.position + Vector2(1.0, 1.0), Vector2(fill_width, BAR_HEIGHT - 2.0))
		draw_rect(fill_rect, color, true)
