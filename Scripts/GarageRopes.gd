class_name GarageRopes
extends Node2D

enum RopeState { HIDDEN, LOCKED, SPENT, OPEN, BUY, PATH }

const ROPE_WIDTH: float = 12.0
const PATH_WIDTH_SCALE: float = 1.5
const MIN_SCREEN_WIDTH: float = 1.5
const SHADOW_OFFSET: Vector2 = Vector2(3.0, 8.0)
const ROPE_TEXTURES: Dictionary[RopeState, Texture2D] = {
	RopeState.LOCKED: preload("res://Content/Art/Garage/parts/rope_locked.png"),
	RopeState.SPENT: preload("res://Content/Art/Garage/parts/rope_spent.png"),
	RopeState.OPEN: preload("res://Content/Art/Garage/parts/rope_open.png"),
	RopeState.BUY: preload("res://Content/Art/Garage/parts/rope_buy.png"),
	RopeState.PATH: preload("res://Content/Art/Garage/parts/rope_path.png"),
}
const SHADOW_TEXTURE: Texture2D = preload("res://Content/Art/Garage/parts/rope_shadow.png")
const RING_TEXTURE: Texture2D = preload("res://Content/Art/Garage/parts/ring.png")
const RING_TEXTURES: Dictionary[RopeState, Texture2D] = {
	RopeState.LOCKED: preload("res://Content/Art/Garage/parts/ring_grey.png"),
	RopeState.SPENT: preload("res://Content/Art/Garage/parts/ring_spent.png"),
}


class Rope:
	var state: RopeState = RopeState.HIDDEN
	var shadow: Line2D
	var line: Line2D
	var ring: Sprite2D


var _ropes: Dictionary[UpgradeData, Dictionary] = {}
var _shadow_layer: Node2D
var _line_layers: Dictionary[RopeState, Node2D] = {}
var _ring_layers: Dictionary[RopeState, Node2D] = {}
var _width: float = ROPE_WIDTH


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_shadow_layer = _make_layer()
	for state: RopeState in ROPE_TEXTURES:
		_line_layers[state] = _make_layer()
		_ring_layers[state] = _make_layer()


func add_rope(from: UpgradeData, to: UpgradeData, start: Vector2, end: Vector2) -> void:
	if _find_rope(from, to) != null:
		return
	var rope := Rope.new()
	rope.shadow = _make_line(start + SHADOW_OFFSET, end + SHADOW_OFFSET)
	rope.shadow.texture = SHADOW_TEXTURE
	rope.shadow.visible = false
	_shadow_layer.add_child(rope.shadow)
	rope.line = _make_line(start, end)
	rope.line.visible = false
	_line_layers[RopeState.LOCKED].add_child(rope.line)
	rope.ring = Sprite2D.new()
	rope.ring.texture = RING_TEXTURE
	rope.ring.position = end
	rope.ring.visible = false
	_ring_layers[RopeState.LOCKED].add_child(rope.ring)
	if not _ropes.has(from):
		_ropes[from] = {}
	_ropes[from][to] = rope


func set_state(from: UpgradeData, to: UpgradeData, state: RopeState) -> void:
	var rope := _find_rope(from, to)
	if rope == null or rope.state == state:
		return
	rope.state = state
	var shown: bool = state != RopeState.HIDDEN
	rope.shadow.visible = shown
	rope.line.visible = shown
	rope.ring.visible = shown
	if not shown:
		return
	rope.line.texture = ROPE_TEXTURES[state]
	rope.ring.texture = RING_TEXTURES.get(state, RING_TEXTURE)
	_apply_width(rope)
	if rope.line.get_parent() != _line_layers[state]:
		rope.line.reparent(_line_layers[state], false)
		rope.ring.reparent(_ring_layers[state], false)


func set_zoom(zoom: float) -> void:
	var width: float = maxf(ROPE_WIDTH, MIN_SCREEN_WIDTH / zoom)
	if is_equal_approx(width, _width):
		return
	_width = width
	for targets: Dictionary in _ropes.values():
		for rope: Rope in targets.values():
			_apply_width(rope)


func clear() -> void:
	for targets: Dictionary in _ropes.values():
		for rope: Rope in targets.values():
			rope.shadow.free()
			rope.line.free()
			rope.ring.free()
	_ropes.clear()


func has_ropes() -> bool:
	return not _ropes.is_empty()


func _apply_width(rope: Rope) -> void:
	var width: float = _width * PATH_WIDTH_SCALE if rope.state == RopeState.PATH else _width
	rope.shadow.width = width
	rope.line.width = width


func _find_rope(from: UpgradeData, to: UpgradeData) -> Rope:
	if not _ropes.has(from):
		return null
	return _ropes[from].get(to) as Rope


func _make_layer() -> Node2D:
	var layer := Node2D.new()
	add_child(layer)
	return layer


func _make_line(start: Vector2, end: Vector2) -> Line2D:
	var line := Line2D.new()
	line.add_point(start)
	line.add_point(end)
	line.width = _width
	line.texture_mode = Line2D.LINE_TEXTURE_TILE
	return line
