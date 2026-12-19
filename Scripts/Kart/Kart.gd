class_name Kart
extends Node2D

## One racing kart: a vehicle class + driver traits, a 1D Guide ("brain")
## on the track spine (distance_along_track, lateral_offset), and a 2D Body (velocity, heading, slip).
## This node only holds state - RaceSimulator owns the movement logic.
## Runtime stats are copied from vehicle_class by apply_vehicle_class().
## The *_multiplier values are global upgrade multipliers kept separate
## from the copied base stats; the simulator applies them when computing
## effective stats, so changing a multiplier never needs a re-apply.

# Accent palette index per vehicle class (KartArt accent ids): Rental amber 0,
# Sport teal 1, GT off-white 2, Formula graphite + amber stripe 3. Unknown
# classes fall back to 0 (Rental amber).
const KART_ACCENT_INDEX: Dictionary = {
	&"JunkKart": 0,
	&"RentalKart": 0,
	&"SportKart": 1,
	&"SuperKart": 1,
	&"GTCar": 2,
	&"FormulaCar": 3,
	&"MP4_4": 3,
}

# --- Pooled effect tuning (Art Style Session 2.3) ---
# Effects route through the shared EffectPool, which caps each kart at 8 live
# particles and every lifetime at 1 s. Emission intervals are in seconds of
# sim time, so the live trail count is about base_lifetime / interval: smoke
# 0.65 / 0.25 = 2.6 and dirt 0.55 / 0.20 = 2.75, leaving room for the 6-puff
# spin ring burst (the pool trims anything over the 8-per-kart cap).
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

# --- Pitstop gauges (Pitstop Session 2.1) ---
# Percent of fuel/tyre a fresh kart can spawn without. Kart holds no
# ConfigData reference, so this mirrors ConfigData.spawn_gauge_variance (8.0);
# keep the two in step if that resource value changes.
const SPAWN_GAUGE_VARIANCE: float = 8.0
# Tyres at or below this percent count as degraded (wear puffs in _update_effects).
const DEGRADED_TYRE_THRESHOLD: float = 30.0
# Largest per-driver racing line differences at line_variation 1.0
# (see line_commitment / line_apex_shift / line_straight_bias).
const LINE_COMMITMENT_SPREAD: float = 0.25
const LINE_APEX_SHIFT_SPREAD: float = 30.0
const LINE_STRAIGHT_SIDE_SPREAD: float = 0.6

@export var vehicle_class: VehicleClassData

# Runtime stats, copied from vehicle_class by apply_vehicle_class().
# Defaults match VehicleClassData defaults so an unconfigured kart is sane.
var top_speed: float = 220.0
var acceleration: float = 140.0
var braking: float = 220.0
var grip: float = 8.0
var turn_rate: float = 6.5

# Global upgrade multipliers (1.0 = no upgrade), applied by the simulator.
var speed_multiplier: float = 1.0
# Temporary hold-to-boost multiplier (1.0 = off), set absolutely by Track
# every frame while boosting. Kept separate from speed_multiplier so
# boost on/off never multiplies/divides a permanent upgrade value.
var boost_multiplier: float = 1.0
var acceleration_multiplier: float = 1.0
var braking_multiplier: float = 1.0
var grip_multiplier: float = 1.0
var turn_rate_multiplier: float = 1.0

# Per-driver randomized traits, set by roll_driver_traits().
var corner_confidence: float = 1.0
var aggression: float = 0.6
var consistency: float = 0.75
var defensive_tendency: float = 0.5
# Racing line rolls in [-1, 1], rolled once per driver. The class
# (VehicleClassData.line_*) sets the base line style; these rolls,
# scaled by the class line_variation, make each driver differ.
var _line_roll_commitment: float = 0.0
var _line_roll_apex: float = 0.0
var _line_roll_side: float = 0.0

# 1D Guide state ("brain" on the track spine).
var distance_along_track: float = 0.0
var lateral_offset: float = 0.0
var target_v: float = 0.0
# Where the body steered this tick (debug overlay aim ring).
var steer_target_pos: Vector2 = Vector2.ZERO
var guide_speed: float = 0.0
var state: GameEnums.GuideState = GameEnums.GuideState.CRUISE
var pass_target: Kart = null
var chosen_pass_side: float = 0.0
var elevation_layer: int = 0
# World position of the Guide, cached by the simulator (debug overlay).
var guide_world_pos: Vector2 = Vector2.ZERO

# 2D Body state (visible kart with real momentum).
var velocity: Vector2 = Vector2.ZERO
var heading: float = 0.0
var slip_angle: float = 0.0
var body_distance_along_track: float = 0.0
var body_lateral_offset: float = 0.0
var current_slice_index: int = 0
var surface: GameEnums.SurfaceType = GameEnums.SurfaceType.ASPHALT
var laps_completed: int = 0

