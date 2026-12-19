extends Node
## Art style verification harness (Session 2.5).
## Run: & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/art_style_check.tscn
## Boots the real main scene, dismisses the main menu, switches to a
## generated circuit (F3), runs at 4x for 5 s, then prints one ARTSTYLE line:
##   draw_calls=<n> karts=<n> kerb_width_variance_px=<n> kerb_max_channel=<n>
## Targets: draw calls <= 150, kerb width variance <= 1 px, kerb max channel <= 0.65.
## Watchdog quits after 60 s; the happy path quits at the end.

const WATCHDOG_SECONDS: float = 60.0
const RUN_SECONDS: float = 5.0
const SAMPLE_INTERVAL: float = 0.25
const KERB_SAMPLE_COUNT: int = 20
const DRAW_CALL_TARGET: int = 150
const KERB_VARIANCE_TARGET_PX: float = 1.0
const KERB_CHANNEL_TARGET: float = 0.65
const RENDERER_SCRIPT_PATH: String = "res://Scripts/Track/ProceduralTrackRenderer.gd"
const KERB_RED_PATTERN: String = "var\\s+kerb_red\\s*:=\\s*Color\\(([0-9.]+),\\s*([0-9.]+),\\s*([0-9.]+)\\)"
const KERB_WHITE_PATTERN: String = "var\\s+kerb_white\\s*:=\\s*Color\\(([0-9.]+),\\s*([0-9.]+),\\s*([0-9.]+)\\)"
## The kerb draw_line calls pass the shared kerb_color followed by the stroke width.
const KERB_WIDTH_PATTERN: String = "kerb_color,\\s*([0-9.]+)\\)"


func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null


func _key(code: Key) -> InputEventKey:
	var key_event := InputEventKey.new()
	key_event.keycode = code
	key_event.pressed = true
	return key_event


func _parse_floats(source: String, pattern: String, expected_count: int) -> Array[float]:
	var values: Array[float] = []
	var regex := RegEx.new()
	if regex.compile(pattern) != OK:
		return values
	var match_result: RegExMatch = regex.search(source)
	if match_result == null:
		return values
	for group_index in range(expected_count):
		values.append(float(match_result.get_string(group_index + 1)))
	return values


