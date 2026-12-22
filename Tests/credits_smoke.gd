extends Node

const WATCHDOG_SECONDS: float = 10.0

func _ready() -> void:
	var watchdog := Timer.new()
	watchdog.process_mode = Node.PROCESS_MODE_ALWAYS
	watchdog.wait_time = WATCHDOG_SECONDS
	watchdog.one_shot = true
	watchdog.timeout.connect(_fail.bind("watchdog timeout"))
	add_child(watchdog)
	watchdog.start()

	var main_menu_scene: PackedScene = load("res://Scenes/MainMenu.tscn") as PackedScene
	var credits_scene: PackedScene = load("res://Scenes/CreditsMenu.tscn") as PackedScene
	if main_menu_scene == null or credits_scene == null:
		_fail("scenes failed to load")
		return

	var host := Control.new()
	host.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(host)

	var credits := credits_scene.instantiate() as Control
	credits.visible = false
	host.add_child(credits)
	var main_menu := main_menu_scene.instantiate() as Control
	host.add_child(main_menu)

	var credits_button: Button = main_menu.get_node_or_null("CenterVBox/MenuCard/CardVBox/CreditsButton") as Button
	if credits_button == null:
		_fail("CreditsButton missing from MainMenu.tscn")
		return

	if not main_menu.visible or credits.visible:
		_fail("initial visibility wrong: main=%s credits=%s" % [main_menu.visible, credits.visible])
		return

	credits_button.pressed.emit()
	if not credits.visible or main_menu.visible:
		_fail("after open: main=%s credits=%s" % [main_menu.visible, credits.visible])
		return
	if credits.process_mode != Node.PROCESS_MODE_ALWAYS:
		_fail("credits process_mode not ALWAYS while open: %d" % credits.process_mode)
		return

	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	credits._input(esc)
	if credits.visible or not main_menu.visible:
		_fail("after cancel: main=%s credits=%s" % [main_menu.visible, credits.visible])
		return

	credits_button.pressed.emit()
	if not credits.visible or main_menu.visible:
		_fail("after reopen: main=%s credits=%s" % [main_menu.visible, credits.visible])
		return
	var close_button: Button = credits.get_node_or_null("Panel/Content/ButtonRow/CloseButton") as Button
	if close_button == null:
		_fail("CloseButton missing from CreditsMenu.tscn")
		return
	close_button.pressed.emit()
	if credits.visible or not main_menu.visible:
		_fail("after close button: main=%s credits=%s" % [main_menu.visible, credits.visible])
		return

	var list: VBoxContainer = credits.get_node_or_null("Panel/Content/CreditsList") as VBoxContainer
	if list == null:
		_fail("CreditsList missing")
		return
	var texts: Array[String] = []
	for child in list.get_children():
		if child is Label:
			texts.append((child as Label).text)
	if not texts.has("LocoTaco") or not texts.has("Built with Godot Engine"):
		_fail("credit text missing: %s" % [texts])
		return

	print("CREDITS_SMOKE PASS")
	get_tree().quit(0)

func _fail(reason: String) -> void:
	print("CREDITS_SMOKE FAIL: %s" % reason)
	get_tree().quit(1)
