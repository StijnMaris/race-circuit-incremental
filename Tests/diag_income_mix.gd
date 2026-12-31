extends Node

const WARMUP_SECONDS: float = 90.0
const MEASURE_SECONDS: float = 300.0
const KART_CLASSES: Array[String] = ["Junk", "Rental", "Sport", "Super"]
const STAGES: Dictionary = {
	"early": {"karts": {"Junk": 3, "Rental": 2}, "capacity": 0},
	"kart_full": {"karts": {"Junk": 1, "Rental": 3, "Sport": 4}, "capacity": 0},
	"club_start": {"karts": {"Junk": 1, "Rental": 2, "Sport": 5, "MX5": 1}, "capacity": 0},
	"club": {"karts": {"Sport": 7, "MX5": 3, "S2000": 2, "GT4": 3}, "capacity": 0},
	"gp": {"karts": {"Sport": 7, "GT4": 6, "Formula4": 2, "GT3": 4, "LMP2": 2, "Formula2": 2}, "capacity": 0},
	"late": {"karts": {"Sport": 6, "Super": 6, "GT4": 6, "Formula4": 6, "LMP2": 6, "Hypercar": 6, "Formula1": 6}, "capacity": 12},
}

var _laps: Dictionary = {}
var _passes: Dictionary = {}
var _stops: Dictionary = {}


func _ready() -> void:
	get_tree().create_timer(570.0, true, false, true).timeout.connect(func() -> void:
		print("MIX WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	GameEvents.LapPayPaid.connect(func(kart: Node2D, amount: int) -> void: _count(_laps, kart, amount))
	GameEvents.PassBonusPaid.connect(func(kart: Node2D, _other: Node2D, _amount: int) -> void: _count(_passes, kart, 1))
	GameEvents.PitStopFinished.connect(func(kart: Node2D, _perfect: bool) -> void: _count(_stops, kart, 1))
	call_deferred("_run")


func _run() -> void:
	var wanted: PackedStringArray = OS.get_cmdline_user_args()
	var seeds: Array = Array(wanted).filter(func(argument: String) -> bool: return argument.is_valid_int())
	for stage: String in STAGES:
		if not wanted.is_empty() and not wanted.has(stage):
			continue
		for value: String in seeds if not seeds.is_empty() else ["1"]:
			await _measure(stage, STAGES[stage], int(value))
	print("MIX DONE")
	get_tree().quit()


func _measure(stage: String, setup: Dictionary, run_seed: int) -> void:
	seed(run_seed)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	var track: Node = main.find_child("Track", true, false)
	track.set("force_nested_tracks", true)
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	GameEvents.IncreaseFieldCapacity.emit(int(setup["capacity"]))
	var sims: Array = track.call("_simulators")
	for sim: RaceSimulator in sims:
		sim.set_process(false)
		sim.set_mistakes_enabled(false)
	for class_id: String in setup["karts"]:
		var full_id: StringName = StringName(class_id + "Kart") if KART_CLASSES.has(class_id) else StringName(class_id)
		for i in range(int(setup["karts"][class_id])):
			track.call("_spawn_kart", false, full_id)
			_step(sims, 1.0)
	_step(sims, WARMUP_SECONDS)
	_laps.clear()
	_passes.clear()
	_stops.clear()
	_step(sims, MEASURE_SECONDS)
	var minutes: float = MEASURE_SECONDS / 60.0
	var parts: Array[String] = []
	for sim: RaceSimulator in sims:
		parts.append("[karts=%d lap$=%.1f passes=%.1f stops=%.1f]" % [sim.karts.size(), int(_laps.get(sim, 0)) / minutes, int(_passes.get(sim, 0)) / minutes, int(_stops.get(sim, 0)) / minutes])
	print("MIX per_min ", stage, " ", " ".join(parts))
	main.free()


func _step(sims: Array, seconds: float) -> void:
	for step in range(roundi(seconds / RaceSimulator.FIXED_DT)):
		for sim: RaceSimulator in sims:
			if not sim.karts.is_empty():
				sim._step_guide(RaceSimulator.FIXED_DT)
				sim._step_body(RaceSimulator.FIXED_DT)


func _count(target: Dictionary, kart: Node2D, amount: int) -> void:
	var sim: Node = kart.get_parent()
	target[sim] = int(target.get(sim, 0)) + amount
