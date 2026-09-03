class_name Economy extends Node

var currentMoney: int

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	GameEvents.TrySpendCurrency.connect(OnTrySpendCurrency)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func OnTrackLapComplete(Laps: int) -> void:
	currentMoney += 1
	GameEvents.CurrencyChanged.emit(currentMoney)


func OnTrySpendCurrency(currencyType: GameEnums.CurrencyType, amount: int, succesCallable : Callable) -> void:
	var wasSuccesfull := false
	
	if currentMoney >= amount:
		currentMoney -= amount
		wasSuccesfull = true
		GameEvents.CurrencyChanged.emit(currentMoney)
	
	succesCallable.call(wasSuccesfull)
	
