class_name EffectPool
extends Node2D
## Pooled field-wide particle container (Art Style Session 2.3).
##
## One MultiMeshInstance2D draws every soft smoke/dirt/spin puff from a
## single 32x32 code-painted round texture; a second small one draws dithered
## wear puffs, and a third shows the spin "!" badge. All karts share one pool
## under the RaceSimulator (Kart._setup_particles calls get_or_create).
## Budget: at most MAX_PARTICLES_PER_KART live particles per kart (soft and
## wear combined), every lifetime <= MAX_LIFETIME seconds, and MAX_PARTICLES
## instances in the soft/wear layers (8 per kart x 40 karts). Lifetimes are
## divided by the simulator's time_scale so effects do not stretch 4x in
## world distance when the sim runs at 2x/4x.

const MAX_PARTICLES_PER_KART: int = 8
const MAX_LIFETIME: float = 1.0
const MIN_LIFETIME: float = 0.05
const MAX_PARTICLES: int = 320
const SOFT_PUFF_BASE_LIFETIME: float = 0.65
const PUFF_TEXTURE_SIZE: int = 32
const PUFF_SCALE_MIN: float = 0.25
const PUFF_SCALE_MAX: float = 0.45
const WEAR_TEXTURE_SIZE: int = 4
const WEAR_MAX_ALPHA: float = 0.35
const WEAR_SCALE_MIN: float = 0.5
const WEAR_SCALE_MAX: float = 1.0
const MAX_BADGES: int = 40
const BADGE_WIDTH: int = 8
const BADGE_HEIGHT: int = 12
const BADGE_FILL_COLOR := Color(0.95, 0.80, 0.35, 1.0)
const BADGE_OUTLINE_COLOR := Color(0.078, 0.086, 0.098, 1.0)

# Static texture caches shared by every pool instance (one ImageTexture each).
static var _puff_texture_cache: Texture2D = null
static var _wear_texture_cache: Texture2D = null
static var _badge_texture_cache: Texture2D = null


## One live particle: pool-local position, linear velocity, colour and age.
## `scale` multiplies the layer's quad size (32 px soft puff or 4 px wear
## quad); `owner_id` is the emitting kart's instance id (-1 = uncounted).
class Particle extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var velocity: Vector2 = Vector2.ZERO
	var colour: Color = Color.WHITE
	var age: float = 0.0
	var lifetime: float = 0.65
	var scale: float = 0.3
	var owner_id: int = -1


var _particles: Array[Particle] = []
var _wear_particles: Array[Particle] = []
# Live particle count per owner_id so emit()/emit_wear() can cap each kart at
# MAX_PARTICLES_PER_KART across both layers; owner_id < 0 is uncounted.
var _owner_counts: Dictionary = {}
# Active spin badges: kart (Object key) -> badge position. Freed owners are
# dropped on the next _process.
var _badges: Dictionary = {}
var _puff_layer: MultiMeshInstance2D = null
var _wear_layer: MultiMeshInstance2D = null
var _badge_layer: MultiMeshInstance2D = null


## Returns the EffectPool sibling under `host`, creating one named
## "EffectPool" on first use. Karts call this with their parent (the
## RaceSimulator), so the whole field shares a single pool that sits in the
## simulator's coordinate space (kart.position works directly). Returns null
## if the host refuses the child right now (Godot blocks add_child() on a
## node that is still walking its children during scene setup); callers
## simply retry on a later frame.
static func get_or_create(host: Node) -> EffectPool:
	if host == null:
		return null
	var existing: Node = host.get_node_or_null("EffectPool")
	if existing is EffectPool:
		return existing as EffectPool
	var pool: EffectPool = EffectPool.new()
	pool.name = "EffectPool"
	pool.z_index = 1
	host.add_child(pool)
	if pool.get_parent() == null:
		pool.free()
		return null
	return pool


func _ready() -> void:
	_ensure_layers()


func _process(delta: float) -> void:
	_advance_particles(_particles, delta)
	_advance_particles(_wear_particles, delta)
	_write_puff_layer()
	_write_wear_layer()
	_write_badge_layer()


