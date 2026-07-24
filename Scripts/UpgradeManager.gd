class_name UpgradeManager extends Node

signal upgradePurchased(upgradeData: UpgradeData)

#const upgradeDatabase = preload("res://Resources/UpgradeDatabase.tres")

@export var upgradeDatabase: UpgradeDatabase

var dependents: Dictionary
var levels: Dictionary

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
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

func purchase(upgradeData: UpgradeData) -> void:
	if isUnlocked(upgradeData): #add money check
		#remove money
		levels[upgradeData] = min(levels[upgradeData] + 1, upgradeData.maxLevel)
		upgradePurchased.emit(upgradeData)
		
func getUpgrades() -> Array[UpgradeData]:
	return upgradeDatabase.upgrades
