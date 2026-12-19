extends Node
## Racing line plot diagnostic: draws each circuit's road edges, the
## shared racing line (green) and the lines of one sample driver per
## class to a PNG, and prints how often the shared line is on the
## inside at APEX slices. No rendering needed (Image pixels only).
## Run headless:
## & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_line_plot.tscn -- <output_dir>
## Writes <output_dir>/line_<label>.png (default user://); watchdog
## quits after 90s.

const IMAGE_SIZE: int = 1800
const CLASS_PATHS: Array[String] = ["res://Resources/Vehicles/RentalKart.tres", "res://Resources/Vehicles/SportKart.tres", "res://Resources/Vehicles/GTCar.tres", "res://Resources/Vehicles/FormulaCar.tres"]
const CLASS_COLORS: Array[Color] = [Color(1.0, 0.85, 0.2), Color(0.3, 0.6, 1.0), Color(1.0, 0.3, 0.9), Color(1.0, 0.2, 0.2)]

var _output_dir: String = "user://"


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		print("PLOT WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.is_empty():
		_output_dir = args[0]
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(0.3).timeout
	var track: Node = _find_by_script(main, "Track.gd")
	var simulator: RaceSimulator = track.get("simulator") as RaceSimulator
	_plot(simulator, "mugello")
	for seed_index in [0, 2, 5]:
		track.call("_apply_new_procedural_circuit", 4242 + seed_index * 104729)
		await get_tree().create_timer(0.1).timeout
		_plot(simulator, "seed%d" % seed_index)
	print("PLOT ALL DONE")
	get_tree().quit()


func _plot(simulator: RaceSimulator, label: String) -> void:
	var slices: Array[TrackSlice] = simulator.slices
	var bounds := Rect2(slices[0].center_pos, Vector2.ZERO)
	for slice in slices:
		bounds = bounds.expand(slice.edge_left_pos).expand(slice.edge_right_pos)
	bounds = bounds.grow(20.0)
	var scale_factor: float = float(IMAGE_SIZE) / maxf(bounds.size.x, bounds.size.y)
	var image := Image.create(IMAGE_SIZE, IMAGE_SIZE, false, Image.FORMAT_RGB8)
	image.fill(Color(0.08, 0.08, 0.1))
	var to_px := func(world: Vector2) -> Vector2: return (world - bounds.position) * scale_factor
	var count: int = slices.size()
	for index in range(count):
		var a: TrackSlice = slices[index]
		var b: TrackSlice = slices[(index + 1) % count]
		_line(image, to_px.call(a.edge_left_pos), to_px.call(b.edge_left_pos), Color(0.6, 0.6, 0.6))
		_line(image, to_px.call(a.edge_right_pos), to_px.call(b.edge_right_pos), Color(0.6, 0.6, 0.6))
		_line(image, to_px.call(a.get_world_pos(a.path_v[0])), to_px.call(b.get_world_pos(b.path_v[0])), Color(0.25, 0.25, 0.3))
		_line(image, to_px.call(a.get_world_pos(a.path_v[2])), to_px.call(b.get_world_pos(b.path_v[2])), Color(0.25, 0.25, 0.3))
	# Sample drivers: one per class, each with fresh random rolls.
	for class_index in range(CLASS_PATHS.size()):
		var kart := Kart.new()
		kart.vehicle_class = load(CLASS_PATHS[class_index]) as VehicleClassData
		kart.roll_driver_traits()
		var previous: Vector2 = Vector2.INF
		var distance: float = 0.0
		while distance <= simulator.lap_length:
			var point: Vector2 = to_px.call(simulator._world_pos_at(distance, simulator.cruise_line_v(kart, distance)))
			if previous != Vector2.INF:
				_line(image, previous, point, CLASS_COLORS[class_index])
			previous = point
			distance += 4.0
		print("PLOT ", label, " ", kart.vehicle_class.class_id, " commitment=", snappedf(kart.line_commitment(), 0.01), " apex_shift=", snappedf(kart.line_apex_shift(), 0.1), " straight_bias=", snappedf(kart.line_straight_bias(), 0.01))
		kart.free()
	# Shared line on top, thick green; APEX slice centres as red dots.
	var apex_count: int = 0
	var apex_inside: int = 0
	for index in range(count):
		var a: TrackSlice = slices[index]
		var b: TrackSlice = slices[(index + 1) % count]
		var pa: Vector2 = to_px.call(a.get_world_pos(a.get_line_v(a.racing_line_n)))
		var pb: Vector2 = to_px.call(b.get_world_pos(b.get_line_v(b.racing_line_n)))
		for o in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1)]:
			_line(image, pa + o, pb + o, Color(0.3, 1.0, 0.4))
		if a.corner_zone == int(GameEnums.CornerZone.APEX):
			apex_count += 1
			if a.racing_line_n * signf(a.curvature) >= 0.7:
				apex_inside += 1
			var c: Vector2 = to_px.call(a.center_pos)
			image.fill_rect(Rect2i(int(c.x) - 2, int(c.y) - 2, 5, 5), Color(1.0, 0.2, 0.2))
	var path: String = _output_dir.path_join("line_%s.png" % label)
	image.save_png(path)
	print("PLOT ", label, " apex_slices=", apex_count, " apex_on_inside(>=0.7)=", apex_inside, " saved=", path)


func _line(image: Image, from: Vector2, to: Vector2, color: Color) -> void:
	var steps: int = maxi(1, int(from.distance_to(to)))
	for step in range(steps + 1):
		var point: Vector2 = from.lerp(to, float(step) / float(steps))
		var x: int = int(point.x)
		var y: int = int(point.y)
		if x >= 0 and y >= 0 and x < IMAGE_SIZE and y < IMAGE_SIZE:
			image.set_pixel(x, y, color)


func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null
