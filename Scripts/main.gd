extends Control

@export var upgrades: Control
@export var settingsMenu: Control

var laps: int = 0

const CheatMoneyAmount: int = 1000
const CheatMoneyKey: Key = KEY_F4
const CheatBuyAllCarsKey: Key = KEY_F7
const CheatBuyAllCarsMoney: int = 1000000000

func _ready() -> void:
	GameEvents.UpgradesMenuButtonPressed.connect(OnMainViewUIUpgradesButtonPressed)
	GameEvents.SettingsMenuButtonPressed.connect(OnMainViewUISettingsButtonPressed)
	#update_text()

func _unhandled_input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == CheatMoneyKey:
		GameEvents.CheatAddCurrency.emit(CheatMoneyAmount)
		print("Cheat: added $%d to money" % CheatMoneyAmount)
	elif key_event.keycode == CheatBuyAllCarsKey:
		GameEvents.CheatAddCurrency.emit(CheatBuyAllCarsMoney)
		GameEvents.CheatBuyAllCars.emit()
		print("Cheat: added $%d and bought all cars" % CheatBuyAllCarsMoney)

#func _process(delta):
	


func _on_path_2d_lap_complete(laps_just_completed: int) -> void:
	laps += laps_just_completed
	prints("Laps:", laps)


func OnMainViewUIUpgradesButtonPressed() -> void:
	upgrades.visible = true;

func OnMainViewUISettingsButtonPressed() -> void:
	if settingsMenu != null:
		settingsMenu.visible = true
