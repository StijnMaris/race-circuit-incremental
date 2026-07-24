#@tool

class_name UpgradeNode extends Node2D

signal DataChanged
signal UpgradePressed(upgradeData: UpgradeData)

# Variables

var upgradeData: UpgradeData

@export var prerequezit : Array[Node]:
	set(value):
		prerequezit = value
		DataChanged.emit()

@export var maxLevel: int = 3
@export var upgradeName: String = "Speed":
	set(value):
		upgradeName = value
		#UpdateVisuals()

@export var upgradeCost: int = 10:
	set(value):
		upgradeCost = value
		#UpdateVisuals()

var level: int = 0:
	set(value):
		level = value
		#UpdateVisuals()

@export_group("internals")
@export var upgradeNameNode: Label
@export var upgradeLevelNode: Label
@export var textureButtonNode: TextureButton
@export var costNode: Label

func _ready() -> void:
	set_notify_transform(true)
	#UpdateVisuals()

# Function to handle skill activation
func _on_pressed() -> void:
	print("Upgrade Pressed")
	if Engine.is_editor_hint():
		return
	
	UpgradePressed.emit(upgradeData)

func UpdateVisuals(isunlocked: bool, buttonLevel: int) -> void:
	if not is_node_ready():
		return
	
	if textureButtonNode.disabled == true && isunlocked:
		textureButtonNode.disabled = false
		textureButtonNode.set_self_modulate(Color(1, 1, 1))
	
	if buttonLevel == upgradeData.maxLevel:
		textureButtonNode.set_self_modulate(Color(1, 0.39215686917305, 0.5137255191803))
	
	textureButtonNode.texture_normal = upgradeData.icon
	upgradeNameNode.set_text(upgradeData.displayName)
	upgradeLevelNode.set_text(str(buttonLevel) + "/" + str(upgradeData.maxLevel))
	costNode.set_text(str(upgradeData.baseCost) + "$")

func _notification(notificationType):
	if notificationType == NOTIFICATION_TRANSFORM_CHANGED:
		DataChanged.emit()
		#print("move")
