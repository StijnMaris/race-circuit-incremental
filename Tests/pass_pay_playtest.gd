extends Node
## Automated playtest for clean-pass pay (Stage 2). Run:
## & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/pass_pay_playtest.tscn
## Boots the real main scene, turns events OFF through the game's own F5 +
## F6 toggles (Track._unhandled_input: F5 -> set_mistakes_enabled(false),
## F6 -> set_overtaking_enabled(false); together: no mistake rolls, no
## overtaking brain, no bump impulses), grows a mixed
## field, then measures two 60-real-second windows at 4x sim speed: pass pay
## OFF then ON. With events off no pass can complete (OvertakeCompleted is
## only emitted by the overtaking brain), so the windows measure the base
## income only; see Baselines/RacingLineBaselines.md. Prints PASSPAY lines;
## ends with PASSPAY ALL DONE. Watchdog 320s.

const WINDOW_SECONDS: float = 60.0
const WATCHDOG_SECONDS: float = 320.0

var _total_passes: int = 0
var _paid_passes: int = 0
var _paid_money: int = 0
var _max_paid_per_kart_per_lap: int = 0
var _paid_this_lap: Dictionary = {}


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


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void:
		print("PASSPAY WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _on_overtake_completed(_passing: Node2D, _passed: Node2D) -> void:
	_total_passes += 1


func _on_pass_bonus_paid(passing: Node2D, _passed: Node2D, amount: int) -> void:
	_paid_passes += 1
	_paid_money += amount
	var c: int = int(_paid_this_lap.get(passing, 0)) + 1
	_paid_this_lap[passing] = c
	if c > _max_paid_per_kart_per_lap:
		_max_paid_per_kart_per_lap = c


func _on_lap_completed(vehicle: Node2D) -> void:
	_paid_this_lap.erase(vehicle)


func _money(economy: Node) -> int:
	return int(economy.get("currentMoney"))


func _run() -> void:
	var main_scene: PackedScene = load("res://Scenes/main.tscn") as PackedScene
	var main: Node = main_scene.instantiate()
	add_child(main)
	var main_menu: Node = main.get_node_or_null("MainMenu")
	if main_menu != null:
		main_menu.call("StartGame")
	await get_tree().create_timer(0.5).timeout
	var track: Node = _find_by_script(main, "Track.gd")
	var economy: Node = _find_by_script(main, "Economy.gd")
	var simulator: Node = track.get("simulator")
	print("PASSPAY configData_present=", economy.get("configData") != null)
	# Events off through the game's own F5 (mistakes) and F6 (overtaking)
	# toggles (no new flag), so mistake rolls, the overtaking brain and
	# bump impulses cannot contaminate the two pass-pay windows.
	track.call("_unhandled_input", _key(KEY_F5))
	track.call("_unhandled_input", _key(KEY_F6))
	print("PASSPAY mistakes_enabled=", simulator.get("mistakes_enabled"), " overtaking_enabled=", simulator.get("overtaking_enabled"))

	GameEvents.OvertakeCompleted.connect(_on_overtake_completed)
	GameEvents.PassBonusPaid.connect(_on_pass_bonus_paid)
	GameEvents.LapCompleted.connect(_on_lap_completed)

	track.call("_unhandled_input", _key(KEY_F2))
	track.call("_unhandled_input", _key(KEY_F2))
	if not is_equal_approx(float(simulator.get("time_scale")), 4.0):
		simulator.set("time_scale", 4.0)
	var time_scale: float = float(simulator.get("time_scale"))
	print("PASSPAY start time_scale=", snappedf(time_scale, 0.01))

	await get_tree().create_timer(3.0).timeout
	GameEvents.IncreaseCarAmountForClass.emit(2, &"RentalKart")
	await get_tree().create_timer(2.5).timeout
	GameEvents.IncreaseCarAmountForClass.emit(1, &"SportKart")
	await get_tree().create_timer(2.0).timeout

	# Phase OFF
	economy.set("pass_pay_enabled", false)
	_total_passes = 0
	_paid_passes = 0
	_paid_money = 0
	_paid_this_lap.clear()
	_max_paid_per_kart_per_lap = 0
	var money_before: int = _money(economy)
	await get_tree().create_timer(WINDOW_SECONDS).timeout
	var money_delta: int = _money(economy) - money_before
	var sim_minutes: float = (WINDOW_SECONDS * time_scale) / 60.0
	var income_per_min: float = 0.0
	if sim_minutes > 0.0:
		income_per_min = float(money_delta) / sim_minutes
	print("PASSPAY phase=OFF sim_seconds=", snappedf(WINDOW_SECONDS * time_scale, 0.01), " passes=", _total_passes, " paid=", _paid_passes, " money_delta=", money_delta, " income_per_min=", snappedf(income_per_min, 0.01))

	# Toggle on
	economy.set("pass_pay_enabled", true)

	# Phase ON
	_total_passes = 0
	_paid_passes = 0
	_paid_money = 0
	_paid_this_lap.clear()
	_max_paid_per_kart_per_lap = 0
	money_before = _money(economy)
	await get_tree().create_timer(WINDOW_SECONDS).timeout
	money_delta = _money(economy) - money_before
	income_per_min = 0.0
	if sim_minutes > 0.0:
		income_per_min = float(money_delta) / sim_minutes
	var paid_per_min: float = 0.0
	if sim_minutes > 0.0:
		paid_per_min = float(_paid_passes) / sim_minutes
	var popup_rate_per_sec: float = float(_paid_passes) / WINDOW_SECONDS
	var base_income: int = money_delta - _paid_money
	print("PASSPAY phase=ON sim_seconds=", snappedf(WINDOW_SECONDS * time_scale, 0.01), " passes=", _total_passes, " paid=", _paid_passes, " money_delta=", money_delta, " income_per_min=", snappedf(income_per_min, 0.01), " paid_per_min=", snappedf(paid_per_min, 0.01), " popup_rate_per_sec=", snappedf(popup_rate_per_sec, 0.01), " popup_rate_per_sec_at_1x=", snappedf(popup_rate_per_sec / 4.0, 0.01), " base=", base_income, " bonus=", _paid_money)

	print("PASSPAY antifarm max_paid_per_kart_per_lap_observed=", _max_paid_per_kart_per_lap)
	print("PASSPAY ALL DONE")
	get_tree().quit()
