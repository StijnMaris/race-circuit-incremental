class_name Economy extends Node

var currentMoney: int
var currentIncomePerLap: int = 1

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	GameEvents.TrySpendCurrency.connect(OnTrySpendCurrency)
	GameEvents.IncomePerLapChanged.connect(OnIncomePerLapChanged)
	GameEvents.CheatAddCurrency.connect(OnCheatAddCurrency)

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func OnTrackLapComplete(_laps_just_completed: int) -> void:
	currentMoney += currentIncomePerLap
	GameEvents.CurrencyChanged.emit(currentMoney)

func OnCheatAddCurrency(amount: int) -> void:
	AddMoney(amount)

func AddMoney(amount: int) -> void:
	currentMoney += amount
	GameEvents.CurrencyChanged.emit(currentMoney)

func OnIncomePerLapChanged(newIncomePerLap: int) -> void:
	currentIncomePerLap = newIncomePerLap

func OnTrySpendCurrency(currency: GameEnums.CurrencyType, amount: int, succesCallable : Callable) -> void:
	var wasSuccesfull := false
	
	if currentMoney >= amount:
		currentMoney -= amount
		wasSuccesfull = true
		GameEvents.CurrencyChanged.emit(currentMoney)
	
	succesCallable.call(wasSuccesfull)
	
