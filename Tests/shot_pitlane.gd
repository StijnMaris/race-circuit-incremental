extends Node
## Windowed screenshot of the pit lane with the F1 debug overlay on.
## Run (NOT headless, needs a renderer):
## & "C:\Godot\Godot_v4.8-rc1_win64.exe" --path . res://Tests/shot_pitlane.tscn -- <out_png_path>
## Saves the full viewport after the first kart has left the pit lane.
## Watchdog quits after 40s.


func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func() -> void:
		print("SHOT WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_path: String = args[0] if args.size() > 0 else "user://pitlane.png"
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	var menu: Node = _find_by_script(main, "MainMenu.gd")
	if menu != null and menu is CanvasItem:
		(menu as CanvasItem).visible = false
	var track: Node = _find_by_script(main, "Track.gd")
	var drawer: CanvasItem = track.get("debug_drawer")
	if drawer != null:
		drawer.visible = true
	var simulator: Node = track.get("simulator")
	simulator.call("set_mistakes_enabled", false)
	track.call("_queue_pit_spawn", &"SportKart")
	await get_tree().create_timer(2.6).timeout
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var err: int = image.save_png(out_path)
	print("SHOT saved=", out_path, " err=", err, " size=", image.get_size())
	get_tree().quit()


func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null
