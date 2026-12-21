class_name AttributeManager extends Node

var effectDispatchTable: Dictionary = {}

func _ready() -> void:
	GameEvents.UpgradePurchased.connect(OnUpgradePurchased)
	
	effectDispatchTable = {
		GameEnums.AttributeType.CAR_ACCELERATION: UpdateCarSpeed
	}

func _process(delta: float) -> void:
	pass

func OnUpgradePurchased(upgradeData: UpgradeData):
	for upgradeEffect in upgradeData.effects:
		upgradeEffect.attributeType
	

func UpdateCarSpeed(upgradeEffect: UpgradeEffect):
	upgradeEffect.OperationType
