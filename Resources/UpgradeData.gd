class_name UpgradeData
extends Resource

@export var saveID: StringName = &"Upgrade"
@export var displayName: String = "Upgrade"
@export var effects: Array[UpgradeEffect]
@export var baseCost: int = 1
@export var costGrowth: float = 1.0
@export var maxLevel: int = 3
@export var tierNames: PackedStringArray
@export var tierTexts: PackedStringArray
@export var prerequisites: Array[UpgradeData]
@export var editorPosition: Vector2
@export var description: String = "This will improve you"
@export var icon: Texture2D
#@export var iconHovered: Texture2D
#@export var iconSelected: Texture2D
#@export var iconDisabled: Texture2D
#@export var iconMaxed: Texture2D


func cost_at(level: int) -> int:
	return roundi(float(baseCost) * pow(costGrowth, float(level)))
