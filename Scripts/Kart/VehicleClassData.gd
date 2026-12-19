class_name VehicleClassData
extends Resource

@export var class_id: StringName = &""
@export var display_name: String = ""
@export var top_speed: float = 220.0
@export var acceleration: float = 140.0
@export var braking: float = 220.0
# Controls both cornering speed multiplier and how fast 2D velocity aligns with heading.
@export var grip: float = 8.0
# Radians per second nose rotation cap.
@export var turn_rate: float = 6.5
# Old round body size. No longer used for collision or lane spacing
# (see body_length / body_width); kept for older code and saved data.
@export var body_radius: float = 8.0
# Collision box, in world px before the per-track car scale
# (RaceSimulator.kart_width_scale). body_length runs along the heading
# (nose to tail), body_width sideways. The same box is used for car-car
# bumps, lane spacing (width) and the F1 debug outline.
@export var body_length: float = 32.0
@export var body_width: float = 24.0
@export var tint_color: Color = Color.WHITE
# Racing line style for this class (RaceSimulator.cruise_line_v).
# line_commitment: how much of the track width the line uses, 0..1
# (1.0 = full outside-inside-outside, 0.5 = half way to the centre).
@export_range(0.0, 1.0) var line_commitment: float = 0.85
# line_apex_shift: px the line is shifted along the track. Positive =
# turns in and apexes earlier, negative = later.
@export var line_apex_shift: float = 0.0
# line_variation: how much drivers of this class differ from the base
# values above, 0..1 (0 = every driver drives the same line).
@export_range(0.0, 1.0) var line_variation: float = 0.5