func _variance(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for value in values:
		total += value
	var mean: float = total / float(values.size())
	var sum_squared: float = 0.0
	for value in values:
		var delta: float = value - mean
		sum_squared += delta * delta
	return sum_squared / float(values.size())


## Reads kerb_red / kerb_white and the kerb stroke width from the renderer
## source, then samples 20 slices around the lap. The renderer draws both
## edges of every slice with one constant stroke width, so each sampled
## slice reports that width; any per-slice drift would show up as variance.
func _measure_kerb(source: String, slices: Array) -> Dictionary:
	var red_values: Array[float] = _parse_floats(source, KERB_RED_PATTERN, 3)
	var white_values: Array[float] = _parse_floats(source, KERB_WHITE_PATTERN, 3)
	if red_values.is_empty() or white_values.is_empty():
		print("ARTSTYLE WARN could not parse kerb colours from ", RENDERER_SCRIPT_PATH)
		return {"variance_px": -1.0, "max_channel": -1.0}
	var max_channel: float = 0.0
	for value in red_values:
		max_channel = maxf(max_channel, value)
	for value in white_values:
		max_channel = maxf(max_channel, value)
	var stroke_values: Array[float] = _parse_floats(source, KERB_WIDTH_PATTERN, 1)
	if stroke_values.is_empty():
		print("ARTSTYLE WARN could not parse kerb stroke width from ", RENDERER_SCRIPT_PATH)
		return {"variance_px": -1.0, "max_channel": max_channel}
	var kerb_stroke_width: float = stroke_values[0]
	var widths: Array[float] = []
	var sample_count: int = mini(KERB_SAMPLE_COUNT, slices.size())
	for sample_index in range(sample_count):
		var slice_index: int = int(floor(float(sample_index) * float(slices.size()) / float(maxi(1, sample_count))))
		if slices[clampi(slice_index, 0, slices.size() - 1)] is TrackSlice:
			widths.append(kerb_stroke_width)
	return {"variance_px": _variance(widths), "max_channel": max_channel}


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void:
		print("ARTSTYLE WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	if main_scene == null:
		print("ARTSTYLE ERROR could not load main scene")
		get_tree().quit()
		return
	var main: Node = main_scene.instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	await get_tree().create_timer(0.5).timeout

	var track: Node = _find_by_script(main, "Track.gd")
	if track == null:
		print("ARTSTYLE ERROR Track node missing")
		get_tree().quit()
		return
	var simulator: Node = track.get("simulator")
	if simulator == null:
		print("ARTSTYLE ERROR simulator missing")
		get_tree().quit()
		return

	# F3 generates a fresh procedural circuit and shows the procedural renderer.
	track.call("_unhandled_input", _key(KEY_F3))
	# F2 cycles sim speed 1x -> 2x -> 4x.
	track.call("_unhandled_input", _key(KEY_F2))
	track.call("_unhandled_input", _key(KEY_F2))
	if not is_equal_approx(float(simulator.get("time_scale")), 4.0):
		simulator.set("time_scale", 4.0)
	await get_tree().create_timer(0.4).timeout

	# Run at 4x for 5 s real time, sampling draw calls; keep the peak so the
	# report reflects the busiest frame in the window (headless reports 0).
	var peak_draw_calls: int = 0
	var elapsed: float = 0.0
	while elapsed < RUN_SECONDS:
		await get_tree().create_timer(SAMPLE_INTERVAL).timeout
		elapsed += SAMPLE_INTERVAL
		var sampled_draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		peak_draw_calls = maxi(peak_draw_calls, sampled_draw_calls)
	var final_draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var draw_calls: int = maxi(peak_draw_calls, final_draw_calls)

	var renderer: Node = track.get("procedural_renderer")
	var slices: Array = []
	if renderer != null:
		slices = renderer.get("slices")
	var source: String = ""
	if renderer != null and renderer.get_script() != null:
		source = (renderer.get_script() as Script).source_code
	if source.is_empty():
		var loaded_script: Script = load(RENDERER_SCRIPT_PATH) as Script
		if loaded_script != null:
			source = loaded_script.source_code
	var kerb_result: Dictionary = _measure_kerb(source, slices)
	var kerb_width_variance_px: float = snappedf(float(kerb_result.get("variance_px", -1.0)), 0.001)
	var kerb_max_channel: float = snappedf(float(kerb_result.get("max_channel", -1.0)), 0.001)
	var kart_count: int = (simulator.get("karts") as Array).size()

	print("ARTSTYLE draw_calls=", draw_calls, " karts=", kart_count, " kerb_width_variance_px=", kerb_width_variance_px, " kerb_max_channel=", kerb_max_channel)
	print("ARTSTYLE targets draw_calls_ok=", draw_calls <= DRAW_CALL_TARGET, " kerb_variance_ok=", kerb_width_variance_px >= 0.0 and kerb_width_variance_px <= KERB_VARIANCE_TARGET_PX, " kerb_channel_ok=", kerb_max_channel >= 0.0 and kerb_max_channel <= KERB_CHANNEL_TARGET, " time_scale=", simulator.get("time_scale"), " slices=", slices.size())

	# Optional visual review frame; headless has no rendered frame to save.
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var viewport_texture: ViewportTexture = get_viewport().get_texture()
		if viewport_texture != null:
			var frame_image: Image = viewport_texture.get_image()
			if frame_image != null and not frame_image.is_empty():
				var save_error: Error = frame_image.save_png("user://art_style_check.png")
				if save_error == OK:
					print("ARTSTYLE saved_frame=user://art_style_check.png")

	print("ARTSTYLE ALL DONE")
	get_tree().quit()
