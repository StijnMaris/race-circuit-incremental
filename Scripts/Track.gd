extends Control

signal LapComplete(laps_just_completed: int)

const PIT_SPAWN_INTERVAL: float = 0.7
const TAKE_TURNS_SECONDS: float = 5.0
const PIT_SPAWN_CLEAR_DISTANCE: float = 40.0
const TRACK_WORLD_SCALE: float = 5.0 / 3.0
const KART_SCENE: PackedScene = preload("res://Scenes/Kart.tscn")
const KART_TRACK_SCENE: PackedScene = preload("res://Scenes/KartTrack.tscn")
const CLUB_TRACK_SCENE: PackedScene = preload("res://Scenes/ClubTrack.tscn")
const KART_TRACK_CLASSES: Array[StringName] = [&"JunkKart", &"RentalKart", &"SportKart"]
const CLUB_TRACK_CLASSES: Array[StringName] = [&"SuperKart", &"MX5", &"S2000", &"GT4", &"Formula4"]
const KART_LEVEL: int = 0
const CLUB_LEVEL: int = 1
const GP_LEVEL: int = 2
const VEHICLE_CLASS_PATHS: Array = [
	"res://Resources/Vehicles/JunkKart.tres",
	"res://Resources/Vehicles/RentalKart.tres",
	"res://Resources/Vehicles/SportKart.tres",
	"res://Resources/Vehicles/SuperKart.tres",
	"res://Resources/Vehicles/MX5.tres",
	"res://Resources/Vehicles/S2000.tres",
	"res://Resources/Vehicles/GT4.tres",
	"res://Resources/Vehicles/GT3.tres",
	"res://Resources/Vehicles/Formula4.tres",
	"res://Resources/Vehicles/Formula2.tres",
	"res://Resources/Vehicles/MP4_4.tres",
	"res://Resources/Vehicles/Formula1.tres",
	"res://Resources/Vehicles/LMP2.tres",
	"res://Resources/Vehicles/Hypercar.tres",
]

const DEFAULT_SPAWN_CLASS: StringName = &"JunkKart"

static var force_nested_tracks: bool = false

@export var trackPathFollow2D: PathFollow2D
@export var configData: ConfigData
@export var use_procedural_circuit: bool = false
@export var lap_pay_multiplier: float = 1.9
@export var switchTrackButton: Button
@export var trackNames: PackedStringArray
@export var trackTextures: Array[Texture2D]
@export var trackCurves: Array[Curve2D]
@export var trackCurveIsRacingLine: Array[bool]
@export var trackCarScales: Array[float]
@export var trackVisualHalfWidths: Array[float]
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
var _generic_pit_lane_offset: float = 54.0
var _generic_pit_exit_distance: float = 180.0
var _applied_pit: Dictionary = {}
var _pending_pit_spawn_classes: Array[StringName] = []
var _field_capacity: int = 8
var _pit_spawn_cooldowns: Dictionary = {}
var kart_track: InnerTrack = null
var club_track: InnerTrack = null
var _open_level: int = GP_LEVEL
var _view_level: int = GP_LEVEL
var _level_alphas: Array[float] = [1.0, 1.0, 1.0]
var _gp_items: Array[CanvasItem] = []
var track_path: Path2D
var vehicle_classes: Array[VehicleClassData] = []

