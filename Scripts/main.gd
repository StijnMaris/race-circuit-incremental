extends Control

@onready var mine_animation_player: AnimationPlayer = $AnimationPlayer
@onready var mine_label: Label = $MarginContainer/PanelContainer/MarginContainer/HBoxContainer/Mine/MarginContainer/VBoxContainer/Label

@export var upgrades: Control

var iron = 0
var laps = 0

#func _ready() -> void:
	#update_text()

func _on_button_pressed() -> void:
	mine_animation_player.play("Mine")

var iron_output = 1
func _on_animation_player_animation_finished(anim_name: StringName) -> void:
	iron += iron_output
	update_text()

var output_cost = 2
@onready var output_upgrade_button_2: Button = $MarginContainer/PanelContainer/MarginContainer/HBoxContainer/Upgrades/MarginContainer/VBoxContainer/OutputUpgradeButton2

func _on_output_upgrade_button_2_pressed() -> void:
	if iron >= output_cost:
		iron -= output_cost
		iron_output += 1
		output_cost *= 2
		update_text()

var speed_cost = 2
var mine_speed = 1.0
@onready var speed_upgrade_button: Button = $MarginContainer/PanelContainer/MarginContainer/HBoxContainer/Upgrades/MarginContainer/VBoxContainer/SpeedUpgradeButton
func _on_speed_upgrade_button_pressed() -> void:
	if iron >= speed_cost:
		iron -= speed_cost
		mine_speed += 0.1
		mine_animation_player.speed_scale = mine_speed
		speed_cost *= 2
		update_text()

func update_text():
	mine_label.text = "The Mine Iron: " + str(iron)
	output_upgrade_button_2.text = "Output \n Cost:" + str(output_cost) + "\n Output Rate: " + str(iron_output)
	speed_upgrade_button.text = "Speed \n Cost:" + str(speed_cost) + "\n Speed Rate: " + str(mine_speed)

#func _process(delta):
	


func _on_path_2d_lap_complete(Laps: int) -> void:
	laps += Laps
	prints("Laps:", laps)


func OnMainViewUIUpgradesButtonPressed() -> void:
	upgrades.visible = true;
