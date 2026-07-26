extends Control

@export var moneyLabel: Label

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	GameEvents.CurrencyChanged.connect(OnMoneyChanged)
	OnMoneyChanged(0)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func OnMoneyChanged(newMoney: int) -> void:
	moneyLabel.set_text("Money: %d" % newMoney)


func OnUpgradesButtonPressed() -> void:
	prints("Upgrades Button Pressed")
	GameEvents.UpgradesMenuButtonPressed.emit()
