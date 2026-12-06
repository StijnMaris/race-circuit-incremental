class_name Car extends CharacterBody2D

signal LapCompleted(laps: int)

@export var route: Path2D
@export var configData: ConfigData

const STATE_DRIVING: int = 0
const STATE_BOOSTED: int = 1
const STATE_OFF_TRACK: int = 2
const STATE_CRASHED: int = 3

var state: int = STATE_DRIVING
var isBoosted: bool = false
var baseCarSpeed: float = 0.01
var desiredCarSpeed: float = 0.01
var currentCarSpeed: float = 0.01

var distanceDriven: float = 0.0
var lapsCompleted: int = 0
var lapLength: float = 0.0
var cornerSpeedLimit: float = 300.0
var boostStrength: float = 1.0

var pathPoints: PackedVector2Array = PackedVector2Array()
var pathWasInitialized: bool = false
var refreshedRoute: Path2D = null

const OFF_TRACK_THRESHOLD: float = 40.0

func _physics_process(delta: float) -> void:
	if state == STATE_OFF_TRACK or state == STATE_CRASHED:
		return

	if route == null:
		return

	if !isBoosted:
		desiredCarSpeed = baseCarSpeed
		currentCarSpeed = min(desiredCarSpeed, cornerSpeedLimit)
	else:
		currentCarSpeed = min(desiredCarSpeed, cornerSpeedLimit * boostStrength)

	var forward_direction: Vector2 = GetForwardDirection()
	if forward_direction != Vector2.ZERO:
		rotation = forward_direction.angle()
		velocity = forward_direction * currentCarSpeed
		move_and_slide()

	var route_distance: float = GetNearestRouteDistance(global_position)
	if route_distance > OFF_TRACK_THRESHOLD:
		state = STATE_OFF_TRACK
		return

	distanceDriven += delta * currentCarSpeed
	if distanceDriven >= lapLength:
		distanceDriven = 0.0
		lapsCompleted += 1
		LapCompleted.emit(lapsCompleted)

func BoostCarSpeed(boostMultiplier: float) -> void:
	if !isBoosted:
		isBoosted = true
		self.boostStrength = boostMultiplier
		desiredCarSpeed = baseCarSpeed * boostMultiplier

func OnBoostEnd() -> void:
	if isBoosted:
		isBoosted = false
		desiredCarSpeed = baseCarSpeed

func RefreshPath() -> void:
	if route == null:
		return
	if refreshedRoute == route:
		return
	refreshedRoute = route
	pathPoints = route.curve.tessellate(8, 4.0)
	pathWasInitialized = true
	lapLength = route.curve.get_baked_length()
	cornerSpeedLimit = CalculateCornerSpeedLimit()

func CalculateCornerSpeedLimit() -> float:
	var limit: float = INF
	for i in range(1, pathPoints.size() - 1):
		var current_dir: Vector2 = pathPoints[i] - pathPoints[i - 1]
		var next_dir: Vector2 = pathPoints[i + 1] - pathPoints[i]
		var current_len: float = current_dir.length()
		var next_len: float = next_dir.length()
		if current_len < 0.001 or next_len < 0.001:
			continue
		var turn_angle: float = abs(current_dir.angle_to(next_dir))
		var effective_radius: float = min(current_len, next_len) / max(turn_angle, 0.001)
		var max_speed: float = sqrt(40.0 * effective_radius)
		limit = min(limit, max_speed)
	return clampf(min(limit, baseCarSpeed), 50.0, baseCarSpeed)

func GetForwardDirection() -> Vector2:
	RefreshPath()
	if pathPoints.size() < 2:
		return Vector2.UP

	var nearest_index: int = 0
	var nearest_distance: float = INF
	for i in range(pathPoints.size() - 1):
		var closest_point: Vector2 = GetClosestPointOnSegment(global_position, pathPoints[i], pathPoints[i + 1])
		var distance: float = global_position.distance_to(closest_point)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_index = i

	var segment_start: Vector2 = pathPoints[nearest_index]
	var segment_end: Vector2 = pathPoints[nearest_index + 1]
	if segment_start.distance_to(segment_end) > 0.001:
		return (segment_end - segment_start).normalized()
	return Vector2.UP

func GetClosestPointOnSegment(world_position: Vector2, segment_start: Vector2, segment_end: Vector2) -> Vector2:
	var segment: Vector2 = segment_end - segment_start
	if segment.length() <= 0.001:
		return segment_start
	var t: float = (world_position - segment_start).dot(segment) / segment.length_squared()
	t = clamp(t, 0.0, 1.0)
	return segment_start + segment * t

func GetNearestRouteDistance(world_position: Vector2) -> float:
	RefreshPath()
	var nearest_distance: float = INF
	for i in range(pathPoints.size() - 1):
		var candidate: Vector2 = GetClosestPointOnSegment(world_position, pathPoints[i], pathPoints[i + 1])
		var distance: float = world_position.distance_to(candidate)
		if distance < nearest_distance:
			nearest_distance = distance
	return nearest_distance
