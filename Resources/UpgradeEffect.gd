class_name UpgradeEffect extends Resource

@export var attributeType: GameEnums.AttributeType = GameEnums.AttributeType.CAR_SPEED
@export var operationType: GameEnums.OperationType = GameEnums.OperationType.FLAT_ADD
@export var valuePerLevel: float = 0
@export var targetClassId: StringName = &"" # empty = applies to every kart (legacy/global); otherwise only karts whose VehicleClassData.class_id matches (e.g. &"RentalKart", &"SportKart")
