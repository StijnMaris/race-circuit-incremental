extends Control

signal LapComplete(laps_just_completed: int)

const PIT_SPAWN_INTERVAL: float = 0.7
# A queued pit spawn waits until no kart is this close (px) to the spawn point.
const PIT_SPAWN_CLEAR_DISTANCE: float = 40.0
# Internal viewport is 1920x1080; authored track curves/images were
# made for 1152x648, so the track world scales by 5/3 (via the
# Path2D transform and these widths). Each artwork's road is a
# different pixel width, so kart sprite size is per-track
# (trackCarScales) to keep car-vs-road proportions similar.
const TRACK_WORLD_SCALE: float = 5.0 / 3.0
const KART_SCENE: PackedScene = preload("res://Scenes/Kart.tscn")
const VEHICLE_CLASS_PATHS: Array = [
	"res://Resources/Vehicles/JunkKart.tres",
	"res://Resources/Vehicles/RentalKart.tres",
	"res://Resources/Vehicles/SportKart.tres",
	"res://Resources/Vehicles/SuperKart.tres",
	"res://Resources/Vehicles/GTCar.tres",
	"res://Resources/Vehicles/FormulaCar.tres",
	"res://Resources/Vehicles/MP4_4.tres",
]

const DEFAULT_SPAWN_CLASS: StringName = &"JunkKart"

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
# Per-track pit lane geometry (index = track index; Mugello = 0). Missing
# or negative entries fall back to the generic value (lane starts at the
# start line, CircuitBuilder offset/exit, box at the lane start).
#  - trackPitEntryDistance: px BEFORE the start line where the lane starts.
#  - trackPitLaneOffset: lateral offset of the pit lane.
#  - trackPitExitDistance: px AFTER the start line where the exit ramp ends.
#  - trackPitBoxDistance: px along the lane from the lane start to the pit box.
#  - trackPitBoxOffset: lateral offset of the pit box (karts slide off the
#    lane into it); negative = on the lane.
#  - trackPitEntryRampLength / trackPitExitRampLength: px length of the
#    turn-off / merge ramps; negative = automatic slope.
@export var trackPitEntryDistance: Array[float] = []
@export var trackPitLaneOffset: Array[float] = []
@export var trackPitExitDistance: Array[float] = []
@export var trackPitBoxDistance: Array[float] = []
@export var trackPitBoxOffset: Array[float] = []
@export var trackPitEntryRampLength: Array[float] = []
@export var trackPitExitRampLength: Array[float] = []
var simulator: RaceSimulator
var debug_drawer: TrackDebugDrawer
var procedural_renderer: ProceduralTrackRenderer
var world_root: Node2D
var world_track_image: TextureRect
var cinematic_camera: CinematicCamera
var _track_background: Control
var _background_texture: Texture2D = null
var _current_track_index: int = 0
var _procedural_active: bool = false
var _upgrades_menu: Control = null
# Generic pit values from CircuitBuilder for the authored circuit, used
# when a per-track export is negative/missing, and the effective values
# last pushed to the simulator (for cheap live-tuning change detection).
var _generic_pit_lane_offset: float = 54.0
var _generic_pit_exit_distance: float = 180.0
var _applied_pit: Dictionary = {}
var _pending_pit_spawn_classes: Array[StringName] = []
var _pit_spawn_cooldown: float = 0.0
var track_path: Path2D
var vehicle_classes: Array[VehicleClassData] = []

