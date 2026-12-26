extends Node

const WATCHDOG_SECONDS: float = 30.0


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void: get_tree().quit(2))
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var menu: Node = main.find_child("MainMenu", true, false)
	if menu != null:
		menu.call("StartGame")
	var track: Node = main.find_child("Track", true, false)
	await get_tree().create_timer(3.0).timeout
	var camera: CinematicCamera = track.get("cinematic_camera")
	camera.enter(track.get("simulator").karts[0])
	_wheel(track, MOUSE_BUTTON_WHEEL_UP)
	await get_tree().create_timer(2.0).timeout
	var world: Node2D = track.get("world_root")
	print("close active=%s scale=%.2f" % [camera.is_active(), world.scale.x])
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png(OS.get_temp_dir().path_join("opencode/close_zoom.png"))
	_wheel(track, MOUSE_BUTTON_WHEEL_DOWN)
	await get_tree().create_timer(2.0).timeout
	print("normal active=%s scale=%.2f" % [camera.is_active(), world.scale.x])
	get_tree().quit()


func _wheel(track: Node, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	track.call("_input", event)
