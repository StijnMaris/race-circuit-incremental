class_name TempPitLane
extends Node2D

const SAMPLE_DISTANCE: float = 8.0
const LANE_WIDTH: float = 26.0
const LINE_WIDTH: float = 2.0
const APRON_END_MARGIN: float = 30.0
const APRON_DEPTH: float = 18.0
const ASPHALT_COLOUR: Color = Color(0.235, 0.255, 0.27)
const LINE_COLOUR: Color = Color(0.78, 0.8, 0.8)

var simulator: RaceSimulator
var is_shown: Callable
var _drawn_key: Array = []


func setup(new_simulator: RaceSimulator, new_is_shown: Callable) -> void:
	simulator = new_simulator
	is_shown = new_is_shown


func _process(_delta: float) -> void:
	visible = is_shown.call()
	var key: Array = [simulator.lap_length, simulator.pit_entry_distance, simulator.pit_merge_distance, simulator.pit_lane_offset, simulator.pit_box_distance, simulator.pit_box_offset, simulator.pit_exit_ramp_length, simulator._pit.pit_capacity()]
	if key != _drawn_key:
		_drawn_key = key
		queue_redraw()


func _draw() -> void:
	if simulator == null or simulator.lap_length <= 0.0:
		return
	_draw_lane()
	_draw_apron()


func _draw_lane() -> void:
	var offset: float = simulator.pit_lane_offset
	var lane_length: float = simulator.pit_lane_length()
	var entry_ramp: float = -simulator.pit_lane_start() + simulator.pit_entry_ramp_start(absf(offset))
	entry_ramp = fposmod(-entry_ramp, simulator.lap_length)
	var exit_ramp: float = simulator.pit_exit_ramp_length if simulator.pit_exit_ramp_length > 0.0 else entry_ramp
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var lane: float = -entry_ramp
	while lane <= lane_length:
		var ramp: float = clampf(minf((lane + entry_ramp) / maxf(entry_ramp, 1.0), (lane_length - lane) / maxf(exit_ramp, 1.0)), 0.0, 1.0)
		var distance: float = simulator.pit_lane_start() + lane
		outer.append(simulator._world_pos_at(distance, offset * ramp + LANE_WIDTH * 0.5))
		inner.append(simulator._world_pos_at(distance, offset * ramp - LANE_WIDTH * 0.5))
		lane += SAMPLE_DISTANCE
	_draw_road(outer, inner)


func _draw_apron() -> void:
	var last_slot: int = maxi(simulator._pit.pit_capacity() - 1, 0)
	var from: float = simulator.pit_box_distance - float(last_slot) * RaceSimulator.PIT_QUEUE_SPACING - APRON_END_MARGIN
	var to: float = simulator.pit_box_distance + APRON_END_MARGIN
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var lane: float = from
	while lane <= to:
		var distance: float = simulator.pit_lane_start() + lane
		outer.append(simulator._world_pos_at(distance, simulator.pit_box_offset + APRON_DEPTH))
		inner.append(simulator._world_pos_at(distance, simulator.pit_lane_offset + LANE_WIDTH * 0.25))
		lane += SAMPLE_DISTANCE
	_draw_road(outer, inner)


func _draw_road(outer: PackedVector2Array, inner: PackedVector2Array) -> void:
	for index in range(outer.size() - 1):
		draw_primitive(PackedVector2Array([outer[index], outer[index + 1], inner[index + 1]]), PackedColorArray([ASPHALT_COLOUR]), PackedVector2Array())
		draw_primitive(PackedVector2Array([outer[index], inner[index + 1], inner[index]]), PackedColorArray([ASPHALT_COLOUR]), PackedVector2Array())
	if outer.size() > 1:
		draw_polyline(outer, LINE_COLOUR, LINE_WIDTH)
		draw_polyline(inner, LINE_COLOUR, LINE_WIDTH)
