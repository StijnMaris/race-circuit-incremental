class_name PitBoxMarkers
extends Node2D

const HALF_LENGTH: float = 24.0
const HALF_DEPTH: float = 12.0
const LINE_WIDTH: float = 2.0
const FUEL_COLOUR: Color = Color(0.93, 0.55, 0.13)
const TYRE_COLOUR: Color = Color(0.2, 0.55, 0.92)
const LOCKED_COLOUR: Color = Color(0.13, 0.14, 0.16)
const LOCKED_LINE_COLOUR: Color = Color(0.42, 0.44, 0.46)
const TEXT_COLOUR: Color = Color.WHITE

var simulator: RaceSimulator
var is_shown: Callable
var _drawn_key: Array = []


func setup(new_simulator: RaceSimulator, new_is_shown: Callable = Callable()) -> void:
	simulator = new_simulator
	is_shown = new_is_shown


func _process(_delta: float) -> void:
	if is_shown.is_valid():
		visible = is_shown.call()
	var key: Array = [simulator.lap_length, simulator.pit_box_distance, simulator.pit_box_offset]
	for slot in range(simulator._pit.boxes_per_service() * 2):
		key.append(simulator._pit.box_services(slot))
	if key != _drawn_key:
		_drawn_key = key
		queue_redraw()


func _draw() -> void:
	if simulator == null or simulator.lap_length <= 0.0:
		return
	var per_service: int = simulator._pit.boxes_per_service()
	for slot in range(per_service * 2):
		_draw_box(slot, slot < per_service, simulator._pit.box_services(slot))


func _draw_box(slot: int, tyre_side: bool, services: int) -> void:
	var distance: float = simulator.pit_lane_start() + simulator.pit_box_distance - float(slot) * RaceSimulator.PIT_QUEUE_SPACING
	var lateral: float = simulator.pit_box_offset
	var from: float = distance - HALF_LENGTH
	var to: float = distance + HALF_LENGTH
	var near: float = lateral - HALF_DEPTH
	var far: float = lateral + HALF_DEPTH
	var colour: Color = TYRE_COLOUR if tyre_side else FUEL_COLOUR
	var label: String = "T" if tyre_side else "F"
	if services == 0:
		_draw_quad(from, to, near, far, LOCKED_COLOUR)
		_draw_outline(from, to, near, far, LOCKED_LINE_COLOUR)
		draw_line(_at(from, near), _at(to, far), LOCKED_LINE_COLOUR, LINE_WIDTH)
		draw_line(_at(from, far), _at(to, near), LOCKED_LINE_COLOUR, LINE_WIDTH)
		return
	_draw_quad(from, to, near, far, colour.darkened(0.45))
	if services == (RaceSimulator.PIT_SERVICE_FUEL | RaceSimulator.PIT_SERVICE_TYRES):
		_draw_quad(from, distance, near, far, FUEL_COLOUR.darkened(0.45))
		label = "F+T"
		colour = TEXT_COLOUR
	_draw_outline(from, to, near, far, colour)
	draw_string(ThemeDB.fallback_font, _at(distance, lateral) + Vector2(-16.0, 6.0), label, HORIZONTAL_ALIGNMENT_CENTER, 32.0, 16, TEXT_COLOUR)


func _at(distance: float, lateral: float) -> Vector2:
	return simulator._world_pos_at(distance, lateral)


func _draw_quad(from: float, to: float, near: float, far: float, colour: Color) -> void:
	draw_primitive(PackedVector2Array([_at(from, near), _at(to, near), _at(to, far)]), PackedColorArray([colour]), PackedVector2Array())
	draw_primitive(PackedVector2Array([_at(from, near), _at(to, far), _at(from, far)]), PackedColorArray([colour]), PackedVector2Array())


func _draw_outline(from: float, to: float, near: float, far: float, colour: Color) -> void:
	draw_polyline(PackedVector2Array([_at(from, near), _at(to, near), _at(to, far), _at(from, far), _at(from, near)]), colour, LINE_WIDTH)
