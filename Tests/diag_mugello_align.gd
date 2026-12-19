extends Node
## Mugello alignment diagnostic: dumps built slices (centre, normal,
## authored offset, edges) plus the Path2D world transform, so the
## overlay against the background texture can be measured offline.
## Run headless:
## & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_mugello_align.tscn
## Writes res://Tests/mugello_slices.csv; watchdog quits after 60s.

func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("ALIGN WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")

func _run() -> void:
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	var track: Node = _find_by_script(main, "Track.gd")
	var simulator: Node = track.get("simulator")
	var track_path: Path2D = track.get("track_path") as Path2D
	var background: Control = track.get("_track_background") as Control
	var drawer: Node = track.get("debug_drawer")
	print("ALIGN path2d_global=", track_path.global_transform)
	print("ALIGN path2d_pos=", track_path.position, " scale=", track_path.scale)
	print("ALIGN background_rect=", background.get_global_rect(), " tex_size=", (background as TextureButton).texture_normal.get_size())
	print("ALIGN visual_half_width=", float(drawer.get("visual_half_width")))
	print("ALIGN lap=", float(simulator.get("lap_length")), " spacing=", float(simulator.get("slice_spacing")), " slices=", (simulator.get("slices") as Array).size())
	var file := FileAccess.open("res://Tests/mugello_slices.csv", FileAccess.WRITE)
	file.store_line("index,dist,cx,cy,nx,ny,authored_v,width_left,width_right,curv,path0_v,path1_v,path2_v")
	for slice_entry in simulator.get("slices"):
		var s: TrackSlice = slice_entry as TrackSlice
		file.store_line("%d,%.2f,%.2f,%.2f,%.3f,%.3f,%.2f,%.2f,%.2f,%.6f,%.2f,%.2f,%.2f" % [s.index, s.distance_along_track, s.center_pos.x, s.center_pos.y, s.normal.x, s.normal.y, s.authored_racing_line_v, s.width_left, s.width_right, s.curvature, s.get_path_v(0), s.get_path_v(1), s.get_path_v(2)])
	file.close()
	# Also dump the raw authored curve points in world space.
	var curve_file := FileAccess.open("res://Tests/mugello_curve.csv", FileAccess.WRITE)
	curve_file.store_line("i,in_x,in_y,x,y,out_x,out_y")
	var curve: Curve2D = track_path.curve
	for i in range(curve.point_count):
		var p: Vector2 = curve.get_point_position(i)
		var pin: Vector2 = curve.get_point_in(i)
		var pout: Vector2 = curve.get_point_out(i)
		curve_file.store_line("%d,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f" % [i, pin.x, pin.y, p.x, p.y, pout.x, pout.y])
	curve_file.close()
	print("ALIGN curve_points=", curve.point_count, " baked_len=", curve.get_baked_length())
	print("ALIGN ALL DONE")
	await get_tree().create_timer(0.2).timeout
	get_tree().quit()
