extends Node

var _paid: int = 0


func _ready() -> void:
	get_tree().create_timer(30.0, true, false, true).timeout.connect(func() -> void:
		print("PPIT WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	var track: Node = _find_by_script(main, "Track.gd")
	var economy: Node = _find_by_script(main, "Economy.gd")
	var simulator: Node = track.get("simulator")
	simulator.call("set_mistakes_enabled", false)
	while (simulator.get("karts") as Array).size() < 2:
		track.call("_queue_pit_spawn", &"")
		await get_tree().create_timer(1.0).timeout
	var karts: Array = simulator.get("karts")
	var passing: Node = karts[0]
	var passed: Node = karts[1]
	GameEvents.PassBonusPaid.connect(func(_a: Node2D, _b: Node2D, _amount: int) -> void:
		_paid += 1
	)
	var results: Dictionary = {}
	results["control"] = _try(economy, passing, passed, 3, 3, 0.0, 0.0)
	results["passing_in_merge_cooldown"] = _try(economy, passing, passed, 3, 3, 2.0, 0.0)
	results["passed_in_merge_cooldown"] = _try(economy, passing, passed, 3, 3, 0.0, 2.0)
	results["passed_has_zero_laps"] = _try(economy, passing, passed, 3, 0, 0.0, 0.0)
	print("PPIT paid(1=yes) ", results)
	var ok: bool = results["control"] == 1 and results["passing_in_merge_cooldown"] == 0 and results["passed_in_merge_cooldown"] == 0 and results["passed_has_zero_laps"] == 0
	print("PPIT RESULT ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _try(economy: Node, passing: Node, passed: Node, passing_laps: int, passed_laps: int, passing_timer: float, passed_timer: float) -> int:
	economy.call("OnKartLapCompleted", passing)
	passing.set("laps_completed", passing_laps)
	passed.set("laps_completed", passed_laps)
	passing.set("pit_merge_timer", passing_timer)
	passed.set("pit_merge_timer", passed_timer)
	var before: int = _paid
	GameEvents.OvertakeCompleted.emit(passing, passed)
	passing.set("pit_merge_timer", 0.0)
	passed.set("pit_merge_timer", 0.0)
	return _paid - before


func _find_by_script(node: Node, script_name: String) -> Node:
	var script: Script = node.get_script() as Script
	if script != null and script.resource_path.ends_with(script_name):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, script_name)
		if found != null:
			return found
	return null
