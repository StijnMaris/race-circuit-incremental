extends Node

const OUTPUT_DIR: String = "C:/Users/stijn/AppData/Local/Temp/opencode/mugello_svg/"
const WATCHDOG_SECONDS: float = 90.0


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("EXPORT WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	await get_tree().create_timer(0.5).timeout
	var track: Node = _find(main, "Track.gd")
	var simulator: Node = track.get("simulator")
	var names: PackedStringArray = track.get("trackNames")
	for track_index in range(names.size()):
		track.call("_apply_track", track_index)
		_export(simulator, "game_slices_%s.json" % names[track_index].to_lower())
	get_tree().quit()


func _export(simulator: Node, file_name: String) -> void:
	var rows: Array = []
	for slice in simulator.get("slices"):
		rows.append({
			"c": [slice.center_pos.x, slice.center_pos.y],
			"n": [slice.normal.x, slice.normal.y],
			"wl": slice.width_left,
			"wr": slice.width_right,
			"p": [slice.path_v[0], slice.path_v[1], slice.path_v[2]],
			"a": slice.authored_racing_line_v,
			"r": slice.racing_line_n,
			"w": [slice.get_world_pos(0.0).x, slice.get_world_pos(0.0).y],
		})
	var file := FileAccess.open(OUTPUT_DIR + file_name, FileAccess.WRITE)
	file.store_string(JSON.stringify({"spacing": simulator.get("slice_spacing"), "lap": simulator.get("lap_length"), "slices": rows, "variants": {}}))
	file.close()
	print("EXPORT ", file_name, " slices=", rows.size(), " lap=", simulator.get("lap_length"))


func _find(node: Node, script_name: String) -> Node:
	var script: Script = node.get_script()
	if script != null and script.resource_path.ends_with(script_name):
		return node
	for child in node.get_children():
		var found: Node = _find(child, script_name)
		if found != null:
			return found
	return null
