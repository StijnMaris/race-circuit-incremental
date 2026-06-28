@tool

extends Control

@export var connectionsNode: Node2D
@export var buttonsNode: Node2D

@export_tool_button("Generate") var generateFunction = GenerateConnections


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	GenerateConnections()
	
	var node = buttonsNode.get_children().front()
	if node is UpgradeNode:
		node.textureButtonNode.set_disabled(false)
	


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
	

func GenerateConnections() -> void:
	#connectionsNode.get_children()
	for node in buttonsNode.get_children():
		if node is UpgradeNode:
			if not node.dataChanged.is_connected(GenerateConnections):
				node.dataChanged.connect(GenerateConnections)

	for node in connectionsNode.get_children():
		if node is Line2D:
			node.queue_free()
	
	for node in buttonsNode.get_children():
		if node is UpgradeNode:
			node.prerequezit
			for prerequezitNode in node.prerequezit:
				var connectionLine = Line2D.new()
				connectionLine.add_point(connectionsNode.to_local
(node.get_global_position()))
				connectionLine.add_point(connectionsNode.to_local
(prerequezitNode.get_global_position()))
				
				connectionsNode.add_child(connectionLine)
				
				
