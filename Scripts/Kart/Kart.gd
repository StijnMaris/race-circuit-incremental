class_name Kart
extends Node2D

const KART_ACCENT_INDEX: Dictionary = {
	&"JunkKart": 0,
	&"RentalKart": 0,
	&"SportKart": 1,
	&"SuperKart": 1,
	&"MX5": 1,
	&"S2000": 1,
	&"GT4": 2,
	&"GT3": 2,
	&"Formula4": 3,
	&"Formula2": 3,
	&"MP4_4": 3,
	&"Formula1": 3,
	&"LMP2": 2,
	&"Hypercar": 3,
}

const SLIPSTREAM_LINE_MIN: float = 0.15
const SLIPSTREAM_LINE_START: float = 11.0
const SLIPSTREAM_LINE_LENGTH: float = 16.0
const SLIPSTREAM_LINE_SPACING: float = 4.0
const SLIPSTREAM_LINE_COLOUR := Color(0.9, 0.95, 1.0, 0.45)
const SMOKE_SLIP_THRESHOLD_DEG: float = 18.0
const SMOKE_EMIT_INTERVAL: float = 0.25
const SMOKE_LIFETIME: float = 0.65
const SMOKE_REAR_OFFSET: float = 10.0
const SMOKE_VELOCITY_MIN: float = 4.0
const SMOKE_VELOCITY_MAX: float = 14.0
const SMOKE_COLOUR := Color(0.85, 0.85, 0.85, 0.25)
const DIRT_EMIT_INTERVAL: float = 0.20
const DIRT_LIFETIME: float = 0.55
const DIRT_REAR_OFFSET: float = 10.0
const DIRT_VELOCITY_MIN: float = 6.0
const DIRT_VELOCITY_MAX: float = 20.0
const DIRT_COLOUR := Color(0.55, 0.42, 0.26, 0.5)
const SPIN_RING_COUNT: int = 6
const SPIN_RING_RADIUS: float = 11.0
const SPIN_RING_SPEED: float = 34.0
const SPIN_RING_LIFETIME: float = 0.45
const SPIN_RING_COLOUR := Color(0.78, 0.72, 0.58, 0.5)
const SPIN_BADGE_OFFSET := Vector2(0.0, -18.0)
const WEAR_EMIT_INTERVAL: float = 0.40
const WEAR_REAR_OFFSET: float = 6.0
const WEAR_COLOUR := Color(0.62, 0.58, 0.50, 0.35)
const MIN_SKID_SEGMENT_LENGTH: float = 4.0
const MAX_SKID_SEGMENT_LENGTH: float = 120.0
const MAX_PENDING_SKID_SEGMENTS: int = 64

const SPAWN_GAUGE_VARIANCE: float = 8.0
const DEGRADED_TYRE_THRESHOLD: float = 30.0
const LINE_COMMITMENT_SPREAD: float = 0.25
const LINE_APEX_SHIFT_SPREAD: float = 50.0
const LINE_STRAIGHT_SIDE_SPREAD: float = 0.6
const THROTTLE_SPREAD: float = 0.15
const THROTTLE_TOP_SPEED_SHARE: float = 0.4
const BRAKING_POINT_SPREAD: float = 0.2
const TYRE_CARE_SPREAD: float = 0.25
const SLIPSTREAM_SKILL_SPREAD: float = 0.4
const AVERAGE_DRIVER_WEIGHT: float = 75.0
const DRIVER_WEIGHT_SPREAD: float = 20.0
const WEIGHT_TOP_SPEED_SHARE: float = 0.2

@export var vehicle_class: VehicleClassData

var top_speed: float = 220.0
var acceleration: float = 140.0
var braking: float = 220.0
var grip: float = 8.0
var turn_rate: float = 6.5
var corner_speed_factor: float = 1.0

var speed_multiplier: float = 1.0
var boost_multiplier: float = 1.0
var acceleration_multiplier: float = 1.0
var braking_multiplier: float = 1.0
var grip_multiplier: float = 1.0
var turn_rate_multiplier: float = 1.0
var tyre_life_multiplier: float = 1.0
var fuel_range_multiplier: float = 1.0