# Timers / incident bookkeeping for bumps, mistakes and spins.
var bump_grip_timer: float = 0.0
var mistake_timer: float = 0.0
var mistake_cooldown: float = 0.0
var spin_incident_id: int = -1

# Pitstop gauges (Pitstop Session 2.1), both on a 0-100 percent scale.
# RaceSimulator drains them each tick and sends a kart to the pits when fuel
# or tyre wear crosses the ConfigData thresholds; the pit_services_* counters
# track the jobs queued for (and finished during) a pit stop.
var fuel: float = 100.0
var tyre_condition: float = 100.0
var pit_services_needed: int = 0
var pit_services_done: int = 0
# Sim-seconds left before a kart that just merged out of the pit lane may
# take or defend a pass; RaceSimulator starts it from ConfigData.pit_merge_cooldown.
var pit_merge_timer: float = 0.0

## Skid segments this kart wants drawn (Art Style Session 2.3): each entry is
## {from: Vector2, to: Vector2} in simulator/world space while the kart is
## sliding, off-track or in a mistake/spin. Capped at MAX_PENDING_SKID_SEGMENTS;
## Session 2.4's skid-scar renderer consumes and clears this list.
var pending_skid_segments: Array = []

@onready var sprite: Sprite2D = $Sprite2D
# SmokeParticles/DirtParticles stay in Kart.tscn switched off and unused:
# Art Style Session 2.3 routes every effect through the shared EffectPool.

var _traits_rolled: bool = false
# True while the sprite shows a code-drawn KartArt texture (see _apply_kart_art).
var _uses_kart_art: bool = false
var _sprite_scale: Vector2 = Vector2.ONE
var _effect_pool: EffectPool = null
var _smoke_emit_accum: float = 0.0
var _dirt_emit_accum: float = 0.0
var _wear_emit_accum: float = 0.0
var _was_spinning: bool = false
var _skid_segment_active: bool = false
var _last_skid_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	# Apply an editor-assigned class now that the sprite exists.
	# Also re-applies the class sprite if apply_vehicle_class() ran before _ready().
	if vehicle_class != null:
		apply_vehicle_class(vehicle_class)
	_setup_particles()


func _process(delta: float) -> void:
	# Track._apply_car_scale() still writes the legacy placeholder scale onto
	# sprite.scale on spawn and on track switches; KartArt sprites are 64x64 px
	# at 1 art px = 1 world px, so undo that scale.
	if _uses_kart_art and sprite != null and sprite.scale != _sprite_scale:
		sprite.scale = _sprite_scale
	_update_effects(delta)


## Hooks this kart up to the shared EffectPool, a sibling under the
## RaceSimulator created on first use. The SmokeParticles/DirtParticles
## CPUParticles2D nodes in Kart.tscn are left switched off and unused.
## _update_effects retries when the parent was still busy with scene setup
## in _ready, so the hookup lands on the first normal frame in that case.
func _setup_particles() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	if _effect_pool != null and is_instance_valid(_effect_pool):
		return
	_effect_pool = EffectPool.get_or_create(host)


