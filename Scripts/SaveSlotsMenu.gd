extends Control

signal slot_chosen(slot: int)
signal active_slot_lost

@export var slot_list: VBoxContainer
@export var hint_label: Label
@export var back_button: Button
@export var confirm_layer: Control
@export var confirm_label: Label
@export var confirm_yes_button: Button
@export var confirm_no_button: Button

var _copy_source: int = 0
var _confirmed_action: Callable

func _ready() -> void:
	back_button.pressed.connect(_on_back_pressed)
	confirm_yes_button.pressed.connect(_on_confirm_yes)
	confirm_no_button.pressed.connect(confirm_layer.hide)

func open() -> void:
	_copy_source = 0
	confirm_layer.hide()
	_refresh()
	show()

func _input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	if confirm_layer.visible:
		confirm_layer.hide()
	else:
		_on_back_pressed()
	get_viewport().set_input_as_handled()

func _on_back_pressed() -> void:
	if _copy_source > 0:
		_copy_source = 0
		_refresh()
		return
	hide()

func _refresh() -> void:
	for row in slot_list.get_children():
		slot_list.remove_child(row)
		row.queue_free()
	for slot in range(1, SaveManager.SLOT_COUNT + 1):
		slot_list.add_child(_build_row(slot))
	hint_label.text = "Copy slot %d to which slot?" % _copy_source if _copy_source > 0 else "Choose a save"
	back_button.text = "Cancel Copy" if _copy_source > 0 else "Back"

func _build_row(slot: int) -> Control:
	var saved: Dictionary = SaveManager.read_slot(slot)
	var state: SaveManager.SlotState = saved["state"]
	var row := HBoxContainer.new()
	row.name = "Slot%d" % slot
	row.add_theme_constant_override("separation", 8)
	var info := Label.new()
	info.text = "Slot %d\n%s" % [slot, _describe(state, saved["data"])]
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var is_empty: bool = state == SaveManager.SlotState.EMPTY
	var is_used: bool = state == SaveManager.SlotState.USED
	if _copy_source > 0:
		if slot != _copy_source and (is_empty or is_used):
			_add_button(row, "CopyHere", "Copy Here", _on_copy_target_pressed.bind(slot, is_used))
		return row
	if is_empty or is_used:
		_add_button(row, "Play", "Play" if is_used else "New Game", slot_chosen.emit.bind(slot))
	if is_used:
		_add_button(row, "Copy", "Copy", _on_copy_pressed.bind(slot))
	if is_used or state == SaveManager.SlotState.DAMAGED:
		_add_button(row, "Delete", "Delete", _on_delete_pressed.bind(slot))
	return row

func _describe(state: SaveManager.SlotState, data: Dictionary) -> String:
	match state:
		SaveManager.SlotState.EMPTY:
			return "Empty"
		SaveManager.SlotState.DAMAGED:
			return "Damaged"
		SaveManager.SlotState.TOO_NEW:
			return "Needs a newer game version"
	var bias_seconds: int = int(Time.get_time_zone_from_system()["bias"]) * 60
	var saved_date: String = Time.get_date_string_from_unix_time(int(data.get("saved_at", 0)) + bias_seconds)
	var karts: int = int(data.get("kart_count", 1))
	return "$%d - %d %s - %s - %s" % [data["money"], karts, "kart" if karts == 1 else "karts", data.get("circuit", ""), saved_date]

func _add_button(row: Control, node_name: String, text: String, action: Callable) -> void:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(110, 44)
	button.pressed.connect(action)
	row.add_child(button)

func _ask(question: String, action: Callable) -> void:
	_confirmed_action = action
	confirm_label.text = question
	confirm_layer.show()

func _on_confirm_yes() -> void:
	confirm_layer.hide()
	_confirmed_action.call()

func _on_copy_pressed(slot: int) -> void:
	_copy_source = slot
	_refresh()

func _on_copy_target_pressed(slot: int, is_used: bool) -> void:
	if is_used:
		_ask("Replace the save in slot %d?" % slot, _copy_to.bind(slot))
	else:
		_copy_to(slot)

func _copy_to(slot: int) -> void:
	var copied: bool = SaveManager.copy_slot(_copy_source, slot)
	_copy_source = 0
	if copied:
		_release_if_active(slot)
	_refresh()

func _on_delete_pressed(slot: int) -> void:
	_ask("Delete the save in slot %d?" % slot, _delete.bind(slot))

func _delete(slot: int) -> void:
	SaveManager.delete_slot(slot)
	_release_if_active(slot)
	_refresh()

func _release_if_active(slot: int) -> void:
	if slot != SaveManager.active_slot:
		return
	SaveManager.active_slot = 0
	active_slot_lost.emit()