var corner_confidence: float = 1.0
var aggression: float = 0.6
var consistency: float = 0.75
var defensive_tendency: float = 0.5
var throttle_skill: float = 1.0
var braking_point: float = 1.0
var tyre_care: float = 1.0
var slipstream_skill: float = 1.0
var driver_weight: float = AVERAGE_DRIVER_WEIGHT
var form: float = 0.0
var form_target: float = 0.0
var form_rate: float = 0.0
var form_timer: float = 0.0
var form_factor: float = 1.0
var _line_roll_commitment: float = 0.0
var _line_roll_apex: float = 0.0
var _line_roll_side: float = 0.0

var distance_along_track: float = 0.0
var lateral_offset: float = 0.0
var target_v: float = 0.0
var steer_target_pos: Vector2 = Vector2.ZERO
var guide_speed: float = 0.0
var slipstream: float = 0.0
var state: GameEnums.GuideState = GameEnums.GuideState.CRUISE
var pass_target: Kart = null
var chosen_pass_side: float = 0.0
var elevation_layer: int = 0
var guide_world_pos: Vector2 = Vector2.ZERO

var velocity: Vector2 = Vector2.ZERO
var heading: float = 0.0
var slip_angle: float = 0.0
var body_distance_along_track: float = 0.0
var body_lateral_offset: float = 0.0
var half_extents: Vector2 = Vector2.ZERO
var half_extents_scale: float = -1.0
var half_extents_class: VehicleClassData = null
var half_diagonal: float = 0.0
var step_top_speed: float = 0.0
var step_acceleration: float = 0.0
var step_grip_scale: float = 1.0
var step_fuel_factor: float = 1.0
var step_tyre_factor: float = 1.0
var pace_leader_id: int = 0
var pace_serial: int = -1
var pace_value: float = 0.0
var own_time_serial: int = -1
var own_time_ahead: float = 0.0
var current_slice_index: int = 0
var surface: GameEnums.SurfaceType = GameEnums.SurfaceType.ASPHALT
var laps_completed: int = 0
var unpaid_laps: int = 0

var bump_grip_timer: float = 0.0
var mistake_timer: float = 0.0
var mistake_cooldown: float = 0.0
var spin_incident_id: int = -1

var fuel: float = 100.0
var tyre_condition: float = 100.0
var pit_services_needed: int = 0
var pit_services_done: int = 0
var pit_merge_timer: float = 0.0
var lap_top_speed: float = 0.0
var lap_corner_speed: float = -1.0
var last_lap_top_speed: float = 0.0
var last_lap_corner_speed: float = -1.0
var stint_best_top_speed: float = 0.0
var stint_best_corner_speed: float = -1.0
var _discard_next_lap_speeds: bool = true

var pending_skid_segments: Array = []

@onready var sprite: Sprite2D = $Sprite2D

var _traits_rolled: bool = false
var _rolled_traits: Dictionary = {}
var _uses_kart_art: bool = false
var _sprite_scale: Vector2 = Vector2.ONE
var _steering: KartSteering = KartSteering.new()
var _effect_pool: EffectPool = null
var _effect_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _smoke_emit_accum: float = 0.0
var _dirt_emit_accum: float = 0.0
var _wear_emit_accum: float = 0.0
var _was_spinning: bool = false
var _skid_segment_active: bool = false
var _drawn_slipstream: float = 0.0
var _last_skid_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	if vehicle_class != null:
		apply_vehicle_class(vehicle_class)
	_setup_particles()


func _process(delta: float) -> void:
	if _uses_kart_art and sprite != null and sprite.scale != _sprite_scale:
		sprite.scale = _sprite_scale
	_steering.update(position, heading, state == GameEnums.GuideState.SPIN_RECOVERY, delta * _current_time_scale())
	_update_effects(delta)
	_refresh_slipstream_lines()


func _draw() -> void:
	if _drawn_slipstream <= 0.0:
		return
	var colour := Color(SLIPSTREAM_LINE_COLOUR, SLIPSTREAM_LINE_COLOUR.a * _drawn_slipstream)
	for side in [-1.0, 1.0]:
		var start := Vector2(-SLIPSTREAM_LINE_START, side * SLIPSTREAM_LINE_SPACING)
		draw_line(start, start + Vector2(-SLIPSTREAM_LINE_LENGTH * _drawn_slipstream, 0.0), colour, 1.0)


