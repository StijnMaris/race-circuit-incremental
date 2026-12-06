class_name SteeringRaceManager extends Node

@onready var steeringTrack: SteeringTrack = get_node_or_null("../SteeringTrack") as SteeringTrack

const SCENARIO_DEFAULT: int = 0
const SCENARIO_OVERTAKE: int = 1
const SCENARIO_AVOIDANCE: int = 2
const SCENARIO_OFF_TRACK: int = 3

@export var carCount: int = 3
@export var raceStartProgress: float = 0.0
@export var scenario: int = SCENARIO_DEFAULT

var steeringCars: Array[SteeringCar] = []

func StartRace() -> void:
	for car in steeringCars:
		car.queue_free()
	steeringCars.clear()
	if scenario == SCENARIO_OVERTAKE:
		StartOvertakeRace()
	elif scenario == SCENARIO_AVOIDANCE:
		StartAvoidanceRace()
	elif scenario == SCENARIO_OFF_TRACK:
		StartOffTrackRace()
	else:
		StartDefaultRace()

func StartDefaultRace() -> void:
	for i in range(carCount):
		var car_progress: float = raceStartProgress + 0.25 * float(i)
		var car_base_speed: float = 300.0 + 75.0 * float(i)
		SpawnCar(car_progress, car_base_speed)

func StartOvertakeRace() -> void:
	# Faster follower behind slower leader with a real gap: catch-up, avoid, then overtake.
	steeringTrack.cornerSpeedLimit = 1000.0
	var leader: SteeringCar = SpawnCar(0.30, 150.0)
	var follower: SteeringCar = SpawnCar(0.25, 350.0)

func StartAvoidanceRace() -> void:
	# Faster follower closing on slower leader with a tight gap: separation absorbs catch-up.
	steeringTrack.cornerSpeedLimit = 1000.0
	var leader: SteeringCar = SpawnCar(0.30, 150.0)
	var follower: SteeringCar = SpawnCar(0.28, 350.0)

func StartOffTrackRace() -> void:
	# Leader placed off track; faster follower must avoid while leader recovers.
	steeringTrack.cornerSpeedLimit = 1000.0
	var leader: SteeringCar = SpawnCar(0.30, 150.0)
	var leader_start: Vector2 = leader.global_position
	var forward: Vector2 = steeringTrack.GetForwardDirection(leader_start)
	leader.global_position = leader_start + forward * 25.0 + Vector2(-forward.y, forward.x) * 100.0
	var follower: SteeringCar = SpawnCar(0.29, 350.0)
	follower.global_position = leader_start - forward * 25.0

func SpawnCar(car_progress: float, car_base_speed: float) -> SteeringCar:
	var car: SteeringCar = SteeringCar.new()
	car.steeringTrack = steeringTrack
	car.baseCarSpeed = car_base_speed
	car.desiredCarSpeed = car_base_speed
	steeringCars.append(car)
	car.steeringCars = steeringCars
	add_child(car)
	var car_sprite: Sprite2D = Sprite2D.new()
	car_sprite.scale = Vector2(0.05, 0.05)
	car_sprite.flip_h = true
	car_sprite.texture = load("res://Content/Temp/f1_pixel.png")
	car.add_child(car_sprite)
	car.position = steeringTrack.GetPositionAtProgress(car_progress)
	return car