## Routes smoke, dirt, spin, wide/off-track and wear visuals through the
## shared EffectPool (Art Style Session 2.3). Same triggers as the old
## CPUParticles2D emitters: tire smoke above 18 deg slip or in
## MISTAKE/SPIN_RECOVERY, dirt on the RUNOFF surface, plus the spin dust ring
## and "!" badge, capped pending skid segments and the wear stub.
func _update_effects(delta: float) -> void:
	if _effect_pool == null or not is_instance_valid(_effect_pool):
		_setup_particles()
		if _effect_pool == null:
			return
	var owner_id: int = get_instance_id()
	# Emission cadence follows the simulator speed; the pool scales particle
	# lifetimes by 1/time_scale to match, so a trail spans the same world
	# distance at 1x/2x/4x.
	var scaled_delta: float = delta * _current_time_scale()
	var spin_now: bool = state == GameEnums.GuideState.SPIN_RECOVERY
	var smoking: bool = absf(slip_angle) > deg_to_rad(SMOKE_SLIP_THRESHOLD_DEG) or state == GameEnums.GuideState.MISTAKE or spin_now
	var dirty: bool = surface == GameEnums.SurfaceType.RUNOFF

	# Spin visual: dust ring on entering SPIN_RECOVERY, "!" badge while it lasts.
	if spin_now and not _was_spinning:
		_emit_spin_ring(owner_id)
	_was_spinning = spin_now
	_effect_pool.set_badge(self, position + SPIN_BADGE_OFFSET, spin_now)

	if smoking:
		_smoke_emit_accum = minf(_smoke_emit_accum + scaled_delta, SMOKE_EMIT_INTERVAL * 2.0)
		if _smoke_emit_accum >= SMOKE_EMIT_INTERVAL:
			_smoke_emit_accum -= SMOKE_EMIT_INTERVAL
			var smoke_velocity: Vector2 = Vector2.from_angle(randf() * TAU) * randf_range(SMOKE_VELOCITY_MIN, SMOKE_VELOCITY_MAX)
			_effect_pool.emit(_rear_position(SMOKE_REAR_OFFSET), SMOKE_COLOUR, smoke_velocity, 1, SMOKE_LIFETIME, owner_id)
	else:
		_smoke_emit_accum = 0.0

	if dirty:
		_dirt_emit_accum = minf(_dirt_emit_accum + scaled_delta, DIRT_EMIT_INTERVAL * 2.0)
		if _dirt_emit_accum >= DIRT_EMIT_INTERVAL:
			_dirt_emit_accum -= DIRT_EMIT_INTERVAL
			var dirt_velocity: Vector2 = Vector2.from_angle(randf() * TAU) * randf_range(DIRT_VELOCITY_MIN, DIRT_VELOCITY_MAX)
			_effect_pool.emit(_rear_position(DIRT_REAR_OFFSET), DIRT_COLOUR, dirt_velocity, 1, DIRT_LIFETIME, owner_id)
	else:
		_dirt_emit_accum = 0.0

	# Wide/off-track/mistake skid trail: request capped segments for Session
	# 2.4's skid-scar renderer (segment drawing is Session 2.4's job).
	_update_pending_skid_segments(smoking or dirty)

	# Wear visual stub: dithered 2x2-4x4 px puffs at <= 0.35 alpha.
	if _is_degraded():
		_wear_emit_accum = minf(_wear_emit_accum + scaled_delta, WEAR_EMIT_INTERVAL * 2.0)
		if _wear_emit_accum >= WEAR_EMIT_INTERVAL:
			_wear_emit_accum -= WEAR_EMIT_INTERVAL
			_effect_pool.emit_wear(_rear_position(WEAR_REAR_OFFSET), WEAR_COLOUR, 1, owner_id)
	else:
		_wear_emit_accum = 0.0


## Simulator speed, read from the parent RaceSimulator with a null guard
## (karts are children of the simulator because add_kart() calls add_child).
func _current_time_scale() -> float:
	var simulator: RaceSimulator = get_parent() as RaceSimulator
	if simulator == null:
		return 1.0
	return maxf(simulator.time_scale, 0.01)


## Position `offset` px behind the kart centre along its heading.
func _rear_position(offset: float) -> Vector2:
	return position - Vector2.from_angle(heading) * offset


## One-off dust ring around a kart that just entered SPIN_RECOVERY: six
## puffs spaced evenly round the kart, drifting outward.
func _emit_spin_ring(owner_id: int) -> void:
	for ring_index in range(SPIN_RING_COUNT):
		var angle: float = TAU * float(ring_index) / float(SPIN_RING_COUNT)
		var radial: Vector2 = Vector2.from_angle(angle)
		_effect_pool.emit(position + radial * SPIN_RING_RADIUS, SPIN_RING_COLOUR, radial * SPIN_RING_SPEED, 1, SPIN_RING_LIFETIME, owner_id)


## Appends one pending skid segment (last recorded point -> current position)
## while the kart is sliding, off-track or in a mistake/spin and has moved at
## least MIN_SKID_SEGMENT_LENGTH px. The oldest segment drops past
## MAX_PENDING_SKID_SEGMENTS, and gaps above MAX_SKID_SEGMENT_LENGTH px
## (teleports / track resets) just restart the trail. Session 2.4 reads
## pending_skid_segments and clears it after drawing.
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


## True while the tyres are worn enough to show smoke/wide lines. Tyre wear
## drives the wear puffs in _update_effects; low fuel has no visual here
## because RaceSimulator turns it into a speed factor instead.
func _is_degraded() -> bool:
	return tyre_condition <= DEGRADED_TYRE_THRESHOLD


## Puts the gauges back to a clean, full state (no spawn variance): full tank,
## fresh tyres, no pit jobs queued and no merge cooldown.
func reset_gauges() -> void:
	fuel = 100.0
	tyre_condition = 100.0
	pit_services_needed = 0
	pit_services_done = 0
	pit_merge_timer = 0.0


