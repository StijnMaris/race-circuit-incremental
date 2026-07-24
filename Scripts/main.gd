extends Control

@export var upgrades: Control

var laps = 0

func _ready() -> void:
	GameEvents.UpgradesMenuButtonPressed.connect(OnMainViewUIUpgradesButtonPressed)
	#update_text()

#func _process(delta):
	


func _on_path_2d_lap_complete(Laps: int) -> void:
	laps += Laps
	prints("Laps:", laps)


func OnMainViewUIUpgradesButtonPressed() -> void:
	upgrades.visible = true;
