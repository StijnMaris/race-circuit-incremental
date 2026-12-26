extends Node

const RUN_SECONDS: float = 25.0
const WATCHDOG_SECONDS: float = 60.0
const CLASSES: Array[StringName] = [&"JunkKart", &"SuperKart", &"Formula4", &"Formula1", &"LMP2"]

var _angles: Array[float] = []
var _jumps: Array[float] = []
var _last: Dictionary = {}
var _track: Node = null


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void: get_tree().quit(2))
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	_track = main.find_child("Track", true, false)
	_track.set("force_nested_tracks", true)
	add_child(main)
	main.get_node("MainMenu").call("StartGame")
	await get_tree().process_frame
	for class_id in CLASSES:
		_track.call("_spawn_kart", false, class_id)
	await get_tree().create_timer(RUN_SECONDS).timeout
	_report()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_temp_dir().path_join("opencode/steering_race.png"))
	get_tree().quit()


func _process(delta: float) -> void:
	if _track == null:
		return
	for kart: Kart in _track.call("_all_karts"):
		var angle: float = absf(rad_to_deg(kart._steering.angle))
		_angles.append(angle)
		if _last.has(kart):
			_jumps.append(absf(rad_to_deg(kart._steering.angle) - float(_last[kart])) / maxf(delta, 0.001))
		_last[kart] = rad_to_deg(kart._steering.angle)


func _report() -> void:
	if _angles.is_empty():
		print("steering_race_check: no karts")
		return
	_angles.sort()
	_jumps.sort()
	print("karts=%d samples=%d" % [_last.size(), _angles.size()])
	for share in [0.25, 0.5, 0.75, 0.9, 0.99]:
		print("p%d angle=%.1f deg  change=%.0f deg/s" % [int(share * 100.0), _angles[int(share * (_angles.size() - 1))], _jumps[int(share * (_jumps.size() - 1))]])
