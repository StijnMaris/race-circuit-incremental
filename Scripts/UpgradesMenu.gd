#@tool

extends Control

@export var connectionsNode: Node2D
@export var buttonsNode: Node2D
@export var upgradeButtonScene: PackedScene
@export var upgradeManagerNode: Node

var connectionMap: Dictionary
var buttonMap: Dictionary

#@export_tool_button("Generate") var generateFunction = GenerateConnections


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	visibility_changed.connect(OnVisibilityChanged)
	
	GameEvents.UpgradePressed.connect(onUpgradePressed)
	GameEvents.UpgradePurchased.connect(onUpgradePurchased)
	GameEvents.UpgradeRequested.connect(upgradeManagerNode.purchase)

	if upgradeManagerNode is UpgradeManager:
		SpawTree()
		GenerateConnections()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		hide()

func OnVisibilityChanged():
	if visible:
		process_mode = PROCESS_MODE_INHERIT
	else:
		process_mode = PROCESS_MODE_DISABLED

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
	

func GenerateConnections() -> void:
	#connectionsNode.get_children()
	for node in buttonsNode.get_children():
		if node is UpgradeNode:
			if not node.DataChanged.is_connected(GenerateConnections):
				node.DataChanged.connect(GenerateConnections)

	for node in connectionsNode.get_children():
		if node is Line2D:
			node.queue_free()
	
	for node in buttonsNode.get_children():
		if node is UpgradeNode:
			for prerequisitData in node.upgradeData.prerequisites:
				var connectionLine = Line2D.new()
				connectionLine.add_point(node.upgradeData.editorPosition)
				connectionLine.add_point(prerequisitData.editorPosition)
				
				connectionsNode.add_child(connectionLine)
				
				
func SpawTree() -> void:
	for upgradeData in upgradeManagerNode.getUpgrades():
		var buttonNode = upgradeButtonScene.instantiate()
		buttonNode.position = upgradeData.editorPosition
		buttonNode.upgradeData = upgradeData
		buttonMap[upgradeData] = buttonNode
		
		if buttonNode is UpgradeNode:
			continue
		
		buttonsNode.add_child(buttonNode)
		buttonNode.UpdateVisuals(upgradeManagerNode.isUnlocked(upgradeData), upgradeManagerNode.levels[upgradeData])
		
func onUpgradePressed(upgradeData: UpgradeData) -> void:
	pass
	
func onUpgradePurchased(upgradeData: UpgradeData) -> void:
	GenerateConnections()
	
	buttonMap[upgradeData].UpdateVisuals(upgradeManagerNode.isUnlocked(upgradeData), upgradeManagerNode.levels[upgradeData])
	
	if upgradeManagerNode.dependents.has(upgradeData):
		for dependantsData in upgradeManagerNode.dependents[upgradeData]:
			buttonMap[dependantsData].UpdateVisuals(upgradeManagerNode.isUnlocked(dependantsData), upgradeManagerNode.levels[dependantsData])
