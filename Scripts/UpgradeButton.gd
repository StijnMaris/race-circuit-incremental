@tool

class_name UpgradeNode extends Node2D

signal dataChanged

# Variables
@export var prerequezit : Array[Node]:
	set(value):
		prerequezit = value
		dataChanged.emit()

@export var maxLevel: int = 3
@export var upgradeName: String = "Speed":
	set(value):
		upgradeName = value
		UpdateVisuals()

@export var upgradeCost: int = 10:
	set(value):
		upgradeCost = value
		UpdateVisuals()

@export_group("internals")
@export var upgradeNameNode: Label
@export var upgradeLevelNode: Label
@export var textureButtonNode: TextureButton
@export var costNode: Label


var level: int = 0:
	set(value):
		level = value
		UpdateVisuals()

func _ready() -> void:
	set_notify_transform(true)
	UpdateVisuals()

# Function to handle skill activation
func _on_pressed() -> void:
	if Engine.is_editor_hint():
		return
	
	level = min(level + 1, maxLevel)
	
	UpdateVisuals()
	
	textureButtonNode.set_self_modulate(Color(1, 1, 1))
	if level == maxLevel:
		textureButtonNode.set_self_modulate(Color(1, 0.39215686917305, 0.5137255191803))
	
	#var upgrades = get_children()
	#for upgrade in upgrades:
	#	if upgrade is UpgradeNode and level == 1:
	#		upgrade.set_disabled(false)

func UpdateVisuals() -> void:
	if not is_node_ready():
		return
	
	upgradeNameNode.set_text(upgradeName)
	upgradeLevelNode.set_text(str(level) + "/" + str(maxLevel))
	costNode.set_text(str(upgradeCost) + "$")

func _notification(notificationType):
	if notificationType == NOTIFICATION_TRANSFORM_CHANGED:
		dataChanged.emit()
		#print("move")
