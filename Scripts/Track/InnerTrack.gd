class_name InnerTrack
extends Node2D

const SLICE_SPACING: float = 10.0
const ROAD_WIDTH: float = 22.0
const REFERENCE_CAR_SCALE: float = 0.05
const PIT_LANE_SAMPLE_DISTANCE: float = 8.0
const PIT_LANE_WIDTH: float = 26.0
const PIT_LINE_WIDTH: float = 2.0
const PIT_BOX_HALF_LENGTH: float = 24.0
const PIT_BOX_DEPTH: float = 12.0
const PIT_ASPHALT_COLOUR: Color = Color(0.235, 0.255, 0.27)
const PIT_LINE_COLOUR: Color = Color(0.78, 0.8, 0.8)

@export var car_scale: float = 0.0328
@export var painted_half_width: float = 34.0
@export var lap_pay_multiplier: float = 1.0
@export var pit_entry_distance: float = 209.0
@export var pit_exit_distance: float = 160.0
@export var pit_lane_offset: float = 63.0
@export var pit_box_distance: float = 250.0
@export var pit_box_offset: float = 82.0
@export var pit_entry_ramp_length: float = 100.0
@export var pit_exit_ramp_length: float = 110.0

@onready var pit_lane: Node2D = $PitLane
@onready var track_image: Sprite2D = $TrackImage
@onready var track_path: Path2D = $TrackPath

var simulator: RaceSimulator
var debug_drawer: TrackDebugDrawer


func setup(config_data: ConfigData, training: DriverTraining, widest_body: float) -> void:
	var width_scale: float = car_scale / REFERENCE_CAR_SCALE
	simulator = RaceSimulator.new()
	add_child(simulator)
	simulator.config_data = config_data
	simulator.training = training
	simulator.lap_pay_multiplier = lap_pay_multiplier
	simulator.kart_width_scale = width_scale
	simulator.set_circuit(_build_circuit(widest_body * 0.5 * width_scale))

	var pit_service_bars := PitServiceBars.new()
	add_child(pit_service_bars)
	pit_service_bars.setup(simulator)

	debug_drawer = TrackDebugDrawer.new()
	debug_drawer.set_simulator(simulator)
	debug_drawer.visual_half_width = painted_half_width
	debug_drawer.visible = false
	add_child(debug_drawer)

	pit_lane.draw.connect(_draw_pit_lane)
	pit_lane.queue_redraw()


func view_rect() -> Rect2:
	var line: PackedVector2Array = transform * (track_path.transform * track_path.curve.get_baked_points())
	var area := Rect2(line[0], Vector2.ZERO)
	for point in line:
		area = area.expand(point)
	return area.grow(painted_half_width * 1.8 * scale.x)


func _build_circuit(car_half_width: float) -> Dictionary:
	var half_width: float = ROAD_WIDTH * track_path.scale.x
	var circuit: Dictionary = CircuitBuilder.build_from_curve(track_path.curve, SLICE_SPACING, half_width, half_width, track_path.transform, false, true, painted_half_width, painted_half_width, car_half_width)
	circuit["pit_entry_distance"] = pit_entry_distance
	circuit["pit_merge_distance"] = pit_exit_distance
	circuit["pit_lane_offset"] = pit_lane_offset
	circuit["pit_box_distance"] = pit_box_distance
	circuit["pit_box_offset"] = pit_box_offset
	circuit["pit_entry_ramp_length"] = pit_entry_ramp_length
	circuit["pit_exit_ramp_length"] = pit_exit_ramp_length
	return circuit


func _pit_edge(side: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var lane_length: float = simulator.pit_lane_length()
	var lane: float = -pit_entry_ramp_length
	while lane <= lane_length:
		var ramp: float = clampf(minf((lane + pit_entry_ramp_length) / pit_entry_ramp_length, (lane_length - lane) / pit_exit_ramp_length), 0.0, 1.0)
		points.append(simulator._world_pos_at(simulator.pit_lane_start() + lane, pit_lane_offset * ramp + side * PIT_LANE_WIDTH * 0.5))
		lane += PIT_LANE_SAMPLE_DISTANCE
	return points


func _draw_pit_lane() -> void:
	var outer: PackedVector2Array = _pit_edge(1.0)
	var inner: PackedVector2Array = _pit_edge(-1.0)
	for index in range(outer.size() - 1):
		pit_lane.draw_colored_polygon(PackedVector2Array([outer[index], outer[index + 1], inner[index + 1], inner[index]]), PIT_ASPHALT_COLOUR)
	pit_lane.draw_polyline(outer, PIT_LINE_COLOUR, PIT_LINE_WIDTH)
	pit_lane.draw_polyline(inner, PIT_LINE_COLOUR, PIT_LINE_WIDTH)

	var box: float = simulator.pit_box_distance_along_track()
	var near_side: float = pit_lane_offset + PIT_LANE_WIDTH * 0.25
	var far_side: float = pit_box_offset + PIT_BOX_DEPTH
	var corners := PackedVector2Array([
		simulator._world_pos_at(box - PIT_BOX_HALF_LENGTH, near_side),
		simulator._world_pos_at(box - PIT_BOX_HALF_LENGTH, far_side),
		simulator._world_pos_at(box + PIT_BOX_HALF_LENGTH, far_side),
		simulator._world_pos_at(box + PIT_BOX_HALF_LENGTH, near_side),
	])
	pit_lane.draw_colored_polygon(corners, PIT_ASPHALT_COLOUR)
	pit_lane.draw_polyline(corners, PIT_LINE_COLOUR, PIT_LINE_WIDTH)