## Stores the class, copies its base stats into the runtime stats, swaps in
## the class sprite (KartArt chassis silhouette + accent stripe, with the
## placeholder tint as fallback), and rolls driver traits the first time only.
## Safe to call before the kart enters the tree: sprite is null until
## _ready(), so the sprite update is skipped here and applied by _ready().
func apply_vehicle_class(data: VehicleClassData) -> void:
	if data == null:
		return
	vehicle_class = data
	top_speed = data.top_speed
	acceleration = data.acceleration
	braking = data.braking
	grip = data.grip
	turn_rate = data.turn_rate
	# Fresh kart, but not a perfectly full tank: a spawn roll knocks a little
	# fuel off so races start with slightly different ranges.
	fuel = 100.0
	tyre_condition = 100.0
	fuel = clampf(fuel - randf_range(0.0, SPAWN_GAUGE_VARIANCE), 0.0, 100.0)
	tyre_condition = clampf(tyre_condition, 0.0, 100.0)
	if sprite != null:
		_apply_kart_art(data)
	if not _traits_rolled:
		roll_driver_traits()


## Gives the sprite the code-drawn class texture from KartArt. Falls back to
## tinting the scene's placeholder sprite with the class colour if no texture
## is available.
func _apply_kart_art(data: VehicleClassData) -> void:
	# Try a class-specific PNG first.
	var class_png_path: String = "res://Resources/Karts/" + str(data.class_id) + ".png"
	if ResourceLoader.exists(class_png_path):
		var class_texture: Texture2D = load(class_png_path) as Texture2D
		if class_texture != null:
			sprite.texture = class_texture
			sprite.modulate = Color.WHITE
			sprite.rotation = PI / 2.0
			_sprite_scale = Vector2(0.035, 0.035)
			sprite.scale = _sprite_scale
			_uses_kart_art = false
			return

	# Fall back to a shared reference image, tinted per class.
	var ref_path: String = "res://Resources/Karts/kart_reference.png"
	if ResourceLoader.exists(ref_path):
		var ref_texture: Texture2D = load(ref_path) as Texture2D
		if ref_texture != null:
			sprite.texture = ref_texture
			sprite.modulate = data.tint_color
			sprite.rotation = PI / 2.0
			_sprite_scale = Vector2(0.035, 0.035)
			sprite.scale = _sprite_scale
			_uses_kart_art = false
			return

	var accent_index: int = int(KART_ACCENT_INDEX.get(data.class_id, 0))
	var kart_texture: Texture2D = KartArt.kart_sprite(KartArt.chassis_for_class(data.class_id), accent_index)
	if kart_texture == null:
		# Placeholder fallback: keep the old per-class modulate tint.
		sprite.modulate = data.tint_color
		_uses_kart_art = false
		return
	sprite.texture = kart_texture
	# Class colours are baked into the painted sprite, so leave it untinted.
	sprite.modulate = Color.WHITE
	# KartArt paints the kart 64 wide x 64 long with the nose in the top row:
	# turn the sprite a quarter turn clockwise so the nose points along +X
	# (heading 0) and draw at 1 art px = 1 world px.
	sprite.rotation = PI / 2.0
	_sprite_scale = Vector2.ONE
	sprite.scale = Vector2.ONE
	_uses_kart_art = true


## Rolls this driver's personality traits in sensible ranges:
## corner_confidence ~0.85-1.15 (speed carried into turns),
## aggression 0.2-1.0 (dive inside / tight following),
## consistency 0.5-1.0 (resistance to corner-entry mistakes),
## defensive_tendency 0.0-1.0 (how much the inside line is protected).
func roll_driver_traits() -> void:
	corner_confidence = randf_range(0.85, 1.15)
	aggression = randf_range(0.2, 1.0)
	consistency = randf_range(0.5, 1.0)
	defensive_tendency = randf_range(0.0, 1.0)
	_line_roll_commitment = randf_range(-1.0, 1.0)
	_line_roll_apex = randf_range(-1.0, 1.0)
	_line_roll_side = randf_range(-1.0, 1.0)
	_traits_rolled = true


## How much of the track width this driver's racing line uses (0.3-1.0):
## class line_commitment plus up to +/-LINE_COMMITMENT_SPREAD.
func line_commitment() -> float:
	if vehicle_class == null:
		return 0.85
	return clampf(vehicle_class.line_commitment + _line_roll_commitment * LINE_COMMITMENT_SPREAD * vehicle_class.line_variation, 0.3, 1.0)


## Px this driver's line is shifted along the track (+ = earlier apex):
## class line_apex_shift plus up to +/-LINE_APEX_SHIFT_SPREAD.
func line_apex_shift() -> float:
	if vehicle_class == null:
		return 0.0
	return vehicle_class.line_apex_shift + _line_roll_apex * LINE_APEX_SHIFT_SPREAD * vehicle_class.line_variation


## Side this driver holds on straights, -1..1 of the path width (0 =
## centre). Only used where the shared line is near the centre.
func line_straight_bias() -> float:
	if vehicle_class == null:
		return 0.0
	return _line_roll_side * LINE_STRAIGHT_SIDE_SPREAD * vehicle_class.line_variation