var _base_speed_bonus: float = 0.0
var _global_speed_multiplier: float = 1.0
var _class_speed_multipliers: Dictionary = {}
var _class_acceleration_multipliers: Dictionary = {}
var _class_braking_multipliers: Dictionary = {}
var _class_grip_multipliers: Dictionary = {}
var _class_tyre_life_multipliers: Dictionary = {}
var _class_fuel_range_multipliers: Dictionary = {}
var _class_earnings: Dictionary = {}
var _boost_active: bool = false
var _boost_charge: float = 1.0
var _current_boost_multiplier: float = 1.0
var _speed_step: int = 0
var _turns_time_left: float = 0.0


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
	simulator.lap_pay_multiplier = lap_pay_multiplier
	world_root.add_child(simulator)
	simulator.config_data = configData

	var temp_pit_lane := TempPitLane.new()
	world_root.add_child(temp_pit_lane)
	world_root.move_child(temp_pit_lane, 0)
	temp_pit_lane.setup(simulator, func() -> bool: return _current_track_index == 0 and not _procedural_active)

	var pit_box_markers := PitBoxMarkers.new()
	world_root.add_child(pit_box_markers)
	world_root.move_child(pit_box_markers, 1)
	pit_box_markers.z_index = 2
	pit_box_markers.setup(simulator)

	var pit_tap_ring := PitTapRing.new()
	add_child(pit_tap_ring)
	pit_tap_ring.setup(simulator, Callable(self, "_menu_visible"))

	var pit_service_bars := PitServiceBars.new()
	world_root.add_child(pit_service_bars)
	pit_service_bars.setup(simulator)
	_gp_items = [world_track_image, simulator, temp_pit_lane, pit_box_markers, pit_service_bars]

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

	if force_nested_tracks or get_tree().current_scene == get_parent():
		_build_inner_tracks()

	GameEvents.ClubTrackUnlocked.connect(_open_to.bind(CLUB_LEVEL))
	GameEvents.GpTrackUnlocked.connect(_open_to.bind(GP_LEVEL))
	GameEvents.DriverTrained.connect(_on_driver_trained)
	GameEvents.IncreaseCarAmount.connect(OnIncreaseCarAmount)
	GameEvents.IncreaseCarAmountForClass.connect(OnIncreaseCarAmountForClass)
	GameEvents.IncreaseFieldCapacity.connect(OnIncreaseFieldCapacity)
	GameEvents.IncreaseCarBaseSpeed.connect(OnIncreaseCarBaseSpeed)
	GameEvents.IncreaseCarSpeedMultipier.connect(OnIncreaseCarSpeedMultipier)
	GameEvents.IncreaseClassSpeedMultiplier.connect(OnIncreaseClassSpeedMultiplier)
	GameEvents.IncreaseClassAccelerationMultiplier.connect(OnIncreaseClassAccelerationMultiplier)
	GameEvents.IncreaseClassBrakingMultiplier.connect(OnIncreaseClassBrakingMultiplier)
	GameEvents.IncreaseClassGripMultiplier.connect(OnIncreaseClassGripMultiplier)
	GameEvents.IncreaseClassTyreLife.connect(OnIncreaseClassTyreLife)
	GameEvents.IncreaseClassFuelRange.connect(OnIncreaseClassFuelRange)
	GameEvents.LapCompleted.connect(_on_kart_lap_completed)
	GameEvents.PitBaysAdded.connect(_on_pit_bays_added)
	GameEvents.PitMultiBaysAdded.connect(_on_pit_multi_bays_added)
	GameEvents.PitServiceTimeMultiplied.connect(_on_pit_service_time_multiplied)

	_field_capacity = int(configData.field_cap_base)
	_spawn_kart(true)

func _build_inner_tracks() -> void:
	club_track = _build_inner_track(CLUB_TRACK_SCENE, CLUB_TRACK_CLASSES)
	kart_track = _build_inner_track(KART_TRACK_SCENE, KART_TRACK_CLASSES)
	_open_level = KART_LEVEL
	_set_level_alpha(CLUB_LEVEL, 0.0)
	_set_level_alpha(GP_LEVEL, 0.0)
	set_track_view(KART_LEVEL, 0.0)
	var simulators: Array[RaceSimulator] = _simulators()
	for turn in range(simulators.size()):
		simulators[turn].run_on_own_thread(turn)
	_turns_time_left = TAKE_TURNS_SECONDS


func _build_inner_track(scene: PackedScene, classes: Array[StringName]) -> InnerTrack:
	var inner := scene.instantiate() as InnerTrack
	world_root.add_child(inner)
	var widest_body: float = 0.0
	for class_id in classes:
		widest_body = maxf(widest_body, _preset_for_class(class_id).body_width)
	inner.setup(configData, simulator.training, widest_body)
	var pit_tap_ring := PitTapRing.new()
	add_child(pit_tap_ring)
	pit_tap_ring.setup(inner.simulator, Callable(self, "_menu_visible"))
	return inner


