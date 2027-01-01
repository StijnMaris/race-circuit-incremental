extends Node

var _failures: int = 0
var _manager: UpgradeManager
var _panel: GoalPanel
var _by_id: Dictionary = {}


func _ready() -> void:
	get_tree().create_timer(55.0, true, false, true).timeout.connect(func() -> void:
		print("GOAL WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	_manager = main.get_node("UpgradesMenu").upgradeManagerNode
	_panel = main.get_node("MainViewUI").goal_panel
	for upgrade in _manager.GetUpgrades():
		_by_id[String(upgrade.saveID)] = upgrade
	_test_income()
	_test_advice()
	_test_panel_text()
	_test_speed()
	print("GOAL DONE failures=%d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _test_income() -> void:
	var junk: float = CarCard.per_minute(CarCard.vehicle(&"JunkKart"), 1.0)
	var rental: float = CarCard.per_minute(CarCard.vehicle(&"RentalKart"), 1.0)
	_check_near("a new game earns one Junk Kart", BuyAdvisor.lap_income({}), junk)
	_check_near("a bought car adds its pay", BuyAdvisor.lap_income(_levels({"BuyNextRental": 1})), junk + rental)
	_check_near("lap pay upgrades count", BuyAdvisor.lap_income(_levels({"EcoSponsorStickers": 1})), junk * 1.1)
	_check_near("only 8 cars fit on a track", BuyAdvisor.lap_income(_levels({"BuyNextJunk": 5, "BuyNextRental": 5})), 3.0 * junk + 5.0 * rental)
	_check("car parts count", BuyAdvisor.lap_income(_levels({"JunkLawnmowerEngine": 3})) > junk * 1.05)


func _test_advice() -> void:
	var club: UpgradeData = _by_id["ClubTrack"]
	var few_karts: Dictionary = _levels({"BasePayStep": 1, "BuyNextJunk": 1, "BuyNextRental": 1, "BuyNextSport": 1})
	var advice: UpgradeData = BuyAdvisor.next_buy(club, few_karts, _manager.GetUpgrades())
	_check("more income comes before a dear unlock: %s" % advice.saveID, advice != club)
	_check("the advice is unlocked and cheaper", BuyAdvisor.is_buyable(advice, few_karts) and advice.cost_at(int(few_karts.get(advice, 0))) < club.baseCost)
	var rental: UpgradeData = _by_id["BuyNextRental"]
	_check("a cheap unlock is not delayed by a dear upgrade", BuyAdvisor.next_buy(rental, _levels({"BasePayStep": 1, "BuyNextJunk": 5, "EcoSponsorStickers": 1}), _manager.GetUpgrades()) == rental)
	var sport: UpgradeData = _by_id["BuyNextSport"]
	var first_rental: Dictionary = _levels({"BasePayStep": 1, "BuyNextJunk": 1, "BuyNextRental": 1})
	var car: UpgradeData = BuyAdvisor.next_buy(sport, first_rental, _manager.GetUpgrades())
	_check("after a first Rental Kart comes another Rental, not a Junk: %s" % car.saveID, car == rental)
	_check("a better car that takes minutes to save for does not hold back the Rental", BuyAdvisor.next_buy(null, first_rental, _manager.GetUpgrades()) == rental)
	_check("you can own 5 Junk Karts, counting the one you start with", _by_id["BuyNextJunk"].maxLevel == 4)
	var all_owned: Dictionary = {}
	for upgrade in _manager.GetUpgrades():
		all_owned[upgrade] = upgrade.maxLevel
	_check("nothing to buy, no advice", BuyAdvisor.next_buy(null, all_owned, _manager.GetUpgrades()) == null)
	all_owned[_by_id["Formula1PowerUnit"]] = 2
	_check("after the last goal it names what is left", BuyAdvisor.next_buy(null, all_owned, _manager.GetUpgrades()) == _by_id["Formula1PowerUnit"])


func _test_panel_text() -> void:
	_own({"BasePayStep": 1, "BuyNextJunk": 5, "BuyNextRental": 5, "BuyNextSport": 5, "VenueCapacity12": 1, "VenueCapacity16": 1, "EcoSponsorStickers": 5})
	_panel._on_currency_changed(3)
	_check("helper buys say why: %s | %s" % [_panel.step_label.text, _panel.goal_label.text], _panel.goal_label.text == "Earns more on the way to Club Track" or _panel.step_label.text.begins_with("NEXT: Club Track"))
	_check("a part is named with its car", CarParts.full_name(_by_id["MX5Gearbox"]) == "MX-5 Gearbox")
	_check("a car is named without Buy", CarParts.full_name(_by_id["BuyNextMX5"]) == "MX-5")
	var everything: Dictionary = {}
	for save_id: String in _by_id:
		everything[save_id] = _by_id[save_id].maxLevel
	everything["Formula1Floor"] = 1
	_own(everything)
	_panel._on_currency_changed(4)
	_check("the panel stays after the last goal: %s | %s" % [_panel.step_label.text, _panel.goal_label.text], _panel.visible and _panel.step_label.text == "NEXT: Formula 1 Floor  $4 / $570" and _panel.goal_label.text == "Still in the garage")
	everything["Formula1Floor"] = 3
	_own(everything)
	_panel._on_currency_changed(5)
	_check("the panel hides when everything is bought", not _panel.visible)


func _test_speed() -> void:
	_own({"BasePayStep": 1, "BuyNextJunk": 5, "BuyNextRental": 5, "BuyNextSport": 5, "ClubTrack": 1, "BuyNextMX5": 5, "BuyNextFormula4": 5, "GPTrack": 1, "BuyNextGT3": 3})
	var start: int = Time.get_ticks_usec()
	BuyAdvisor.next_buy(_by_id["BuyNextFormula1"], _manager.levels, _manager.GetUpgrades())
	print("GOAL advice_ms=%.1f" % (float(Time.get_ticks_usec() - start) / 1000.0))
	start = Time.get_ticks_usec()
	for i in range(100):
		_panel._on_currency_changed(i)
	print("GOAL money_change_ms=%.3f" % (float(Time.get_ticks_usec() - start) / 100000.0))


func _own(by_id: Dictionary) -> void:
	for upgrade in _manager.GetUpgrades():
		_manager.levels[upgrade] = int(by_id.get(String(upgrade.saveID), 0))


func _levels(by_id: Dictionary) -> Dictionary:
	var levels: Dictionary = {}
	for save_id: String in by_id:
		levels[_by_id[save_id]] = by_id[save_id]
	return levels


func _check(label: String, passed: bool) -> void:
	if not passed:
		_failures += 1
		print("GOAL FAIL ", label)


func _check_near(label: String, got: float, want: float) -> void:
	_check("%s: got %f, want %f" % [label, got, want], absf(got - want) < 0.001)
