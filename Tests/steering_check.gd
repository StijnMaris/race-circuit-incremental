extends Node2D

const KART_SCENE: PackedScene = preload("res://Scenes/Kart.tscn")
const CLASSES: Array[StringName] = [
	&"JunkKart", &"RentalKart", &"SportKart", &"SuperKart", &"MX5", &"S2000",
	&"Formula4", &"Formula2", &"Formula1", &"MP4_4", &"LMP2", &"Hypercar",
]
const COLUMNS: int = 6
const CELL := Vector2(320.0, 540.0)
const WATCHDOG_SECONDS: float = 30.0

var _failures: int = 0


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void: get_tree().quit(2))
	RenderingServer.set_default_clear_color(Color(0.45, 0.65, 0.45))
	_check_direction()
	for turn in [0.0, 0.36, 1.0, -1.0]:
		await _capture(turn)
	print("steering_check failures=%d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		print("FAIL ", label)


func _check_direction() -> void:
	var sprite := Sprite2D.new()
	sprite.scale = Vector2.ONE * 0.05
	add_child(sprite)
	var steering := KartSteering.new()
	steering.setup(sprite, &"Formula1")
	_drive(steering, 0.01)
	_expect(steering.angle > deg_to_rad(5.0), "right turn steers right")
	_drive(steering, 0.0)
	_expect(absf(steering.angle) < deg_to_rad(1.0), "straight centres the wheels")
	_drive(steering, -0.1)
	_expect(is_equal_approx(steering.target_angle, -KartSteering.MAX_ANGLE), "tight left turn stops at full lock")
	_check_roll(steering)
	sprite.queue_free()


func _check_roll(steering: KartSteering) -> void:
	steering.update(Vector2.ZERO, 0.0, false, 1.0 / 60.0)
	steering.roll_phase = 0.5
	steering.update(Vector2.ZERO, 0.0, false, 1.0 / 60.0)
	_expect(is_equal_approx(steering.roll_phase, 0.5), "standing still does not roll")
	steering.update(Vector2.RIGHT, 0.0, false, 1.0 / 60.0)
	_expect(steering.roll_phase > 0.5, "driving forward rolls forward")
	steering.update(Vector2.ZERO, 0.0, false, 1.0 / 60.0)
	_expect(is_equal_approx(steering.roll_phase, 0.5), "reversing rolls back")


func _drive(steering: KartSteering, curvature: float) -> void:
	var travelled := Vector2.ZERO
	var heading: float = 0.0
	for step in range(120):
		heading += curvature * 5.0
		travelled += Vector2.from_angle(heading) * 5.0
		steering.update(travelled, heading, false, 1.0 / 60.0)


func _capture(turn: float) -> void:
	var karts: Array[Kart] = []
	for index in range(CLASSES.size()):
		var kart: Kart = KART_SCENE.instantiate() as Kart
		kart.vehicle_class = load("res://Resources/Vehicles/%s.tres" % CLASSES[index])
		add_child(kart)
		kart.position = CELL * (Vector2(index % COLUMNS, floori(float(index) / COLUMNS)) + Vector2(0.5, 0.6))
		kart.rotation = -PI / 2.0
		kart.sprite.scale = Vector2.ONE * 0.6
		kart.set_process(false)
		kart._steering.angle = turn * KartSteering.MAX_ANGLE
		kart._steering._show_angle()
		karts.append(kart)
	for frame in range(3):
		await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png(OS.get_temp_dir().path_join("opencode/steering_%d.png" % roundi(turn * rad_to_deg(KartSteering.MAX_ANGLE))))
	for kart in karts:
		kart.queue_free()
	await get_tree().process_frame