func _set_level_alpha(level: int, alpha: float) -> void:
	_level_alphas[level] = alpha
	var items: Array[CanvasItem] = _gp_items
	if level == CLUB_LEVEL:
		items = [club_track]
	for item in items:
		item.modulate.a = alpha
		item.visible = alpha > 0.0


func _update_level_reveal(delta: float) -> void:
	if _upgrades_menu_visible():
		return
	for level in range(CLUB_LEVEL, _open_level + 1):
		if _level_alphas[level] < 1.0:
			_set_level_alpha(level, minf(1.0, _level_alphas[level] + delta / maxf(0.01, configData.track_reveal_fade_time)))


func _open_to(level: int) -> void:
	if level <= _open_level:
		return
	_open_level = level
	if cinematic_camera.is_active():
		cinematic_camera.exit()
	set_track_view(level, configData.track_unlock_zoom_time)


func finish_track_reveal() -> void:
	if kart_track == null or _open_level == KART_LEVEL:
		return
	for level in range(CLUB_LEVEL, _open_level + 1):
		_set_level_alpha(level, 1.0)
	cinematic_camera.snap_home()


func get_open_level() -> int:
	return _open_level


func get_view_level() -> int:
	return _view_level


func get_level_alpha(level: int) -> float:
	return _level_alphas[level]


func set_track_view(level: int, duration: float) -> void:
	if kart_track == null:
		return
	_view_level = level
	var view := Rect2()
	if level != GP_LEVEL:
		var inner: InnerTrack = kart_track if level == KART_LEVEL else club_track
		var drawn: Rect2 = inner.view_rect()
		view = Rect2(drawn.get_center() - drawn.size * 0.5 * configData.inner_view_margin, drawn.size * configData.inner_view_margin)
	cinematic_camera.set_home(view, duration)
	GameEvents.TrackViewChanged.emit()


func get_next_view_level() -> int:
	return _open_level if _view_level == KART_LEVEL else _view_level - 1


func toggle_track_view() -> void:
	_change_track_view(get_next_view_level())


func _change_track_view(level: int) -> void:
	if level < KART_LEVEL or level > _open_level or level == _view_level:
		return
	if cinematic_camera.is_active():
		cinematic_camera.exit()
	set_track_view(level, configData.track_view_zoom_time)


func get_kart_count() -> int:
	return _all_karts().size()


func owned_class_ids() -> Array[StringName]:
	var found: Array[StringName] = []
	for kart in _all_karts():
		if kart.vehicle_class != null:
			found.append(kart.vehicle_class.class_id)
	found.append_array(_pending_pit_spawn_classes)
	return found


func has_room_for_class(class_id: StringName) -> bool:
	return _owned_on_track_of(class_id).size() < _field_capacity


func would_race(class_id: StringName) -> bool:
	return _earns_a_place(class_id, _class_earning(class_id))


func would_race_with_stat_bonus(class_id: StringName, stat_bonus: float) -> bool:
	var preset: VehicleClassData = _preset_for_class(class_id)
	return preset != null and _earns_a_place(class_id, preset.earning(stat_bonus))


func _earns_a_place(class_id: StringName, earning: float) -> bool:
	var ahead: int = 0
	for owned: StringName in _owned_on_track_of(class_id):
		if owned == class_id or _class_earning(owned) >= earning:
			ahead += 1
	return ahead < _field_capacity


func cars_on_track_of(class_id: StringName) -> int:
	return mini(_owned_on_track_of(class_id).size(), _field_capacity)


func _owned_on_track_of(class_id: StringName) -> Array[StringName]:
	var sim: RaceSimulator = _simulator_for_class(class_id)
	var owned: Array[StringName] = []
	for kart in sim.karts:
		if kart.vehicle_class != null:
			owned.append(kart.vehicle_class.class_id)
	for pending: StringName in _pending_pit_spawn_classes:
		if _simulator_for_class(pending) == sim:
			owned.append(pending)
	return owned


func _class_earning(class_id: StringName) -> float:
	if not _class_earnings.has(class_id):
		var preset: VehicleClassData = _preset_for_class(class_id)
		_class_earnings[class_id] = preset.earning(_class_stat_bonus(class_id)) if preset != null else 0.0
	return _class_earnings[class_id]


