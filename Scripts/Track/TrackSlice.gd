class_name TrackSlice extends RefCounted

const LANE_STRETCH_MIN: float = 0.4
const LANE_STRETCH_MAX: float = 1.8

var index: int = 0
var distance_along_track: float = 0.0
var center_pos: Vector2 = Vector2.ZERO
var forward: Vector2 = Vector2.RIGHT
var normal: Vector2 = Vector2.DOWN
var width_left: float = 32.0
var width_right: float = 32.0
var edge_left_pos: Vector2 = Vector2.ZERO
var edge_right_pos: Vector2 = Vector2.ZERO
## Angle per authored curve unit, not per world px: do not multiply it with px distances, use lane_stretch().
var curvature: float = 0.0
var lane_stretch_centre: float = 1.0
var lane_stretch_per_px: float = 0.0
var path_v: Array[float] = [0.0, 0.0, 0.0]
var racing_line_n: float = 0.0
var authored_racing_line_v: float = 0.0
var usable_min_v: float = -26.0
var usable_max_v: float = 26.0
var painted_edge_left: float = -1.0
var painted_edge_right: float = -1.0
var target_speed: float = 300.0
var corner_zone: int = 0
var corner_severity: float = 0.0
var bend_bounds: Vector2 = Vector2.ZERO
var elevation_layer: int = 0


func get_path_v(path_index: int) -> float:
	return path_v[clampi(path_index, 0, 2)]


func get_line_v(n: float) -> float:
	if n >= 0.0:
		return lerpf(path_v[1], path_v[2], minf(n, 1.0))
	return lerpf(path_v[1], path_v[0], minf(-n, 1.0))


## World px driven at this lateral offset per unit of distance_along_track.
func lane_stretch(lateral_offset: float) -> float:
	return clampf(lane_stretch_centre + lane_stretch_per_px * lateral_offset, LANE_STRETCH_MIN, LANE_STRETCH_MAX)


func get_world_pos(lateral_offset: float) -> Vector2:
	return center_pos + normal * lateral_offset
