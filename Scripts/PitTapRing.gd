class_name PitTapRing
extends Control

const FIXED_RING_RADIUS: float = 14.0
const CLOSING_RING_START_RADIUS: float = 44.0
const HIT_RADIUS: float = 32.0
const LINE_WIDTH: float = 2.0
const RING_POINTS: int = 48
const PERFECT_FLASH_TIME: float = 0.3
const MISS_FLASH_TIME: float = 0.2

var _simulator: RaceSimulator
var _is_blocked: Callable
var _center: Vector2 = Vector2.ZERO
var _was_open: bool = false
var _stop_kart: Kart
var _flash_kart: Node2D
var _flash_perfect: bool = false
var _flash_time: float = 0.0
var _flash_active: bool = false
var _flash_center: Vector2 = Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func setup(simulator: RaceSimulator, is_blocked: Callable) -> void:
	_simulator = simulator
	_is_blocked = is_blocked


func _ready() -> void:
	GameEvents.PitTapResolved.connect(_on_pit_tap_resolved)


func _on_pit_tap_resolved(vehicle: Node2D, perfect: bool) -> void:
	_flash_kart = vehicle
	_flash_perfect = perfect
	_flash_time = 0.0
	_flash_active = true
	_flash_center = _center
	if is_instance_valid(vehicle):
		_flash_center = make_canvas_position_local(vehicle.get_global_transform_with_canvas().origin)
	queue_redraw()


func _process(delta: float) -> void:
	if _flash_active:
		_flash_time += delta
		var duration: float = PERFECT_FLASH_TIME if _flash_perfect else MISS_FLASH_TIME
		if _flash_time >= duration or not is_instance_valid(_flash_kart):
			_flash_active = false
			_flash_kart = null
		else:
			_flash_center = make_canvas_position_local(_flash_kart.get_global_transform_with_canvas().origin)
		queue_redraw()
	if _simulator == null:
		return
	var kart: Kart = _simulator.get_pit_tap_kart()
	if kart == null:
		if _was_open:
			_was_open = false
			queue_redraw()
		return
	_was_open = true
	_stop_kart = kart
	_center = make_canvas_position_local(kart.get_global_transform_with_canvas().origin)
	queue_redraw()


func _draw_flash() -> void:
	if not _flash_active:
		return
	if _flash_perfect:
		var t: float = clampf(_flash_time / PERFECT_FLASH_TIME, 0.0, 1.0)
		var radius: float = lerpf(FIXED_RING_RADIUS, FIXED_RING_RADIUS * 2.0, t)
		draw_arc(_flash_center, radius, 0.0, TAU, RING_POINTS, Color(0.3, 1.0, 0.3, 1.0 - t), LINE_WIDTH, true)
	else:
		var t: float = clampf(_flash_time / MISS_FLASH_TIME, 0.0, 1.0)
		draw_arc(_flash_center, FIXED_RING_RADIUS, 0.0, TAU, RING_POINTS, Color(0.6, 0.6, 0.6, 1.0 - t), LINE_WIDTH, true)


func _draw() -> void:
	_draw_flash()
	if _simulator == null or _simulator.get_pit_tap_kart() == null:
		return
	var progress: float = clampf(_simulator.get_pit_tap_progress(), 0.0, 1.0)
	var in_window: bool = progress >= 1.0 - _simulator.get_pit_tap_window_fraction()
	var fixed_color: Color = Color(0.3, 1.0, 0.3) if in_window else Color.WHITE
	var closing_radius: float = lerpf(CLOSING_RING_START_RADIUS, FIXED_RING_RADIUS, progress)
	draw_arc(_center, FIXED_RING_RADIUS, 0.0, TAU, RING_POINTS, fixed_color, LINE_WIDTH, true)
	draw_arc(_center, closing_radius, 0.0, TAU, RING_POINTS, Color.WHITE, LINE_WIDTH, true)


func _input(event: InputEvent) -> void:
	if _simulator == null:
		return
	var button := event as InputEventMouseButton
	if button == null or button.button_index != MOUSE_BUTTON_LEFT or not button.pressed:
		return
	if _is_blocked.is_valid() and _is_blocked.call():
		return
	var ring_kart: Kart = _simulator.get_pit_tap_kart()
	var box_kart: Kart = ring_kart if ring_kart != null else _stop_kart
	if box_kart == null or not is_instance_valid(box_kart) or box_kart.state != GameEnums.GuideState.PIT_STOP:
		return
	var center: Vector2 = make_canvas_position_local(box_kart.get_global_transform_with_canvas().origin)
	var local_click := make_input_local(button) as InputEventMouseButton
	if local_click.position.distance_to(center) > HIT_RADIUS:
		return
	if ring_kart != null:
		_simulator.try_pit_tap()
	get_viewport().set_input_as_handled()