var _base_speed_bonus: float = 0.0
var _global_speed_multiplier: float = 1.0
# Per-vehicle-class pace multipliers (StringName classId -> float, 1.0 = stock),
# set by the class upgrade signals and written onto each kart's own
# *_multiplier fields so RaceSimulator's _eff_* helpers read them.
var _class_speed_multipliers: Dictionary = {}
var _class_acceleration_multipliers: Dictionary = {}
var _class_braking_multipliers: Dictionary = {}
var _class_grip_multipliers: Dictionary = {}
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
	if _track_background != null:
		_track_background.focus_mode = Control.FOCUS_NONE
	if _track_background is TextureButton:
		_background_texture = (_track_background as TextureButton).texture_normal
	if get_parent() != null:
		_upgrades_menu = get_parent().get_node_or_null("UpgradesMenu") as Control

	world_root = Node2D.new()
	world_root.name = "WorldRoot"
	add_child(world_root)
	# Authored track photo lives inside world_root (first child, below Path2D,
	# renderer and karts) so it zooms/moves with the follow camera.
	world_track_image = TextureRect.new()
	world_track_image.name = "WorldTrackImage"
	world_track_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _track_background != null:
		world_track_image.position = _track_background.position
		world_track_image.size = _track_background.size
	else:
		world_track_image.size = Vector2(1920, 1080)
	world_track_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	world_track_image.stretch_mode = TextureRect.STRETCH_SCALE
	world_track_image.texture = _background_texture
	world_track_image.z_index = 0
	# Smooth (linear) filtering so the upscaled photo looks soft instead of
	# blocky when the follow camera zooms in (user choice, 2026-12-19).
	world_track_image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	world_root.add_child(world_track_image)
	world_root.move_child(world_track_image, 0)
	if track_path != null:
		track_path.reparent(world_root, true)

	if trackPathFollow2D != null and track_path != null and trackPathFollow2D.get_parent() == track_path:
		track_path.remove_child(trackPathFollow2D)
		trackPathFollow2D.queue_free()

	for path in VEHICLE_CLASS_PATHS:
		var preset := load(path) as VehicleClassData
		if preset != null:
			vehicle_classes.append(preset)

	procedural_renderer = ProceduralTrackRenderer.new()
	procedural_renderer.visible = false
	world_root.add_child(procedural_renderer)

	simulator = RaceSimulator.new()
	world_root.add_child(simulator)
	# Pitstop tuning (fuel tank laps, tyre life, service times, ...) comes from
	# ConfigData; RaceSimulator falls back to its DEFAULT_* constants when null.
	simulator.config_data = configData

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
	world_root.add_child(debug_drawer)

	cinematic_camera = CinematicCamera.new()
	add_child(cinematic_camera)
	cinematic_camera.setup(world_root, self, configData)

	GameEvents.IncreaseCarAmount.connect(OnIncreaseCarAmount)
	GameEvents.IncreaseCarAmountForClass.connect(OnIncreaseCarAmountForClass)
	GameEvents.IncreaseCarBaseSpeed.connect(OnIncreaseCarBaseSpeed)
	GameEvents.IncreaseCarSpeedMultipier.connect(OnIncreaseCarSpeedMultipier)
	GameEvents.IncreaseClassSpeedMultiplier.connect(OnIncreaseClassSpeedMultiplier)
	GameEvents.IncreaseClassAccelerationMultiplier.connect(OnIncreaseClassAccelerationMultiplier)
	GameEvents.IncreaseClassBrakingMultiplier.connect(OnIncreaseClassBrakingMultiplier)
	GameEvents.IncreaseClassGripMultiplier.connect(OnIncreaseClassGripMultiplier)
	GameEvents.LapCompleted.connect(_on_kart_lap_completed)

	# The starting kart rolls out of the pit lane like every bought kart.
	_spawn_kart(true)

# Known caveat: if the upgrades menu stays open a long time, a bought kart is
# silently delayed until it closes. A future "kart waiting in pits" indicator
# or max-delay spawn is a noted TBD in the plan; do not add UI here.
func _process(delta: float) -> void:
	if _pit_spawn_cooldown > 0.0:
		_pit_spawn_cooldown = maxf(0.0, _pit_spawn_cooldown - delta)
	_sync_pit_geometry()
	_try_spawn_pending()
	_update_boost(delta)


## Live tuning (inspector edits with F1 debug on): cheap equality check
## per frame; re-pushes the pit values to the simulator and redraws the
## debug overlay only when one of them changed. Procedural circuits
## always use the generic values, so they are left alone.
func _sync_pit_geometry() -> void:
	if simulator == null or _procedural_active or simulator.lap_length <= 0.0:
		return
	var pit: Dictionary = _pit_values_for_track(_current_track_index)
	if pit == _applied_pit:
		return
	simulator.set_pit_geometry(pit)
	_applied_pit = pit
	if debug_drawer != null:
		debug_drawer.queue_redraw()


## Per-track value at track_index, or fallback when missing / negative.
func _per_track(values: Array[float], track_index: int, fallback: float) -> float:
	if track_index >= 0 and track_index < values.size() and values[track_index] >= 0.0:
		return values[track_index]
	return fallback


