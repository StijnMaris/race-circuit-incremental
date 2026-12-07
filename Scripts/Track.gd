extends Control

signal LapComplete(laps_just_completed: int)

const PIT_SPAWN_INTERVAL: float = 0.7
# Internal viewport is 1920x1080; authored track curves/images were
# made for 1152x648, so the track world scales by 5/3 (via the
# Path2D transform and these widths). Each artwork's road is a
# different pixel width, so kart sprite size is per-track
# (trackCarScales) to keep car-vs-road proportions similar.
const TRACK_WORLD_SCALE: float = 5.0 / 3.0
const KART_SCENE: PackedScene = preload("res://Scenes/Kart.tscn")
const VEHICLE_CLASS_PATHS: Array = [
	"res://Resources/Vehicles/RentalKart.tres",
	"res://Resources/Vehicles/SportKart.tres",
	"res://Resources/Vehicles/GTCar.tres",
	"res://Resources/Vehicles/FormulaCar.tres",
]

# Legacy wiring used solely to find the Path2D; the node itself is freed in _ready.
@export var trackPathFollow2D: PathFollow2D
@export var configData: ConfigData
@export var use_procedural_circuit: bool = false
@export var switchTrackButton: Button
@export var trackNames: PackedStringArray
@export var trackTextures: Array[Texture2D]
@export var trackCurves: Array[Curve2D]
@export var trackCurveIsRacingLine: Array[bool]
@export var trackCarScales: Array[float]
@export var trackVisualHalfWidths: Array[float]

var simulator: RaceSimulator
var debug_drawer: TrackDebugDrawer
var procedural_renderer: ProceduralTrackRenderer
var _track_background: Control
var _background_texture: Texture2D = null
var _current_track_index: int = 0
var _procedural_active: bool = false
var _upgrades_menu: Control = null
var _pending_pit_spawns: int = 0
var _pit_spawn_cooldown: float = 0.0
var track_path: Path2D
var vehicle_classes: Array[VehicleClassData] = []

var _base_speed_bonus: float = 0.0
var _global_speed_multiplier: float = 1.0
var _boost_held: bool = false
var _current_boost_multiplier: float = 1.0
var _speed_step: int = 0


func _ready() -> void:
	if trackPathFollow2D != null:
		track_path = trackPathFollow2D.get_parent() as Path2D
	if track_path == null:
		track_path = get_node("TextureButton/Path2D") as Path2D
	if track_path != null:
		_track_background = track_path.get_parent() as Control
	if _track_background is TextureButton:
		_background_texture = (_track_background as TextureButton).texture_normal
	if get_parent() != null:
		_upgrades_menu = get_parent().get_node_or_null("UpgradesMenu") as Control

	if trackPathFollow2D != null and track_path != null and trackPathFollow2D.get_parent() == track_path:
		track_path.remove_child(trackPathFollow2D)
		trackPathFollow2D.queue_free()

	for path in VEHICLE_CLASS_PATHS:
		var preset := load(path) as VehicleClassData
		if preset != null:
			vehicle_classes.append(preset)

	procedural_renderer = ProceduralTrackRenderer.new()
	procedural_renderer.visible = false
	add_child(procedural_renderer)

	simulator = RaceSimulator.new()
	add_child(simulator)

	if use_procedural_circuit:
		var procedural_ok: bool = _apply_new_procedural_circuit(randi())
		if not procedural_ok:
			_apply_circuit(_build_current_authored_circuit(), false)
	else:
		_apply_circuit(_build_current_authored_circuit(), false)

	_update_switch_track_button_text()
	_apply_current_car_scale_to_all()

	debug_drawer = TrackDebugDrawer.new()
	debug_drawer.set_simulator(simulator)
	_apply_visual_half_width()
	debug_drawer.visible = false
	add_child(debug_drawer)

	GameEvents.IncreaseCarAmount.connect(OnIncreaseCarAmount)
	GameEvents.IncreaseCarBaseSpeed.connect(OnIncreaseCarBaseSpeed)
	GameEvents.IncreaseCarSpeedMultipier.connect(OnIncreaseCarSpeedMultipier)
	GameEvents.LapCompleted.connect(_on_kart_lap_completed)

	_spawn_kart(false)


