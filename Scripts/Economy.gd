class_name Economy extends Node

var currentMoney: int

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	GameEvents.TrySpendMoney.connect(OnTrySpendMoney)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func OnTrackLapComplete(Laps: int) -> void:
	currentMoney += 1
	GameEvents.MoneyChanged.emit(currentMoney)


func OnTrySpendMoney(Money: int) -> void:
	if currentMoney > Money:
		currentMoney -= Money
		GameEvents.MoneyChanged.emit(currentMoney)
	
