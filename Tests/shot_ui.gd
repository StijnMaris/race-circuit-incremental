extends Node
## Windowed screenshots of the UI: main menu, race HUD, upgrades menu.
## Run (NOT headless, needs a renderer):
## & "C:\Godot\Godot_v4.8-rc1_win64.exe" --path . res://Tests/shot_ui.tscn -- <out_dir>
## Watchdog quits after 40s.


func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func() -> void:
		print("SHOT WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://"
	GameEvents.CheatAddCurrency.emit(5000)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	await _shot(out_dir.path_join("ui_menu.png"))
	get_tree().paused = false
	var menu: Node = _find_by_script(main, "MainMenu.gd")
	if menu != null and menu is CanvasItem:
		(menu as CanvasItem).visible = false
	var track: Node = _find_by_script(main, "Track.gd")
	if track != null:
		track.call("_queue_pit_spawn", &"RentalKart")
	await get_tree().create_timer(4.0).timeout
	GameEvents.CheatAddCurrency.emit(5000)
	await get_tree().create_timer(0.3).timeout
	await _shot(out_dir.path_join("ui_hud.png"))
	GameEvents.UpgradesMenuButtonPressed.emit()
	await get_tree().create_timer(1.0).timeout
	await _shot(out_dir.path_join("ui_upgrades.png"))
	GameEvents.SettingsMenuButtonPressed.emit()
	await get_tree().create_timer(0.6).timeout
	await _shot(out_dir.path_join("ui_settings.png"))
	get_tree().quit()


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var err: int = image.save_png(path)
	print("SHOT saved=", path, " err=", err, " size=", image.get_size())


func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null