func _class_stat_bonus(class_id: StringName) -> float:
	var total: float = 0.0
	for multipliers: Dictionary in [_class_speed_multipliers, _class_acceleration_multipliers, _class_braking_multipliers, _class_grip_multipliers]:
		total += float(multipliers.get(class_id, 1.0)) - 1.0
	return total / 4.0


func _simulators() -> Array[RaceSimulator]:
	var found: Array[RaceSimulator] = []
	for inner: InnerTrack in [kart_track, club_track]:
		if inner != null:
			found.append(inner.simulator)
	if simulator != null:
		found.append(simulator)
	return found


func _all_karts() -> Array[Kart]:
	var found: Array[Kart] = []
	for sim in _simulators():
		found.append_array(sim.karts)
	return found


func _simulator_for_class(class_id: StringName) -> RaceSimulator:
	if kart_track == null:
		return simulator
	if class_id == &"" or KART_TRACK_CLASSES.has(class_id):
		return kart_track.simulator
	return club_track.simulator if CLUB_TRACK_CLASSES.has(class_id) else simulator


func _viewed_simulator() -> RaceSimulator:
	if kart_track == null or _view_level == GP_LEVEL:
		return simulator
	return kart_track.simulator if _view_level == KART_LEVEL else club_track.simulator


func _level_of(sim: RaceSimulator) -> int:
	if kart_track != null and sim == kart_track.simulator:
		return KART_LEVEL
	if club_track != null and sim == club_track.simulator:
		return CLUB_LEVEL
	return GP_LEVEL


func _process(delta: float) -> void:
	for sim in _simulators():
		sim.send_waiting_events()
	for sim in _pit_spawn_cooldowns:
		_pit_spawn_cooldowns[sim] = maxf(0.0, float(_pit_spawn_cooldowns[sim]) - delta)
	_update_thread_turns(delta)
	_update_level_reveal(delta)
	_sync_pit_geometry()
	_try_spawn_pending()
	_update_boost(delta)


func _update_thread_turns(delta: float) -> void:
	if _turns_time_left <= 0.0:
		return
	_turns_time_left -= delta
	if _turns_time_left <= 0.0:
		for sim in _simulators():
			sim.run_alongside_others()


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


func _per_track(values: Array[float], track_index: int, fallback: float) -> float:
	if track_index >= 0 and track_index < values.size() and values[track_index] >= 0.0:
		return values[track_index]
	return fallback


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


func _apply_per_track_pit_values(circuit: Dictionary) -> void:
	circuit.merge(_pit_values_for_track(_current_track_index), true)


func _record_applied_pit_values(_circuit: Dictionary) -> void:
	if _procedural_active:
		_applied_pit = {}
		return
	_applied_pit = _pit_values_for_track(_current_track_index)


func _update_boost(delta: float) -> void:
	if _boost_active:
		_boost_charge = move_toward(_boost_charge, 0.0, delta / maxf(0.01, configData.boost_burst_time))
		_boost_active = _boost_charge > 0.0
	else:
		_boost_charge = move_toward(_boost_charge, 1.0, delta / maxf(0.01, configData.boost_recharge_time))
	var max_multiplier: float = 1.0
	if configData != null:
		max_multiplier = maxf(1.0, float(configData.boost_max_multiplier))
	var target: float = max_multiplier if _boost_active else 1.0
	if delta > 0.0:
		var spool_time: float = maxf(0.01, float(configData.boost_spool_time)) if configData != null else 0.6
		var release_time: float = maxf(0.01, float(configData.boost_release_time)) if configData != null else 0.35
		var ramp_time: float = spool_time if target > _current_boost_multiplier else release_time
		var rate: float = (max_multiplier - 1.0) / ramp_time
		_current_boost_multiplier = move_toward(_current_boost_multiplier, target, rate * delta)
	for kart in _all_karts():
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
	_pending_pit_spawn_classes.append(classId if classId != &"" else DEFAULT_SPAWN_CLASS)
	_try_spawn_pending()


