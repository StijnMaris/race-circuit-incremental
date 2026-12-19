extends Node
## Automated playtest for the Upgrade Catalogue (measurement only, one run).
## Run: & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/catalogue_playtest.tscn
## Boots the real main scene once, then measures three sequential windows
## at 4x sim speed (no scene reload, so earlier upgrades stay applied):
##   A all-Rental plain, B Rental +10% pace, C a Sport kart joins +10% pace.
## Pace "purchases" here are GameEvents signal emits (the same signals the
## shop fires), never shop buys, so no money is spent: money_delta per
## window is pure income earned, because Economy adds currentIncomePerLap
## once per completed kart lap (Track.LapComplete -> Economy.OnTrackLapComplete).
## Passes are GameEvents.OvertakeCompleted(passing_vehicle, passed_vehicle).
## Rates are per SIM minute: sim_seconds = window seconds * simulator.time_scale.
## Also prints one PLAYTEST kart snapshot per kart per window (class, pace
## multipliers, distance, state) so a 0-pass window can be diagnosed.
## Prints PLAYTEST lines; ends with PLAYTEST ALL DONE.

## Real seconds per window (at 4x sim speed that is 240 sim seconds = 4 sim-minutes per window).
const WINDOW_SECONDS: float = 60.0
## One 10% step per pace stat = one "Power Kit" + one "Corner Kit" equivalent.
const PACE_STEP: float = 0.10
## Total run is about 190 real seconds; the watchdog is only a safety net.
const WATCHDOG_SECONDS: float = 320.0
## Kart.tscn boots exactly one kart, and an overtake needs a leader ahead to
## catch, so a one-kart "all-Rental" window would always read passes=0. Add
## two baseline Rentals before window A (roster setup, not a measured emit;
## Track._spawn_kart picks the class by kart count, so ask for Rentals by name).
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


# Emits the four per-class pace signals one step each (speed, acceleration,
# braking, grip), the same four UpgradeManager fires for a pace tile.
func _emit_class_pace(class_id: StringName) -> void:
	GameEvents.IncreaseClassSpeedMultiplier.emit(PACE_STEP, class_id)
	GameEvents.IncreaseClassAccelerationMultiplier.emit(PACE_STEP, class_id)
	GameEvents.IncreaseClassBrakingMultiplier.emit(PACE_STEP, class_id)
	GameEvents.IncreaseClassGripMultiplier.emit(PACE_STEP, class_id)


# Counts overtakes and income for one window, then prints one PLAYTEST line
# plus one PLAYTEST kart snapshot line per kart (in simulator.karts order).
# The counter and the money snapshot are both taken at the window's start.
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
	# Per-kart snapshot: if one class is boosted and the others are not, these
	# multipliers and distances show whether the field actually split.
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

	# Connect before window A so every pass in all three windows is counted.
	GameEvents.OvertakeCompleted.connect(_on_overtake_completed)

	# 4x the same way smoke_test's F2 does: Track._unhandled_input cycles
	# 1x -> 2x -> 4x on the simulator. Fall back to setting it directly if
	# the key path did not take (the printed header shows which happened).
	track.call("_unhandled_input", _key(KEY_F2))
	track.call("_unhandled_input", _key(KEY_F2))
	if not is_equal_approx(float(simulator.get("time_scale")), 4.0):
		simulator.set("time_scale", 4.0)
	var time_scale: float = float(simulator.get("time_scale"))
	var sim_seconds: float = WINDOW_SECONDS * time_scale
	print("PLAYTEST start time_scale=", snappedf(time_scale, 0.01))

	# Boot settle: let the boot kart run a few seconds (smoke waits 3s for
	# movement), then grow the baseline all-Rental roster and let the pit
	# spawns merge (0.7s pit cooldown each, smoke waits 1.6s for one).
	await get_tree().create_timer(3.0).timeout
	GameEvents.IncreaseCarAmountForClass.emit(BASELINE_RENTAL_KARTS, &"RentalKart")
	await get_tree().create_timer(2.5).timeout

	# Window A: all-Rental, stock pace, no emits during the measurement.
	await _measure_window("A", simulator, economy, sim_seconds)

	# Window B: Rental pace kit equivalent, then measure.
	_emit_class_pace(&"RentalKart")
	await _measure_window("B", simulator, economy, sim_seconds)

	# Window C: one Sport kart merges in, gets the same 10% pace kit, then
	# measure. Both classes are now boosted, so the field stays comparable.
	GameEvents.IncreaseCarAmountForClass.emit(1, &"SportKart")
	await get_tree().create_timer(2.0).timeout
	_emit_class_pace(&"SportKart")
	await _measure_window("C", simulator, economy, sim_seconds)

	print("PLAYTEST ALL DONE")
	get_tree().quit()
