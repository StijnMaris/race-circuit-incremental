extends Node
## Headless harness for the cinematic follow camera (Session 4.1).
## Run: & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/cinematic_check.tscn
## Prints CINEMATIC PASS / FAIL lines, CINEMATIC RESULT fails=<n>, then
## CINEMATIC ALL DONE. Exit code is 1 when any check failed.

var _fails: int = 0

func _check(check_name: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("CINEMATIC PASS ", check_name)
	else:
		_fails += 1
		print("CINEMATIC FAIL ", check_name, " ", detail)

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

func _mb_pressed(pos: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	return ev

# Esc through the real input pipeline; two frames let handlers settle.
func _dispatch_cancel() -> void:
	var cancel_event := InputEventAction.new()
	cancel_event.action = &"ui_cancel"
	cancel_event.pressed = true
	Input.parse_input_event(cancel_event)
	await get_tree().process_frame
	await get_tree().process_frame
	var release_event := InputEventAction.new()
	release_event.action = &"ui_cancel"
	release_event.pressed = false
	Input.parse_input_event(release_event)
	await get_tree().process_frame

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame

func _is_active(cam: Node) -> bool:
	return cam != null and bool(cam.call("is_active"))

var _boost_max_dev: float = 0.0

func _sample_boost(track: Node) -> void:
	_boost_max_dev = maxf(_boost_max_dev, absf(float(track.get("_current_boost_multiplier")) - 1.0))

# Mouse clicks call track._input directly instead of Input.parse_input_event:
# in headless mode the window is not 1920x1080, and the canvas_items stretch
# rescales mouse positions sent through the pipeline, so they would miss the
# karts. Tab and Esc are not positional, so they stay on the real pipeline.
# Samples the boost multiplier every frame after the click.
func _click_kart(track: Node, world_root: Node2D, kart: Node2D, _cam: Node = null) -> void:
	var screen_pos: Vector2 = world_root.get_global_transform() * kart.position
	track.call("_input", _mb_pressed(screen_pos))
	for i in range(4):
		await get_tree().process_frame
		_sample_boost(track)

func _tab_via_pipeline() -> void:
	var press := InputEventKey.new()
	press.keycode = KEY_TAB
	press.physical_keycode = KEY_TAB
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventKey.new()
	release.keycode = KEY_TAB
	release.physical_keycode = KEY_TAB
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(2)

func _whole(value: float) -> bool:
	return absf(value - roundf(value)) < 0.0001

func _ready() -> void:
	get_tree().create_timer(180.0).timeout.connect(func() -> void:
		print("CINEMATIC WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")

func _run() -> void:
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	await _frames(2)

	var track: Node = _find_by_script(main, "Track.gd")
	var ui: Control = main.get_node_or_null("MainViewUI") as Control
	if ui == null:
		ui = _find_by_script(main, "MainViewUi.gd") as Control
	var garage: Node = main.get_node_or_null("UpgradesMenu")
	_check("setup_track", track != null, "Track.gd node not found")
	if track == null:
		_finish()
		return
	var simulator: Node = track.get("simulator")
	var world_root: Node2D = track.get("world_root") as Node2D
	var cam: Node = track.get("cinematic_camera")
	_check("setup_nodes", simulator != null and world_root != null and cam != null, "simulator=%s world_root=%s cam=%s" % [simulator, world_root, cam])
	if simulator == null or world_root == null or cam == null:
		_finish()
		return

	# 1. Boot track (Mugello, authored photo track): world_root identity while inactive.
	await get_tree().create_timer(0.5).timeout
	_check("world_root_identity_at_boot", world_root.scale.is_equal_approx(Vector2.ONE) and world_root.position.is_equal_approx(Vector2.ZERO), "scale=%s pos=%s" % [world_root.scale, world_root.position])
	var track_image: TextureRect = track.get("world_track_image") as TextureRect
	_check("mugello_track_image_visible", track_image != null and track_image.visible and track_image.texture != null and track_image.get_parent() == world_root, "image=%s visible=%s texture=%s parent_ok=%s" % [track_image, track_image.visible if track_image != null else "null", track_image.texture if track_image != null else "null", track_image.get_parent() == world_root if track_image != null else "null"])

	# Make sure retargeting can be tested: queue pit spawns up to 3 karts.
	GameEvents.IncreaseCarAmount.emit(3)
	var spawn_wait: float = 0.0
	while (simulator.get("karts") as Array).size() < 3 and spawn_wait < 15.0:
		await get_tree().create_timer(0.25).timeout
		spawn_wait += 0.25
	_check("have_three_karts", (simulator.get("karts") as Array).size() >= 3, "karts=%d after %.2fs" % [(simulator.get("karts") as Array).size(), spawn_wait])

	var karts: Array = simulator.get("karts") as Array
	_check("have_karts", karts.size() >= 1, "karts=%d" % karts.size())
	if karts.is_empty():
		_finish()
		return
	var kart0: Node2D = karts[0] as Node2D

	# 5 (part). HUD rect before entering.
	var ui_rect_before: Rect2 = ui.get_global_rect() if ui != null else Rect2()
	_check("hud_found", ui != null, "MainViewUI not found")

	# 2. Click on a kart.
	await _click_kart(track, world_root, kart0, cam)
	_check("click_kart_active", _is_active(cam), "active=%s" % _is_active(cam))
	_check("click_kart_no_boost", not bool(track.get("_boost_held")) and _boost_max_dev <= 0.001, "_boost_held=%s max_boost_deviation=%s" % [track.get("_boost_held"), _boost_max_dev])
	var target_first: Variant = cam.get("_target")

	# 5 (part). HUD rect while active.
	await _frames(2)
	var ui_rect_active: Rect2 = ui.get_global_rect() if ui != null else Rect2()
	_check("hud_rect_unchanged_active", ui_rect_before.is_equal_approx(ui_rect_active), "before=%s active=%s" % [ui_rect_before, ui_rect_active])

	# 3. Click another kart while active.
	if karts.size() >= 2:
		# Pick a kart farther than 2x the pick radius (screen px) from the
		# current target so the nearest-kart pick cannot land on the same kart.
		var pick_radius: float = 30.0
		var pick_config: Variant = track.get("configData")
		if pick_config != null and pick_config.get("cinematic_pick_radius") != null:
			pick_radius = float(pick_config.get("cinematic_pick_radius"))
		var other: Node2D = null
		for attempt in range(6):
			karts = simulator.get("karts") as Array
			var target_node: Node2D = cam.get("_target") as Node2D
			if target_node != null:
				var target_screen: Vector2 = world_root.get_global_transform() * target_node.position
				for k in karts:
					var kart_node: Node2D = k as Node2D
					if kart_node == null or kart_node == target_node:
						continue
					if (world_root.get_global_transform() * kart_node.position).distance_to(target_screen) > 2.0 * pick_radius:
						other = kart_node
						break
			if other != null:
				break
			await get_tree().create_timer(0.5).timeout
		if other == null:
			_check("click_other_kart_target_changes", false, "no kart farther than %.1f px from the target after retries" % (2.0 * pick_radius))
		else:
			var target_before_click: Variant = cam.get("_target")
			await _click_kart(track, world_root, other, cam)
			_check("click_other_kart_target_changes", _is_active(cam) and cam.get("_target") != target_before_click, "active=%s target_same=%s" % [_is_active(cam), cam.get("_target") == target_before_click])
	else:
		print("CINEMATIC SKIP click_other_kart_target_changes (only 1 kart)")

	# 4. Click empty space (>= 200 px from every kart).
	var empty_screen: Variant = null
	var xform: Transform2D = world_root.get_global_transform()
	var view_size: Vector2 = get_viewport().get_visible_rect().size
	var step: float = 40.0
	var sx: float = 20.0
	while sx < view_size.x and empty_screen == null:
		var sy: float = 20.0
		while sy < view_size.y and empty_screen == null:
			var candidate := Vector2(sx, sy)
			var clear: bool = true
			for k in karts:
				if (xform * (k as Node2D).position).distance_to(candidate) < 200.0:
					clear = false
					break
			if clear:
				empty_screen = candidate
			sy += step
		sx += step
	if empty_screen == null:
		# Fall back to far outside the viewport; still >= 200 px from karts if so.
		empty_screen = Vector2(-5000.0, -5000.0)
	track.call("_input", _mb_pressed(empty_screen as Vector2))
	await _frames(4)
	_check("click_empty_inactive", not _is_active(cam), "active=%s point=%s" % [_is_active(cam), empty_screen])

	# 5 (part). HUD rect after exiting.
	await _frames(2)
	var ui_rect_after: Rect2 = ui.get_global_rect() if ui != null else Rect2()
	_check("hud_rect_unchanged_after", ui_rect_before.is_equal_approx(ui_rect_after), "before=%s after=%s" % [ui_rect_before, ui_rect_after])

	# 6. Hotkeys.
	track.call("_unhandled_input", _key(KEY_C))
	await _frames(2)
	_check("key_c_active", _is_active(cam), "active=%s" % _is_active(cam))
	var target_before_tab: Variant = cam.get("_target")
	# Tab through the real pipeline with a HUD button holding focus.
	var focus_button: Control = ui.get_node_or_null("SettingsButton") as Control if ui != null else null
	_check("tab_focus_button_found", focus_button != null, "MainViewUI/SettingsButton missing")
	if focus_button != null:
		focus_button.grab_focus()
	await _tab_via_pipeline()
	get_viewport().gui_release_focus()
	_check("key_tab_active", _is_active(cam), "active=%s" % _is_active(cam))
	if karts.size() >= 2:
		_check("key_tab_changes_target", cam.get("_target") != target_before_tab, "target unchanged")
	else:
		print("CINEMATIC SKIP key_tab_changes_target (only 1 kart)")

	# 7. Esc via real pipeline while active.
	await _dispatch_cancel()
	_check("esc_exits_follow", not _is_active(cam), "active=%s" % _is_active(cam))
	_check("esc_menu_stays_hidden", main_menu != null and not main_menu.visible, "menu_visible=%s" % (main_menu.visible if main_menu != null else "null"))
	_check("esc_tree_not_paused", not get_tree().paused, "paused=%s" % get_tree().paused)
	await _dispatch_cancel()
	_check("esc_second_opens_pause_menu", main_menu != null and main_menu.visible, "menu_visible=%s" % (main_menu.visible if main_menu != null else "null"))
	# Close the pause menu again and make sure the tree runs.
	await _dispatch_cancel()
	_check("esc_menu_closed_unpaused", main_menu != null and not main_menu.visible and not get_tree().paused, "menu_visible=%s paused=%s" % [main_menu.visible if main_menu != null else "null", get_tree().paused])
	# Safety net so later checks run even if the third Esc did not close it.
	if main_menu != null and main_menu.visible:
		main_menu.call("StartGame")
		await _frames(2)
	get_tree().paused = false

	# 8. Whole-pixel transform while following after zoom settles.
	var zoom: float = 2.0
	var config: Variant = track.get("configData")
	if config != null and config.get("cinematic_zoom") != null:
		zoom = float(config.get("cinematic_zoom"))
	karts = simulator.get("karts") as Array
	if not _is_active(cam):
		track.call("_unhandled_input", _key(KEY_C))
	await get_tree().create_timer(0.7).timeout
	_check("pixel_snap_active", _is_active(cam), "camera not active for pixel check")
	_check("pixel_snap_whole_position", _whole(world_root.position.x) and _whole(world_root.position.y), "pos=%s" % world_root.position)
	_check("pixel_snap_scale", world_root.scale.is_equal_approx(Vector2(zoom, zoom)), "scale=%s expected=%s" % [world_root.scale, zoom])
	var image_scale: Vector2 = track_image.get_global_transform().get_scale() if track_image != null else Vector2.ZERO
	_check("mugello_image_zooms", track_image != null and image_scale.is_equal_approx(Vector2(zoom, zoom)), "image_global_scale=%s expected=%s" % [image_scale, zoom])
	var garage_button: Control = ui.get_node_or_null("UpgradesButton") as Control if ui != null else null
	_check("garage_button_hidden_while_following", garage_button != null and not garage_button.visible, "button=%s visible=%s" % [garage_button, garage_button.visible if garage_button != null else "null"])

	# 10. Upgrades menu suspends follow (done while still following).
	if garage != null:
		garage.set("visible", true)
		var pos_before_menu: Vector2 = world_root.position
		await get_tree().create_timer(0.3).timeout
		_check("garage_suspends_follow", world_root.position.is_equal_approx(pos_before_menu), "before=%s after=%s" % [pos_before_menu, world_root.position])
		garage.set("visible", false)
		await _frames(2)
	else:
		_check("garage_suspends_follow", false, "UpgradesMenu node not found")

	# Esc with the garage open closes only the garage; follow stays active.
	if not _is_active(cam):
		track.call("_unhandled_input", _key(KEY_C))
		await _frames(2)
	GameEvents.UpgradesMenuButtonPressed.emit()
	await _frames(2)
	_check("garage_opened_for_esc", garage != null and garage.visible, "garage_visible=%s" % (garage.visible if garage != null else "null"))
	await _dispatch_cancel()
	_check("garage_esc_keeps_follow", garage != null and not garage.visible and _is_active(cam), "garage_visible=%s active=%s" % [garage.visible if garage != null else "null", _is_active(cam)])
	await _dispatch_cancel()
	_check("garage_esc_second_exits_follow", not _is_active(cam), "active=%s" % _is_active(cam))
	if main_menu != null and main_menu.visible:
		main_menu.call("StartGame")
		await _frames(2)
	get_tree().paused = false

	# Re-enter mid-exit: no position jump.
	if not _is_active(cam):
		track.call("_unhandled_input", _key(KEY_C))
		await get_tree().create_timer(0.5).timeout
	var reenter_target: Kart = cam.get("_target") as Kart
	_check("reenter_target_found", reenter_target != null, "cam._target null")
	if reenter_target != null:
		cam.call("exit")
		await get_tree().create_timer(0.1).timeout
		var pos_mid_exit: Vector2 = world_root.position
		cam.call("enter", reenter_target)
		await _frames(1)
		var jump: float = world_root.position.distance_to(pos_mid_exit)
		_check("reenter_during_exit", jump < 40.0 and _is_active(cam), "jump=%.1f px active=%s" % [jump, _is_active(cam)])
		cam.call("exit")
		await get_tree().create_timer(0.7).timeout
		_check("reenter_then_exit_identity", world_root.scale.is_equal_approx(Vector2.ONE) and world_root.position.is_equal_approx(Vector2.ZERO), "scale=%s pos=%s" % [world_root.scale, world_root.position])

	# Garage button comes back after follow ends.
	if _is_active(cam):
		cam.call("exit")
		await get_tree().create_timer(0.7).timeout
	_check("garage_button_restored", garage_button != null and garage_button.visible, "button=%s visible=%s" % [garage_button, garage_button.visible if garage_button != null else "null"])

	# Track switch while following resets the camera right away (Spa, then back).
	var switch_target: Kart = (simulator.get("karts") as Array)[0] as Kart if (simulator.get("karts") as Array).size() > 0 else null
	_check("track_switch_target_found", switch_target != null, "no kart")
	if switch_target != null and track.has_method("_apply_track"):
		cam.call("enter", switch_target)
		await get_tree().create_timer(0.5).timeout
		track.call("_apply_track", 1)
		_check("track_switch_resets_camera", not _is_active(cam) and world_root.scale.is_equal_approx(Vector2.ONE) and world_root.position.is_equal_approx(Vector2.ZERO), "active=%s scale=%s pos=%s" % [_is_active(cam), world_root.scale, world_root.position])
		await get_tree().create_timer(0.5).timeout
		track.call("_apply_track", 0)
		await get_tree().create_timer(0.5).timeout
	else:
		_check("track_switch_resets_camera", false, "Track._apply_track missing or no kart")

	# F3 while mid-exit: identity immediately.
	var f3_target: Kart = (simulator.get("karts") as Array)[0] as Kart if (simulator.get("karts") as Array).size() > 0 else null
	_check("f3_mid_exit_target_found", f3_target != null, "no kart")
	if f3_target != null:
		cam.call("enter", f3_target)
		await get_tree().create_timer(0.5).timeout
		cam.call("exit")
		track.call("_unhandled_input", _key(KEY_F3))
		await _frames(1)
		_check("f3_mid_exit_identity", world_root.scale.is_equal_approx(Vector2.ONE) and world_root.position.is_equal_approx(Vector2.ZERO) and not _is_active(cam), "scale=%s pos=%s active=%s" % [world_root.scale, world_root.position, _is_active(cam)])
		await get_tree().create_timer(0.5).timeout

	# Short procedural section (F3 pressed above).
	_check("procedural_identity_after_f3", world_root.scale.is_equal_approx(Vector2.ONE) and world_root.position.is_equal_approx(Vector2.ZERO), "scale=%s pos=%s" % [world_root.scale, world_root.position])
	_check("procedural_track_image_hidden", track_image != null and not track_image.visible, "image=%s visible=%s" % [track_image, track_image.visible if track_image != null else "null"])
	var proc_karts: Array = simulator.get("karts") as Array
	if proc_karts.size() > 0:
		await _click_kart(track, world_root, proc_karts[0] as Node2D, cam)
		_check("procedural_click_enters_follow", _is_active(cam), "active=%s" % _is_active(cam))
	else:
		_check("procedural_click_enters_follow", false, "no karts after F3")

	# 9. Load at 4x while following.
	if not _is_active(cam):
		track.call("_unhandled_input", _key(KEY_C))
		await _frames(2)
	simulator.set("time_scale", 4.0)
	var count_before: int = (simulator.get("karts") as Array).size()
	var to_add: int = maxi(0, 40 - count_before)
	if to_add > 0:
		GameEvents.IncreaseCarAmount.emit(to_add)
	var waited: float = 0.0
	while (simulator.get("karts") as Array).size() < 40 and waited < 60.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	var kart_total: int = (simulator.get("karts") as Array).size()
	_check("load_4x_kart_count", kart_total >= 40, "karts=%d after %.1fs" % [kart_total, waited])
	var still_active: bool = _is_active(cam)
	var target_obj: Variant = cam.get("_target")
	var target_valid: bool = target_obj != null and is_instance_valid(target_obj) and (simulator.get("karts") as Array).has(target_obj)
	# Active with a live target, or cleanly exited (inactive, identity transform).
	var clean: bool = (still_active and target_valid) or (not still_active and world_root.scale.is_equal_approx(Vector2.ONE))
	_check("load_4x_camera_state", clean, "active=%s target_valid=%s scale=%s" % [still_active, target_valid, world_root.scale])
	simulator.set("time_scale", 1.0)
	cam.call("exit")
	await get_tree().create_timer(0.7).timeout
	_check("final_exit_world_root_identity", world_root.scale.is_equal_approx(Vector2.ONE) and world_root.position.is_equal_approx(Vector2.ZERO), "scale=%s pos=%s" % [world_root.scale, world_root.position])

	_finish()

func _finish() -> void:
	print("CINEMATIC RESULT fails=", _fails)
	print("CINEMATIC ALL DONE")
	get_tree().quit(1 if _fails > 0 else 0)
