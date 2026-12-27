extends Node

const ECONOMY_PREFIX := "Eco"

var _failures: int = 0


func _ready() -> void:
	get_tree().create_timer(60.0, true, false, true).timeout.connect(func() -> void:
		print("ECONOMY WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	var manager: UpgradeManager = main.find_child("UpgradeManager", true, false)
	var economy: Economy = main.find_child("Economy", true, false)
	var simulator: RaceSimulator = main.find_child("Track", true, false).simulator
	simulator.set_process(false)
	var kart: Kart = simulator.karts[0]
	var by_id: Dictionary = {}
	for upgrade in manager.GetUpgrades():
		by_id[String(upgrade.saveID)] = upgrade

	GameEvents.OvertakeCompleted.emit(kart, simulator.karts[0])
	var base_rate: float = economy._base_pay_rate()
	var stickers: UpgradeData = by_id["EcoSponsorStickers"]
	GameEvents.UpgradeRequested.emit(by_id["BasePayStep"])
	economy.restore_money(84)
	manager.levels[by_id["BasePayStep"]] = 1
	GameEvents.UpgradeRequested.emit(stickers)
	_check("first level costs 30", economy.currentMoney, 54.0)
	GameEvents.UpgradeRequested.emit(stickers)
	_check("second level costs 54", economy.currentMoney, 0.0)
	GameEvents.UpgradeRequested.emit(stickers)
	_check("no money, no level", manager.levels[stickers], 2.0)
	economy.restore_money(1000000)
	for i in range(6):
		GameEvents.UpgradeRequested.emit(stickers)
	_check("stops at max level", manager.levels[stickers], 5.0)
	_check("maxed upgrade takes no money", economy.currentMoney, 1000000.0 - 97.0 - 175.0 - 315.0)

	var bought: int = 0
	for save_id: String in by_id:
		if not save_id.begins_with(ECONOMY_PREFIX):
			continue
		bought += 1
		while int(manager.levels[by_id[save_id]]) < by_id[save_id].maxLevel:
			manager.Purchase(by_id[save_id])
	_check("tiles", bought, 12.0)
	_check("menu and payout agree", manager.lap_pay_factor() * base_rate / float(manager.currentIncomePerLap) * float(economy.income_tier), economy._base_pay_rate())
	_check("lap pay bonus", manager.lapPayBonus, 3.0)

	var before: int = economy.currentMoney
	GameEvents.OvertakeCompleted.emit(kart, kart)
	_check("overtake pays 5", economy.currentMoney - before, 5.0)

	economy._lap_pay_since_stop.clear()
	economy._lap_pay_since_stop[kart.get_instance_id()] = 200.0
	before = economy.currentMoney
	kart.pit_services_done = RaceSimulator.PIT_SERVICE_FUEL
	simulator._pit._finish_pit_stop(kart)
	_check("pit stop pays 21 percent of 200", economy.currentMoney - before, 42.0)
	before = economy.currentMoney
	kart.pit_services_done = RaceSimulator.PIT_SERVICE_FUEL
	simulator._pit._finish_pit_stop(kart, true)
	_check("perfect stop adds 15", economy.currentMoney - before, 15.0)

	economy.set_process(false)
	economy._recent_earnings.clear()
	economy._race_seconds = 100.0
	economy._earn(30)
	GameEvents.CheatAddCurrency.emit(500)
	_check("income ignores cheats", economy.income_per_minute(), 30.0)
	economy._race_seconds = 161.0
	_check("old income drops out", economy.income_per_minute(), 0.0)

	var saved: Dictionary = manager.export_levels()
	var fresh := UpgradeManager.new()
	fresh.upgradeDatabase = manager.upgradeDatabase
	add_child(fresh)
	fresh.restore_levels(saved)
	_check("bonus restored from save", fresh.lapPayBonus, 3.0)
	print("ECONOMY DONE failures=%d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check(label: String, got: float, want: float) -> void:
	if absf(got - want) > 0.001:
		_failures += 1
		print("ECONOMY FAIL %s got=%f want=%f" % [label, got, want])