# Known caveat: if the upgrades menu stays open a long time, a bought kart is
# silently delayed until it closes. A future "kart waiting in pits" indicator
# or max-delay spawn is a noted TBD in the plan; do not add UI here.
func _process(delta: float) -> void:
	if _pit_spawn_cooldown > 0.0:
		_pit_spawn_cooldown = maxf(0.0, _pit_spawn_cooldown - delta)
	_try_spawn_pending()
	_update_boost(delta)


## Hold-to-boost: while the player holds the track button, the boost
## multiplier spools up to ConfigData.boost_max_multiplier (boost_spool_time
## seconds to full); releasing fades it back to 1.0 over boost_release_time.
## The value is assigned absolutely to every kart each frame, never
## multiplied/divided, so karts spawned mid-boost join at the current
## level and releasing can never leave a kart stuck below 1.0. Holding
## through a corner is risky (see RaceSimulator._boost_risk_chance_per_sec).
func _update_boost(delta: float) -> void:
	# _boost_held is driven by the track button's button_down/button_up
	# signals (OnBoostButtonDown/OnBoostButtonUp, wired in track.tscn).
	var max_multiplier: float = 1.0
	if configData != null:
		max_multiplier = maxf(1.0, float(configData.boost_max_multiplier))
	var target: float = max_multiplier if _boost_held and not _upgrades_menu_visible() else 1.0
	if delta > 0.0:
		var spool_time: float = maxf(0.01, float(configData.boost_spool_time)) if configData != null else 0.6
		var release_time: float = maxf(0.01, float(configData.boost_release_time)) if configData != null else 0.35
		var ramp_time: float = spool_time if target > _current_boost_multiplier else release_time
		var rate: float = (max_multiplier - 1.0) / ramp_time
		_current_boost_multiplier = move_toward(_current_boost_multiplier, target, rate * delta)
	if simulator != null:
		for kart in simulator.karts:
			kart.boost_multiplier = _current_boost_multiplier


func _upgrades_menu_visible() -> bool:
	return _upgrades_menu != null and is_instance_valid(_upgrades_menu) and _upgrades_menu.visible


func _queue_pit_spawn() -> void:
	_pending_pit_spawns += 1
	_try_spawn_pending()


func _try_spawn_pending() -> void:
	if _pending_pit_spawns <= 0 or _pit_spawn_cooldown > 0.0 or _upgrades_menu_visible():
		return
	_pending_pit_spawns -= 1
	_spawn_kart(true)
	_pit_spawn_cooldown = PIT_SPAWN_INTERVAL


func _unhandled_input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_F1:
		if debug_drawer != null:
			debug_drawer.visible = !debug_drawer.visible
			if debug_drawer.visible:
				debug_drawer.queue_redraw()
	elif key_event.keycode == KEY_F2:
		if simulator != null:
			_speed_step = (_speed_step + 1) % 3
			match _speed_step:
				0:
					simulator.time_scale = 1.0
				1:
					simulator.time_scale = 2.0
				2:
					simulator.time_scale = 4.0
			prints("Sim speed: ", simulator.time_scale, "x")
	elif key_event.keycode == KEY_F5:
		if simulator != null:
			simulator.set_events_enabled(not simulator.events_enabled)
			prints("Events: ", "on" if simulator.events_enabled else "off")
	elif key_event.keycode == KEY_F3:
		var procedural_ok: bool = _apply_new_procedural_circuit(randi())
		if not procedural_ok:
			_apply_circuit(_build_current_authored_circuit(), false)
			_reset_karts_on_current_circuit()


func _spawn_kart(from_pit: bool) -> Kart:
	if simulator == null:
		return null
	var kart := KART_SCENE.instantiate() as Kart
	if kart == null:
		return null
	var preset: VehicleClassData = vehicle_classes[simulator.karts.size() % vehicle_classes.size()] if not vehicle_classes.is_empty() else null
	if preset != null:
		kart.apply_vehicle_class(preset)
		_apply_global_speed_to(kart)
	if from_pit:
		kart.distance_along_track = 0.0
		kart.lateral_offset = simulator.pit_lane_offset
		kart.target_v = kart.lateral_offset
		kart.state = GameEnums.GuideState.PIT_EXIT
	else:
		kart.distance_along_track = -30.0 * float(simulator.karts.size())
		kart.state = GameEnums.GuideState.CRUISE
	_place_kart_at_guide(kart)
	kart.z_index = 2
	simulator.add_kart(kart)
	_apply_car_scale(kart)
	if preset != null:
		# Kart._ready() re-applies the raw class stats on entering the tree,
		# which would wipe the global speed recompute above, so redo it.
		kart.apply_vehicle_class(preset)
		_apply_global_speed_to(kart)
	kart.boost_multiplier = _current_boost_multiplier
	return kart


