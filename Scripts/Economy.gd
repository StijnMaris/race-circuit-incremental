class_name Economy extends Node

var currentMoney: int
var currentIncomePerLap: int = 1

@export var configData: ConfigData
@export var pass_pay_enabled: bool = true

var _paid_passes_this_lap: Dictionary = {}

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	GameEvents.TrySpendCurrency.connect(OnTrySpendCurrency)
	GameEvents.IncomePerLapChanged.connect(OnIncomePerLapChanged)
	GameEvents.CheatAddCurrency.connect(OnCheatAddCurrency)
	GameEvents.OvertakeCompleted.connect(OnOvertakeCompleted)
	GameEvents.LapCompleted.connect(OnKartLapCompleted)
	print("PASSPAY Economy _ready pass_pay_enabled=", pass_pay_enabled, " configData=", configData)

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

func OnOvertakeCompleted(passing_vehicle: Node2D, passed_vehicle: Node2D) -> void:
	print("PASSPAY overtake passing=", passing_vehicle, " passed=", passed_vehicle, " pass_pay_enabled=", pass_pay_enabled)
	if not pass_pay_enabled:
		print("PASSPAY skip: pass pay disabled")
		return
	if passing_vehicle == null or passed_vehicle == null:
		print("PASSPAY skip: null vehicle")
		return
	if not is_instance_valid(passing_vehicle) or not is_instance_valid(passed_vehicle):
		print("PASSPAY skip: invalid vehicle")
		return
	# Pit-reordering guardrail: skip if the passed kart has not finished a
	# full lap (i.e. it is a freshly spawned/merged kart being overtaken
	# only because it was slow off the pit exit). A fresh passer catching a
	# mature leader is a legitimate pass and still pays.
	var passed_laps: int = int(passed_vehicle.get("laps_completed"))
	var passing_laps: int = int(passing_vehicle.get("laps_completed"))
	print("PASSPAY laps passing=", passing_laps, " passed=", passed_laps)
	if passed_laps == 0:
		print("PASSPAY skip: passed kart has 0 laps (pit reorder)")
		return
	# Pit-adjacent guardrail: a kart still inside the pit merge cooldown is
	# not a clean on-track pass, so skip payment when either kart is flagged.
	var passing_pit_merge: float = float(passing_vehicle.get("pit_merge_timer"))
	var passed_pit_merge: float = float(passed_vehicle.get("pit_merge_timer"))
	if passing_pit_merge > 0.0 or passed_pit_merge > 0.0:
		print("PASSPAY skip: pit-adjacent")
		return
	# Anti-farm cap.
	var max_paid: int = 1
	if configData != null:
		max_paid = configData.max_paid_passes_per_kart_per_lap
	print("PASSPAY max_paid=", max_paid)
	var current_count: int = int(_paid_passes_this_lap.get(passing_vehicle, 0))
	if current_count >= max_paid:
		print("PASSPAY skip: anti-farm cap reached (", current_count, "/", max_paid, ")")
		return
	var bonus: int = 2
	if configData != null:
		bonus = configData.pass_bonus_amount
	print("PASSPAY paying bonus=", bonus, " (configData=", configData, ")")
	AddMoney(bonus)
	_paid_passes_this_lap[passing_vehicle] = current_count + 1
	GameEvents.PassBonusPaid.emit(passing_vehicle, passed_vehicle, bonus)

func OnKartLapCompleted(vehicle: Node2D) -> void:
	_paid_passes_this_lap.erase(vehicle)
	for key in _paid_passes_this_lap.keys():
		if not is_instance_valid(key):
			_paid_passes_this_lap.erase(key)