## Effective pit values for a track, keyed like the circuit dictionary.
func _pit_values_for_track(track_index: int) -> Dictionary:
	var lane_offset: float = _per_track(trackPitLaneOffset, track_index, _generic_pit_lane_offset)
	return {
		"pit_entry_distance": _per_track(trackPitEntryDistance, track_index, 0.0),
		"pit_lane_offset": lane_offset,
		"pit_merge_distance": _per_track(trackPitExitDistance, track_index, _generic_pit_exit_distance),
		"pit_box_distance": _per_track(trackPitBoxDistance, track_index, 0.0),
		"pit_box_offset": _per_track(trackPitBoxOffset, track_index, lane_offset),
		"pit_entry_ramp_length": _per_track(trackPitEntryRampLength, track_index, 0.0),
		"pit_exit_ramp_length": _per_track(trackPitExitRampLength, track_index, 0.0),
	}


## Writes the effective per-track pit values into an authored circuit
## dictionary (procedural circuits keep the generic CircuitBuilder values).
func _apply_per_track_pit_values(circuit: Dictionary) -> void:
	circuit.merge(_pit_values_for_track(_current_track_index), true)


func _record_applied_pit_values(_circuit: Dictionary) -> void:
	if _procedural_active:
		_applied_pit = {}
		return
	_applied_pit = _pit_values_for_track(_current_track_index)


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
	# Boost is unavailable while the cinematic camera is active (design).
	var cinematic_active: bool = cinematic_camera != null and is_instance_valid(cinematic_camera) and cinematic_camera.is_active()
	if cinematic_active:
		_boost_held = false
	var max_multiplier: float = 1.0
	if configData != null:
		max_multiplier = maxf(1.0, float(configData.boost_max_multiplier))
	var boost_disabled: bool = _upgrades_menu_visible() or cinematic_active
	var target: float = max_multiplier if (_boost_held and not boost_disabled) else 1.0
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


func _settings_menu_visible() -> bool:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return false
	var menu := parent_node.get_node_or_null("SettingsMenu") as Control
	return menu != null and is_instance_valid(menu) and menu.visible


func _menu_visible() -> bool:
	return _upgrades_menu_visible() or _settings_menu_visible()


func _queue_pit_spawn(classId: StringName = &"") -> void:
	_pending_pit_spawn_classes.append(classId)
	_try_spawn_pending()


func _try_spawn_pending() -> void:
	if _pending_pit_spawn_classes.is_empty() or _pit_spawn_cooldown > 0.0 or _upgrades_menu_visible():
		return
	if not _pit_exit_clear():
		return
	var class_id: StringName = _pending_pit_spawn_classes.pop_front()
	_spawn_kart(true, class_id)
	_pit_spawn_cooldown = PIT_SPAWN_INTERVAL


## True when no kart is within PIT_SPAWN_CLEAR_DISTANCE of the pit-lane
## spawn point. Spawning on top of a kart that is still pulling away
## bumped it sideways off the start (measured 2026-12-19,
## Tests/diag_backwards.tscn), so queued spawns wait for a clear spot.
func _pit_exit_clear() -> bool:
	if simulator == null:
		return true
	var spawn_slice: TrackSlice = simulator.get_slice_at_distance(simulator.pit_box_distance_along_track())
	if spawn_slice == null:
		return true
	var spawn_pos: Vector2 = spawn_slice.get_world_pos(simulator.pit_box_offset)
	for kart in simulator.karts:
		if kart != null and kart.position.distance_to(spawn_pos) < PIT_SPAWN_CLEAR_DISTANCE:
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if event.is_action_pressed("ui_cancel"):
		if cinematic_camera != null and cinematic_camera.is_active() and not _upgrades_menu_visible() and not _settings_menu_visible():
			cinematic_camera.exit()
			get_viewport().set_input_as_handled()
		return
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
			simulator.set_mistakes_enabled(not simulator.mistakes_enabled)
			prints("Mistakes: ", "on" if simulator.mistakes_enabled else "off")
	elif key_event.keycode == KEY_F6:
		if simulator != null:
			simulator.set_overtaking_enabled(not simulator.overtaking_enabled)
			prints("Overtaking: ", "on" if simulator.overtaking_enabled else "off")
	elif key_event.keycode == KEY_F3:
		if cinematic_camera != null:
			if cinematic_camera.is_active():
				cinematic_camera.exit()
			cinematic_camera.reset_to_identity()
		var procedural_ok: bool = _apply_new_procedural_circuit(randi())
		if not procedural_ok:
			_apply_circuit(_build_current_authored_circuit(), false)
			_reset_karts_on_current_circuit()
	elif key_event.keycode == KEY_C:
		if not _menu_visible() and simulator != null and simulator.karts.size() > 0:
			if cinematic_camera != null and cinematic_camera.is_active():
				cinematic_camera.exit()
			elif cinematic_camera != null:
				cinematic_camera.enter(simulator.karts[0])


