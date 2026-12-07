extends Control

@export var upgrades: Control

var laps: int = 0

const CheatMoneyAmount: int = 1000
const CheatMoneyKey: Key = KEY_F4

func _ready() -> void:
	GameEvents.UpgradesMenuButtonPressed.connect(OnMainViewUIUpgradesButtonPressed)
	#update_text()

func _unhandled_input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == CheatMoneyKey:
		GameEvents.CheatAddCurrency.emit(CheatMoneyAmount)
		print("Cheat: added $%d to money" % CheatMoneyAmount)

#func _process(delta):
	


func _on_path_2d_lap_complete(laps_just_completed: int) -> void:
	laps += laps_just_completed
	prints("Laps:", laps)


func OnMainViewUIUpgradesButtonPressed() -> void:
	upgrades.visible = true;
