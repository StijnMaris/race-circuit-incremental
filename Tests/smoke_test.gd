extends Node
## Permanent runtime smoke harness.
## Run: & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn
## Boots the real main scene, checks generator validity, kart movement,
## pit spawns, F1/F2/F4 keys, money lap bridge plumbing, and an F3 switch.
## Prints SMOKE lines; ends with SMOKE ALL DONE. Keep this file — reuse
## and extend it instead of writing throwaway harnesses in Content/Temp.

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

# Esc goes through the real input pipeline so MainMenu/UpgradesMenu _input
# handlers run, then two frames pass for queued synthetic input to propagate
# through all _input handlers and their visibility/pause side effects settle
# before assertions print.
func _dispatch_cancel() -> void:
	var cancel_event := InputEventAction.new()
	cancel_event.action = &"ui_cancel"
	cancel_event.pressed = true
	Input.parse_input_event(cancel_event)
	await get_tree().process_frame
	await get_tree().process_frame

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void:
		print("SMOKE WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")

func _run() -> void:
	# Generator: 5 seeds must all validate, no curvature spikes.
	var valid_count: int = 0
	var worst_curv: float = 0.0
	var worst_path_v: float = 0.0
	var path_violations: int = 0
	for seed_index in range(5):
		var generated_circuit: Dictionary = CircuitGenerator.generate_circuit(4242 + seed_index * 104729)
		var built: Dictionary = CircuitBuilder.build_from_curve(generated_circuit["curve"], 10.0, generated_circuit["width_left"], generated_circuit["width_right"], Transform2D.IDENTITY)
		for slice in built["slices"]:
			var track_slice: TrackSlice = slice as TrackSlice
			worst_curv = maxf(worst_curv, absf(track_slice.curvature))
			var bound_min: float = maxf(track_slice.usable_min_v, -(track_slice.width_left - 6.0))
			var bound_max: float = minf(track_slice.usable_max_v, track_slice.width_right - 6.0)
			# Same non-degenerate test as the CircuitBuilder._compute_paths fallback.
			var has_edge_margin_bounds: bool = bound_min < 0.0 and bound_max > 0.0
			for path_index in range(3):
				var path_v: float = track_slice.get_path_v(path_index)
				worst_path_v = maxf(worst_path_v, absf(path_v))
				if path_v < track_slice.usable_min_v or path_v > track_slice.usable_max_v or (has_edge_margin_bounds and (path_v < bound_min or path_v > bound_max)):
					path_violations += 1
		if bool(generated_circuit.get("valid", false)):
			valid_count += 1
	print("SMOKE generator valid=", valid_count, "/5 worst_curv=", snappedf(worst_curv, 0.004), " worst_path_v=", snappedf(worst_path_v, 0.1), " path_violations=", path_violations)

	# Boot the real game.
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	# Main menu boots on top and pauses the tree; dismiss it before the waits.
	var main_menu: Node = main.get_node_or_null("MainMenu")
	print("SMOKE main_menu boot visible=", main_menu.visible if main_menu != null else "null", " paused=", get_tree().paused)
	if main_menu != null:
		main_menu.call("StartGame")
	print("SMOKE main_menu closed visible=", main_menu.visible if main_menu != null else "null", " paused=", get_tree().paused)
	# Esc layering: the garage opens the way the game opens it (the HUD button
	# emits UpgradesMenuButtonPressed, main.gd shows the garage). Opening the
	# garage does not pause the tree; Esc closes only the garage (MainMenu
	# ignores it while an overlay is visible), the next Esc opens the pause
	# menu, the third resumes - leaving the rest of the run unpaused.
	var garage: Node = main.get_node_or_null("UpgradesMenu")
	GameEvents.UpgradesMenuButtonPressed.emit()
	print("SMOKE esc_garage_opened garage_visible=", garage.visible if garage != null else "null", " paused=", get_tree().paused)
	await _dispatch_cancel()
	print("SMOKE esc_garage menu_visible=", main_menu.visible if main_menu != null else "null", " garage_visible=", garage.visible if garage != null else "null", " paused=", get_tree().paused)
	await _dispatch_cancel()
	print("SMOKE esc_open menu_visible=", main_menu.visible if main_menu != null else "null", " paused=", get_tree().paused)
	await _dispatch_cancel()
	print("SMOKE esc_resume menu_visible=", main_menu.visible if main_menu != null else "null", " paused=", get_tree().paused)
	# Settings opened from the paused menu: MainMenu pauses the tree, so it must
	# force SettingsMenu to PROCESS_MODE_ALWAYS (3) while the panel is open and
	# restore the saved mode (INHERIT = 0 for this scene) on close. Signals skip
	# process_mode input gating, so this proves wiring/visibility/enum, not real
	# mouse clicks while paused.
	await _dispatch_cancel()
	var settings_menu: Control = main.get_node_or_null("SettingsMenu") as Control
	# Read the button off MainMenu's own exported reference instead of a fixed
	# node path, so re-laying out the menu scene cannot silently break this step.
	var settings_button: Node = main_menu.get("settingsButton") as Node if main_menu != null else null
	if settings_button != null:
		settings_button.emit_signal("pressed")
	await get_tree().process_frame
	print("SMOKE settings_open main_visible=", main_menu.visible if main_menu != null else "null", " settings_visible=", settings_menu.visible if settings_menu != null else "null", " paused=", get_tree().paused, " settings_process_mode=", int(settings_menu.process_mode) if settings_menu != null else "null")
	# The panel's own close button just calls hide(); same effect from here.
	if settings_menu != null:
		settings_menu.hide()
	await get_tree().process_frame
	print("SMOKE settings_closed main_visible=", main_menu.visible if main_menu != null else "null", " settings_visible=", settings_menu.visible if settings_menu != null else "null", " paused=", get_tree().paused, " settings_process_mode=", int(settings_menu.process_mode) if settings_menu != null else "null")
	await _dispatch_cancel()
	print("SMOKE settings_resume main_visible=", main_menu.visible if main_menu != null else "null", " paused=", get_tree().paused)
	await get_tree().create_timer(0.5).timeout
	var track: Node = _find_by_script(main, "Track.gd")
	var main_node: Node = _find_by_script(main, "main.gd")
	var economy: Node = _find_by_script(main, "Economy.gd")
	var simulator: Node = track.get("simulator")
	var slices: Array = simulator.get("slices")
	var karts: Array = simulator.get("karts")
	var mugello_max_path_v: float = 0.0
	for slice in slices:
		for path_index in range(3):
			mugello_max_path_v = maxf(mugello_max_path_v, absf((slice as TrackSlice).get_path_v(path_index)))
	print("SMOKE boot slices=", slices.size(), " lap=", int(simulator.get("lap_length")), " karts=", karts.size(), " mugello_max_path_v=", snappedf(mugello_max_path_v, 0.1))
	# Authored lanes must stay inside the painted edge (the debug
	# drawer's visual_half_width), inset by half the biggest car:
	# Mugello boots first, so visual_half_width is Mugello's here.
	var mugello_visual_half: float = float((track.get("debug_drawer") as Node).get("visual_half_width"))
	var mugello_paths_beyond_paint: int = 0
	for slice in slices:
		var track_slice: TrackSlice = slice as TrackSlice
		if absf(track_slice.get_path_v(0)) > mugello_visual_half or absf(track_slice.get_path_v(2)) > mugello_visual_half:
			mugello_paths_beyond_paint += 1
	print("SMOKE mugello_paths_beyond_paint=", mugello_paths_beyond_paint, " visual_half=", snappedf(mugello_visual_half, 0.1))

	# Kart actually drives.
	var kart0: Node2D = karts[0]
	var position_before: Vector2 = kart0.position
	await get_tree().create_timer(3.0).timeout
	print("SMOKE kart_moved_3s=", int(kart0.position.distance_to(position_before)), " state=", kart0.get("state"))

	# Keys: F1 drawer, F2 speed cycle, F5 events toggle, F4 cheat (F2 must not pay via main).
	var drawer: Node = track.get("debug_drawer")
	track.call("_unhandled_input", _key(KEY_F1))
	print("SMOKE F1 drawer_visible=", drawer.visible if drawer != null else "null")
	track.call("_unhandled_input", _key(KEY_F1))
	track.call("_unhandled_input", _key(KEY_F2))
	print("SMOKE F2 time_scale=", simulator.get("time_scale"))
	track.call("_unhandled_input", _key(KEY_F2))
	track.call("_unhandled_input", _key(KEY_F2))
	track.call("_unhandled_input", _key(KEY_F5))
	print("SMOKE F5 events_enabled=", simulator.get("events_enabled"))
	track.call("_unhandled_input", _key(KEY_F5))
	print("SMOKE F5 events_enabled=", simulator.get("events_enabled"))
	var money_before_cheat: int = int(economy.get("currentMoney"))
	main_node.call("_unhandled_input", _key(KEY_F4))
	print("SMOKE F4 money_delta=", int(economy.get("currentMoney")) - money_before_cheat)

	# Pit spawns delayed while the upgrades menu is open (Session 6.3).
	var menu: Node = main.get_node_or_null("UpgradesMenu")
	if menu != null:
		menu.set("visible", true)
	var menu_money_label: Label = menu.get_node_or_null("MoneyLabel") as Label if menu != null else null
	print("SMOKE upgrades_menu_money=", menu_money_label.text if menu_money_label != null else "null", " expected=", int(economy.get("currentMoney")))
	GameEvents.IncreaseCarAmount.emit(2)
	await get_tree().create_timer(0.5).timeout
	print("SMOKE pit_spawn_while_menu_open karts=", (simulator.get("karts") as Array).size())
	if menu != null:
		menu.set("visible", false)
	await get_tree().create_timer(1.6).timeout
	print("SMOKE pit_spawn_after_menu_close karts=", (simulator.get("karts") as Array).size())

	# Catalogue: a class-targeted purchase adds exactly one kart of that
	# class, and class pace upgrades land only on karts of that class.
	var sport_count_before: int = 0
	for kart_entry in (simulator.get("karts") as Array):
		var entry_class: VehicleClassData = (kart_entry as Node2D).get("vehicle_class") as VehicleClassData
		if entry_class != null and entry_class.class_id == &"SportKart":
			sport_count_before += 1
	GameEvents.IncreaseCarAmountForClass.emit(1, &"SportKart")
	await get_tree().create_timer(1.6).timeout
	var sport_count_after: int = 0
	var pace_sport_kart: Node2D = null
	var pace_rental_kart: Node2D = null
	for kart_entry in (simulator.get("karts") as Array):
		var pace_class: VehicleClassData = (kart_entry as Node2D).get("vehicle_class") as VehicleClassData
		if pace_class == null:
			continue
		if pace_class.class_id == &"SportKart":
			sport_count_after += 1
			if pace_sport_kart == null:
				pace_sport_kart = kart_entry as Node2D
		elif pace_class.class_id == &"RentalKart" and pace_rental_kart == null:
			pace_rental_kart = kart_entry as Node2D
	print("SMOKE catalogue sport_spawn_delta=", sport_count_after - sport_count_before)
	# Signals are synchronous, so the kart multipliers are set by the time
	# the print runs; no extra wait needed.
	GameEvents.IncreaseClassSpeedMultiplier.emit(0.10, &"SportKart")
	GameEvents.IncreaseClassAccelerationMultiplier.emit(0.10, &"SportKart")
	GameEvents.IncreaseClassBrakingMultiplier.emit(0.10, &"SportKart")
	GameEvents.IncreaseClassGripMultiplier.emit(0.10, &"SportKart")
	print("SMOKE catalogue pace sport_speed_mult=", snappedf(float(pace_sport_kart.get("speed_multiplier")), 0.01) if pace_sport_kart != null else "null", " sport_accel_mult=", snappedf(float(pace_sport_kart.get("acceleration_multiplier")), 0.01) if pace_sport_kart != null else "null", " rental_speed_mult=", snappedf(float(pace_rental_kart.get("speed_multiplier")), 0.01) if pace_rental_kart != null else "null")

	# F3 procedural switch; karts keep moving on the new layout.
	var lap_before: float = float(simulator.get("lap_length"))
	track.call("_unhandled_input", _key(KEY_F3))
	await get_tree().create_timer(0.4).timeout
	var renderer: Node = track.get("procedural_renderer")
	kart0 = (simulator.get("karts") as Array)[0]
	position_before = kart0.position
	await get_tree().create_timer(2.0).timeout
	print("SMOKE F3 lap_changed=", int(simulator.get("lap_length")) != int(lap_before), " renderer_visible=", renderer.visible if renderer != null else "null", " kart_moved=", int(kart0.position.distance_to(position_before)))

	# Track switch button cycles Mugello -> Spa -> Silverstone -> Mugello
	# and leaves procedural mode (F3 above) for the authored circuit.
	var background_button: TextureButton = track.get_node_or_null("TextureButton") as TextureButton
	var switch_button: Button = track.get("switchTrackButton") as Button
	print("SMOKE track_switch initial text=", switch_button.text if switch_button != null else "null", " index=", track.get("_current_track_index"))
	for switch_step in range(3):
		if switch_button != null:
			switch_button.pressed.emit()
		await get_tree().create_timer(0.4).timeout
		var bg_path: String = background_button.texture_normal.resource_path if background_button != null and background_button.texture_normal != null else "null"
		var first_kart: Node2D = (simulator.get("karts") as Array)[0] as Node2D if (simulator.get("karts") as Array).size() > 0 else null
		var first_sprite: Sprite2D = first_kart.get_node_or_null("Sprite2D") as Sprite2D if first_kart != null else null
		print("SMOKE track_switch step=", switch_step + 1, " text=", switch_button.text if switch_button != null else "null", " index=", track.get("_current_track_index"), " bg=", bg_path, " lap=", int(simulator.get("lap_length")), " slices=", (simulator.get("slices") as Array).size(), " renderer_visible=", renderer.visible if renderer != null else "null", " sprite_scale=", snappedf(first_sprite.scale.x, 0.0001) if first_sprite != null else "null", " kart_width_scale=", snappedf(float(simulator.get("kart_width_scale")), 0.01), " visual_half=", snappedf(float(drawer.get("visual_half_width")), 0.1) if drawer != null else "null")
	kart0 = (simulator.get("karts") as Array)[0] if (simulator.get("karts") as Array).size() > 0 else null
	if kart0 != null:
		position_before = kart0.position
		await get_tree().create_timer(2.0).timeout
		print("SMOKE track_switch wrapped mugello kart_moved=", int(kart0.position.distance_to(position_before)))

	# Hold-to-boost: spool while the track button is held, release fades
	# back to 1.0, a kart spawned mid-boost joins at the current level
	# (regression: old multiply/divide left such a kart stuck at 0.2).
	# Prints boosted vs plain desired speed and the corner risk roll:
	# positive over the sharpest slice, zero on the straightest.
	track.call("OnBoostButtonDown")
	await get_tree().create_timer(1.2).timeout
	var boost_kart: Node2D = (simulator.get("karts") as Array)[0]
	print("SMOKE boost held multiplier=", snappedf(float(boost_kart.get("boost_multiplier")), 0.01), " guide_speed=", int(boost_kart.get("guide_speed")))
	GameEvents.IncreaseCarAmount.emit(1)
	await get_tree().create_timer(1.2).timeout
	var boosted_karts: Array = simulator.get("karts")
	var spawned_kart: Node2D = boosted_karts[boosted_karts.size() - 1]
	print("SMOKE boost mid_spawn multiplier=", snappedf(float(spawned_kart.get("boost_multiplier")), 0.01), " karts=", boosted_karts.size())
	track.call("OnBoostButtonUp")
	await get_tree().create_timer(0.8).timeout
	print("SMOKE boost released multiplier=", snappedf(float(boost_kart.get("boost_multiplier")), 0.01), " spawned=", snappedf(float(spawned_kart.get("boost_multiplier")), 0.01))
	var risk_kart: Node2D = boost_kart
	for candidate in boosted_karts:
		var candidate_state: int = int((candidate as Node2D).get("state"))
		if candidate_state != int(GameEnums.GuideState.MISTAKE) and candidate_state != int(GameEnums.GuideState.SPIN_RECOVERY):
			risk_kart = candidate as Node2D
			break
	var sharp_slice: TrackSlice = null
	var straight_slice: TrackSlice = null
	for slice_entry in simulator.get("slices"):
		var entry_slice: TrackSlice = slice_entry as TrackSlice
		if sharp_slice == null or absf(entry_slice.curvature) > absf(sharp_slice.curvature):
			sharp_slice = entry_slice
		if straight_slice == null or absf(entry_slice.curvature) < absf(straight_slice.curvature):
			straight_slice = entry_slice
	# Same synchronous block, so Track._process cannot overwrite the
	# manual boost value between setting and sampling it.
	risk_kart.set("boost_multiplier", 2.0)
	var desired_boosted: float = float(simulator.call("_desired_speed", risk_kart))
	risk_kart.set("boost_multiplier", 1.0)
	var desired_plain: float = float(simulator.call("_desired_speed", risk_kart))
	risk_kart.set("distance_along_track", sharp_slice.distance_along_track)
	risk_kart.set("boost_multiplier", 2.0)
	var grip_scale: float = sqrt(clampf(float(risk_kart.get("grip")) / 8.0, 0.5, 2.0))
	var safe_speed: float = sharp_slice.target_speed * grip_scale * float(risk_kart.get("corner_confidence"))
	risk_kart.set("guide_speed", safe_speed * 1.8)
	var risk_sharp: float = float(simulator.call("_boost_risk_chance_per_sec", risk_kart, sharp_slice))
	var risk_straight: float = float(simulator.call("_boost_risk_chance_per_sec", risk_kart, straight_slice))
	print("SMOKE boost desired boosted=", int(desired_boosted), " plain=", int(desired_plain), " risk_sharp=", snappedf(risk_sharp, 0.01), " risk_straight=", snappedf(risk_straight, 0.01))

	print("SMOKE ALL DONE")
	get_tree().quit()