func _input(event: InputEvent) -> void:
	var tab_event := event as InputEventKey
	if tab_event != null and tab_event.pressed and not tab_event.echo and tab_event.keycode == KEY_TAB:
		if cinematic_camera != null and cinematic_camera.is_active() and not _menu_visible():
			cinematic_camera.cycle(1)
			get_viewport().set_input_as_handled()
			return
	if _menu_visible():
		return
	var viewport := get_viewport()
	if viewport != null:
		var hovered: Control = viewport.gui_get_hovered_control() as Control
		# The full-screen boost button always sits under the cursor, but it
		# must not block camera picking on the track beneath it.
		if hovered != null and hovered != _track_background:
			return
	var mouse_event := event as InputEventMouseButton
	if mouse_event == null:
		return
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return
	if world_root == null:
		return
	var world_pos: Vector2 = world_root.to_local(mouse_event.position)
	# Null-guard simulator
	if simulator == null:
		return
	var radius: float = 30.0
	if configData != null:
		radius = float(configData.cinematic_pick_radius)
	# Find nearest kart within radius; tie-break by distance then index.
	var best_kart: Kart = null
	var best_dist: float = INF
	var karts: Array = simulator.karts
	for i in range(karts.size()):
		var kart := karts[i] as Kart
		if kart == null or not is_instance_valid(kart):
			continue
		var d: float = world_pos.distance_to(kart.position)
		if d <= radius and d < best_dist:
			best_dist = d
			best_kart = kart
	if best_kart != null:
		if cinematic_camera == null:
			return
		if not cinematic_camera.is_active():
			cinematic_camera.enter(best_kart)
		else:
			cinematic_camera.focus([best_kart])
		if viewport != null:
			viewport.set_input_as_handled()
		return
	if cinematic_camera != null and cinematic_camera.is_active():
		cinematic_camera.exit()
		if viewport != null:
			viewport.set_input_as_handled()


func _spawn_kart(from_pit: bool, class_id: StringName = &"") -> Kart:
	if simulator == null:
		return null
	var kart := KART_SCENE.instantiate() as Kart
	if kart == null:
		return null
	var preset: VehicleClassData = null
	if class_id == &"":
		class_id = DEFAULT_SPAWN_CLASS
	preset = _preset_for_class(class_id)
	if preset == null and not vehicle_classes.is_empty():
		preset = vehicle_classes[0]
	if preset != null:
		kart.apply_vehicle_class(preset)
		_apply_global_speed_to(kart)
	if from_pit:
		kart.distance_along_track = simulator.pit_box_distance_along_track()
		kart.lateral_offset = simulator.pit_box_offset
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
	# New karts start with full gauges (no spawn variance): apply_vehicle_class
	# rolls a little fuel off, so reset after the final call above.
	kart.reset_gauges()
	_apply_class_pace_to(kart)
	kart.boost_multiplier = _current_boost_multiplier
	return kart


func _preset_for_class(class_id: StringName) -> VehicleClassData:
	for vehicle_class in vehicle_classes:
		if vehicle_class != null and vehicle_class.class_id == class_id:
			return vehicle_class
	return null


func _place_kart_at_guide(kart: Kart) -> void:
	if simulator == null or kart == null:
		return
	var slice := simulator.get_slice_at_distance(kart.distance_along_track)
	if slice == null:
		return
	# Simulator sits under WorldRoot, which is identity while building/placing,
	# so local coords match slice world positions.
	kart.position = slice.get_world_pos(kart.lateral_offset)
	kart.heading = slice.forward.angle()
	kart.rotation = kart.heading
	kart.velocity = Vector2.ZERO
	kart.guide_world_pos = kart.position
	kart.current_slice_index = slice.index
	# Body starts exactly on the guide, so its own track position matches
	# (the body pursuit point is measured from it on the very first tick).
	kart.body_distance_along_track = fposmod(kart.distance_along_track, simulator.lap_length) if simulator.lap_length > 0.0 else kart.distance_along_track
	kart.body_lateral_offset = kart.lateral_offset


