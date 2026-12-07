extends Node
## Slip-angle baseline for Session 6.4 (handling feel tune).
## Run: & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/slip_baseline.tscn
## Boots the real game with 4 karts, samples |slip_angle| for ~25s
## (about one Mugello lap), prints median/p95/max and threshold shares.
## Run before and after a handling tune to compare.

func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void:
		print("SLIPBASE WATCHDOG TIMEOUT")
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
	GameEvents.IncreaseCarAmount.emit(3)
	await get_tree().create_timer(0.5).timeout
	var karts: Array = simulator.get("karts")
	print("SLIPBASE karts=", karts.size())
	var samples: Array[float] = []
	var waited: float = 0.0
	while waited < 25.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
		for kart in karts:
			samples.append(absf(rad_to_deg(float(kart.get("slip_angle")))))
	samples.sort()
	var sample_count: int = samples.size()
	var over14: int = 0
	var over18: int = 0
	var over25: int = 0
	for sample_slip in samples:
		if sample_slip > 14.0:
			over14 += 1
		if sample_slip > 18.0:
			over18 += 1
		if sample_slip > 25.0:
			over25 += 1
	if sample_count > 0:
		print("SLIPBASE n=", sample_count, " median=", snappedf(samples[sample_count / 2], 0.1), " p95=", snappedf(samples[int(sample_count * 0.95)], 0.1), " max=", snappedf(samples[sample_count - 1], 0.1), " pct_over_14=", snappedf(100.0 * over14 / sample_count, 0.1), " pct_over_18=", snappedf(100.0 * over18 / sample_count, 0.1), " pct_over_25=", snappedf(100.0 * over25 / sample_count, 0.1))
	print("SLIPBASE ALL DONE")
	get_tree().quit()
