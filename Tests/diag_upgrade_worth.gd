extends Node

const WARMUP_SECONDS: float = 60.0
const MEASURE_SECONDS: float = 240.0
const WATCHDOG_SECONDS: float = 1500.0
const FIELDS: Dictionary = {
	"kart": {"JunkKart": 2, "RentalKart": 5, "SportKart": 5},
	"club": {"MX5": 4, "S2000": 4, "GT4": 4, "Formula4": 4},
	"gp": {"GT3": 5, "LMP2": 5, "Formula2": 5, "Formula1": 5},
}
const GROUPS: Dictionary = {
	"nothing": [],
	"driver_pace": ["DriverFitness", "DriverThrottle", "DriverCornering", "DriverBraking"],
	"driver_safety": ["DriverSchool", "DriverWeightTransfer", "DriverTrailBraking", "DriverAwareness", "DriverRecovery", "DriverProCoaching"],
	"driver_passing": ["DriverSlipstream", "DriverOvertaking", "DriverSlingshot"],
	"driver_pits": ["DriverTyres", "DriverFuel", "DriverPitLane"],
	"pit_crew": ["PitFuelBay2", "PitFuelSpeed", "PitFuelBay3", "PitTyreBay2", "PitTyreSpeed", "PitTyreBay3", "PitMultiBay"],
}


## Arguments, all optional: track names (kart, club, gp), seeds, group names, and "with_pits" to compare on top of a full pit crew.
func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("WORTH WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")


func _run() -> void:
	var arguments: Array = Array(OS.get_cmdline_user_args())
	var seeds: Array = arguments.filter(func(argument: String) -> bool: return argument.is_valid_int())
	if seeds.is_empty():
		seeds = ["1", "2"]
	var owned: Array = GROUPS["pit_crew"] if arguments.has("with_pits") else []
	for field: String in FIELDS:
		if not arguments.is_empty() and not arguments.has(field):
			continue
		var baseline: float = 0.0
		for group: String in GROUPS:
			if group != "nothing" and arguments.any(func(argument: String) -> bool: return GROUPS.has(argument)) and not arguments.has(group):
				continue
			var results: Array[float] = []
			for run_seed: String in seeds:
				results.append(await _pay_per_minute(field, owned + GROUPS[group], int(run_seed)))
			var average: float = results.reduce(func(sum: float, value: float) -> float: return sum + value, 0.0) / results.size()
			if group == "nothing":
				baseline = average
			print("WORTH %s %s pay_per_min=%.2f gain=%+.1f%% cost=%d runs=%s" % [field, group, average, (average / baseline - 1.0) * 100.0, _cost(GROUPS[group]), results.map(func(value: float) -> float: return snappedf(value, 0.01))])
	get_tree().quit()


func _pay_per_minute(field: String, save_ids: Array, run_seed: int) -> float:
	seed(run_seed)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	var track: Node = main.get_node("Track")
	track.set("force_nested_tracks", true)
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	track.set_process(false)
	var manager: UpgradeManager = main.get_node("UpgradesMenu").upgradeManagerNode
	for upgrade in manager.GetUpgrades():
		if save_ids.has(String(upgrade.saveID)):
			for effect in upgrade.effects:
				manager.ApplyEffect(effect, effect.valuePerLevel)
	for other: RaceSimulator in track.call("_simulators"):
		other.set_process(false)
		for kart: Kart in other.karts.duplicate():
			other.remove_kart(kart)
			kart.queue_free()
	var sim: RaceSimulator = null
	for class_id: String in FIELDS[field]:
		sim = track.call("_simulator_for_class", StringName(class_id))
		sim.random._own.seed = run_seed
		for index in range(int(FIELDS[field][class_id])):
			track.call("_spawn_kart", false, StringName(class_id))
			_step(sim, 1.0)
	_step(sim, WARMUP_SECONDS)
	var start: float = _pay_distance(sim)
	_step(sim, MEASURE_SECONDS)
	var pay: float = (_pay_distance(sim) - start) * CarCard.CONFIG.base_pay_rate_per_px * 60.0 / MEASURE_SECONDS
	main.free()
	return pay


func _pay_distance(sim: RaceSimulator) -> float:
	var total: float = 0.0
	for kart: Kart in sim.karts:
		total += (float(kart.laps_completed) + kart.distance_along_track / sim.lap_length) * sim.authored_lap_length * sim.lap_pay_multiplier * kart.vehicle_class.pay_multiplier
	return total


func _step(sim: RaceSimulator, seconds: float) -> void:
	for step in range(roundi(seconds / RaceSimulator.FIXED_DT)):
		sim._step_guide(RaceSimulator.FIXED_DT)
		sim._step_body(RaceSimulator.FIXED_DT)
		sim._resolve_bumps()


func _cost(save_ids: Array) -> int:
	var total: int = 0
	for upgrade in (load("res://Resources/UpgradeDatabase.tres") as UpgradeDatabase).upgrades:
		if save_ids.has(String(upgrade.saveID)):
			total += upgrade.baseCost
	return total
