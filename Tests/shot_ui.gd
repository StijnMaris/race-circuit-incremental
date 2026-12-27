extends Node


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
	(main.get_node("SettingsMenu") as Control).hide()
	for overlay_name: String in ["CreditsMenu", "SaveSlotsMenu"]:
		var overlay := main.get_node(overlay_name) as Control
		if overlay.has_method("open"):
			overlay.call("open")
		else:
			overlay.show()
		await get_tree().create_timer(0.3).timeout
		await _shot(out_dir.path_join("ui_%s.png" % overlay_name.to_snake_case()))
		overlay.hide()
	(menu as CanvasItem).hide()
	await _shoot_unlocked_garage(main, out_dir)
	var upgrades_menu := main.get_node("UpgradesMenu") as Control
	upgrades_menu.hide()
	GameEvents.UpgradesMenuVisibilityChanged.emit(false)
	var follow_panel := _find_by_script(main, "FollowInfoPanel.gd") as FollowInfoPanel
	follow_panel.set_target(track.call("_all_karts")[0] as Kart)
	await get_tree().create_timer(0.3).timeout
	await _shot(out_dir.path_join("ui_follow.png"))
	get_tree().quit()


func _shoot_unlocked_garage(main: Node, out_dir: String) -> void:
	GameEvents.CheatAddCurrency.emit(500000)
	var cards: Node = main.get_node("UpgradesMenu/Buttons")
	for purchase_round in 4:
		for card in cards.get_children():
			if card is UpgradeNode and card.tier == UpgradeNode.RevealTier.AVAILABLE and card.level < card.upgradeData.maxLevel:
				GameEvents.UpgradeRequested.emit(card.upgradeData)
		await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(1.0).timeout
	await _shot(out_dir.path_join("ui_garage_unlocked.png"))
	for card in cards.get_children():
		if card is UpgradeNode and card.visible and UpgradeNode.track_level_for(card.upgradeData) >= 0:
			card.NodeHovered.emit(card)
	await get_tree().create_timer(0.3).timeout
	await _shot(out_dir.path_join("ui_garage_kart.png"))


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
