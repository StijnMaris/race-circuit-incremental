class_name SteeringTest extends Control

@onready var race_manager: SteeringRaceManager = get_node_or_null("SteeringRaceManager") as SteeringRaceManager

enum Scenario {
	Overtake = 1,
	Avoidance = 2,
	OffTrack = 3,
}

var current_scenario: int = Scenario.Overtake
var frames_left: int = 0
var cars: Array[SteeringCar] = []

func _ready() -> void:
	RunScenario(Scenario.Overtake)

func RunScenario(scenario: int) -> void:
	current_scenario = scenario
	race_manager.scenario = scenario
	race_manager.StartRace()
	cars = race_manager.steeringCars
	print("SCENARIO_START scenario=", scenario)
	print("SCENARIO_DESCRIPTION ", GetScenarioDescription(scenario))
	frames_left = GetFrameBudget(scenario)

func GetScenarioDescription(scenario: int) -> String:
	if scenario == Scenario.Overtake:
		return "Overtake: faster follower behind slower leader with a real gap - catch-up, avoid, then overtake."
	if scenario == Scenario.Avoidance:
		return "Avoidance: faster follower closing on slower leader with a tight gap - separation absorbs catch-up."
	return "OffTrack: leader placed off track; faster follower avoids while leader recovers."

func GetFrameBudget(scenario: int) -> int:
	if scenario == Scenario.Overtake:
		return 900
	if scenario == Scenario.Avoidance:
		return 900
	if scenario == Scenario.OffTrack:
		return 300
	return 300

func GetStateName(state: int) -> String:
	if state == SteeringCar.STATE_DRIVING:
		return "DRIVING"
	if state == SteeringCar.STATE_OFF_TRACK:
		return "OFF_TRACK"
	return "CRASHED"

func _process(_delta: float) -> void:
	frames_left -= 1
	if frames_left > 0:
		return
	print("FRAME_BUDGET_DONE scenario=", current_scenario)
	for i in range(cars.size()):
		var car: SteeringCar = cars[i]
		print("CAR ", i, " pos=", car.global_position, " speed=", car.currentCarSpeed, " state=", GetStateName(car.state))
	for i in range(cars.size()):
		for j in range(i + 1, cars.size()):
			print("DIST ", i, " ", j, " dist=", cars[i].global_position.distance_to(cars[j].global_position))
	if current_scenario == Scenario.OffTrack:
		get_tree().quit()
		return
	var next_scenario: int = current_scenario + 1
	if next_scenario > Scenario.OffTrack:
		get_tree().quit()
		return
	RunScenario(next_scenario)
