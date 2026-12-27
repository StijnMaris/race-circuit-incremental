class_name Economy extends Node

const INCOME_WINDOW_SECONDS: float = 60.0
const INCOME_MIN_SECONDS: float = 15.0

var currentMoney: int
var _race_seconds: float = 0.0
var _recent_earnings: Array[Vector2] = []
var income_tier: int = 1
var _circuit_lap_length: float = 0.0
var _base_pay_balance: float = 0.0
var _income_bonuses: Dictionary = {}
var _lap_pay_since_stop: Dictionary = {}
var _pit_pay_balance: float = 0.0

@export var configData: ConfigData
@export var pass_pay_enabled: bool = true

func _ready() -> void:
	GameEvents.TrySpendCurrency.connect(OnTrySpendCurrency)
	GameEvents.IncomePerLapChanged.connect(OnIncomePerLapChanged)
	GameEvents.CheatAddCurrency.connect(OnCheatAddCurrency)
	GameEvents.OvertakeCompleted.connect(OnOvertakeCompleted)
	GameEvents.CircuitLapLengthChanged.connect(OnCircuitLapLengthChanged)
	GameEvents.LapCompleted.connect(OnLapCompleted)
	GameEvents.IncomeUpgraded.connect(OnIncomeUpgraded)
	GameEvents.PitStopFinished.connect(OnPitStopFinished)

func _process(delta: float) -> void:
	_race_seconds += delta

func income_per_minute() -> float:
	while not _recent_earnings.is_empty() and _recent_earnings[0].x < _race_seconds - INCOME_WINDOW_SECONDS:
		_recent_earnings.pop_front()
	var total: float = 0.0
	for earning in _recent_earnings:
		total += earning.y
	return total * 60.0 / clampf(_race_seconds, INCOME_MIN_SECONDS, INCOME_WINDOW_SECONDS)

func _earn(amount: int) -> void:
	_recent_earnings.append(Vector2(_race_seconds, float(amount)))
	AddMoney(amount)

func _base_pay_rate() -> float:
	return (configData.base_pay_rate_per_px if configData != null else 0.0007) * float(income_tier) * (1.0 + _income_bonus(GameEnums.AttributeType.LAP_PAY))

func _income_bonus(attribute: GameEnums.AttributeType) -> float:
	return float(_income_bonuses.get(attribute, 0.0))

func OnIncomeUpgraded(attribute: GameEnums.AttributeType, amount: float) -> void:
	_income_bonuses[attribute] = _income_bonus(attribute) + amount

func OnPitStopFinished(vehicle: Node2D, perfect: bool) -> void:
	var lap_pay: float = float(_lap_pay_since_stop.get(vehicle.get_instance_id(), 0.0))
	_lap_pay_since_stop.erase(vehicle.get_instance_id())
	_pit_pay_balance += lap_pay * _income_bonus(GameEnums.AttributeType.PIT_STOP_PAY)
	if perfect:
		_pit_pay_balance += _income_bonus(GameEnums.AttributeType.PERFECT_STOP_PAY)
	var paid: int = int(floor(_pit_pay_balance))
	_pit_pay_balance -= float(paid)
	if paid > 0:
		_earn(paid)
		GameEvents.PitPayPaid.emit(vehicle, paid)

func OnCircuitLapLengthChanged(lap_length: float) -> void:
	_circuit_lap_length = maxf(0.0, lap_length)

func _paid_lap_length(vehicle: Node2D) -> float:
	var simulator: RaceSimulator = vehicle.get_parent() as RaceSimulator if vehicle != null else null
	if simulator == null:
		return _circuit_lap_length
	var kart := vehicle as Kart
	var class_pay: float = kart.vehicle_class.pay_multiplier if kart != null and kart.vehicle_class != null else 1.0
	return simulator.authored_lap_length * simulator.lap_pay_multiplier * class_pay

func OnLapCompleted(vehicle: Node2D) -> void:
	var lap_length: float = _paid_lap_length(vehicle)
	if lap_length <= 0.0:
		return
	var lap_pay: float = _base_pay_rate() * lap_length
	var vehicle_id: int = vehicle.get_instance_id() if vehicle != null else 0
	_lap_pay_since_stop[vehicle_id] = float(_lap_pay_since_stop.get(vehicle_id, 0.0)) + lap_pay
	var earned: float = lap_pay + _base_pay_balance
	var paid: int = int(floor(earned))
	_base_pay_balance = earned - float(paid)
	if paid > 0:
		_earn(paid)
		GameEvents.LapPayPaid.emit(vehicle, paid)

func OnCheatAddCurrency(amount: int) -> void:
	AddMoney(amount)

func AddMoney(amount: int) -> void:
	currentMoney += amount
	GameEvents.CurrencyChanged.emit(currentMoney)

func restore_money(amount: int) -> void:
	currentMoney = maxi(0, amount)
	_base_pay_balance = 0.0
	_pit_pay_balance = 0.0
	GameEvents.CurrencyChanged.emit(currentMoney)

func OnIncomePerLapChanged(new_income_tier: int) -> void:
	income_tier = maxi(1, new_income_tier)

func OnTrySpendCurrency(currency: GameEnums.CurrencyType, amount: int, succesCallable : Callable) -> void:
	var wasSuccesfull := false
	
	if currentMoney >= amount:
		currentMoney -= amount
		wasSuccesfull = true
		GameEvents.CurrencyChanged.emit(currentMoney)
	
	succesCallable.call(wasSuccesfull)

func OnOvertakeCompleted(passing_vehicle: Node2D, passed_vehicle: Node2D) -> void:
	if not pass_pay_enabled:
		return
	if passing_vehicle == null or passed_vehicle == null:
		return
	if not is_instance_valid(passing_vehicle) or not is_instance_valid(passed_vehicle):
		return
	var passing_pit_merge: float = float(passing_vehicle.get("pit_merge_timer"))
	var passed_pit_merge: float = float(passed_vehicle.get("pit_merge_timer"))
	if passing_pit_merge > 0.0 or passed_pit_merge > 0.0:
		return
	var bonus: int = 1
	if configData != null:
		bonus = configData.pass_bonus_amount
	bonus += int(_income_bonus(GameEnums.AttributeType.PASS_PAY))
	_earn(bonus)
	GameEvents.PassBonusPaid.emit(passing_vehicle, passed_vehicle, bonus)
