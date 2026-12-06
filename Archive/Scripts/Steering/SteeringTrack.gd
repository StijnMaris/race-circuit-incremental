class_name SteeringTrack extends Node2D

@export var trackPath: Path2D
@export var loopPoints: PackedVector2Array = PackedVector2Array()

# Toggle between "loop" (path baked from the oval loop points) and "curve"
# (path from the design curve). Pressing this key flips between the two.
const PATH_TOGGLE_KEY: Key = KEY_F3
const DEFAULT_LOOP_COUNT: int = 64

var bake_from_loop: bool = true
var loop: PackedVector2Array = PackedVector2Array()
var designCurve: Curve2D = null
var bakedPoints: PackedVector2Array = PackedVector2Array()
var lapLength: float = 0.0
var cornerSpeedLimit: float = 300.0
var debugLine: Line2D

func _ready() -> void:
	_setup()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == PATH_TOGGLE_KEY:
			bake_from_loop = not bake_from_loop
			_rebuild()

func _setup() -> void:
	if loopPoints.size() >= 2:
		loop = loopPoints
	else:
		loop = GenerateLoop()
	var design: Curve2D = CreateClosedCurve(loop)
	designCurve = design
	if bake_from_loop:
		bakedPoints = loop
	else:
		bakedPoints = design.tessellate(8, 4.0)
	lapLength = CalculatePathLength(bakedPoints)
	cornerSpeedLimit = CalculateCornerSpeedLimit()
	var debug_line: Line2D = Line2D.new()
	debug_line.width = 6.0
	debug_line.default_color = Color(1.0, 0.0, 0.0, 0.9)
	debug_line.z_index = -1
	add_child(debug_line)
	debugLine = debug_line
	UpdateDebugLine()

func _rebuild() -> void:
	if bake_from_loop:
		bakedPoints = loop
	else:
		bakedPoints = designCurve.tessellate(8, 4.0)
	lapLength = CalculatePathLength(bakedPoints)
	cornerSpeedLimit = CalculateCornerSpeedLimit()
	UpdateDebugLine()

func GenerateLoop() -> PackedVector2Array:
	var loop_points: PackedVector2Array = PackedVector2Array()
	for i in range(DEFAULT_LOOP_COUNT):
		var angle: float = TAU * float(i) / float(DEFAULT_LOOP_COUNT)
		loop_points.append(Vector2(cos(angle) * 400.0, sin(angle) * 250.0))
	return loop_points

func UpdateDebugLine() -> void:
	var debug_points: Array[Vector2] = []
	for point in bakedPoints:
		debug_points.append(point)
	if debug_points.size() > 1:
		debug_points.append(bakedPoints[0])
	debugLine.points = debug_points

static func CreateClosedCurve(points: PackedVector2Array) -> Curve2D:
	var curve := Curve2D.new()
	if points.size() < 2:
		return curve
	for i in range(points.size()):
		var current: Vector2 = points[i]
		var previous: Vector2 = points[(i - 1 + points.size()) % points.size()]
		var next: Vector2 = points[(i + 1) % points.size()]
		var in_direction: Vector2 = (current - previous).normalized()
		var out_direction: Vector2 = (next - current).normalized()
		var radius: float = CalculateHandleRadius(previous, current, next)
		curve.add_point(current, current - in_direction * radius, current + out_direction * radius)
	return curve

static func CalculateHandleRadius(previous: Vector2, current: Vector2, next: Vector2) -> float:
	var in_length: float = (current - previous).length()
	var out_length: float = (next - current).length()
	return min(in_length, out_length)

static func CalculatePathLength(points: PackedVector2Array) -> float:
	var total: float = 0.0
	var count: int = points.size()
	for i in range(count):
		total += points[i].distance_to(points[(i + 1) % count])
	return total

func GetClosestPointOnSegment(world_position: Vector2, segment_start: Vector2, segment_end: Vector2) -> Vector2:
	var segment: Vector2 = segment_end - segment_start
	if segment.length() <= 0.001:
		return segment_start
	var t: float = (world_position - segment_start).dot(segment) / segment.length_squared()
	t = clampf(t, 0.0, 1.0)
	return segment_start + segment * t

