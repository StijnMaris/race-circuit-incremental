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
# Cruise paths: index 0 = -normal side, 1 = centre, 2 = +normal side.
var path_v: Array[float] = [0.0, 0.0, 0.0]
# Shared racing line, normalised: -1 = path 0, 0 = path 1, +1 = path 2.
# Built by RaceSimulator._build_racing_line; each kart scales/shifts it.
var racing_line_n: float = 0.0
var authored_racing_line_v: float = 0.0
var usable_min_v: float = -26.0
var usable_max_v: float = 26.0
# How far a car's SIDE may reach on each side: the painted road
# half-width minus CircuitBuilder.PATH_PAINTED_EDGE_MARGIN, or -1 when
# the track has no painted edge (generated circuits). usable_min_v /
# usable_max_v already subtract the widest car's half width for every
# kart; pass lanes subtract the passer's own half width from these
# instead (RaceSimulator._pass_lane_bounds).
var painted_edge_left: float = -1.0
var painted_edge_right: float = -1.0
var target_speed: float = 300.0
var corner_zone: int = 0
var corner_severity: float = 0.0
var elevation_layer: int = 0


func get_path_v(path_index: int) -> float:
	return path_v[clampi(path_index, 0, 2)]


## Lateral offset for a normalised line value n in [-1, 1]: blends
## from the centre path toward path 0 (n < 0) or path 2 (n > 0).
func get_line_v(n: float) -> float:
	if n >= 0.0:
		return lerpf(path_v[1], path_v[2], minf(n, 1.0))
	return lerpf(path_v[1], path_v[0], minf(-n, 1.0))


func get_world_pos(lateral_offset: float) -> Vector2:
	return center_pos + normal * lateral_offset
