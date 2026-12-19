extends Node
## Spin diagnostic: with events DISABLED, does the kart body pirouette
## (heading accumulates full turns) while its guide state stays CRUISE?
## Run headless:
## & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_spin.tscn
## Boots the game, turns events OFF via RaceSimulator.set_events_enabled(false),
## samples kart 0 on Mugello then generated seed index 2.
## Prints SPIN lines; watchdog quits after 180s.

func _ready() -> void:
	get_tree().create_timer(180.0).timeout.connect(func() -> void:
		print("SPIN WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")

func _run() -> void:
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	var track: Node = _find_by_script(main, "Track.gd")
	var simulator: Node = track.get("simulator")
	simulator.call("set_mistakes_enabled", false)
	simulator.call("set_overtaking_enabled", false)
	print("SPIN mistakes_enabled=", simulator.get("mistakes_enabled"), " overtaking_enabled=", simulator.get("overtaking_enabled"))
	await _sample(simulator, "mugello", 22.0)
	track.call("_apply_new_procedural_circuit", 4242 + 2 * 104729)
	await get_tree().create_timer(0.5).timeout
	simulator.call("set_events_enabled", false)
	await _sample(simulator, "generated-seed2", 22.0)
	print("SPIN ALL DONE")
	await get_tree().create_timer(0.2).timeout
	get_tree().quit()

func _sample(simulator: Node, label: String, seconds: float) -> void:
	var karts: Array = simulator.get("karts")
	if karts.is_empty():
		print("SPIN ", label, " NO KARTS")
		return
	var kart: Node = karts[0]
	var waited: float = 0.0
	var prev_heading: float = float(kart.get("heading"))
	var cum_abs_rot_deg: float = 0.0
	var max_abs_slip: float = 0.0
	var high_slip_samples: int = 0
	var samples: int = 0
	var state_counts: Dictionary = {}
	var min_speed_at_high_slip: float = 9999.0
	while waited < seconds:
		await get_tree().create_timer(0.05).timeout
		waited += 0.05
		var heading: float = float(kart.get("heading"))
		var delta_deg: float = rad_to_deg(wrapf(heading - prev_heading, -PI, PI))
		prev_heading = heading
		cum_abs_rot_deg += absf(delta_deg)
		var slip_deg: float = absf(rad_to_deg(float(kart.get("slip_angle"))))
		max_abs_slip = maxf(max_abs_slip, slip_deg)
		if slip_deg > 60.0:
			high_slip_samples += 1
			min_speed_at_high_slip = minf(min_speed_at_high_slip, float(kart.get("guide_speed")))
		var state_val: int = int(kart.get("state"))
		state_counts[state_val] = int(state_counts.get(state_val, 0)) + 1
		samples += 1
	print("SPIN ", label, " n=", samples, " cum_abs_heading_rot_deg=", int(cum_abs_rot_deg), " max_abs_slip_deg=", snappedf(max_abs_slip, 0.1), " high_slip_samples=", high_slip_samples, " min_speed_at_high_slip=", snappedf(min_speed_at_high_slip, 0.0) if high_slip_samples > 0 else -1, " states=", state_counts, " mistakes_enabled=", simulator.get("mistakes_enabled"), " overtaking_enabled=", simulator.get("overtaking_enabled"))

func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null
