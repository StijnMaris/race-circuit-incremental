extends Node
func _ready() -> void:
	print("HARNESS BOOT")
	get_tree().create_timer(30.0).timeout.connect(func() -> void:
		print("HARNESS WATCHDOG")
		get_tree().quit()
	)
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	await get_tree().process_frame
	await get_tree().process_frame
	GameEvents.CheatAddCurrency.emit(100000)
	await get_tree().process_frame
	var garage: Node = main.get_node_or_null("UpgradesMenu")
	GameEvents.UpgradesMenuButtonPressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	if garage != null:
		garage.visible = true
	await get_tree().create_timer(1.0).timeout
	var manager: Node = garage.get_node_or_null("UpgradeManager")
	var to_buy: Array = ["BasePayStep","BuyNextJunk","BuyNextRental","BuyNextSport"]
	for target in to_buy:
		for ud in manager.call("GetUpgrades"):
			if String(ud.saveID) == target:
				GameEvents.UpgradeRequested.emit(ud)
				await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(2.0).timeout
	var conn = garage.get_node("Connections") as Node
	print("CONN COUNT=", conn.get_child_count())
	for c in conn.get_children():
		if c is Line2D:
			print("  LINE width=", (c as Line2D).width, " tex=", (c as Line2D).texture)
	var image: Image = get_viewport().get_texture().get_image()
	var out_path: String = "C:/Users/stijn/AppData/Local/Temp/opencode/dbg_check.png"
	var err: int = image.save_png(out_path)
	print("DBGSHOT saved=", out_path, " err=", err)
	get_tree().quit()