func _refresh_slipstream_lines() -> void:
	var shown: float = slipstream if slipstream >= SLIPSTREAM_LINE_MIN else 0.0
	if is_equal_approx(shown, _drawn_slipstream):
		return
	_drawn_slipstream = shown
	queue_redraw()


func _setup_particles() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	if _effect_pool != null and is_instance_valid(_effect_pool):
		return
	_effect_pool = EffectPool.get_or_create(host)


func _update_effects(delta: float) -> void:
	if _effect_pool == null or not is_instance_valid(_effect_pool):
		_setup_particles()
		if _effect_pool == null:
			return
	var owner_id: int = get_instance_id()
	var scaled_delta: float = delta * _current_time_scale()
	var spin_now: bool = state == GameEnums.GuideState.SPIN_RECOVERY
	var smoking: bool = absf(slip_angle) > deg_to_rad(SMOKE_SLIP_THRESHOLD_DEG) or state == GameEnums.GuideState.MISTAKE or spin_now
	var dirty: bool = surface == GameEnums.SurfaceType.RUNOFF

	if spin_now and not _was_spinning:
		_emit_spin_ring(owner_id)
	_was_spinning = spin_now
	_effect_pool.set_badge(self, position + SPIN_BADGE_OFFSET.rotated(-_effect_pool.global_rotation), spin_now)

	if smoking:
		_smoke_emit_accum = minf(_smoke_emit_accum + scaled_delta, SMOKE_EMIT_INTERVAL * 2.0)
		if _smoke_emit_accum >= SMOKE_EMIT_INTERVAL:
			_smoke_emit_accum -= SMOKE_EMIT_INTERVAL
			var smoke_velocity: Vector2 = Vector2.from_angle(_effect_rng.randf() * TAU) * _effect_rng.randf_range(SMOKE_VELOCITY_MIN, SMOKE_VELOCITY_MAX)
			_effect_pool.emit(_rear_position(SMOKE_REAR_OFFSET), SMOKE_COLOUR, smoke_velocity, 1, SMOKE_LIFETIME, owner_id)
	else:
		_smoke_emit_accum = 0.0

	if dirty:
		_dirt_emit_accum = minf(_dirt_emit_accum + scaled_delta, DIRT_EMIT_INTERVAL * 2.0)
		if _dirt_emit_accum >= DIRT_EMIT_INTERVAL:
			_dirt_emit_accum -= DIRT_EMIT_INTERVAL
			var dirt_velocity: Vector2 = Vector2.from_angle(_effect_rng.randf() * TAU) * _effect_rng.randf_range(DIRT_VELOCITY_MIN, DIRT_VELOCITY_MAX)
			_effect_pool.emit(_rear_position(DIRT_REAR_OFFSET), DIRT_COLOUR, dirt_velocity, 1, DIRT_LIFETIME, owner_id)
	else:
		_dirt_emit_accum = 0.0

	_update_pending_skid_segments(smoking or dirty)

	if _is_degraded():
		_wear_emit_accum = minf(_wear_emit_accum + scaled_delta, WEAR_EMIT_INTERVAL * 2.0)
		if _wear_emit_accum >= WEAR_EMIT_INTERVAL:
			_wear_emit_accum -= WEAR_EMIT_INTERVAL
			_effect_pool.emit_wear(_rear_position(WEAR_REAR_OFFSET), WEAR_COLOUR, 1, owner_id)
	else:
		_wear_emit_accum = 0.0


func _current_time_scale() -> float:
	var simulator: RaceSimulator = get_parent() as RaceSimulator
	if simulator == null:
		return 1.0
	return maxf(simulator.time_scale, 0.01)


func _rear_position(offset: float) -> Vector2:
	return position - Vector2.from_angle(heading) * offset


func _emit_spin_ring(owner_id: int) -> void:
	for ring_index in range(SPIN_RING_COUNT):
		var angle: float = TAU * float(ring_index) / float(SPIN_RING_COUNT)
		var radial: Vector2 = Vector2.from_angle(angle)
		_effect_pool.emit(position + radial * SPIN_RING_RADIUS, SPIN_RING_COLOUR, radial * SPIN_RING_SPEED, 1, SPIN_RING_LIFETIME, owner_id)


