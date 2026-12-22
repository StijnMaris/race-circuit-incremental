extends Control

const CREDITS: Array[Dictionary] = [
	{"role": "Game design, programming and art", "name": "LocoTaco"},
]
const FOOTER_LINES: Array[String] = ["Built with Godot Engine"]

@export var close_button: Button
@export var credits_list: VBoxContainer

func _ready() -> void:
	if close_button != null:
		close_button.pressed.connect(hide)
	_populate_credits()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		hide()
		get_viewport().set_input_as_handled()

func _populate_credits() -> void:
	if credits_list == null:
		return
	for entry in CREDITS:
		_add_label(str(entry["role"]), &"SecondaryLabel")
		_add_label(str(entry["name"]), &"HeadingLabel")
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	credits_list.add_child(spacer)
	for line in FOOTER_LINES:
		_add_label(line, &"SecondaryLabel")

func _add_label(text: String, variation: StringName) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.theme_type_variation = variation
	credits_list.add_child(label)
