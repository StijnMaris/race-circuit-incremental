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

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	# Generator: 5 seeds must all validate, no curvature spikes.
	var valid_count: int = 0
	var worst_curv: float = 0.0
	var worst_racing_v: float = 0.0
	for seed_index in range(5):
		var generated_circuit: Dictionary = CircuitGenerator.generate_circuit(4242 + seed_index * 104729)
		var built: Dictionary = CircuitBuilder.build_from_curve(generated_circuit["curve"], 10.0, generated_circuit["width_left"], generated_circuit["width_right"], Transform2D.IDENTITY)
		for slice in built["slices"]:
			worst_curv = maxf(worst_curv, absf((slice as TrackSlice).curvature))
			worst_racing_v = maxf(worst_racing_v, absf((slice as TrackSlice).racing_line_v))
		if bool(generated_circuit.get("valid", false)):
			valid_count += 1
	print("SMOKE generator valid=", valid_count, "/5 worst_curv=", snappedf(worst_curv, 0.004), " worst_racing_v=", snappedf(worst_racing_v, 0.1))

	# Boot the real game.
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	var track: Node = _find_by_script(main, "Track.gd")
	var main_node: Node = _find_by_script(main, "main.gd")
	var economy: Node = _find_by_script(main, "Economy.gd")
	var simulator: Node = track.get("simulator")
	var slices: Array = simulator.get("slices")
	var karts: Array = simulator.get("karts")
	var mugello_max_v: float = 0.0
	for slice in slices:
		mugello_max_v = maxf(mugello_max_v, absf((slice as TrackSlice).racing_line_v))
	print("SMOKE boot slices=", slices.size(), " lap=", int(simulator.get("lap_length")), " karts=", karts.size(), " mugello_max_v=", snappedf(mugello_max_v, 0.1))

	# Kart actually drives.
	var kart0: Node2D = karts[0]
	var position_before: Vector2 = kart0.position
	await get_tree().create_timer(3.0).timeout
	print("SMOKE kart_moved_3s=", int(kart0.position.distance_to(position_before)), " state=", kart0.get("state"))

	# Keys: F1 drawer, F2 speed cycle, F4 cheat (F2 must not pay via main).
	var drawer: Node = track.get("debug_drawer")
	track.call("_unhandled_input", _key(KEY_F1))
	print("SMOKE F1 drawer_visible=", drawer.visible if drawer != null else "null")
	track.call("_unhandled_input", _key(KEY_F1))
	track.call("_unhandled_input", _key(KEY_F2))
	print("SMOKE F2 time_scale=", simulator.get("time_scale"))
	track.call("_unhandled_input", _key(KEY_F2))
	track.call("_unhandled_input", _key(KEY_F2))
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

	# F3 procedural switch; karts keep moving on the new layout.
	var lap_before: float = float(simulator.get("lap_length"))
	track.call("_unhandled_input", _key(KEY_F3))
	await get_tree().create_timer(0.4).timeout
	var renderer: Node = track.get("procedural_renderer")
	kart0 = (simulator.get("karts") as Array)[0]
	position_before = kart0.position
	await get_tree().create_timer(2.0).timeout
	print("SMOKE F3 lap_changed=", int(simulator.get("lap_length")) != int(lap_before), " renderer_visible=", renderer.visible if renderer != null else "null", " kart_moved=", int(kart0.position.distance_to(position_before)))

	print("SMOKE ALL DONE")
	get_tree().quit()