## Spawns `count` soft puffs at `pos` (pool-local, the same space as kart
## positions) with the given colour and initial velocity. `lifetime` is the
## base lifetime in sim-time seconds (<= MAX_LIFETIME); it is divided by the
## simulator's time_scale here, so a puff lives 1/time_scale as long in real
## time. When `owner_id` is a kart instance id, the kart's live count (soft
## plus wear) is capped at MAX_PARTICLES_PER_KART.
func emit(pos: Vector2, colour: Color, velocity: Vector2, count: int = 1, lifetime: float = -1.0, owner_id: int = -1) -> void:
	_ensure_layers()
	var emit_count: int = clampi(count, 0, MAX_PARTICLES_PER_KART)
	if emit_count <= 0:
		return
	var base_lifetime: float = SOFT_PUFF_BASE_LIFETIME if lifetime <= 0.0 else lifetime
	var scaled_lifetime: float = _scale_lifetime(base_lifetime)
	emit_count = _cap_emit_count(emit_count, _particles.size(), owner_id)
	for _spawn_index in range(emit_count):
		var particle: Particle = Particle.new()
		particle.pos = pos
		particle.velocity = velocity
		particle.colour = colour
		particle.lifetime = scaled_lifetime
		particle.scale = randf_range(PUFF_SCALE_MIN, PUFF_SCALE_MAX)
		particle.owner_id = owner_id
		_particles.append(particle)
		_owner_add(owner_id)


## Spawns `count` dithered 2x2-4x4 px wear puffs at `pos` (Art Style Session
## 2.3 wear visual). Colour alpha is clamped to WEAR_MAX_ALPHA (0.35); the
## same per-kart cap and time-scaled lifetime as emit() apply.
func emit_wear(pos: Vector2, colour: Color, count: int = 1, owner_id: int = -1) -> void:
	_ensure_layers()
	var emit_count: int = clampi(count, 0, MAX_PARTICLES_PER_KART)
	if emit_count <= 0:
		return
	var safe_colour: Color = colour
	safe_colour.a = clampf(colour.a, 0.0, WEAR_MAX_ALPHA)
	var scaled_lifetime: float = _scale_lifetime(SOFT_PUFF_BASE_LIFETIME)
	emit_count = _cap_emit_count(emit_count, _wear_particles.size(), owner_id)
	for _spawn_index in range(emit_count):
		var particle: Particle = Particle.new()
		particle.pos = pos
		particle.velocity = Vector2.ZERO
		particle.colour = safe_colour
		particle.lifetime = scaled_lifetime
		particle.scale = randf_range(WEAR_SCALE_MIN, WEAR_SCALE_MAX)
		particle.owner_id = owner_id
		_wear_particles.append(particle)
		_owner_add(owner_id)


## Shows (`active` true) or clears the little "!" badge owned by
## `badge_owner` at pool-local `pos`. Each kart calls this every frame with
## its spin state; freed owners are cleaned up automatically.
func set_badge(badge_owner: Object, pos: Vector2, active: bool) -> void:
	if badge_owner == null:
		return
	if active:
		_badges[badge_owner] = pos
	else:
		_badges.erase(badge_owner)


## Simulator time scale, read from the parent RaceSimulator with a null
## guard (get_or_create adds the pool as a child of the simulator). Non-
## RaceSimulator hosts and free-standing pools fall back to 1.0.
func _current_time_scale() -> float:
	var simulator: RaceSimulator = get_parent() as RaceSimulator
	if simulator == null:
		return 1.0
	return maxf(simulator.time_scale, 0.01)


## Converts a base lifetime in sim-time seconds into real seconds
## (base / time_scale), clamped so every particle lives between MIN_LIFETIME
## and MAX_LIFETIME (<= 1 s).
func _scale_lifetime(base_lifetime: float) -> float:
	var safe_base: float = clampf(base_lifetime, MIN_LIFETIME, MAX_LIFETIME)
	return clampf(safe_base / _current_time_scale(), MIN_LIFETIME, MAX_LIFETIME)


