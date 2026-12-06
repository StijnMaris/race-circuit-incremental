class_name UpgradeManager extends Node

#const upgradeDatabase = preload("res://Resources/UpgradeDatabase.tres")

@export var upgradeDatabase: UpgradeDatabase

var dependents: Dictionary
var levels: Dictionary
var currentIncomePerLap: int = 1

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	GameEvents.UpgradeRequested.connect(OnUpgradeRequested)
	for upgradeData in  upgradeDatabase.upgrades:
		levels[upgradeData] = 0
		
		for prerequisite in upgradeData.prerequisites:
			if not dependents.has(prerequisite):
				dependents[prerequisite] = []
			dependents[prerequisite].append(upgradeData)

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func isUnlocked(upgradeData: UpgradeData) -> bool:
	for prerequisite in upgradeData.prerequisites:
		if levels[prerequisite] == 0:
			return false
	
	return true;
	
func OnUpgradeRequested(upgradeData: UpgradeData) -> void:
	if isUnlocked(upgradeData):
		var callback: Callable = OnCurrencySpent.bind(upgradeData)
		GameEvents.TrySpendCurrency.emit(GameEnums.CurrencyType.MONEY, upgradeData.baseCost, callback )

func OnCurrencySpent(wasSuccesfull: bool, upgradeData: UpgradeData) -> void:
	if wasSuccesfull:
		Purchase(upgradeData)

func Purchase(upgradeData: UpgradeData) -> void:
	var oldLevel: int = int(levels[upgradeData])
	levels[upgradeData] = min(oldLevel + 1, upgradeData.maxLevel)
	var levelDelta: int = int(levels[upgradeData]) - oldLevel
	GameEvents.UpgradePurchased.emit(upgradeData)
	
	for upgradeEffect in upgradeData.effects:
		var effectValue: float = upgradeEffect.valuePerLevel * levelDelta
		ApplyEffect(upgradeEffect, effectValue)

func ApplyEffect(upgradeEffect: UpgradeEffect, effectValue: float) -> void:
	if upgradeEffect.attributeType == GameEnums.AttributeType.CAR_AMOUNT:
		GameEvents.IncreaseCarAmount.emit(int(effectValue))
	elif upgradeEffect.attributeType == GameEnums.AttributeType.CAR_SPEED:
		if upgradeEffect.operationType == GameEnums.OperationType.FLAT_ADD:
			GameEvents.IncreaseCarBaseSpeed.emit(effectValue)
		else:
			# PERCENT_ADD / MULTIPLIER scale the car speed by the per level value
			var speedMultiplier: float = upgradeEffect.valuePerLevel
			if upgradeEffect.operationType == GameEnums.OperationType.PERCENT_ADD:
				speedMultiplier = upgradeEffect.valuePerLevel / 100.0
			GameEvents.IncreaseCarSpeedMultipier.emit(speedMultiplier)
	elif upgradeEffect.attributeType == GameEnums.AttributeType.INCOME_PER_LAP:
		currentIncomePerLap += int(effectValue)
		GameEvents.IncomePerLapChanged.emit(currentIncomePerLap)

func GetUpgrades() -> Array[UpgradeData]:
	return upgradeDatabase.upgrades
