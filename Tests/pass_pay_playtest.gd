extends Node

const WINDOW_SECONDS: float = 60.0
const WATCHDOG_SECONDS: float = 320.0

var _track: Node
var _economy: Node
var _simulator: Node

var _total_passes: int = 0
var _paid_passes: int = 0
var _paid_money: int = 0
var _max_paid_per_kart_per_lap: int = 0
var _paid_this_lap: Dictionary = {}
var _laps: int = 0
var _expected_base: float = 0.0
var _pairs: Dictionary = {}
var _paid_pairs: Dictionary = {}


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


func _class_id(vehicle: Node2D) -> String:
	if vehicle == null:
		return "unknown"
	var klass: Variant = vehicle.get("vehicle_class")
	if klass == null:
		return "unknown"
	var class_id: Variant = klass.get("class_id")
	if class_id == null or String(class_id) == "":
		return "unknown"
	return String(class_id)


func _pair_key(passing: Node2D, passed: Node2D) -> String:
	return _class_id(passing) + "->" + _class_id(passed)


func _bump(dict: Dictionary, key: String) -> void:
	dict[key] = int(dict.get(key, 0)) + 1


func _sorted_counts(dict: Dictionary) -> String:
	var keys: Array = dict.keys()
	keys.sort()
	var parts: Array[String] = []
	for key in keys:
		parts.append(str(key) + ":" + str(dict[key]))
	return ",".join(parts)


func _reset_phase_counters() -> void:
	_total_passes = 0
	_paid_passes = 0
	_paid_money = 0
	_paid_this_lap.clear()
	_max_paid_per_kart_per_lap = 0
	_laps = 0
	_expected_base = 0.0
	_pairs.clear()
	_paid_pairs.clear()


func _on_overtake_completed(passing: Node2D, passed: Node2D) -> void:
	_total_passes += 1
	_bump(_pairs, _pair_key(passing, passed))


func _on_pass_bonus_paid(passing: Node2D, passed: Node2D, amount: int) -> void:
	_paid_passes += 1
	_paid_money += amount
	_bump(_paid_pairs, _pair_key(passing, passed))
	var c: int = int(_paid_this_lap.get(passing, 0)) + 1
	_paid_this_lap[passing] = c
	if c > _max_paid_per_kart_per_lap:
		_max_paid_per_kart_per_lap = c


func _on_lap_completed(vehicle: Node2D) -> void:
	_laps += 1
	var lap_length: float = float(_simulator.get("authored_lap_length")) * float(_simulator.get("lap_pay_multiplier"))
	var rate: float = float(_economy.get("configData").get("base_pay_rate_per_px"))
	var tier: int = int(_economy.get("income_tier"))
	_expected_base += rate * float(tier) * lap_length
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
	_track = _find_by_script(main, "Track.gd")
	_economy = _find_by_script(main, "Economy.gd")
	_simulator = _track.get("simulator")
	var cfg: Variant = _economy.get("configData")
	print("PASSPAY configData_present=", cfg != null)
	if cfg != null:
		print("PASSPAY config_path=", cfg.resource_path, " base_pay_rate_per_px=", cfg.get("base_pay_rate_per_px"), " income_tier=", _economy.get("income_tier"), " lap_length=", snappedf(float(_simulator.get("authored_lap_length")), 0.01), " pass_bonus_amount=", cfg.get("pass_bonus_amount"))
	_track.call("_unhandled_input", _key(KEY_F5))
	print("PASSPAY mistakes_enabled=", _simulator.get("mistakes_enabled"), " overtaking_enabled=", _simulator.get("overtaking_enabled"))

	GameEvents.OvertakeCompleted.connect(_on_overtake_completed)
	GameEvents.PassBonusPaid.connect(_on_pass_bonus_paid)
	GameEvents.LapCompleted.connect(_on_lap_completed)

	_track.call("_unhandled_input", _key(KEY_F2))
	_track.call("_unhandled_input", _key(KEY_F2))
	if not is_equal_approx(float(_simulator.get("time_scale")), 4.0):
		_simulator.set("time_scale", 4.0)
	var time_scale: float = float(_simulator.get("time_scale"))
	print("PASSPAY start time_scale=", snappedf(time_scale, 0.01))

	await get_tree().create_timer(3.0).timeout
	GameEvents.IncreaseCarAmountForClass.emit(2, &"RentalKart")
	await get_tree().create_timer(2.5).timeout
	GameEvents.IncreaseCarAmountForClass.emit(1, &"SportKart")
	await get_tree().create_timer(2.0).timeout

	_economy.set("pass_pay_enabled", false)
	_reset_phase_counters()
	var money_before: int = _money(_economy)
	await get_tree().create_timer(WINDOW_SECONDS).timeout
	var money_delta: int = _money(_economy) - money_before
	var sim_minutes: float = (WINDOW_SECONDS * time_scale) / 60.0
	var income_per_min: float = 0.0
	if sim_minutes > 0.0:
		income_per_min = float(money_delta) / sim_minutes
	var base_observed: float = float(money_delta - _paid_money)
	print("PASSPAY phase=OFF sim_seconds=", snappedf(WINDOW_SECONDS * time_scale, 0.01), " passes=", _total_passes, " paid=", _paid_passes, " money_delta=", money_delta, " income_per_min=", snappedf(income_per_min, 0.01), " laps=", _laps, " base_expected=", snappedf(_expected_base, 0.01), " base_observed=", snappedf(base_observed, 0.01), " base_diff=", snappedf(base_observed - _expected_base, 0.01), " pairs=", _sorted_counts(_pairs), " paid_pairs=", _sorted_counts(_paid_pairs))

	_economy.set("pass_pay_enabled", true)

	_reset_phase_counters()
	money_before = _money(_economy)
	await get_tree().create_timer(WINDOW_SECONDS).timeout
	money_delta = _money(_economy) - money_before
	income_per_min = 0.0
	if sim_minutes > 0.0:
		income_per_min = float(money_delta) / sim_minutes
	var paid_per_min: float = 0.0
	if sim_minutes > 0.0:
		paid_per_min = float(_paid_passes) / sim_minutes
	var popup_rate_per_sec: float = float(_paid_passes) / WINDOW_SECONDS
	var base_income: int = money_delta - _paid_money
	base_observed = float(money_delta - _paid_money)
	print("PASSPAY phase=ON sim_seconds=", snappedf(WINDOW_SECONDS * time_scale, 0.01), " passes=", _total_passes, " paid=", _paid_passes, " money_delta=", money_delta, " income_per_min=", snappedf(income_per_min, 0.01), " paid_per_min=", snappedf(paid_per_min, 0.01), " popup_rate_per_sec=", snappedf(popup_rate_per_sec, 0.01), " popup_rate_per_sec_at_1x=", snappedf(popup_rate_per_sec / 4.0, 0.01), " base=", base_income, " bonus=", _paid_money, " laps=", _laps, " base_expected=", snappedf(_expected_base, 0.01), " base_observed=", snappedf(base_observed, 0.01), " base_diff=", snappedf(base_observed - _expected_base, 0.01), " pairs=", _sorted_counts(_pairs), " paid_pairs=", _sorted_counts(_paid_pairs))

	print("PASSPAY antifarm max_paid_per_kart_per_lap_observed=", _max_paid_per_kart_per_lap)
	print("PASSPAY ALL DONE")
	get_tree().quit()