func _update_pending_skid_segments(skidding: bool) -> void:
	if not skidding:
		_skid_segment_active = false
		return
	if not _skid_segment_active:
		_skid_segment_active = true
		_last_skid_pos = position
		return
	var gap: float = _last_skid_pos.distance_to(position)
	if gap >= MAX_SKID_SEGMENT_LENGTH:
		_last_skid_pos = position
		return
	if gap < MIN_SKID_SEGMENT_LENGTH:
		return
	pending_skid_segments.append({"from": _last_skid_pos, "to": position})
	while pending_skid_segments.size() > MAX_PENDING_SKID_SEGMENTS:
		pending_skid_segments.pop_front()
	_last_skid_pos = position


func _is_degraded() -> bool:
	return tyre_condition <= DEGRADED_TYRE_THRESHOLD


func reset_gauges() -> void:
	fuel = 100.0
	tyre_condition = 100.0
	pit_services_needed = 0
	pit_services_done = 0
	pit_merge_timer = 0.0
	start_new_stint()


func record_speed_sample(speed: float, in_corner: bool) -> void:
	lap_top_speed = maxf(lap_top_speed, speed)
	if in_corner:
		lap_corner_speed = speed if lap_corner_speed < 0.0 else minf(lap_corner_speed, speed)


func finish_lap_speeds() -> void:
	if not _discard_next_lap_speeds:
		last_lap_top_speed = lap_top_speed
		last_lap_corner_speed = lap_corner_speed
		stint_best_top_speed = maxf(stint_best_top_speed, lap_top_speed)
		stint_best_corner_speed = maxf(stint_best_corner_speed, lap_corner_speed)
	_discard_next_lap_speeds = false
	lap_top_speed = 0.0
	lap_corner_speed = -1.0


func start_new_stint() -> void:
	lap_top_speed = 0.0
	lap_corner_speed = -1.0
	last_lap_top_speed = 0.0
	last_lap_corner_speed = -1.0
	stint_best_top_speed = 0.0
	stint_best_corner_speed = -1.0
	_discard_next_lap_speeds = true


func apply_vehicle_class(data: VehicleClassData) -> void:
	if data == null:
		return
	vehicle_class = data
	top_speed = data.top_speed
	acceleration = data.acceleration
	braking = data.braking
	grip = data.grip
	turn_rate = data.turn_rate
	corner_speed_factor = data.corner_speed_factor
	fuel = 100.0
	tyre_condition = 100.0
	fuel = clampf(fuel - randf_range(0.0, SPAWN_GAUGE_VARIANCE), 0.0, 100.0)
	tyre_condition = clampf(tyre_condition, 0.0, 100.0)
	if sprite != null:
		_apply_kart_art(data)
	if not _traits_rolled:
		roll_driver_traits()


func _apply_kart_art(data: VehicleClassData) -> void:
	_steering.setup(sprite, data.class_id)
	var class_png_path: String = "res://Resources/Karts/" + str(data.class_id) + ".png"
	if ResourceLoader.exists(class_png_path):
		var class_texture: Texture2D = load(class_png_path) as Texture2D
		if class_texture != null:
			sprite.texture = class_texture
			sprite.modulate = Color.WHITE
			sprite.rotation = PI / 2.0
			_sprite_scale = Vector2(0.035, 0.035) * data.visual_scale
			sprite.scale = _sprite_scale
			_uses_kart_art = false
			return

	var ref_path: String = "res://Resources/Karts/kart_reference.png"
	if ResourceLoader.exists(ref_path):
		var ref_texture: Texture2D = load(ref_path) as Texture2D
		if ref_texture != null:
			sprite.texture = ref_texture
			sprite.modulate = data.tint_color
			sprite.rotation = PI / 2.0
			_sprite_scale = Vector2(0.035, 0.035) * data.visual_scale
			sprite.scale = _sprite_scale
			_uses_kart_art = false
			return

	var accent_index: int = int(KART_ACCENT_INDEX.get(data.class_id, 0))
	var kart_texture: Texture2D = KartArt.kart_sprite(KartArt.chassis_for_class(data.class_id), accent_index)
	if kart_texture == null:
		sprite.modulate = data.tint_color
		_uses_kart_art = false
		return
	sprite.texture = kart_texture
	sprite.modulate = Color.WHITE
	sprite.rotation = PI / 2.0
	_sprite_scale = Vector2.ONE
	sprite.scale = Vector2.ONE
	_uses_kart_art = true