## How many of `count` requested particles fit: inside the layer's global
## budget and, for a kart owner, inside the per-kart budget.
func _cap_emit_count(count: int, layer_size: int, owner_id: int) -> int:
	var allowed: int = mini(count, MAX_PARTICLES - layer_size)
	if owner_id >= 0:
		var owner_live: int = int(_owner_counts.get(owner_id, 0))
		allowed = mini(allowed, MAX_PARTICLES_PER_KART - owner_live)
	return maxi(allowed, 0)


func _owner_add(owner_id: int) -> void:
	if owner_id < 0:
		return
	_owner_counts[owner_id] = int(_owner_counts.get(owner_id, 0)) + 1


func _owner_release(owner_id: int) -> void:
	if owner_id < 0:
		return
	var remaining: int = int(_owner_counts.get(owner_id, 0)) - 1
	if remaining <= 0:
		_owner_counts.erase(owner_id)
	else:
		_owner_counts[owner_id] = remaining


func _advance_particles(particles: Array[Particle], delta: float) -> void:
	var index: int = particles.size() - 1
	while index >= 0:
		var particle: Particle = particles[index]
		particle.age += delta
		if particle.age >= particle.lifetime:
			_owner_release(particle.owner_id)
			particles.remove_at(index)
		else:
			particle.pos += particle.velocity * delta
		index -= 1


func _write_puff_layer() -> void:
	if _puff_layer == null:
		return
	_write_particle_layer(_puff_layer, _particles, MAX_PARTICLES)


func _write_wear_layer() -> void:
	if _wear_layer == null:
		return
	_write_particle_layer(_wear_layer, _wear_particles, MAX_PARTICLES)


func _write_particle_layer(layer: MultiMeshInstance2D, particles: Array[Particle], capacity: int) -> void:
	var multimesh: MultiMesh = layer.multimesh
	var count: int = mini(particles.size(), capacity)
	multimesh.visible_instance_count = count
	for index in range(count):
		var particle: Particle = particles[index]
		var particle_scale: Vector2 = Vector2(particle.scale, particle.scale)
		multimesh.set_instance_transform_2d(index, Transform2D(0.0, particle_scale, 0.0, particle.pos))
		multimesh.set_instance_color(index, _faded_colour(particle))


func _faded_colour(particle: Particle) -> Color:
	var remaining: float = clampf(1.0 - particle.age / maxf(particle.lifetime, 0.001), 0.0, 1.0)
	var colour: Color = particle.colour
	colour.a *= remaining
	return colour


func _write_badge_layer() -> void:
	if _badge_layer == null:
		return
	var multimesh: MultiMesh = _badge_layer.multimesh
	var index: int = 0
	for badge_owner in _badges.keys():
		if not is_instance_valid(badge_owner):
			_badges.erase(badge_owner)
			continue
		if index >= MAX_BADGES:
			break
		var badge_pos: Vector2 = _badges[badge_owner]
		multimesh.set_instance_transform_2d(index, Transform2D(0.0, badge_pos))
		multimesh.set_instance_color(index, Color.WHITE)
		index += 1
	multimesh.visible_instance_count = index


func _ensure_layers() -> void:
	if _puff_layer != null:
		return
	_puff_layer = _make_multimesh_layer(_puff_texture(), MAX_PARTICLES, Vector2(PUFF_TEXTURE_SIZE, PUFF_TEXTURE_SIZE))
	add_child(_puff_layer)
	_wear_layer = _make_multimesh_layer(_wear_texture(), MAX_PARTICLES, Vector2(WEAR_TEXTURE_SIZE, WEAR_TEXTURE_SIZE))
	add_child(_wear_layer)
	_badge_layer = _make_multimesh_layer(_badge_texture(), MAX_BADGES, Vector2(BADGE_WIDTH, BADGE_HEIGHT))
	_badge_layer.z_index = 2
	add_child(_badge_layer)


func _make_multimesh_layer(texture: Texture2D, capacity: int, quad_size: Vector2) -> MultiMeshInstance2D:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = quad_size
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = capacity
	multimesh.visible_instance_count = 0
	var layer: MultiMeshInstance2D = MultiMeshInstance2D.new()
	layer.multimesh = multimesh
	layer.texture = texture
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return layer


