class_name SteeringGame extends Control

@onready var race_manager: SteeringRaceManager = get_node_or_null("SteeringRaceManager") as SteeringRaceManager

func _ready() -> void:
	if race_manager != null:
		race_manager.StartRace()
