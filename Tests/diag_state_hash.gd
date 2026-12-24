extends Node

const WATCHDOG_SECONDS: float = 280.0
const FIELD_SIZE: int = 16
const STEPS: int = 2700
const PRINT_EVERY: int = 900
const CLASS_IDS: Array[StringName] = [&"JunkKart", &"RentalKart", &"SportKart", &"MX5", &"GT4", &"Formula4", &"GT3", &"Formula1"]


func _ready() -> void:
	seed(20261224)
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("STATEHASH WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	for track_index in range(3):
		seed(100 + track_index)
		var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
		add_child(main)
		main.get_node("MainMenu").call("StartGame")
		var track: Node = _find(main)
		var simulator: RaceSimulator = track.get("simulator") as RaceSimulator
		simulator.set_process(false)
		track.set_process(false)
		var names: PackedStringArray = track.get("trackNames")
		track.call("_apply_track", track_index)
		for index in range(simulator.karts.size(), FIELD_SIZE):
			track.call("_spawn_kart", false, CLASS_IDS[index % CLASS_IDS.size()])
		for index in range(FIELD_SIZE):
			simulator.karts[index].fuel = 25.0 + 5.0 * index
		var running: int = 0
		var states: Dictionary = {}
		for step in range(STEPS):
			var boost: float = 1.5 if (step / 600) % 3 == 2 else 1.0
			for kart in simulator.karts:
				kart.boost_multiplier = boost
			simulator._step_guide(RaceSimulator.FIXED_DT)
			simulator._step_body(RaceSimulator.FIXED_DT)
			simulator._resolve_bumps()
			for kart in simulator.karts:
				running = hash([running, kart.position, kart.velocity, kart.heading, kart.guide_speed, kart.lateral_offset, kart.fuel, int(kart.state)])
				states[int(kart.state)] = int(states.get(int(kart.state), 0)) + 1
			if (step + 1) % PRINT_EVERY == 0:
				print("STATEHASH %s step=%d hash=%d" % [names[track_index], step + 1, running])
				await get_tree().process_frame
		print("STATEHASH %s frames_by_state=%s" % [names[track_index], states])
		main.free()
	print("STATEHASH ALL DONE")
	get_tree().quit()


func _find(node: Node) -> Node:
	var script: Script = node.get_script()
	if script != null and script.resource_path.ends_with("/Track.gd"):
		return node
	for child in node.get_children():
		var found: Node = _find(child)
		if found != null:
			return found
	return null
