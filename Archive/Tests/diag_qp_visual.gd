extends Node2D
## Visual comparison of the legacy racing line vs the new QP line
## (RacingLineOptimizer, Session 2.1) on Mugello and generated tracks.
## Run WINDOWED (headless rendering is blank):
## & "C:\Godot\Godot_v4.8-rc1_win64.exe" --path . res://Tests/diag_qp_visual.tscn
## Saves a PNG screenshot to the temp path below and prints per-panel
## QP ok/solve_ms lines. Grey thick = road centre, blue = current
## (legacy) line, green = new QP line; orange = QP fell back to the
## centre line (ok=false), drawn on top of the road centre.
## Watchdog quits after 120s so a failed run cannot hang.

const OUTPUT_PATH: String = "C:/Users/stijn/AppData/Local/Temp/opencode/racing_line_qp_compare.png"
const VIEW_W: int = 1800
const VIEW_H: int = 1000
const PANEL_W: int = 600

var panels: Array = []

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void:
		print("VISUAL WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")

func _run() -> void:
	get_window().size = Vector2i(VIEW_W, VIEW_H)
	# Mugello: boot the real game, take its slices, compute the QP line.
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	var simulator: Node = _find_simulator(main)
	if simulator != null:
		panels.append(_build_panel("Mugello", simulator.get("slices"), float(simulator.get("slice_spacing"))))
	# Remove the booted game so its own rendering does not pollute the shot.
	remove_child(main)
	main.free()
	# Generated tracks: seed 2 (the one seed where QP succeeds) and
	# seed 0 (representative centre-fallback seed).
	for seed_index in [2, 0]:
		var generated: Dictionary = CircuitGenerator.generate_circuit(4242 + seed_index * 104729)
		var built: Dictionary = CircuitBuilder.build_from_curve(generated["curve"], 10.0, generated["width_left"], generated["width_right"], Transform2D.IDENTITY)
		panels.append(_build_panel("Generated seed %d" % seed_index, built["slices"], float(built["slice_spacing"])))
	_make_labels()
	queue_redraw()
	for frame_index in range(3):
		await get_tree().process_frame
	var image: Image = get_viewport().get_texture().get_image()
	var save_err: Error = image.save_png(OUTPUT_PATH)
	print("VISUAL saved=", OUTPUT_PATH, " err=", int(save_err), " size=", image.get_size())
	for panel in panels:
		print("VISUAL panel=", panel["title"], " ", panel["subtitle"])
	await get_tree().create_timer(0.2).timeout
	get_tree().quit()

func _build_panel(title: String, slices: Array, spacing: float) -> Dictionary:
	var typed = []
	for slice_value in slices:
		typed.append(slice_value as TrackSlice)
	# Archive scaffolding: `typed` is untyped so the legacy
	# `typed[i].racing_line_v` read below stays a dynamic access now
	# that the live TrackSlice field is gone (Session 3.5).
	var legacy_alpha: Array[float] = []
	legacy_alpha.resize(typed.size())
	for i in range(typed.size()):
		legacy_alpha[i] = typed[i].racing_line_v
	var t0: int = Time.get_ticks_msec()
	var result: Dictionary = RacingLineOptimizer.compute_racing_line(typed, spacing)
	var solve_ms: int = Time.get_ticks_msec() - t0
	var qp_alpha: Array[float] = []
	qp_alpha.resize(typed.size())
	var raw_alpha: Array = result.get("alpha", []) as Array
	for i in range(mini(typed.size(), raw_alpha.size())):
		qp_alpha[i] = float(raw_alpha[i])
	var centre_points := PackedVector2Array()
	var legacy_points := PackedVector2Array()
	var qp_points := PackedVector2Array()
	for i in range(typed.size()):
		var slice: TrackSlice = typed[i]
		centre_points.append(slice.center_pos)
		legacy_points.append(slice.get_world_pos(legacy_alpha[i]))
		qp_points.append(slice.get_world_pos(qp_alpha[i]))
	if typed.size() > 0:
		centre_points.append(centre_points[0])
		legacy_points.append(legacy_points[0])
		qp_points.append(qp_points[0])
	return {
		"title": title,
		"subtitle": "QP ok=%s solve_ms=%d" % [str(bool(result.get("ok", false))), solve_ms],
		"ok": bool(result.get("ok", false)),
		"centre": centre_points,
		"legacy": legacy_points,
		"qp": qp_points,
	}