## 32x32 soft round puff, identical to the texture Kart._setup_particles used
## to paint: alpha falls off linearly from 1 at the centre to 0 at the edge.
static func _puff_texture() -> Texture2D:
	if _puff_texture_cache != null:
		return _puff_texture_cache
	var puff_image: Image = Image.create(PUFF_TEXTURE_SIZE, PUFF_TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	var half_extent: float = float(PUFF_TEXTURE_SIZE) * 0.5
	for pixel_y in range(PUFF_TEXTURE_SIZE):
		for pixel_x in range(PUFF_TEXTURE_SIZE):
			var center: Vector2 = Vector2(float(pixel_x) + 0.5, float(pixel_y) + 0.5) - Vector2(half_extent, half_extent)
			var alpha: float = clampf(1.0 - center.length() / half_extent, 0.0, 1.0)
			puff_image.set_pixel(pixel_x, pixel_y, Color(1.0, 1.0, 1.0, alpha))
	_puff_texture_cache = ImageTexture.create_from_image(puff_image)
	return _puff_texture_cache


## 4x4 checkerboard dither pattern used by wear puffs (scaled to 2-4 px).
static func _wear_texture() -> Texture2D:
	if _wear_texture_cache != null:
		return _wear_texture_cache
	var wear_image: Image = Image.create(WEAR_TEXTURE_SIZE, WEAR_TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	wear_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for pixel_y in range(WEAR_TEXTURE_SIZE):
		for pixel_x in range(WEAR_TEXTURE_SIZE):
			if (pixel_x + pixel_y) % 2 == 0:
				wear_image.set_pixel(pixel_x, pixel_y, Color(1.0, 1.0, 1.0, 1.0))
	_wear_texture_cache = ImageTexture.create_from_image(wear_image)
	return _wear_texture_cache


## 8x12 spin badge: a 2 px wide "!" glyph (6 px bar + 2x2 dot) with a 1 px
## near-black outline matching KartArt's outline colour.
static func _badge_texture() -> Texture2D:
	if _badge_texture_cache != null:
		return _badge_texture_cache
	var badge_image: Image = Image.create(BADGE_WIDTH, BADGE_HEIGHT, false, Image.FORMAT_RGBA8)
	badge_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for pixel_y in range(2, 8):
		for pixel_x in range(3, 5):
			badge_image.set_pixel(pixel_x, pixel_y, BADGE_FILL_COLOR)
	for pixel_y in range(9, 11):
		for pixel_x in range(3, 5):
			badge_image.set_pixel(pixel_x, pixel_y, BADGE_FILL_COLOR)
	var outline: Image = Image.create(BADGE_WIDTH, BADGE_HEIGHT, false, Image.FORMAT_RGBA8)
	outline.fill(Color(0.0, 0.0, 0.0, 0.0))
	for pixel_y in range(BADGE_HEIGHT):
		for pixel_x in range(BADGE_WIDTH):
			if badge_image.get_pixel(pixel_x, pixel_y).a > 0.0:
				continue
			if _has_opaque_neighbor(badge_image, pixel_x, pixel_y):
				outline.set_pixel(pixel_x, pixel_y, BADGE_OUTLINE_COLOR)
	for pixel_y in range(BADGE_HEIGHT):
		for pixel_x in range(BADGE_WIDTH):
			if outline.get_pixel(pixel_x, pixel_y).a > 0.0:
				badge_image.set_pixel(pixel_x, pixel_y, BADGE_OUTLINE_COLOR)
	_badge_texture_cache = ImageTexture.create_from_image(badge_image)
	return _badge_texture_cache


static func _has_opaque_neighbor(image: Image, pixel_x: int, pixel_y: int) -> bool:
	for offset_y in range(-1, 2):
		for offset_x in range(-1, 2):
			var neighbor_x: int = pixel_x + offset_x
			var neighbor_y: int = pixel_y + offset_y
			if neighbor_x < 0 or neighbor_x >= BADGE_WIDTH or neighbor_y < 0 or neighbor_y >= BADGE_HEIGHT:
				continue
			if image.get_pixel(neighbor_x, neighbor_y).a > 0.0:
				return true
	return false