func roll_driver_traits() -> void:
	corner_confidence = randf_range(0.85, 1.15)
	aggression = randf_range(0.2, 1.0)
	consistency = randf_range(0.5, 1.0)
	defensive_tendency = randf_range(0.0, 1.0)
	_line_roll_commitment = randf_range(-1.0, 1.0)
	_line_roll_apex = randf_range(-1.0, 1.0)
	_line_roll_side = randf_range(-1.0, 1.0)
	throttle_skill = 1.0 + randf_range(-THROTTLE_SPREAD, THROTTLE_SPREAD)
	braking_point = 1.0 + randf_range(-BRAKING_POINT_SPREAD, BRAKING_POINT_SPREAD)
	tyre_care = 1.0 + randf_range(-TYRE_CARE_SPREAD, TYRE_CARE_SPREAD)
	slipstream_skill = 1.0 + randf_range(-SLIPSTREAM_SKILL_SPREAD, SLIPSTREAM_SKILL_SPREAD)
	driver_weight = AVERAGE_DRIVER_WEIGHT + randf_range(-DRIVER_WEIGHT_SPREAD, DRIVER_WEIGHT_SPREAD)
	form = randf_range(-1.0, 1.0)
	form_target = form
	form_timer = 0.0
	_rolled_traits = {
		&"corner_confidence": corner_confidence,
		&"aggression": aggression,
		&"consistency": consistency,
		&"throttle_skill": throttle_skill,
		&"braking_point": braking_point,
		&"tyre_care": tyre_care,
		&"slipstream_skill": slipstream_skill,
		&"driver_weight": driver_weight,
	}
	_traits_rolled = true


func apply_training(training: DriverTraining) -> void:
	if not _traits_rolled:
		return
	consistency = 1.0 - (1.0 - float(_rolled_traits[&"consistency"])) * training.consistency_gap
	aggression = 1.0 - (1.0 - float(_rolled_traits[&"aggression"])) * training.aggression_gap
	driver_weight = float(_rolled_traits[&"driver_weight"]) + training.weight_change
	throttle_skill = float(_rolled_traits[&"throttle_skill"]) + training.throttle_bonus
	braking_point = float(_rolled_traits[&"braking_point"]) * training.braking_point
	tyre_care = float(_rolled_traits[&"tyre_care"]) * training.tyre_care
	slipstream_skill = float(_rolled_traits[&"slipstream_skill"]) * training.slipstream_skill
	if vehicle_class != null:
		corner_speed_factor = vehicle_class.corner_speed_factor * training.corner_speed


func corner_skill() -> float:
	if vehicle_class == null:
		return corner_confidence
	return corner_confidence * corner_speed_factor / vehicle_class.corner_speed_factor


func driver_top_speed_factor(weight: float = weight_factor()) -> float:
	return (1.0 + (throttle_skill - 1.0) * THROTTLE_TOP_SPEED_SHARE) * (1.0 + (weight - 1.0) * WEIGHT_TOP_SPEED_SHARE)


func weight_factor() -> float:
	if vehicle_class == null:
		return 1.0
	return (vehicle_class.vehicle_weight + AVERAGE_DRIVER_WEIGHT) / (vehicle_class.vehicle_weight + driver_weight)


func line_commitment() -> float:
	if vehicle_class == null:
		return 0.85
	return clampf(vehicle_class.line_commitment + _line_roll_commitment * LINE_COMMITMENT_SPREAD * vehicle_class.line_variation, 0.3, 1.0)


func line_apex_shift() -> float:
	if vehicle_class == null:
		return 0.0
	return vehicle_class.line_apex_shift + _line_roll_apex * LINE_APEX_SHIFT_SPREAD * vehicle_class.line_variation


func line_straight_bias() -> float:
	if vehicle_class == null:
		return 0.0
	return _line_roll_side * LINE_STRAIGHT_SIDE_SPREAD * vehicle_class.line_variation
