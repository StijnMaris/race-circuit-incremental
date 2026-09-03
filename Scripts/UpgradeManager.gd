class_name UpgradeManager extends Node

#const upgradeDatabase = preload("res://Resources/UpgradeDatabase.tres")

@export var upgradeDatabase: UpgradeDatabase

var dependents: Dictionary
var levels: Dictionary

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
	levels[upgradeData] = min(levels[upgradeData] + 1, upgradeData.maxLevel)
	GameEvents.UpgradePurchased.emit(upgradeData)

func GetUpgrades() -> Array[UpgradeData]:
	return upgradeDatabase.upgrades