func _build_current_authored_circuit() -> Dictionary:
	if track_path == null:
		return {"slices": [], "lap_length": 0.0}
	# All three authored curves are centre lines traced from their
	# background images (Mugello's was re-traced from the paint after
	# the old hand-authored racing line sat off the road centre), so
	# they keep this flag false. The builder's racing-line centre
	# derivation stays available for any future authored racing-line
	# curve, but no current track uses it.
	var curve_is_racing_line: bool = true
	if _current_track_index < trackCurveIsRacingLine.size():
		curve_is_racing_line = trackCurveIsRacingLine[_current_track_index]
	# The simulator road (widths above) is deliberately wider than
	# the paint, so the painted half-width is passed separately as
	# the lane edge: the outer cruise lanes then stay inset from
	# the painted edge by at least half the biggest car's width
	# instead of sitting on it (see CircuitBuilder._compute_paths).
	var painted_half_width: float = -1.0
	if _current_track_index < trackVisualHalfWidths.size():
		painted_half_width = trackVisualHalfWidths[_current_track_index]
	var circuit: Dictionary = CircuitBuilder.build_from_curve(track_path.curve, 10.0, 22.0 * TRACK_WORLD_SCALE, 22.0 * TRACK_WORLD_SCALE, track_path.global_transform, curve_is_racing_line, true, painted_half_width, painted_half_width, _largest_vehicle_half_width())
	# Remember CircuitBuilder's generic values, then apply the per-track
	# pit lane exports (negative/missing entries keep the generic value).
	_generic_pit_lane_offset = float(circuit.get("pit_lane_offset", 54.0))
	_generic_pit_exit_distance = float(circuit.get("pit_merge_distance", 180.0))
	_apply_per_track_pit_values(circuit)
	return circuit


func _apply_circuit(circuit: Dictionary, procedural: bool) -> void:
	if simulator == null:
		return
	_procedural_active = procedural
	simulator.set_circuit(circuit)
	_record_applied_pit_values(circuit)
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
		if world_track_image != null:
			world_track_image.visible = false
	else:
		if procedural_renderer != null:
			procedural_renderer.visible = false
			procedural_renderer.clear_circuit()
		if _track_background != null:
			# Photo is drawn by world_track_image (zooms with the camera); the
			# button stays visible but transparent so it still takes boost holds.
			_track_background.visible = true
			_track_background.modulate = Color(1, 1, 1, 0)
			if _track_background is TextureButton:
				(_track_background as TextureButton).texture_normal = _background_texture
		if world_track_image != null:
			world_track_image.texture = _background_texture
			world_track_image.visible = true


func _apply_new_procedural_circuit(seed_val: int) -> bool:
	var generated_circuit: Dictionary = CircuitGenerator.generate_circuit(seed_val)
	if not bool(generated_circuit.get("valid", false)):
		prints("Procedural circuit invalid for seed ", seed_val, " retrying once")
		generated_circuit = CircuitGenerator.generate_circuit(seed_val + 1)
	if not bool(generated_circuit.get("valid", false)):
		push_warning("Procedural circuit invalid for seed " + str(seed_val) + " and retry " + str(seed_val + 1) + "; not applying it")
		return false
	var procedural_transform := Transform2D.IDENTITY.scaled(Vector2(TRACK_WORLD_SCALE, TRACK_WORLD_SCALE))
	# No painted edge on generated circuits (negative = slice widths);
	# the biggest-car inset still applies against the simulator edge.
	var built: Dictionary = CircuitBuilder.build_from_curve(generated_circuit["curve"], 10.0, float(generated_circuit["width_left"]) * TRACK_WORLD_SCALE, float(generated_circuit["width_right"]) * TRACK_WORLD_SCALE, procedural_transform, false, true, -1.0, -1.0, _largest_vehicle_half_width())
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
		kart.lateral_offset = simulator.cruise_line_v(kart, kart.distance_along_track) if starting_slice != null else 0.0
		kart.target_v = kart.lateral_offset
		kart.state = GameEnums.GuideState.CRUISE
		kart.laps_completed = 0
		kart.velocity = Vector2.ZERO
		# A fresh circuit restarts the race, so fuel/tyres/pit jobs reset too.
		kart.reset_gauges()
		_place_kart_at_guide(kart)


func _current_car_scale() -> float:
	if _current_track_index < trackCarScales.size():
		return trackCarScales[_current_track_index]
	return 0.05