func _try_spawn_pending() -> void:
	if _pending_pit_spawn_classes.is_empty() or _upgrades_menu_visible():
		return
	for sim in _simulators():
		_try_spawn_on(sim)


func _try_spawn_on(sim: RaceSimulator) -> void:
	if float(_pit_spawn_cooldowns.get(sim, 0.0)) > 0.0 or _level_of(sim) > _open_level:
		return
	var class_id: StringName = _best_waiting_class(sim)
	if class_id == &"" or not _pit_exit_clear(sim):
		return
	if sim.karts.size() >= _field_capacity and not _retire_slower_kart(sim, class_id):
		return
	_pending_pit_spawn_classes.erase(class_id)
	_spawn_kart(true, class_id)
	_pit_spawn_cooldowns[sim] = PIT_SPAWN_INTERVAL


func _best_waiting_class(sim: RaceSimulator) -> StringName:
	var best: StringName = &""
	for class_id: StringName in _pending_pit_spawn_classes:
		if _simulator_for_class(class_id) == sim and (best == &"" or _class_earning(class_id) > _class_earning(best)):
			best = class_id
	return best


func _retire_slower_kart(sim: RaceSimulator, class_id: StringName) -> bool:
	var slowest: Kart = null
	for kart in sim.karts:
		if kart.vehicle_class != null and (slowest == null or _class_earning(kart.vehicle_class.class_id) < _class_earning(slowest.vehicle_class.class_id)):
			slowest = kart
	if slowest == null or _class_earning(slowest.vehicle_class.class_id) >= _class_earning(class_id):
		return false
	if not sim._is_racing_state(slowest.state):
		return false
	_pending_pit_spawn_classes.append(slowest.vehicle_class.class_id)
	sim.remove_kart(slowest)
	slowest.process_mode = Node.PROCESS_MODE_DISABLED
	var fade: Tween = create_tween()
	fade.tween_property(slowest, "modulate:a", 0.0, configData.kart_retire_fade_time)
	fade.tween_callback(slowest.queue_free)
	return true


