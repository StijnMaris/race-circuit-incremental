class_name TrackSlice extends RefCounted

var index: int = 0
var distance_along_track: float = 0.0
var center_pos: Vector2 = Vector2.ZERO
var forward: Vector2 = Vector2.RIGHT
var normal: Vector2 = Vector2.DOWN
var width_left: float = 32.0
var width_right: float = 32.0
var edge_left_pos: Vector2 = Vector2.ZERO
var edge_right_pos: Vector2 = Vector2.ZERO
var curvature: float = 0.0
var racing_line_v: float = 0.0
var racing_line_curvature: float = 0.0
var authored_racing_line_v: float = 0.0
var usable_min_v: float = -26.0
var usable_max_v: float = 26.0
var target_speed: float = 300.0
var corner_zone: int = 0
var corner_severity: float = 0.0
var elevation_layer: int = 0


func get_world_pos(lateral_offset: float) -> Vector2:
	return center_pos + normal * lateral_offset