func _place_kart_at_guide(kart: Kart) -> void:
	if simulator == null or kart == null:
		return
	var slice := simulator.get_slice_at_distance(kart.distance_along_track)
	if slice == null:
		return
	# Simulator sits at the origin with identity transform as a child of
	# this Control at the origin, so local coords match slice world positions.
	kart.position = slice.get_world_pos(kart.lateral_offset)
	kart.heading = slice.forward.angle()
	kart.rotation = kart.heading
	kart.velocity = Vector2.ZERO
	kart.guide_world_pos = kart.position
	kart.current_slice_index = slice.index


func _build_current_authored_circuit() -> Dictionary:
	if track_path == null:
		return {"slices": [], "lap_length": 0.0}
	# Mugello's hand-authored Path2D is the ideal racing line, not the
	# centre line, so the builder derives the centre/edges from it.
	# The Spa/Silverstone curves were traced from their background
	# images as centre lines, so they keep this flag false.
	var curve_is_racing_line: bool = true
	if _current_track_index < trackCurveIsRacingLine.size():
		curve_is_racing_line = trackCurveIsRacingLine[_current_track_index]
	return CircuitBuilder.build_from_curve(track_path.curve, 10.0, 22.0 * TRACK_WORLD_SCALE, 22.0 * TRACK_WORLD_SCALE, track_path.global_transform, curve_is_racing_line)


func _apply_circuit(circuit: Dictionary, procedural: bool) -> void:
	if simulator == null:
		return
	_procedural_active = procedural
	simulator.set_circuit(circuit)
	_apply_visual_half_width()
	if procedural:
		var typed_slices: Array[TrackSlice] = []
		var raw_slices: Array = circuit.get("slices", [])
		for entry in raw_slices:
			if entry is TrackSlice:
				typed_slices.append(entry as TrackSlice)
		if procedural_renderer != null:
			procedural_renderer.set_circuit_data(typed_slices, float(circuit.get("pit_lane_offset", 54.0)), float(circuit.get("pit_merge_distance", 180.0)))
			procedural_renderer.visible = true
		if _track_background != null:
			# Invisible-but-present button still receives holds -> the
			# hold-to-boost works over the procedural renderer.
			# The renderer is a Node2D under this Control; Control gui input
			# happens in the viewport gui phase regardless of Node2D drawing,
			# and procedural_renderer (Node2D, no gui input) does not consume
			# clicks over the button rect.
			_track_background.visible = true
			_track_background.modulate = Color(1, 1, 1, 0)
			if _track_background is TextureButton:
				(_track_background as TextureButton).texture_normal = null
	else:
		if procedural_renderer != null:
			procedural_renderer.visible = false
			procedural_renderer.clear_circuit()
		if _track_background != null:
			_track_background.visible = true
			_track_background.modulate = Color(1, 1, 1, 1)
			if _track_background is TextureButton:
				(_track_background as TextureButton).texture_normal = _background_texture


func _apply_new_procedural_circuit(seed_val: int) -> bool:
	var generated_circuit: Dictionary = CircuitGenerator.generate_circuit(seed_val)
	if not bool(generated_circuit.get("valid", false)):
		prints("Procedural circuit invalid for seed ", seed_val, " retrying once")
		generated_circuit = CircuitGenerator.generate_circuit(seed_val + 1)
	if not bool(generated_circuit.get("valid", false)):
		push_warning("Procedural circuit invalid for seed " + str(seed_val) + " and retry " + str(seed_val + 1) + "; not applying it")
		return false
	var procedural_transform := Transform2D.IDENTITY.scaled(Vector2(TRACK_WORLD_SCALE, TRACK_WORLD_SCALE))
	var built: Dictionary = CircuitBuilder.build_from_curve(generated_circuit["curve"], 10.0, float(generated_circuit["width_left"]) * TRACK_WORLD_SCALE, float(generated_circuit["width_right"]) * TRACK_WORLD_SCALE, procedural_transform)
	_apply_circuit(built, true)
	_reset_karts_on_current_circuit()
	prints("Procedural circuit ", seed_val, " lap=", int(built["lap_length"]))
	return true


