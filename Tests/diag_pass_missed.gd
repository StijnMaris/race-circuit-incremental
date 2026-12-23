extends Node

const WATCHDOG_SECONDS: float = 480.0
const WINDOW_SECONDS: float = 60.0
const SIDE_GAP: float = 12.0
const NEAR_GAP: float = 150.0
const MATCH_SECONDS: float = 8.0

var _economy: Node
var _simulator: Node
var _ui: Node
var _clock: float = 0.0
var _recording: bool = false
var _side: Dictionary = {}
var _crossings: Array[Dictionary] = []
var _completed: Array[Dictionary] = []
var _paid_flag: bool = false
var _paid_total: int = 0
var _laps: int = 0
var _hud_mismatch: int = 0


func _ready() -> void:
	get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(func() -> void:
		print("PASSMISS WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _find_by_script(node: Node, suffix: String) -> Node:
	if node.get_script() != null and (node.get_script() as Script).resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, suffix)
		if found != null:
			return found
	return null


func _class_id(vehicle: Node2D) -> String:
	var klass: Variant = vehicle.get("vehicle_class")
	return "unknown" if klass == null else String(klass.get("class_id"))


func _state_name(vehicle: Node2D) -> String:
	return str(GameEnums.GuideState.find_key(int(vehicle.get("state"))))


func _on_paid(_passing: Node2D, _passed: Node2D, amount: int) -> void:
	_paid_flag = true
	_paid_total += amount
	var label: Label = _ui.get("moneyLabel") as Label
	if label == null or label.text != "Earnings: $%d" % int(_economy.get("currentMoney")):
		_hud_mismatch += 1


func _on_completed(passing: Node2D, passed: Node2D) -> void:
	var reason: String = "paid"
	if not _paid_flag:
		if float(passing.get("pit_merge_timer")) > 0.0 or float(passed.get("pit_merge_timer")) > 0.0:
			reason = "skip_pit_merge"
		else:
			reason = "skip_unknown"
	_paid_flag = false
	if _recording:
		_completed.append({"a": passing, "b": passed, "t": _clock, "reason": reason, "used": false})


func _process(delta: float) -> void:
	if _simulator == null:
		return
	_clock += delta * float(_simulator.get("time_scale"))
	if not _recording:
		return
	var karts: Array = _simulator.get("karts")
	for i in karts.size():
		for j in range(i + 1, karts.size()):
			_track_pair(karts[i], karts[j])


func _track_pair(first: Node2D, second: Node2D) -> void:
	var gap: float = float(_simulator.call("_nearest_lap_delta", first.get("body_distance_along_track"), second.get("body_distance_along_track")))
	var key: String = "%d_%d" % [first.get_instance_id(), second.get_instance_id()]
	if absf(gap) > NEAR_GAP:
		_side.erase(key)
		return
	if absf(gap) < SIDE_GAP:
		return
	var side: int = 1 if gap > 0.0 else -1
	var old_side: int = int(_side.get(key, 0))
	_side[key] = side
	if old_side == 0 or old_side == side:
		return
	var passer: Node2D = second if side > 0 else first
	var passed: Node2D = first if side > 0 else second
	_crossings.append({"a": passer, "b": passed, "t": _clock, "pair": _class_id(passer) + "->" + _class_id(passed), "states": _state_name(passer) + "/" + _state_name(passed)})


func _bump(counts: Dictionary, key: String) -> void:
	counts[key] = int(counts.get(key, 0)) + 1


func _measure(label: String) -> void:
	_side.clear()
	_crossings.clear()
	_completed.clear()
	_paid_total = 0
	_laps = 0
	var money_before: int = int(_economy.get("currentMoney"))
	_recording = true
	await get_tree().create_timer(WINDOW_SECONDS).timeout
	_recording = false
	var outcomes: Dictionary = {}
	var missed_states: Dictionary = {}
	for crossing in _crossings:
		var outcome: String = "no_overtake_event"
		for event in _completed:
			if not event["used"] and event["a"] == crossing["a"] and event["b"] == crossing["b"] and absf(float(event["t"]) - float(crossing["t"])) <= MATCH_SECONDS:
				event["used"] = true
				outcome = event["reason"]
				break
		_bump(outcomes, outcome)
		if outcome == "no_overtake_event":
			_bump(missed_states, crossing["states"])
	var event_reasons: Dictionary = {}
	for event in _completed:
		_bump(event_reasons, event["reason"])
	print("PASSMISS ", label, " karts=", (_simulator.get("karts") as Array).size(), " mistakes=", _simulator.get("mistakes_enabled"), " tier=", _economy.get("income_tier"), " laps=", _laps, " money_delta=", int(_economy.get("currentMoney")) - money_before, " pass_money=", _paid_total, " hud_mismatch=", _hud_mismatch)
	print("PASSMISS ", label, " on_track_passes=", _crossings.size(), " outcomes=", outcomes)
	print("PASSMISS ", label, " missed(passer/passed)=", missed_states)
	print("PASSMISS ", label, " overtake_events=", _completed.size(), " reasons=", event_reasons)


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	main.get_node("MainMenu").call("StartGame")
	await get_tree().create_timer(0.5).timeout
	_economy = _find_by_script(main, "Economy.gd")
	_ui = _find_by_script(main, "MainViewUi.gd")
	_simulator = _find_by_script(main, "Track.gd").get("simulator")
	GameEvents.PassBonusPaid.connect(_on_paid)
	GameEvents.OvertakeCompleted.connect(_on_completed)
	GameEvents.LapCompleted.connect(func(_vehicle: Node2D) -> void: _laps += 1)
	_simulator.set("time_scale", 4.0)
	var manager: Node = _find_by_script(main, "UpgradeManager.gd")
	GameEvents.CheatAddCurrency.emit(1000000)
	for upgrade in manager.get("upgradeDatabase").upgrades:
		if upgrade.saveID == &"BuyNextSport":
			manager.call("_cheat_buy_with_prerequisites", upgrade)
	await get_tree().create_timer(6.0).timeout
	await _measure("one_sport")
	GameEvents.CheatBuyAllCars.emit()
	await get_tree().create_timer(15.0).timeout
	await _measure("all_cars")
	var track: Node = _find_by_script(main, "Track.gd")
	track.call("OnBoostButtonDown")
	await get_tree().create_timer(3.0).timeout
	await _measure("all_cars_boost")
	_simulator.call("set_mistakes_enabled", false)
	await get_tree().create_timer(5.0).timeout
	await _measure("all_cars_boost_no_mistakes")
	print("PASSMISS ALL DONE")
	get_tree().quit()
