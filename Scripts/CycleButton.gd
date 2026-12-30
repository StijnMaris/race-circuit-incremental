class_name CycleButton
extends Button

signal item_selected(index: int)

var selected: int = -1
var item_count: int:
	get:
		return _items.size()

var _items: PackedStringArray = PackedStringArray()
var _step: int = 1


func add_item(label: String) -> void:
	_items.append(label)
	if selected < 0:
		select(0)


func select(index: int) -> void:
	if index < 0 or index >= _items.size():
		return
	selected = index
	text = "<  %s  >" % _items[index]


func _gui_input(event: InputEvent) -> void:
	var mouse_event := event as InputEventMouseButton
	if mouse_event != null and mouse_event.button_index == MOUSE_BUTTON_LEFT:
		_step = -1 if mouse_event.position.x < size.x * 0.5 else 1
	elif event is InputEventKey or event is InputEventJoypadButton:
		_step = 1


func _pressed() -> void:
	if _items.is_empty():
		return
	select(posmod(selected + _step, _items.size()))
	_step = 1
	item_selected.emit(selected)
