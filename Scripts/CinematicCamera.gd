class_name CinematicCamera
extends Node2D

signal mode_changed(active: bool, focus: Kart)

var world_root: Node2D = null
var track: Control = null
var config: ConfigData = null

var _active: bool = false
var _target: Kart = null
var _pos: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _zoom_target: float = 1.0
var _suspended: bool = false
var _enter_time_ms: int = 0
var _ring: Line2D = null
var _exit_t: float = 1.0
var _exit_from_pos: Vector2 = Vector2.ZERO
var _exit_from_zoom: float = 1.0

# --- Config access with null guards ---
func _cfg_zoom() -> float:
	if config == null:
		return 2.0
	return float(config.cinematic_zoom)

func _cfg_enter_time() -> float:
	if config == null:
		return 0.2
	return maxf(0.01, float(config.cinematic_enter_time))

func _cfg_exit_time() -> float:
	if config == null:
		return 0.3
	return maxf(0.01, float(config.cinematic_exit_time))

func _cfg_smoothing_time() -> float:
	if config == null:
		return 0.15
	return maxf(0.01, float(config.cinematic_smoothing_time))

func _cfg_lookahead_factor() -> float:
	if config == null:
		return 0.25
	return float(config.cinematic_lookahead_factor)

func _cfg_lookahead_max() -> float:
	if config == null:
		return 150.0
	return float(config.cinematic_lookahead_max)

func _cfg_pick_radius() -> float:
	if config == null:
		return 30.0
	return float(config.cinematic_pick_radius)

func setup(wr: Node2D, tr: Control, cfg: ConfigData) -> void:
	world_root = wr
	track = tr
	config = cfg
	add_to_group("cinematic_camera")
	if world_root != null:
		_ring = Line2D.new()
		_ring.name = "CinematicRing"
		_ring.closed = true
		_ring.width = 1.0
		_ring.z_index = 3
		_ring.visible = false
		var points := PackedVector2Array()
		var radius: float = 18.0
		for i in range(25):
			var a: float = TAU * float(i) / 24.0
			points.append(Vector2(cos(a), sin(a)) * radius)
		_ring.points = points
		world_root.add_child(_ring)
	_pos = _screen_centre()

func _screen_centre() -> Vector2:
	if track != null:
		return track.size * 0.5
	return Vector2(960.0, 540.0)

func enter(kart: Kart) -> void:
	if kart == null:
		return
	_target = kart
	if not _active:
		_active = true
		_enter_time_ms = Time.get_ticks_msec()
		_zoom_target = _cfg_zoom()
		emit_signal("mode_changed", true, kart)
	else:
		emit_signal("mode_changed", true, kart)

func exit() -> void:
	if not _active:
		return
	var dwell: float = float(Time.get_ticks_msec() - _enter_time_ms) / 1000.0
	print("Cinematic dwell: %.2f s" % dwell)
	_active = false
	_target = null
	_zoom_target = 1.0
	_exit_t = 0.0
	_exit_from_pos = _pos
	_exit_from_zoom = _zoom
	emit_signal("mode_changed", false, null)

func focus(karts: Array) -> void:
	if karts.is_empty():
		exit()
		return
	var kart := karts[0] as Kart
	if kart == null:
		exit()
		return
	if _active:
		_target = kart
		emit_signal("mode_changed", true, kart)
	else:
		enter(kart)

func cycle(step: int) -> void:
	if not _active:
		return
	var sim: RaceSimulator = _simulator()
	if sim == null or sim.karts.is_empty():
		return
	var current_index: int = sim.karts.find(_target)
	var next_index: int = 0
	if current_index >= 0:
		next_index = (current_index + step) % sim.karts.size()
		if next_index < 0:
			next_index += sim.karts.size()
	var kart := sim.karts[next_index] as Kart
	enter(kart)

func reset_to_identity() -> void:
	_active = false
	_target = null
	_zoom = 1.0
	_zoom_target = 1.0
	_exit_t = 1.0
	_pos = _screen_centre()
	if world_root != null and is_instance_valid(world_root):
		world_root.scale = Vector2.ONE
		world_root.position = Vector2.ZERO
	if _ring != null and is_instance_valid(_ring):
		_ring.visible = false

func is_active() -> bool:
	return _active

func _simulator() -> RaceSimulator:
	if track == null:
		return null
	return track.get("simulator") as RaceSimulator

func _menu_visible() -> bool:
	if track == null:
		return false
	if track.has_method("_menu_visible"):
		return bool(track.call("_menu_visible"))
	var menu: Variant = track.get("_upgrades_menu")
	if menu is Control:
		return (menu as Control).visible
	return false

func _process(delta: float) -> void:
	if world_root == null or track == null:
		return

	var menu_visible: bool = _menu_visible()
	_suspended = menu_visible

	var sim: RaceSimulator = _simulator()
	var time_scale: float = 1.0
	if sim != null:
		time_scale = maxf(sim.time_scale, 0.01)

	var centre: Vector2 = _screen_centre()

	# Validate target while active.
	if _active:
		if _target == null or not is_instance_valid(_target) or sim == null or not sim.karts.has(_target):
			exit()

	if _active:
		if not _suspended:
			# Zoom toward target using enter/exit time.
			_zoom_target = _cfg_zoom()
			var ramp_time: float = _cfg_enter_time() if _zoom_target > _zoom else _cfg_exit_time()
			_zoom = move_toward(_zoom, _zoom_target, (1.0 / ramp_time) * delta)

			# Exponential smoothing of _pos, time constant scaled by time_scale.
			var tau: float = _cfg_smoothing_time() / time_scale
			var desired: Vector2 = _target.position
			var vel_len: float = 0.0
			if _target != null:
				vel_len = _target.velocity.length()
			var lookahead: float = clampf(vel_len * time_scale * _cfg_lookahead_factor(), 0.0, _cfg_lookahead_max())
			if vel_len > 0.001 and _target != null:
				desired += _target.velocity.normalized() * lookahead
			var alpha: float = 1.0 - exp(-delta / tau)
			_pos = _pos.lerp(desired, alpha)
	else:
		# Inactive: ease _pos to screen centre and zoom to 1 over exit time.
		if not _suspended:
			_zoom_target = 1.0
			if _exit_t < 1.0:
				_exit_t = minf(1.0, _exit_t + delta / _cfg_exit_time())
			if _exit_t >= 1.0:
				_pos = centre
				_zoom = 1.0
			else:
				var eased: float = smoothstep(0.0, 1.0, _exit_t)
				_pos = _exit_from_pos.lerp(centre, eased)
				_zoom = lerpf(_exit_from_zoom, 1.0, eased)

	# Apply transform to world_root.
	var fully_inactive: bool = (not _active) and absf(_zoom - 1.0) < 0.001 and _pos.distance_to(centre) < 0.5
	if fully_inactive:
		world_root.scale = Vector2.ONE
		world_root.position = Vector2.ZERO
	else:
		world_root.scale = Vector2.ONE * _zoom
		world_root.position = (centre - _pos * _zoom).round()

	# Ring update.
	if _ring != null and is_instance_valid(_ring):
		if _active and _target != null and is_instance_valid(_target):
			_ring.visible = true
			_ring.position = _target.position
			var accent: Color = Color.WHITE
			if _target.vehicle_class != null:
				accent = _target.vehicle_class.tint_color
			_ring.default_color = accent
		else:
			_ring.visible = false
