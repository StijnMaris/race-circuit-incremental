extends Node

const WATCHDOG_SECONDS: float = 150.0
const FRAME_SAMPLES: int = 600
const FIELD_SIZE: int = 8
const ROUNDS: int = 2

var _label: String = ""


func _ready() -> void:
	seed(20261224)
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("FLOOR WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	_unlock_frame_rate()
	await _measure("empty scene, before the game loads")
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	main.get_node("MainMenu").call("StartGame")
	var simulator: RaceSimulator = _find_simulator(main)
	var track: Node = simulator.get_parent()
	while track.get("simulator") != simulator:
		track = track.get_parent()
	_unlock_frame_rate()
	while simulator.karts.size() < FIELD_SIZE:
		track.call("_spawn_kart", false, &"GT4")
	for warm in range(240):
		await get_tree().process_frame
	for round_index in range(ROUNDS):
		await _measure("full game")
		simulator.set_process(false)
		await _measure("simulation off")
		main.process_mode = Node.PROCESS_MODE_DISABLED
		await _measure("all game scripts off")
		for child in main.get_children():
			if child is CanvasItem or child is CanvasLayer:
				var was_visible: bool = child.visible
				child.visible = false
				await _measure("  scripts off, hidden: %s" % child.name)
				child.visible = was_visible
		var shown: Array[Node] = []
		for child in main.get_children():
			if (child is CanvasItem or child is CanvasLayer) and child.visible:
				child.visible = false
				shown.append(child)
		await _measure("scripts off, everything hidden")
		for child in shown:
			child.visible = true
		main.process_mode = Node.PROCESS_MODE_INHERIT
		simulator.set_process(true)
	main.free()
	await _measure("empty scene, after the game is freed")
	print("FLOOR ALL DONE")
	get_tree().quit()


func _unlock_frame_rate() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0


func _measure(label: String) -> void:
	for warm in range(30):
		await get_tree().process_frame
	var frames: Array[float] = []
	var last: int = Time.get_ticks_usec()
	for index in range(FRAME_SAMPLES):
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		frames.append(float(now - last) / 1000.0)
		last = now
	frames.sort()
	var total: float = 0.0
	for value in frames:
		total += value
	print("FLOOR %-48s avg_ms=%.2f median_ms=%.2f draw_calls=%d" % [label, total / FRAME_SAMPLES, frames[FRAME_SAMPLES / 2], int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])


func _find_simulator(node: Node) -> RaceSimulator:
	if node is RaceSimulator:
		return node
	for child in node.get_children():
		var found: RaceSimulator = _find_simulator(child)
		if found != null:
			return found
	return null