func _pit_exit_clear(sim: RaceSimulator) -> bool:
	var spawn_slice: TrackSlice = sim.get_slice_at_distance(sim.pit_box_distance_along_track())
	if spawn_slice == null:
		return true
	var spawn_pos: Vector2 = spawn_slice.get_world_pos(sim.pit_box_offset)
	for kart in sim.karts:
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
			if kart_track != null:
				for inner: InnerTrack in [kart_track, club_track]:
					inner.debug_drawer.visible = debug_drawer.visible
					inner.debug_drawer.queue_redraw()
				debug_drawer.modulate.a = 1.0 if _open_level == GP_LEVEL else 0.0
	elif key_event.keycode == KEY_F2:
		if simulator != null:
			_speed_step = (_speed_step + 1) % 3
			for sim in _simulators():
				sim.time_scale = pow(2.0, float(_speed_step))
			prints("Sim speed: ", simulator.time_scale, "x")
	elif key_event.keycode == KEY_F5:
		if simulator != null:
			var mistakes_on: bool = not simulator.mistakes_enabled
			for sim in _simulators():
				sim.set_mistakes_enabled(mistakes_on)
			prints("Mistakes: ", "on" if simulator.mistakes_enabled else "off")
	elif key_event.keycode == KEY_F6:
		if simulator != null:
			var overtaking_on: bool = not simulator.overtaking_enabled
			for sim in _simulators():
				sim.set_overtaking_enabled(overtaking_on)
			prints("Overtaking: ", "on" if simulator.overtaking_enabled else "off")
	elif key_event.keycode == KEY_F3:
		if kart_track != null:
			prints("F3 is off: a random track does not fit around the kart track")
			return
		if cinematic_camera != null:
			if cinematic_camera.is_active():
				cinematic_camera.exit()
			cinematic_camera.reset_to_identity()
		var procedural_ok: bool = _apply_new_procedural_circuit(randi())
		if not procedural_ok:
			_apply_circuit(_build_current_authored_circuit(), false)
			_reset_karts_on_current_circuit()
	elif key_event.keycode == KEY_C:
		if not _menu_visible() and simulator != null and cinematic_camera != null:
			var viewed: RaceSimulator = _viewed_simulator()
			if cinematic_camera.is_active():
				cinematic_camera.exit()
			elif viewed.karts.size() > 0:
				cinematic_camera.enter(viewed.karts[0])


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
		if hovered != null and hovered != _track_background:
			return
	var mouse_event := event as InputEventMouseButton
	if mouse_event == null:
		return
	if mouse_event.pressed and mouse_event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var is_wheel_up: bool = mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP
		if cinematic_camera != null and cinematic_camera.is_active() and (is_wheel_up or cinematic_camera.is_close()):
			cinematic_camera.set_close(is_wheel_up)
			get_viewport().set_input_as_handled()
			return
		_change_track_view(_view_level + (-1 if is_wheel_up else 1))
		return
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return
	if world_root == null:
		return
	var world_pos: Vector2 = world_root.to_local(mouse_event.position)
	if simulator == null:
		return
	var radius: float = 30.0
	if configData != null:
		radius = float(configData.cinematic_pick_radius)
	var best_kart: Kart = null
	var best_dist: float = INF
	for sim in _simulators():
		var inner := sim.get_parent() as InnerTrack
		var space: Transform2D = inner.transform if inner != null else Transform2D.IDENTITY
		var pick_radius: float = radius * space.get_scale().x
		for kart in sim.karts:
			if kart == null or not is_instance_valid(kart):
				continue
			var d: float = world_pos.distance_to(space * kart.position)
			if d <= pick_radius and d < best_dist:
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
	var sim: RaceSimulator = _simulator_for_class(class_id)
	preset = _preset_for_class(class_id)
	if preset == null and not vehicle_classes.is_empty():
		preset = vehicle_classes[0]
	if preset != null:
		kart.apply_vehicle_class(preset)
		_apply_global_speed_to(kart)
	if from_pit:
		kart.distance_along_track = sim.pit_box_distance_along_track()
		kart.lateral_offset = sim.pit_box_offset
		kart.target_v = kart.lateral_offset
		kart.state = GameEnums.GuideState.PIT_EXIT
	else:
		kart.distance_along_track = -50.0 * float(sim.karts.size())
		kart.state = GameEnums.GuideState.CRUISE
	_place_kart_at_guide(kart, sim)
	kart.z_index = 2
	sim.add_kart(kart)
	_apply_car_scale(kart)
	if preset != null:
		# Kart._ready() re-applies raw class stats on entering the tree, wiping the global speed set above, so redo it.
		kart.apply_vehicle_class(preset)
		_apply_global_speed_to(kart)
	# apply_vehicle_class rolls spawn-variance fuel, so reset gauges after the final call above.
	kart.reset_gauges()
	_apply_class_pace_to(kart)
	kart.apply_training(simulator.training)
	kart.boost_multiplier = _current_boost_multiplier
	return kart


func _preset_for_class(class_id: StringName) -> VehicleClassData:
	for vehicle_class in vehicle_classes:
		if vehicle_class != null and vehicle_class.class_id == class_id:
			return vehicle_class
	return null


func _place_kart_at_guide(kart: Kart, sim: RaceSimulator) -> void:
	if sim == null or kart == null:
		return
	var slice := sim.get_slice_at_distance(kart.distance_along_track)
	if slice == null:
		return
	kart.position = slice.get_world_pos(kart.lateral_offset)
	kart.heading = slice.forward.angle()
	kart.rotation = kart.heading
	kart.velocity = Vector2.ZERO
	kart.guide_world_pos = kart.position
	kart.current_slice_index = slice.index
	kart.body_distance_along_track = fposmod(kart.distance_along_track, sim.lap_length) if sim.lap_length > 0.0 else kart.distance_along_track
	kart.body_lateral_offset = kart.lateral_offset