func GetForwardDirection(world_position: Vector2) -> Vector2:
	var nearest_index: int = 0
	var nearest_distance: float = INF
	var point_count: int = bakedPoints.size()
	for i in range(point_count):
		var closest_point: Vector2 = GetClosestPointOnSegment(world_position, bakedPoints[i], bakedPoints[(i + 1) % point_count])
		var distance: float = world_position.distance_to(closest_point)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_index = i
	var segment_start: Vector2 = bakedPoints[nearest_index]
	var segment_end: Vector2 = bakedPoints[(nearest_index + 1) % point_count]
	if segment_start.distance_to(segment_end) > 0.001:
		return (segment_end - segment_start).normalized()
	return Vector2.UP

func GetNearestPoint(world_position: Vector2) -> Vector2:
	var nearest_point: Vector2 = bakedPoints[0]
	var nearest_distance: float = INF
	var point_count: int = bakedPoints.size()
	for i in range(point_count):
		var candidate: Vector2 = GetClosestPointOnSegment(world_position, bakedPoints[i], bakedPoints[(i + 1) % point_count])
		var distance: float = world_position.distance_to(candidate)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_point = candidate
	return nearest_point

func GetDistanceAlongPath(world_position: Vector2) -> float:
	var distance: float = 0.0
	var point_count: int = bakedPoints.size()
	for i in range(point_count):
		var segment_start: Vector2 = bakedPoints[i]
		var segment_end: Vector2 = bakedPoints[(i + 1) % point_count]
		var segment_length: float = segment_start.distance_to(segment_end)
		var closest_point: Vector2 = GetClosestPointOnSegment(world_position, segment_start, segment_end)
		if world_position.distance_to(closest_point) <= segment_length * 0.5 or i == point_count - 1:
			var t: float = 0.0
			if segment_length > 0.001:
				t = (world_position - segment_start).dot(segment_end - segment_start) / (segment_length * segment_length)
				t = clampf(t, 0.0, 1.0)
			return distance + segment_length * t
		distance += segment_length
	return distance

func GetLookaheadPoint(world_position: Vector2, distance_ahead: float) -> Vector2:
	var distance: float = GetDistanceAlongPath(world_position)
	var target_distance: float = distance + distance_ahead
	var traveled: float = 0.0
	var point_count: int = bakedPoints.size()
	for i in range(point_count):
		var segment_start: Vector2 = bakedPoints[i]
		var segment_end: Vector2 = bakedPoints[(i + 1) % point_count]
		var segment_length: float = segment_start.distance_to(segment_end)
		if traveled + segment_length >= target_distance or i == point_count - 1:
			var t: float = 0.0
			if segment_length > 0.001:
				t = (target_distance - traveled) / segment_length
				t = clampf(t, 0.0, 1.0)
			return segment_start.lerp(segment_end, t)
		traveled += segment_length
	return bakedPoints[0]

func GetPositionAtProgress(progress: float) -> Vector2:
	var target_distance: float = progress * lapLength
	if bakedPoints.size() < 2:
		return Vector2.ZERO
	var traveled: float = 0.0
	var point_count: int = bakedPoints.size()
	for i in range(point_count):
		var segment_start: Vector2 = bakedPoints[i]
		var segment_end: Vector2 = bakedPoints[(i + 1) % point_count]
		var segment_length: float = segment_start.distance_to(segment_end)
		if traveled + segment_length >= target_distance or i == point_count - 1:
			var t: float = 0.0
			if segment_length > 0.001:
				t = (target_distance - traveled) / segment_length
				t = clampf(t, 0.0, 1.0)
			return segment_start.lerp(segment_end, t)
		traveled += segment_length
	return bakedPoints[0]

func GetTargetSpeed(world_position: Vector2) -> float:
	return cornerSpeedLimit

func CalculateCornerSpeedLimit() -> float:
	var limit: float = INF
	for i in range(1, bakedPoints.size() - 1):
		var current_dir: Vector2 = bakedPoints[i] - bakedPoints[i - 1]
		var next_dir: Vector2 = bakedPoints[i + 1] - bakedPoints[i]
		var current_len: float = current_dir.length()
		var next_len: float = next_dir.length()
		if current_len < 0.001 or next_len < 0.001:
			continue
		var turn_angle: float = abs(current_dir.angle_to(next_dir))
		var effective_radius: float = min(current_len, next_len) / max(turn_angle, 0.001)
		var max_speed: float = sqrt(40.0 * effective_radius)
		limit = min(limit, max_speed)
	if limit == INF:
		return 300.0
	return limit
