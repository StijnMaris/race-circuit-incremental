class_name VehicleClassData
extends Resource

@export var class_id: StringName = &""
@export var display_name: String = ""
@export var paid_px_per_sec: float = 0.0
@export var pay_multiplier: float = 1.0
@export var parts_pace_share: float = 0.0
@export var top_speed: float = 220.0
@export var acceleration: float = 140.0
@export var braking: float = 220.0
@export var grip: float = 8.0
@export var turn_rate: float = 6.5
@export var vehicle_weight: float = 1000.0
@export_range(0.3, 2.0) var corner_speed_factor: float = 1.0
@export var body_radius: float = 8.0
@export var body_length: float = 32.0
@export var body_width: float = 24.0
@export var tint_color: Color = Color.WHITE
@export_range(0.0, 1.0) var line_commitment: float = 0.85
@export var line_apex_shift: float = 0.0
@export_range(0.0, 1.0) var line_variation: float = 0.5
@export_range(0.5, 3.0) var visual_scale: float = 1.0


func earning(stat_bonus: float = 0.0) -> float:
	return paid_px_per_sec * (1.0 + parts_pace_share * stat_bonus) * pay_multiplier
