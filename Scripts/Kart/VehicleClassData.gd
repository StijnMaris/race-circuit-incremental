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
@export var body_radius: float = 8.0
@export var tint_color: Color = Color.WHITE