## Half the biggest vehicle's width in world px: the largest class
## body_width / 2 (the half-width RaceSimulator._kart_width uses)
## scaled to this track's car size, matching simulator.kart_width_scale.
## Computed from the track scale directly because circuits are built
## in _ready before kart_width_scale is assigned. Falls back to a
## half-width of 8 (RaceSimulator.FALLBACK_KART_WIDTH / 2) before
## classes load.
func _largest_vehicle_half_width() -> float:
	var largest_half_width: float = 8.0
	for vehicle_class in vehicle_classes:
		largest_half_width = maxf(largest_half_width, vehicle_class.body_width * 0.5)
	return largest_half_width * _current_car_scale() / 0.05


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


## Writes the stored per-class pace multipliers onto one kart. The kart's
## own *_multiplier fields are what RaceSimulator._eff_* reads, so this is
## the only place class multipliers need to land.
func _apply_class_pace_to(kart: Kart) -> void:
	if kart == null or kart.vehicle_class == null:
		return
	var class_id: StringName = kart.vehicle_class.class_id
	kart.speed_multiplier = float(_class_speed_multipliers.get(class_id, 1.0))
	kart.acceleration_multiplier = float(_class_acceleration_multipliers.get(class_id, 1.0))
	kart.braking_multiplier = float(_class_braking_multipliers.get(class_id, 1.0))
	kart.grip_multiplier = float(_class_grip_multipliers.get(class_id, 1.0))


func OnIncreaseCarAmount(amount: int) -> void:
	for i in range(amount):
		_queue_pit_spawn(DEFAULT_SPAWN_CLASS)


func OnIncreaseCarAmountForClass(amount: int, classId: StringName) -> void:
	for i in range(amount):
		_queue_pit_spawn(classId)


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


func OnIncreaseClassSpeedMultiplier(amount: float, classId: StringName) -> void:
	_class_speed_multipliers[classId] = float(_class_speed_multipliers.get(classId, 1.0)) * (1.0 + amount)
	if simulator == null:
		return
	for kart in simulator.karts:
		if kart != null and kart.vehicle_class != null and kart.vehicle_class.class_id == classId:
			_apply_class_pace_to(kart)


func OnIncreaseClassAccelerationMultiplier(amount: float, classId: StringName) -> void:
	_class_acceleration_multipliers[classId] = float(_class_acceleration_multipliers.get(classId, 1.0)) * (1.0 + amount)
	if simulator == null:
		return
	for kart in simulator.karts:
		if kart != null and kart.vehicle_class != null and kart.vehicle_class.class_id == classId:
			_apply_class_pace_to(kart)


func OnIncreaseClassBrakingMultiplier(amount: float, classId: StringName) -> void:
	_class_braking_multipliers[classId] = float(_class_braking_multipliers.get(classId, 1.0)) * (1.0 + amount)
	if simulator == null:
		return
	for kart in simulator.karts:
		if kart != null and kart.vehicle_class != null and kart.vehicle_class.class_id == classId:
			_apply_class_pace_to(kart)


func OnIncreaseClassGripMultiplier(amount: float, classId: StringName) -> void:
	_class_grip_multipliers[classId] = float(_class_grip_multipliers.get(classId, 1.0)) * (1.0 + amount)
	if simulator == null:
		return
	for kart in simulator.karts:
		if kart != null and kart.vehicle_class != null and kart.vehicle_class.class_id == classId:
			_apply_class_pace_to(kart)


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
	# Authored build reads track_path.global_transform: must run at identity.
	if cinematic_camera != null and is_instance_valid(cinematic_camera):
		if cinematic_camera.is_active():
			cinematic_camera.exit()
		cinematic_camera.reset_to_identity()
	if track_path != null:
		track_path.curve = trackCurves[track_index]
	_background_texture = trackTextures[track_index]
	_update_switch_track_button_text()
	_apply_current_car_scale_to_all()
	_apply_circuit(_build_current_authored_circuit(), false)
	_reset_karts_on_current_circuit()
	prints("Track switched to: ", trackNames[track_index])


func _update_switch_track_button_text() -> void:
	# Player-hidden/dev-only: SwitchTrackButton is visible = false in track.tscn
	# (track switching is via F3). Keep the node, its pressed handler and this
	# text update so the smoke test's track_switch text assertions still pass.
	if switchTrackButton != null and _current_track_index < trackNames.size():
		switchTrackButton.text = "Track: %s >" % trackNames[_current_track_index]
