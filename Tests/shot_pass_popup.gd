extends Node

const WATCHDOG_SECONDS: float = 100.0
const SHOT_COUNT: int = 2
const CROP_SIZE: Vector2i = Vector2i(960, 540)

var _shots: int = 0
var _busy: bool = false
var _out_dir: String = "user://"


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void:
		print("POPUP WATCHDOG TIMEOUT shots=", _shots)
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		_out_dir = args[0]
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	main.get_node("MainMenu").call("StartGame")
	await get_tree().create_timer(0.5).timeout
	GameEvents.CheatAddCurrency.emit(1000000)
	GameEvents.CheatBuyAllCars.emit()
	main.get_node("Track").get("simulator").set("time_scale", 4.0)
	GameEvents.PassBonusPaid.connect(_on_paid)


func _on_paid(passing: Node2D, _passed: Node2D, amount: int) -> void:
	if _busy or _shots >= SHOT_COUNT:
		return
	_busy = true
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var center := Vector2i(get_viewport().get_screen_transform() * passing.get_global_transform_with_canvas().origin)
	var popups: int = get_tree().root.find_children("*", "PassPayPopup", true, false).size()
	image.save_png(_out_dir.path_join("popup_full_%d.png" % _shots))
	var origin: Vector2i = (center - CROP_SIZE / 2).clamp(Vector2i.ZERO, (image.get_size() - CROP_SIZE).max(Vector2i.ZERO))
	image.get_region(Rect2i(origin, CROP_SIZE)).save_png(_out_dir.path_join("popup_crop_%d.png" % _shots))
	print("POPUP shot=", _shots, " amount=", amount, " popups=", popups, " center=", center, " image=", image.get_size())
	_shots += 1
	_busy = false
	if _shots >= SHOT_COUNT:
		print("POPUP ALL DONE")
		get_tree().quit()
