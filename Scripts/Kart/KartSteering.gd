class_name KartSteering
extends RefCounted

const MATERIAL_PATH: String = "res://Resources/Karts/Steering/%s.tres"
const MAX_ANGLE: float = deg_to_rad(22.0)
const EXAGGERATION: float = 2.0
const ART_WHEELBASE: float = 440.0
const SAMPLE_DISTANCE: float = 4.0
const TELEPORT_DISTANCE: float = 200.0
const RESPONSE_RATE: float = 10.0
const REDRAW_STEP: float = deg_to_rad(0.5)
const ROLL_PHASE_PER_ART_PIXEL: float = 0.002
const MAX_ROLL_STEP: float = 0.12

var angle: float = 0.0
var target_angle: float = 0.0
var roll_phase: float = 0.0

var _sprite: Sprite2D = null
var _shown_angle: float = 0.0
var _last_position: Vector2 = Vector2.ZERO
var _last_heading: float = 0.0
var _roll_position: Vector2 = Vector2.ZERO


func setup(sprite: Sprite2D, class_id: StringName) -> void:
	_sprite = sprite
	var path: String = MATERIAL_PATH % class_id
	_sprite.material = load(path) as ShaderMaterial if ResourceLoader.exists(path) else null
	_show_angle()


func update(position: Vector2, heading: float, is_spinning: bool, delta: float) -> void:
	if _sprite == null or _sprite.material == null:
		return
	_roll(position, heading)
	var distance: float = _last_position.distance_to(position)
	if distance >= SAMPLE_DISTANCE:
		if distance < TELEPORT_DISTANCE:
			var turn: float = wrapf(heading - _last_heading, -PI, PI)
			target_angle = _angle_for_curvature(turn / distance)
			if is_spinning:
				target_angle = -target_angle
		_last_position = position
		_last_heading = heading
	angle = lerpf(angle, target_angle, 1.0 - exp(-RESPONSE_RATE * delta))
	if absf(angle - _shown_angle) >= REDRAW_STEP:
		_show_angle()


func _roll(position: Vector2, heading: float) -> void:
	var movement: Vector2 = position - _roll_position
	_roll_position = position
	if movement.is_zero_approx() or movement.length() >= TELEPORT_DISTANCE:
		return
	var travelled: float = movement.dot(Vector2.from_angle(heading)) / _sprite.scale.y
	var step: float = clampf(travelled * ROLL_PHASE_PER_ART_PIXEL, -MAX_ROLL_STEP, MAX_ROLL_STEP)
	roll_phase = fposmod(roll_phase + step, 1.0)
	_sprite.set_instance_shader_parameter(&"roll_phase", roll_phase)


func _angle_for_curvature(curvature: float) -> float:
	var wheelbase: float = ART_WHEELBASE * _sprite.scale.y
	return clampf(atan(wheelbase * curvature) * EXAGGERATION, -MAX_ANGLE, MAX_ANGLE)


func _show_angle() -> void:
	_shown_angle = angle
	_sprite.set_instance_shader_parameter(&"steer", -angle if _sprite.flip_h else angle)