func _build_current_authored_circuit() -> Dictionary:
	if track_path == null:
		return {"slices": [], "lap_length": 0.0}
	var curve_is_racing_line: bool = true
	if _current_track_index < trackCurveIsRacingLine.size():
		curve_is_racing_line = trackCurveIsRacingLine[_current_track_index]
	var painted_half_width: float = -1.0
	if _current_track_index < trackVisualHalfWidths.size():
		painted_half_width = trackVisualHalfWidths[_current_track_index]
	var circuit: Dictionary = CircuitBuilder.build_from_curve(track_path.curve, 10.0, 22.0 * TRACK_WORLD_SCALE, 22.0 * TRACK_WORLD_SCALE, track_path.global_transform, curve_is_racing_line, true, painted_half_width, painted_half_width, _largest_vehicle_half_width())
	_generic_pit_lane_offset = float(circuit.get("pit_lane_offset", 54.0))
	_generic_pit_exit_distance = float(circuit.get("pit_merge_distance", 180.0))
	_apply_per_track_pit_values(circuit)
	circuit["reference_line"] = _load_reference_line(_current_track_index)
	return circuit


func _load_reference_line(track_index: int) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	if track_index < 0 or track_index >= trackNames.size():
		return samples
	var path: String = "res://Resources/ReferenceLines/%s.json" % trackNames[track_index]
	if not FileAccess.file_exists(path):
		return samples
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		for value in (parsed as Dictionary).get("samples", []):
			samples.append(float(value))
	return samples


func _apply_circuit(circuit: Dictionary, procedural: bool) -> void:
	if simulator == null:
		return
	_procedural_active = procedural
	simulator.set_circuit(circuit)
	GameEvents.CircuitLapLengthChanged.emit(simulator.authored_lap_length)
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
		kart.distance_along_track = -50.0 * float(kart_index)
		var starting_slice: TrackSlice = simulator.get_slice_at_distance(kart.distance_along_track)
		kart.lateral_offset = simulator.cruise_line_v(kart, kart.distance_along_track) if starting_slice != null else 0.0
		kart.target_v = kart.lateral_offset
		kart.state = GameEnums.GuideState.CRUISE
		kart.laps_completed = 0
		kart.unpaid_laps = 0
		kart.velocity = Vector2.ZERO
		kart.reset_gauges()
		_place_kart_at_guide(kart, simulator)


func _current_car_scale() -> float:
	if _current_track_index < trackCarScales.size():
		return trackCarScales[_current_track_index]
	return 0.05


func _largest_vehicle_half_width() -> float:
	var largest_half_width: float = 8.0
	for vehicle_class in vehicle_classes:
		largest_half_width = maxf(largest_half_width, vehicle_class.body_width * 0.5)
	return largest_half_width * _current_car_scale() / 0.05


func _apply_car_scale(kart: Kart) -> void:
	if kart == null or kart.sprite == null:
		return
	var class_scale: float = 1.0
	if kart.vehicle_class != null:
		class_scale = kart.vehicle_class.visual_scale
	var inner: InnerTrack = null
	if kart.get_parent() != null:
		inner = kart.get_parent().get_parent() as InnerTrack
	kart.sprite.scale = Vector2.ONE * (inner.car_scale if inner != null else _current_car_scale()) * class_scale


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


func _apply_class_pace_to(kart: Kart) -> void:
	if kart == null or kart.vehicle_class == null:
		return
	var class_id: StringName = kart.vehicle_class.class_id
	kart.speed_multiplier = float(_class_speed_multipliers.get(class_id, 1.0))
	kart.acceleration_multiplier = float(_class_acceleration_multipliers.get(class_id, 1.0))
	kart.braking_multiplier = float(_class_braking_multipliers.get(class_id, 1.0))
	kart.grip_multiplier = float(_class_grip_multipliers.get(class_id, 1.0))
	kart.tyre_life_multiplier = float(_class_tyre_life_multipliers.get(class_id, 1.0))
	kart.fuel_range_multiplier = float(_class_fuel_range_multipliers.get(class_id, 1.0))


func OnIncreaseCarAmount(amount: int) -> void:
	for i in range(amount):
		_queue_pit_spawn(DEFAULT_SPAWN_CLASS)


func OnIncreaseCarAmountForClass(amount: int, classId: StringName) -> void:
	for i in range(amount):
		_queue_pit_spawn(classId)


func OnIncreaseFieldCapacity(amount: int) -> void:
	_field_capacity += amount
	_try_spawn_pending()


func get_field_capacity() -> int:
	return _field_capacity


