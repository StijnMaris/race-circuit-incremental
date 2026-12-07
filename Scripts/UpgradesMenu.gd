#@tool

extends Control

@export var connectionsNode: Node2D
@export var buttonsNode: Node2D
@export var upgradeButtonScene: PackedScene
@export var upgradeManagerNode: Node
@export var moneyLabel: Label

var connectionMap: Dictionary
var buttonMap: Dictionary

var isDraggingGroup: bool = false
var dragGrabOffset: Vector2 = Vector2.ZERO
var dragStartButtonsPos: Vector2 = Vector2.ZERO
var dragCurrentPos: Vector2 = Vector2.ZERO

#@export_tool_button("Generate") var generateFunction = GenerateConnections


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	visibility_changed.connect(OnVisibilityChanged)
	GameEvents.UpgradeRequested.connect(OnUpgradeRequested)
	GameEvents.UpgradePurchased.connect(OnUpgradePurchased)
	GameEvents.CurrencyChanged.connect(OnMoneyChanged)
	OnMoneyChanged(0)

	if upgradeManagerNode is UpgradeManager:
		SpawTree()
		GenerateConnections()

	var colorRect := get_node("ColorRect") as ColorRect
	colorRect.mouse_filter = Control.MOUSE_FILTER_PASS

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		hide()
	
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var localPos: Vector2 = get_global_transform().affine_inverse() * event.position
			if not IsOverUpgradeButton(localPos):
				isDraggingGroup = true
				dragStartButtonsPos = buttonsNode.position
				dragGrabOffset = localPos - dragStartButtonsPos
				dragCurrentPos = dragStartButtonsPos
		elif event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			isDraggingGroup = false
	elif event is InputEventMouseMotion and isDraggingGroup:
		var localPos: Vector2 = get_global_transform().affine_inverse() * event.position
		var newPos: Vector2 = localPos - dragGrabOffset
		var delta: Vector2 = newPos - dragCurrentPos
		dragCurrentPos = newPos
		for buttonNode in buttonsNode.get_children():
			if buttonNode is UpgradeNode:
				buttonNode.position = buttonNode.position + delta
				buttonNode.upgradeData.editorPosition = buttonNode.position
		for connectionLine in connectionsNode.get_children():
			if connectionLine is Line2D:
				connectionLine.position = connectionLine.position + delta

func IsOverUpgradeButton(localPos: Vector2) -> bool:
	for buttonNode in buttonsNode.get_children():
		if buttonNode is UpgradeNode:
			var buttonGlobalPos: Vector2 = buttonNode.get_global_transform().origin
			if (localPos - buttonGlobalPos).length() <= 107.0:
				return true
	return false

func OnMoneyChanged(newMoney: int) -> void:
	if moneyLabel != null:
		moneyLabel.set_text("Money: %d" % newMoney)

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
	for upgradeData in upgradeManagerNode.GetUpgrades():
		var buttonNode = upgradeButtonScene.instantiate()
		buttonNode.position = upgradeData.editorPosition
		buttonNode.upgradeData = upgradeData
		buttonMap[upgradeData] = buttonNode
		
		if buttonNode is UpgradeNode:
			pass
		
		buttonsNode.add_child(buttonNode)
		buttonNode.UpdateVisuals(upgradeManagerNode.isUnlocked(upgradeData), upgradeManagerNode.levels[upgradeData])
	
func OnUpgradeRequested(upgradeData: UpgradeData) -> void:
	pass
	
func OnUpgradePurchased(upgradeData: UpgradeData) -> void:
	GenerateConnections()
	
	buttonMap[upgradeData].UpdateVisuals(upgradeManagerNode.isUnlocked(upgradeData), upgradeManagerNode.levels[upgradeData])
	
	if upgradeManagerNode.dependents.has(upgradeData):
		for dependantsData in upgradeManagerNode.dependents[upgradeData]:
			buttonMap[dependantsData].UpdateVisuals(upgradeManagerNode.isUnlocked(dependantsData), upgradeManagerNode.levels[dependantsData])