func _find_simulator(root_node: Node) -> Node:
	if root_node.get_script() != null and (root_node.get_script() as Script).resource_path.ends_with("RaceSimulator.gd"):
		return root_node
	for child in root_node.get_children():
		var found: Node = _find_simulator(child)
		if found != null:
			return found
	return null

func _make_labels() -> void:
	for i in range(panels.size()):
		var panel: Dictionary = panels[i]
		var title_label := Label.new()
		title_label.text = str(panel["title"])
		title_label.position = Vector2(float(i * PANEL_W) + 16.0, 10.0)
		title_label.add_theme_font_size_override("font_size", 28)
		title_label.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08))
		add_child(title_label)
		var sub_label := Label.new()
		sub_label.text = str(panel["subtitle"])
		sub_label.position = Vector2(float(i * PANEL_W) + 16.0, 48.0)
		sub_label.add_theme_font_size_override("font_size", 19)
		sub_label.add_theme_color_override("font_color", Color(0.25, 0.25, 0.25))
		add_child(sub_label)
	var legend_lines: Array[String] = [
		"grey thick = road centre   blue = current (legacy) line",
		"green = new QP line   orange on centre = QP fell back to centre (ok=false)",
	]
	for j in range(legend_lines.size()):
		var legend := Label.new()
		legend.text = legend_lines[j]
		legend.position = Vector2(16.0, float(VIEW_H) - 64.0 + float(j) * 26.0)
		legend.add_theme_font_size_override("font_size", 19)
		legend.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08))
		add_child(legend)

func _draw() -> void:
	draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color(0.96, 0.96, 0.96), true)
	for i in range(panels.size()):
		var panel: Dictionary = panels[i]
		draw_rect(Rect2(i * PANEL_W, 0, PANEL_W, VIEW_H), Color(0.75, 0.75, 0.75), false, 2.0)
		var rect := Rect2(float(i * PANEL_W) + 24.0, 92.0, float(PANEL_W) - 48.0, float(VIEW_H) - 92.0 - 90.0)
		var centre_fit: PackedVector2Array = _fit_points(panel["centre"], rect)
		var scale: float = _last_fit_scale
		draw_polyline(centre_fit, Color(0.38, 0.38, 0.38), clampf(60.0 * scale, 8.0, 26.0), true)
		draw_polyline(_fit_points(panel["legacy"], rect), Color(0.10, 0.30, 0.95), 3.0, true)
		var qp_color: Color = Color(0.0, 0.72, 0.25) if bool(panel["ok"]) else Color(1.0, 0.45, 0.0)
		draw_polyline(_fit_points(panel["qp"], rect), qp_color, 3.5, true)

var _last_fit_scale: float = 1.0

func _fit_points(points: PackedVector2Array, rect: Rect2) -> PackedVector2Array:
	var fitted := PackedVector2Array()
	if points.is_empty():
		return fitted
	var min_x: float = points[0].x
	var max_x: float = points[0].x
	var min_y: float = points[0].y
	var max_y: float = points[0].y
	for p in points:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	var world_size := Vector2(maxf(max_x - min_x, 1.0), maxf(max_y - min_y, 1.0))
	var scale: float = minf(rect.size.x / world_size.x, rect.size.y / world_size.y)
	_last_fit_scale = scale
	var offset: Vector2 = rect.position + (rect.size - world_size * scale) * 0.5 - Vector2(min_x, min_y) * scale
	for p in points:
		fitted.append(offset + p * scale)
	return fitted
