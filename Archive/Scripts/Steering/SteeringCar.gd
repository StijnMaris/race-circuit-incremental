class_name SteeringCar extends CharacterBody2D

@export var steeringTrack: SteeringTrack

var steeringCars: Array[SteeringCar] = []

const STATE_DRIVING: int = 0
const STATE_OFF_TRACK: int = 1
const STATE_CRASHED: int = 2

const OFF_TRACK_THRESHOLD: float = 30.0
const OFF_TRACK_SPEED: float = 15.0
const STEERING_CAR_RADIUS: float = 10.0
const COLLISION_RADIUS: float = 30.0
const LOOKAHEAD_DISTANCE: float = 50.0
const DESIRED_SEPARATION: float = COLLISION_RADIUS + STEERING_CAR_RADIUS
const MAX_SEPARATION_CORRECTION: float = 10.0
const PASS_COMMIT_DISTANCE: float = 100.0
const PASS_LATERAL: float = 30.0
const OVERTAKE_LATERAL_RAMP: float = 25.0

var state: int = STATE_DRIVING
var baseCarSpeed: float = 60.0
var desiredCarSpeed: float = 60.0
var currentCarSpeed: float = 60.0
var distanceDriven: float = 0.0
var lapsCompleted: int = 0
var lapLength: float = 0.0

func _ready() -> void:
	if steeringTrack != null:
		lapLength = steeringTrack.lapLength

var is_overtaking: bool = false
var overtake_lateral: float = 0.0

func _physics_process(delta: float) -> void:
	if steeringTrack == null:
		return

	var target_speed: float = steeringTrack.GetTargetSpeed(global_position)
	if state == STATE_OFF_TRACK:
		target_speed = OFF_TRACK_SPEED
	currentCarSpeed = min(target_speed, baseCarSpeed)

	var seek_pos: Vector2 = steeringTrack.GetLookaheadPoint(global_position, LOOKAHEAD_DISTANCE)
	if state == STATE_OFF_TRACK:
		seek_pos = steeringTrack.GetNearestPoint(global_position)

	var steer_pos: Vector2 = seek_pos
	var overtaking: bool = false
	for other in steeringCars:
		if other == self:
			continue
		var diff: Vector2 = global_position - other.global_position
		var distance: float = diff.length()
		if distance < 0.001 or distance > PASS_COMMIT_DISTANCE:
			continue
		var away: Vector2 = diff.normalized()
		var closing: bool = (velocity - other.velocity).dot(away) < 0.0
		if not closing:
			continue
		if currentCarSpeed > other.currentCarSpeed:
			# Faster car avoids by steering to the side instead of plowing through.
			var forward: Vector2 = (seek_pos - global_position).normalized()
			if forward.length() > 0.001:
				# Smoothly ramp the lateral offset in/out instead of an abrupt jump.
				overtake_lateral = min(overtake_lateral + OVERTAKE_LATERAL_RAMP * delta, PASS_LATERAL)
				steer_pos = seek_pos + Vector2(-forward.y, forward.x) * overtake_lateral
				overtaking = true
		elif distance < COLLISION_RADIUS:
			var correction: float = min(DESIRED_SEPARATION - distance, MAX_SEPARATION_CORRECTION)
			steer_pos = global_position + away * correction
	if overtaking:
		is_overtaking = true
	else:
		is_overtaking = false
		overtake_lateral = 0.0
		steer_pos = seek_pos

	var to_target: Vector2 = steer_pos - global_position
	var move_dir: Vector2 = Vector2.ZERO
	if to_target.length() > 0.001:
		move_dir = to_target.normalized()
	else:
		move_dir = steeringTrack.GetForwardDirection(global_position)
	rotation = move_dir.angle()
	velocity = move_dir * currentCarSpeed
	move_and_slide()

	var off_track: bool = global_position.distance_to(steeringTrack.GetNearestPoint(global_position)) > OFF_TRACK_THRESHOLD
	# An active overtake maneuver intentionally leaves the racing line; don't
	# punish it with the off-track slowdown/recovery while the pass is in flight.
	if off_track and not is_overtaking:
		state = STATE_OFF_TRACK
		return

	state = STATE_DRIVING
	desiredCarSpeed = steeringTrack.GetTargetSpeed(global_position)
	distanceDriven += delta * currentCarSpeed
	if distanceDriven >= lapLength:
		distanceDriven = 0.0
		lapsCompleted += 1