func get_pending_spawn_count() -> int:
	return _pending_pit_spawn_classes.size()


func OnIncreaseCarBaseSpeed(amount: float) -> void:
	_base_speed_bonus += amount
	for kart in _all_karts():
		_apply_global_speed_to(kart)


func OnIncreaseCarSpeedMultipier(amount: float) -> void:
	_global_speed_multiplier *= (1.0 + amount)
	for kart in _all_karts():
		_apply_global_speed_to(kart)


func OnIncreaseClassSpeedMultiplier(amount: float, classId: StringName) -> void:
	_add_class_bonus(_class_speed_multipliers, amount, classId)


func OnIncreaseClassAccelerationMultiplier(amount: float, classId: StringName) -> void:
	_add_class_bonus(_class_acceleration_multipliers, amount, classId)


func OnIncreaseClassBrakingMultiplier(amount: float, classId: StringName) -> void:
	_add_class_bonus(_class_braking_multipliers, amount, classId)


func OnIncreaseClassGripMultiplier(amount: float, classId: StringName) -> void:
	_add_class_bonus(_class_grip_multipliers, amount, classId)


func OnIncreaseClassTyreLife(amount: float, classId: StringName) -> void:
	_add_class_bonus(_class_tyre_life_multipliers, amount, classId)


func OnIncreaseClassFuelRange(amount: float, classId: StringName) -> void:
	_add_class_bonus(_class_fuel_range_multipliers, amount, classId)


func _add_class_bonus(multipliers: Dictionary, amount: float, class_id: StringName) -> void:
	multipliers[class_id] = float(multipliers.get(class_id, 1.0)) + amount
	_class_earnings.erase(class_id)
	for kart in _all_karts():
		if kart != null and kart.vehicle_class != null and kart.vehicle_class.class_id == class_id:
			_apply_class_pace_to(kart)


func _on_kart_lap_completed(vehicle: Node2D) -> void:
	var kart := vehicle as Kart
	if kart != null:
		# Emit the delta (1), not kart.laps_completed: main's laps counter adds the argument, so the total would grow 1, 3, 6, 10...
		LapComplete.emit(1)


func _on_driver_trained(attribute: GameEnums.AttributeType, amount: float) -> void:
	if simulator == null:
		return
	simulator.training.add(attribute, amount)
	for kart in _all_karts():
		if kart != null:
			kart.apply_training(simulator.training)


func _on_pit_bays_added(service_bit: int, delta: int) -> void:
	for sim in _simulators():
		sim.add_pit_bays(service_bit, delta)


func _on_pit_multi_bays_added(delta: int) -> void:
	for sim in _simulators():
		sim.add_multi_bays(delta)


func _on_pit_service_time_multiplied(service_bit: int, factor: float) -> void:
	for sim in _simulators():
		sim.multiply_pit_service_time(service_bit, factor)


func OnBoostButtonDown() -> void:
	if _boost_charge >= 1.0 and not cinematic_camera.is_active():
		_boost_active = true


func get_boost_charge() -> float:
	return _boost_charge


func is_boosting() -> bool:
	return _boost_active


func has_kart_in_pits() -> bool:
	for kart in _all_karts():
		if kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP:
			return true
	return false


func OnSwitchTrackButtonPressed() -> void:
	if kart_track != null or trackNames.is_empty() or trackTextures.is_empty() or trackCurves.is_empty():
		return
	_apply_track((_current_track_index + 1) % trackNames.size())
	GameEvents.CircuitSwitched.emit()


func get_circuit_name() -> String:
	if _current_track_index >= trackNames.size():
		return ""
	return trackNames[_current_track_index]


func restore_circuit(circuit_name: String) -> void:
	if kart_track != null:
		return
	var track_index: int = trackNames.find(circuit_name)
	if track_index < 0:
		push_warning("Track.restore_circuit: unknown circuit '%s' - keeping the default." % circuit_name)
	elif track_index != _current_track_index:
		_apply_track(track_index)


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
	if switchTrackButton != null and _current_track_index < trackNames.size():
		switchTrackButton.text = "Track: %s >" % trackNames[_current_track_index]
