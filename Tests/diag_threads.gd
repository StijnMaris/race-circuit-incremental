extends Node

const SAVE_DIR: String = "user://perf"
const WATCHDOG_SECONDS: float = 70.0

var _track: Node
var _hash: int = 0
var _frame: int = 0
var _money: Array[int] = []


## Runs a copied save (user://perf) with threads=1 or threads=0. The hash must be the same for both. Needs --fixed-fps 60.
## Arguments: threads=1 slot=1 frames=400 speed=1
func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("THREADS WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	seed(4242)
	SaveManager.save_dir = SAVE_DIR
	SaveManager.force_enabled = true
	load("res://Scripts/Track.gd").set("force_nested_tracks", true)
	SaveManager.pending_slot = _argument("slot", 1)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	_track = main.get_node("Track")
	var waiting: Array[StringName] = _track.get("_pending_pit_spawn_classes")
	for class_id: StringName in waiting.duplicate():
		if _track._simulator_for_class(class_id).karts.size() < _track.get_field_capacity():
			_track._spawn_kart(false, class_id)
			waiting.erase(class_id)
	for simulator: RaceSimulator in _track._simulators():
		simulator.random._own.seed = 77 + simulator.karts.size()
		simulator.time_scale = float(_argument("speed", 1))
		if _argument("threads", 1) == 0:
			simulator.process_thread_group = Node.PROCESS_THREAD_GROUP_INHERIT
			simulator.process_priority = -1
	GameEvents.CurrencyChanged.connect(func(money: int) -> void: _money.append(money))
	get_tree().process_frame.connect(_on_frame)


func _argument(key: String, fallback: int) -> int:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(key + "="):
			return int(argument.trim_prefix(key + "="))
	return fallback


func _on_frame() -> void:
	_frame += 1
	for simulator: RaceSimulator in _track._simulators():
		for kart in simulator.karts:
			_hash = hash([_hash, kart.position, kart.velocity, kart.heading, kart.guide_speed, kart.lateral_offset, kart.fuel, kart.laps_completed, int(kart.state)])
	if _frame == _argument("frames", 400):
		print("THREADS slot=%d hash=%d payments=%d final_money=%d" % [_argument("slot", 1), _hash, _money.size(), _money[-1]])
		get_tree().quit()
