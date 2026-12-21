extends Node

const WINDOW_SECONDS: float = 60.0
const PACE_STEP: float = 0.10
const WATCHDOG_SECONDS: float = 320.0
const BASELINE_RENTAL_KARTS: int = 2

var _passes: int = 0


func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null


func _key(code: Key) -> InputEventKey:
	var key_event := InputEventKey.new()
	key_event.keycode = code
	key_event.pressed = true
	return key_event


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void:
		print("PLAYTEST WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _on_overtake_completed(_passing_vehicle: Node2D, _passed_vehicle: Node2D) -> void:
	_passes += 1


func _money(economy: Node) -> int:
	return int(economy.get("currentMoney"))


func _kart_count(simulator: Node) -> int:
	return (simulator.get("karts") as Array).size()


func _sport_count(simulator: Node) -> int:
	var sport_karts: int = 0
	for kart_entry in (simulator.get("karts") as Array):
		var kart_class: VehicleClassData = (kart_entry as Node2D).get("vehicle_class") as VehicleClassData
		if kart_class != null and kart_class.class_id == &"SportKart":
			sport_karts += 1
	return sport_karts


func _emit_class_pace(class_id: StringName) -> void:
	GameEvents.IncreaseClassSpeedMultiplier.emit(PACE_STEP, class_id)
	GameEvents.IncreaseClassAccelerationMultiplier.emit(PACE_STEP, class_id)
	GameEvents.IncreaseClassBrakingMultiplier.emit(PACE_STEP, class_id)
	GameEvents.IncreaseClassGripMultiplier.emit(PACE_STEP, class_id)


func _measure_window(window_label: String, simulator: Node, economy: Node, sim_seconds: float) -> void:
	_passes = 0
	var money_before: int = _money(economy)
	await get_tree().create_timer(WINDOW_SECONDS).timeout
	var money_delta: int = _money(economy) - money_before
	var minutes: float = sim_seconds / 60.0
	var passes_per_min: float = 0.0
	var income_per_min: float = 0.0
	if minutes > 0.0:
		passes_per_min = float(_passes) / minutes
		income_per_min = float(money_delta) / minutes
	print("PLAYTEST window=", window_label, " sim_seconds=", snappedf(sim_seconds, 0.01), " passes=", _passes, " passes_per_min=", snappedf(passes_per_min, 0.01), " money_delta=", money_delta, " income_per_min=", snappedf(income_per_min, 0.01), " karts=", _kart_count(simulator), " sport_karts=", _sport_count(simulator))
	var karts: Array = simulator.get("karts") as Array
	for kart_index in range(karts.size()):
		var kart: Node2D = karts[kart_index] as Node2D
		var kart_class: VehicleClassData = kart.get("vehicle_class") as VehicleClassData
		var class_text: String = "none" if kart_class == null else String(kart_class.class_id)
		print("PLAYTEST kart window=", window_label, " idx=", kart_index, " class=", class_text, " guide_speed=", snappedf(float(kart.get("guide_speed")), 0.01), " speed_mult=", snappedf(float(kart.get("speed_multiplier")), 0.01), " accel_mult=", snappedf(float(kart.get("acceleration_multiplier")), 0.01), " distance=", snappedf(float(kart.get("distance_along_track")), 0.01), " state=", int(kart.get("state")))


func _run() -> void:
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	await get_tree().create_timer(0.5).timeout
	var track: Node = _find_by_script(main, "Track.gd")
	var economy: Node = _find_by_script(main, "Economy.gd")
	var simulator: Node = track.get("simulator")

	GameEvents.OvertakeCompleted.connect(_on_overtake_completed)

	track.call("_unhandled_input", _key(KEY_F2))
	track.call("_unhandled_input", _key(KEY_F2))
	if not is_equal_approx(float(simulator.get("time_scale")), 4.0):
		simulator.set("time_scale", 4.0)
	var time_scale: float = float(simulator.get("time_scale"))
	var sim_seconds: float = WINDOW_SECONDS * time_scale
	print("PLAYTEST start time_scale=", snappedf(time_scale, 0.01))

	await get_tree().create_timer(3.0).timeout
	GameEvents.IncreaseCarAmountForClass.emit(BASELINE_RENTAL_KARTS, &"RentalKart")
	await get_tree().create_timer(2.5).timeout

	await _measure_window("A", simulator, economy, sim_seconds)

	_emit_class_pace(&"RentalKart")
	await _measure_window("B", simulator, economy, sim_seconds)

	GameEvents.IncreaseCarAmountForClass.emit(1, &"SportKart")
	await get_tree().create_timer(2.0).timeout
	_emit_class_pace(&"SportKart")
	await _measure_window("C", simulator, economy, sim_seconds)

	print("PLAYTEST ALL DONE")
	get_tree().quit()
