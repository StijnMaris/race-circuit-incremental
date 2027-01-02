extends Node

const WATCHDOG_SECONDS: float = 240.0
const THREADED_SCRIPTS: Array[String] = ["res://Scripts/Track/Sim/SimGuide.gd", "res://Scripts/Track/Sim/SimBody.gd", "res://Scripts/Track/Sim/SimOvertaking.gd", "res://Scripts/Track/Sim/SimDefense.gd", "res://Scripts/Track/Sim/SimGeometry.gd", "res://Scripts/Track/Sim/SimPitstop.gd", "res://Scripts/Track/Sim/SimLanePlan.gd", "res://Scripts/Track/Sim/SimMistakes.gd"]

var _track: Node
var _frames: int = 0
var _reloads: int = 0
var _worst_ms: float = 0.0
var _last_usec: int = 0


## Loads a game with every upgrade bought, then recompiles the simulator scripts every few frames so their code is new to all
## three track threads again. A crash shows as an exit code other than 0 and no LOADCRASH DONE line.
## Arguments: dir=<empty folder for the save> karts=1 (per track) every=1 (frames per recompile) reloads=250
## turns=1 (tracks take turns, as just after loading) or turns=0 (side by side from the start, expected to crash)
func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("LOADCRASH WATCHDOG TIMEOUT frames=%d reloads=%d worst_ms=%.0f" % [_frames, _reloads, _worst_ms])
		get_tree().quit(1)
	)
	_run.call_deferred()


func _argument(key: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(key + "="):
			return argument.trim_prefix(key + "=")
	return fallback


func _run() -> void:
	SaveManager.save_dir = _argument("dir", "user://load_crash")
	SaveManager.force_enabled = true
	SaveManager.pending_slot = 1
	SaveManager.write_slot(1, _full_save())
	load("res://Scripts/Track.gd").set("force_nested_tracks", true)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	_track = main.get_node("Track")
	_fill_fields(int(_argument("karts", "1")))
	_set_turns(_argument("turns", "1") == "1")
	_last_usec = Time.get_ticks_usec()
	get_tree().process_frame.connect(_on_frame)
	var target: int = int(_argument("reloads", "250"))
	while _reloads < target:
		await get_tree().process_frame
	var fields: Array = _track._simulators().map(func(sim: RaceSimulator) -> int: return sim.karts.size())
	print("LOADCRASH DONE fields=%s frames=%d reloads=%d worst_ms=%.0f" % [fields, _frames, _reloads, _worst_ms])
	get_tree().quit()


func _on_frame() -> void:
	var now: int = Time.get_ticks_usec()
	_worst_ms = maxf(_worst_ms, float(now - _last_usec) / 1000.0)
	_last_usec = now
	_frames += 1
	if _frames % int(_argument("every", "1")) == 0:
		for path in THREADED_SCRIPTS:
			if (load(path) as GDScript).reload(true) != OK:
				print("LOADCRASH RELOAD FAILED ", path)
				get_tree().quit(1)
		_reloads += 1


func _set_turns(take_turns: bool) -> void:
	_track.set("_turns_time_left", 0.0)
	var simulators: Array[RaceSimulator] = _track._simulators()
	for turn in range(simulators.size()):
		simulators[turn].process_thread_group_order = -1 - (turn if take_turns else 0)


func _full_save() -> Dictionary:
	var levels: Dictionary = {}
	for upgrade: UpgradeData in (load("res://Resources/UpgradeDatabase.tres") as UpgradeDatabase).upgrades:
		levels[String(upgrade.saveID)] = upgrade.maxLevel
	return {"version": SaveManager.VERSION, "money": 1000, "circuit": "Mugello", "upgrades": levels, "kart_count": 1, "saved_at": 0}


func _fill_fields(karts_per_track: int) -> void:
	var waiting: Array[StringName] = _track.get("_pending_pit_spawn_classes")
	var limit: int = mini(karts_per_track, _track.get_field_capacity())
	for class_id: StringName in waiting.duplicate():
		if _track._simulator_for_class(class_id).karts.size() < limit:
			_track._spawn_kart(false, class_id)
	waiting.clear()
