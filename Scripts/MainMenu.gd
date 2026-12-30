extends Control

const OVERLAY_NAMES: Array[String] = ["UpgradesMenu", "SettingsMenu", "CreditsMenu", "SaveSlotsMenu"]

@export var dimmer: ColorRect
@export var topKerb: TextureRect
@export var bottomKerb: TextureRect
@export var playButton: Button
@export var settingsButton: Button
@export var creditsButton: Button
@export var quitButton: Button
@export var hintLabel: Label
@export var changeSaveButton: Button

var _game_started: bool = false
var _settings_opened_from_menu: bool = false
# The settings panel is forced to PROCESS_MODE_ALWAYS while open because this
# menu pauses the tree: an inherited/pausable panel would get no input and
# leave the player stuck on a dead screen.
var _settings_prev_process_mode: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var _credits_opened_from_menu: bool = false
var _credits_prev_process_mode: Node.ProcessMode = Node.PROCESS_MODE_INHERIT

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	GameEvents.MainMenuButtonPressed.connect(OpenMenu)
	if playButton != null:
		playButton.pressed.connect(_on_play_pressed)
	if changeSaveButton != null:
		changeSaveButton.pressed.connect(_on_change_save_pressed)
		changeSaveButton.visible = false
	var slots_menu: Control = _get_slots_menu()
	if slots_menu != null:
		slots_menu.visibility_changed.connect(_on_slots_menu_visibility_changed)
		slots_menu.slot_chosen.connect(_on_slot_chosen)
		slots_menu.active_slot_lost.connect(_on_active_slot_lost)
	if settingsButton != null:
		settingsButton.pressed.connect(_on_settings_pressed)
	var settings_menu: Control = _get_settings_menu()
	if settings_menu != null and not settings_menu.visibility_changed.is_connected(_on_settings_menu_visibility_changed):
		settings_menu.visibility_changed.connect(_on_settings_menu_visibility_changed)
	if creditsButton != null:
		creditsButton.pressed.connect(_on_credits_pressed)
	var credits_menu: Control = _get_credits_menu()
	if credits_menu != null and not credits_menu.visibility_changed.is_connected(_on_credits_menu_visibility_changed):
		credits_menu.visibility_changed.connect(_on_credits_menu_visibility_changed)
	if quitButton != null:
		quitButton.pressed.connect(_on_quit_pressed)
	_apply_kerb_strips()
	visible = true
	if playButton != null:
		playButton.text = "Play"
	if hintLabel != null:
		hintLabel.visible = false
	get_tree().paused = true

func _apply_kerb_strips() -> void:
	var kerb_texture: Texture2D = MenuArt.kerb_dash_texture()
	for strip in [topKerb, bottomKerb]:
		var kerb_strip := strip as TextureRect
		if kerb_strip != null:
			kerb_strip.texture = kerb_texture
			kerb_strip.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED

func _input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event != null and key_event.echo:
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	if _is_overlay_open():
		return
	if not visible:
		for cam in get_tree().get_nodes_in_group("cinematic_camera"):
			var follow_cam := cam as CinematicCamera
			if follow_cam != null and follow_cam.is_active():
				return
	if visible:
		if _game_started:
			StartGame()
			get_viewport().set_input_as_handled()
		return
	OpenMenu()
	get_viewport().set_input_as_handled()

func _is_overlay_open() -> bool:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return false
	for overlay_name in OVERLAY_NAMES:
		var overlay := parent_node.get_node_or_null(overlay_name) as Control
		if overlay != null and overlay.visible:
			return true
	return false

func StartGame() -> void:
	_game_started = true
	visible = false
	get_tree().paused = false

func OpenMenu() -> void:
	visible = true
	get_tree().paused = true
	if playButton != null:
		playButton.text = "Resume"
	if hintLabel != null:
		hintLabel.visible = true
	var save_manager: SaveManager = _get_save_manager()
	if changeSaveButton != null:
		changeSaveButton.visible = save_manager != null and save_manager.is_enabled()

func _on_play_pressed() -> void:
	var save_manager: SaveManager = _get_save_manager()
	if _game_started or save_manager == null or not save_manager.is_enabled() or _get_slots_menu() == null:
		StartGame()
		return
	_open_slots_menu()

func _on_change_save_pressed() -> void:
	_get_save_manager().save_now()
	_open_slots_menu()

func _on_quit_pressed() -> void:
	var save_manager: SaveManager = _get_save_manager()
	if save_manager != null:
		save_manager.save_now()
	get_tree().quit()

func _get_save_manager() -> SaveManager:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return null
	return parent_node.get_node_or_null("SaveManager") as SaveManager

func _get_slots_menu() -> Control:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return null
	return parent_node.get_node_or_null("SaveSlotsMenu") as Control

func _open_slots_menu() -> void:
	visible = false
	_get_slots_menu().open()

func _on_slots_menu_visibility_changed() -> void:
	if not _get_slots_menu().visible:
		visible = true

func _on_slot_chosen(slot: int) -> void:
	_get_save_manager().pick_slot(slot)

func _on_active_slot_lost() -> void:
	_game_started = false
	if playButton != null:
		playButton.text = "Play"
	if changeSaveButton != null:
		changeSaveButton.visible = false
	if hintLabel != null:
		hintLabel.visible = false

func _get_settings_menu() -> Control:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return null
	return parent_node.get_node_or_null("SettingsMenu") as Control

func _on_settings_pressed() -> void:
	var settings_menu: Control = _get_settings_menu()
	if settings_menu == null:
		push_warning("MainMenu: SettingsMenu node not found; cannot open settings.")
		return
	if not settings_menu.visibility_changed.is_connected(_on_settings_menu_visibility_changed):
		settings_menu.visibility_changed.connect(_on_settings_menu_visibility_changed)
	_settings_opened_from_menu = true
	if not settings_menu.visible:
		_settings_prev_process_mode = settings_menu.process_mode
	settings_menu.process_mode = PROCESS_MODE_ALWAYS
	visible = false
	settings_menu.show()

func _on_settings_menu_visibility_changed() -> void:
	if not _settings_opened_from_menu:
		return
	var settings_menu: Control = _get_settings_menu()
	if settings_menu != null and settings_menu.visible:
		return
	_settings_opened_from_menu = false
	# Restore before showing this menu again, so a hidden SettingsMenu never
	# keeps PROCESS_MODE_ALWAYS (and can never eat input) after it is closed.
	if settings_menu != null:
		settings_menu.process_mode = _settings_prev_process_mode
	visible = true

func _get_credits_menu() -> Control:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return null
	return parent_node.get_node_or_null("CreditsMenu") as Control

func _on_credits_pressed() -> void:
	var credits_menu: Control = _get_credits_menu()
	if credits_menu == null:
		push_warning("MainMenu: CreditsMenu node not found; cannot open credits.")
		return
	if not credits_menu.visibility_changed.is_connected(_on_credits_menu_visibility_changed):
		credits_menu.visibility_changed.connect(_on_credits_menu_visibility_changed)
	_credits_opened_from_menu = true
	if not credits_menu.visible:
		_credits_prev_process_mode = credits_menu.process_mode
	credits_menu.process_mode = PROCESS_MODE_ALWAYS
	visible = false
	credits_menu.show()

func _on_credits_menu_visibility_changed() -> void:
	if not _credits_opened_from_menu:
		return
	var credits_menu: Control = _get_credits_menu()
	if credits_menu != null and credits_menu.visible:
		return
	_credits_opened_from_menu = false
	if credits_menu != null:
		credits_menu.process_mode = _credits_prev_process_mode
	visible = true
