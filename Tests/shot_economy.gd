extends Node

const STARTERS: Array[String] = ["BasePayStep", "EcoSponsorStickers", "EcoSponsorStickers", "EcoTracksideBanners", "EcoOvertakeBonus", "EcoPitShop", "EcoTvDeal"]


func _ready() -> void:
	get_tree().create_timer(40.0, true, false, true).timeout.connect(func() -> void:
		print("SHOT WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	process_mode = PROCESS_MODE_ALWAYS
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var path: String = args[0] if args.size() > 0 else "user://economy.png"
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	get_tree().paused = false
	main.get_node("MainMenu").visible = false
	GameEvents.CheatAddCurrency.emit(5000)
	GameEvents.UpgradesMenuButtonPressed.emit()
	await get_tree().create_timer(0.5).timeout
	var menu: Node = main.get_node("UpgradesMenu")
	var manager: UpgradeManager = menu.upgradeManagerNode
	var by_id: Dictionary = {}
	for upgrade in manager.GetUpgrades():
		by_id[String(upgrade.saveID)] = upgrade
	for save_id in STARTERS:
		GameEvents.UpgradeRequested.emit(by_id[save_id])
	await get_tree().create_timer(1.0).timeout
	menu.SelectData(by_id["EcoSponsorStickers"])
	menu.RefreshDetailPanel()
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	print("SHOT err=", get_viewport().get_texture().get_image().save_png(path))
	get_tree().quit()
