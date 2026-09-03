class_name AttributeManager extends Node

var effectDispatchTable: Dictionary = {}

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	GameEvents.UpgradePurchased.connect(OnUpgradePurchased)
	
	effectDispatchTable = {
		GameEnums.AttributeType.CAR_ACCELERATION: UpdateCarSpeed
	}

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func OnUpgradePurchased(upgradeData: UpgradeData):
	for upgradeEffect in upgradeData.effects:
		upgradeEffect.attributeType
	

func UpdateCarSpeed(upgradeEffect: UpgradeEffect):
	upgradeEffect.OperationType