func _reset_karts_on_current_circuit() -> void:
	if simulator == null:
		return
	for kart_index in range(simulator.karts.size()):
		var kart: Kart = simulator.karts[kart_index]
		if kart == null:
			continue
		kart.distance_along_track = -30.0 * float(kart_index)
		var starting_slice: TrackSlice = simulator.get_slice_at_distance(kart.distance_along_track)
		kart.lateral_offset = starting_slice.racing_line_v if starting_slice != null else 0.0
		kart.target_v = kart.lateral_offset
		kart.state = GameEnums.GuideState.CRUISE
		kart.laps_completed = 0
		kart.velocity = Vector2.ZERO
		_place_kart_at_guide(kart)


func _current_car_scale() -> float:
	if _current_track_index < trackCarScales.size():
		return trackCarScales[_current_track_index]
	return 0.05


func _apply_car_scale(kart: Kart) -> void:
	if kart == null or kart.sprite == null:
		return
	kart.sprite.scale = Vector2.ONE * _current_car_scale()


func _apply_current_car_scale_to_all() -> void:
	if simulator == null:
		return
	simulator.kart_width_scale = _current_car_scale() / 0.05
	for kart in simulator.karts:
		_apply_car_scale(kart)


func _apply_visual_half_width() -> void:
	if debug_drawer == null:
		return
	if _procedural_active or _current_track_index >= trackVisualHalfWidths.size():
		debug_drawer.visual_half_width = 0.0
	else:
		debug_drawer.visual_half_width = trackVisualHalfWidths[_current_track_index]


func _apply_global_speed_to(kart: Kart) -> void:
	if kart == null or kart.vehicle_class == null:
		return
	kart.top_speed = kart.vehicle_class.top_speed * _global_speed_multiplier + _base_speed_bonus


func OnIncreaseCarAmount(amount: int) -> void:
	for i in range(amount):
		_queue_pit_spawn()


func OnIncreaseCarBaseSpeed(amount: float) -> void:
	_base_speed_bonus += amount
	if simulator == null:
		return
	for kart in simulator.karts:
		_apply_global_speed_to(kart)


func OnIncreaseCarSpeedMultipier(amount: float) -> void:
	_global_speed_multiplier *= (1.0 + amount)
	if simulator == null:
		return
	for kart in simulator.karts:
		_apply_global_speed_to(kart)


func _on_kart_lap_completed(vehicle: Node2D) -> void:
	var kart := vehicle as Kart
	if kart != null:
		# One LapCompleted event = one lap just finished by this kart.
		# Emit that delta (1), not kart.laps_completed (the kart's running
		# total): forwarding the total made main's laps += Laps counter
		# grow 1, 3, 6, 10... instead of 1, 2, 3, 4...
		LapComplete.emit(1)


func OnBoostButtonDown() -> void:
	_boost_held = true


func OnBoostButtonUp() -> void:
	_boost_held = false


func OnSwitchTrackButtonPressed() -> void:
	if trackNames.is_empty() or trackTextures.is_empty() or trackCurves.is_empty():
		return
	_apply_track((_current_track_index + 1) % trackNames.size())


func _apply_track(track_index: int) -> void:
	if track_index < 0 or track_index >= trackNames.size():
		return
	if track_index >= trackTextures.size() or track_index >= trackCurves.size():
		return
	_current_track_index = track_index
	if track_path != null:
		track_path.curve = trackCurves[track_index]
	_background_texture = trackTextures[track_index]
	_update_switch_track_button_text()
	_apply_current_car_scale_to_all()
	_apply_circuit(_build_current_authored_circuit(), false)
	_reset_karts_on_current_circuit()
	prints("Track switched to: ", trackNames[track_index])


func _update_switch_track_button_text() -> void:
	if switchTrackButton != null and _current_track_index < trackNames.size():
		switchTrackButton.text = "Track: %s >" % trackNames[_current_track_index]
