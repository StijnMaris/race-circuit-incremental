extends Control

signal slot_chosen(slot: int)
signal active_slot_lost

const MONTH_NAMES: Array[String] = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
const ROW_SIZE := Vector2(610, 144)
const MONEY_RECT := Rect2(28, 14, 380, 52)
const DETAIL_RECT := Rect2(28, 62, 380, 24)
const MESSAGE_RECT := Rect2(28, 0, 340, 144)
const PLAY_BUTTON_RECT := Rect2(420, 32, 160, 80)
const WIDE_BUTTON_RECT := Rect2(380, 32, 200, 80)
const COPY_BUTTON_RECT := Rect2(28, 90, 110, 42)
const DELETE_BUTTON_RECT := Rect2(154, 90, 120, 42)
const MONEY_FONT_SIZE := 40
const MESSAGE_FONT_SIZE := 22
const DETAIL_FONT_SIZE := 18
const MAIN_BUTTON_FONT_SIZE := 22
const SMALL_BUTTON_FONT_SIZE := 16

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
	hint_label.text = "Copy slot %d to which slot?" % _copy_source
	hint_label.visible = _copy_source > 0
	back_button.text = "Cancel Copy" if _copy_source > 0 else "Back"

func _build_row(slot: int) -> Control:
	var saved: Dictionary = SaveManager.read_slot(slot)
	var state: SaveManager.SlotState = saved["state"]
	var row := Control.new()
	row.name = "Slot%d" % slot
	row.custom_minimum_size = ROW_SIZE
	var background := PanelContainer.new()
	background.theme_type_variation = &"DarkField"
	background.size = ROW_SIZE
	row.add_child(background)
	_add_description(row, state, saved["data"])
	var is_empty: bool = state == SaveManager.SlotState.EMPTY
	var is_used: bool = state == SaveManager.SlotState.USED
	if _copy_source > 0:
		if slot != _copy_source and (is_empty or is_used):
			_add_main_button(row, "CopyHere", "Copy Here", WIDE_BUTTON_RECT, _on_copy_target_pressed.bind(slot, is_used))
		return row
	if is_used:
		_add_main_button(row, "Play", "Play", PLAY_BUTTON_RECT, slot_chosen.emit.bind(slot))
		_add_small_button(row, "Copy", "Copy", COPY_BUTTON_RECT, _on_copy_pressed.bind(slot))
		_add_small_button(row, "Delete", "Delete", DELETE_BUTTON_RECT, _on_delete_pressed.bind(slot))
	elif is_empty:
		_add_main_button(row, "Play", "New Game", WIDE_BUTTON_RECT, slot_chosen.emit.bind(slot))
	elif state == SaveManager.SlotState.DAMAGED:
		_add_small_button(row, "Delete", "Delete", COPY_BUTTON_RECT, _on_delete_pressed.bind(slot))
	return row

func _add_description(row: Control, state: SaveManager.SlotState, data: Dictionary) -> void:
	match state:
		SaveManager.SlotState.EMPTY:
			_add_label(row, "Empty", MESSAGE_RECT, &"HeadingLabel", MONEY_FONT_SIZE)
		SaveManager.SlotState.DAMAGED:
			_add_label(row, "Damaged", MONEY_RECT, &"HeadingLabel", MONEY_FONT_SIZE)
		SaveManager.SlotState.TOO_NEW:
			_add_label(row, "Needs a newer game version", MESSAGE_RECT, &"", MESSAGE_FONT_SIZE)
		_:
			var money := _add_label(row, "$%d" % data["money"], MONEY_RECT, &"HeadingLabel", MONEY_FONT_SIZE)
			_shrink_to_fit(money, MONEY_FONT_SIZE, MONEY_RECT.size.x)
			var karts: int = int(data.get("kart_count", 1))
			var detail: String = "%d %s - %s" % [karts, "KART" if karts == 1 else "KARTS", _date_text(int(data.get("saved_at", 0)))]
			_add_label(row, detail, DETAIL_RECT, &"DimLabel", DETAIL_FONT_SIZE)

func _date_text(saved_at: int) -> String:
	var bias_seconds: int = int(Time.get_time_zone_from_system()["bias"]) * 60
	var saved: Dictionary = Time.get_date_dict_from_unix_time(saved_at + bias_seconds)
	var today: Dictionary = Time.get_date_dict_from_system()
	if saved["year"] == today["year"] and saved["month"] == today["month"] and saved["day"] == today["day"]:
		return "TODAY"
	return "%d %s" % [saved["day"], MONTH_NAMES[saved["month"] - 1]]

func _add_label(row: Control, text: String, rect: Rect2, variation: StringName, font_size: int) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.add_theme_font_size_override("font_size", font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if rect == MESSAGE_RECT else TextServer.AUTOWRAP_OFF
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text = text
	row.add_child(label)
	label.position = rect.position
	label.size = rect.size
	return label

func _shrink_to_fit(label: Label, font_size: int, available: float) -> void:
	var font: Font = slot_list.get_theme_font("font", label.theme_type_variation)
	var width: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if width <= available:
		return
	label.add_theme_font_size_override("font_size", floori(font_size * available / width))
	label.size.x = available

func _add_main_button(row: Control, node_name: String, text: String, rect: Rect2, action: Callable) -> void:
	var button := _add_button(row, node_name, text, rect, action)
	button.theme_type_variation = &"PrimaryButton"
	button.add_theme_font_size_override("font_size", MAIN_BUTTON_FONT_SIZE)

func _add_small_button(row: Control, node_name: String, text: String, rect: Rect2, action: Callable) -> void:
	var button := _add_button(row, node_name, text, rect, action)
	button.add_theme_font_size_override("font_size", SMALL_BUTTON_FONT_SIZE)

func _add_button(row: Control, node_name: String, text: String, rect: Rect2, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.position = rect.position
	button.size = rect.size
	button.pressed.connect(action)
	row.add_child(button)
	return button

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
