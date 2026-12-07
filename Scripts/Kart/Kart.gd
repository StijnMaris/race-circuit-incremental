class_name Kart
extends Node2D

## One racing kart: a vehicle class + driver traits, a 1D Guide ("brain")
## on the track spine (distance_along_track, lateral_offset), and a 2D Body (velocity, heading, slip).
## This node only holds state - RaceSimulator owns the movement logic.
## Runtime stats are copied from vehicle_class by apply_vehicle_class().
## The *_multiplier values are global upgrade multipliers kept separate
## from the copied base stats; the simulator applies them when computing
## effective stats, so changing a multiplier never needs a re-apply.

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

# 1D Guide state ("brain" on the track spine).
var distance_along_track: float = 0.0
var lateral_offset: float = 0.0
var target_v: float = 0.0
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

@onready var sprite: Sprite2D = $Sprite2D
@onready var smoke_particles: CPUParticles2D = $SmokeParticles
@onready var dirt_particles: CPUParticles2D = $DirtParticles

var _traits_rolled: bool = false


func _ready() -> void:
	# Apply an editor-assigned class now that the sprite exists.
	# Also re-applies (re-tints) if apply_vehicle_class() ran before _ready().
	if vehicle_class != null:
		apply_vehicle_class(vehicle_class)
	_setup_particles()


func _process(_delta: float) -> void:
	# Session 6.4: smoke threshold 14deg -> 18deg for occasional tire smoke
	# in real slides, not a constant trail (baseline: 21.1% of samples over
	# 14deg, 16.5% over 18deg). MISTAKE/SPIN_RECOVERY still emit below.
	if smoke_particles != null:
		smoke_particles.emitting = absf(slip_angle) > deg_to_rad(18.0) or state == GameEnums.GuideState.MISTAKE or state == GameEnums.GuideState.SPIN_RECOVERY
	if dirt_particles != null:
		dirt_particles.emitting = surface == GameEnums.SurfaceType.RUNOFF


## Configures the smoke and dirt particle emitters in code (the scene
## only holds the two nodes, switched off). One soft round puff texture
## is generated here and shared by both emitters.
func _setup_particles() -> void:
	if smoke_particles == null and dirt_particles == null:
		return
	var puff_image: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for pixel_y in range(32):
		for pixel_x in range(32):
			var dist_from_center: float = Vector2(float(pixel_x) - 15.5, float(pixel_y) - 15.5).length()
			var alpha: float = clampf(1.0 - dist_from_center / 16.0, 0.0, 1.0)
			puff_image.set_pixel(pixel_x, pixel_y, Color(1.0, 1.0, 1.0, alpha))
	var puff_texture: Texture2D = ImageTexture.create_from_image(puff_image)
	# Session 6.4: smoke amount 28 -> 20, alpha 0.32 -> 0.25 (see _process).
	if smoke_particles != null:
		smoke_particles.texture = puff_texture
		smoke_particles.amount = 20
		smoke_particles.lifetime = 0.65
		smoke_particles.local_coords = false
		smoke_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		smoke_particles.emission_sphere_radius = 3.0
		smoke_particles.direction = Vector2(-1.0, 0.0)
		smoke_particles.spread = 180.0
		smoke_particles.gravity = Vector2.ZERO
		smoke_particles.initial_velocity_min = 4.0
		smoke_particles.initial_velocity_max = 14.0
		smoke_particles.scale_amount_min = 2.0
		smoke_particles.scale_amount_max = 4.0
		smoke_particles.color = Color(0.85, 0.85, 0.85, 0.25)
	if dirt_particles != null:
		dirt_particles.texture = puff_texture
		dirt_particles.amount = 24
		dirt_particles.lifetime = 0.55
		dirt_particles.local_coords = false
		dirt_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		dirt_particles.emission_sphere_radius = 3.0
		dirt_particles.direction = Vector2(-1.0, 0.0)
		dirt_particles.spread = 180.0
		dirt_particles.gravity = Vector2(0.0, 120.0)
		dirt_particles.initial_velocity_min = 6.0
		dirt_particles.initial_velocity_max = 20.0
		dirt_particles.scale_amount_min = 1.5
		dirt_particles.scale_amount_max = 3.0
		dirt_particles.color = Color(0.55, 0.42, 0.26, 0.5)


## Stores the class, copies its base stats into the runtime stats, tints
## the sprite, and rolls driver traits the first time only.
## Safe to call before the kart enters the tree: sprite is null until
## _ready(), so the tint is skipped here and applied by _ready() instead.
func apply_vehicle_class(data: VehicleClassData) -> void:
	if data == null:
		return
	vehicle_class = data
	top_speed = data.top_speed
	acceleration = data.acceleration
	braking = data.braking
	grip = data.grip
	turn_rate = data.turn_rate
	if sprite != null:
		sprite.modulate = data.tint_color
	if not _traits_rolled:
		roll_driver_traits()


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
	_traits_rolled = true
