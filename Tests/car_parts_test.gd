extends Node

const DT: float = RaceSimulator.FIXED_DT
const PARTS_PER_CAR: int = 5
const TIERS: int = 3
const STAT_TOTALS: Dictionary = {
	&"JunkKart": 30.0, &"RentalKart": 39.0, &"SportKart": 15.0, &"MX5": 24.0, &"S2000": 15.0,
	&"GT4": 30.0, &"Formula4": 13.5, &"SuperKart": 15.0, &"GT3": 18.0, &"LMP2": 13.5,
	&"Hypercar": 18.0, &"Formula2": 15.0, &"MP4_4": 15.0, &"Formula1": 15.0,
}
const TIER_1_PRICES: Dictionary = {
	&"JunkKart": 2, &"RentalKart": 3, &"SportKart": 6, &"MX5": 15, &"S2000": 12,
	&"GT4": 30, &"Formula4": 26, &"SuperKart": 26, &"GT3": 55, &"LMP2": 105,
	&"Hypercar": 230, &"Formula2": 135, &"MP4_4": 160, &"Formula1": 285,
}
const RACE_STATS: Array[GameEnums.AttributeType] = [
	GameEnums.AttributeType.CAR_SPEED,
	GameEnums.AttributeType.CAR_ACCELERATION,
	GameEnums.AttributeType.CAR_BRAKING,
	GameEnums.AttributeType.CAR_GRIP,
]

var _failures: int = 0
var _track: Node
var _manager: UpgradeManager
var _menu: Control


func _ready() -> void:
	get_tree().create_timer(55.0, true, false, true).timeout.connect(func() -> void:
		print("PARTS WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")


func _run() -> void:
	load("res://Scripts/Track.gd").set("force_nested_tracks", true)
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	_track = main.get_node("Track")
	_menu = main.get_node("UpgradesMenu")
	_manager = _menu.upgradeManagerNode
	_track.set_process(false)
	for sim: RaceSimulator in _track._simulators():
		sim.set_process(false)
	_test_tiers_add_up()
	_test_wear()
	_test_late_car()
	_test_stock_order()
	_test_maxed_car_keeps_place()
	_test_part_brings_waiting_car_in()
	_test_part_data()
	_test_icons_differ()
	_test_stat_totals()
	_test_convert_kits()
	_test_tier_text()
	_test_waiting_car_text()
	_test_hopeless_car_text()
	_test_part_names_fit()
	print("PARTS DONE failures=%d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _test_tiers_add_up() -> void:
	_reset_bonuses()
	for tier in range(3):
		GameEvents.IncreaseClassSpeedMultiplier.emit(0.08, &"MX5")
	var car: Kart = _track._spawn_kart(false, &"MX5")
	_check_near("three tiers of 8 percent make 24 percent", car.speed_multiplier, 1.24)


func _test_wear() -> void:
	_reset_bonuses()
	var sim: RaceSimulator = _track.kart_track.simulator
	var plain: Kart = _track._spawn_kart(false, &"JunkKart")
	var tuned: Kart = _track._spawn_kart(false, &"JunkKart")
	tuned.tyre_life_multiplier = 1.3
	tuned.fuel_range_multiplier = 1.3
	for kart: Kart in [plain, tuned]:
		kart.tyre_care = 1.0
		kart.guide_speed = 80.0
		kart.fuel = 100.0
		kart.tyre_condition = 100.0
		sim._pit._deplete_wear(kart, sim.slices[0], 5.0)
	_check_near("tyres last 30 percent longer", (100.0 - plain.tyre_condition) / (100.0 - tuned.tyre_condition), 1.3)
	_check_near("fuel lasts 30 percent longer", (100.0 - plain.fuel) / (100.0 - tuned.fuel), 1.3)


func _test_late_car() -> void:
	_reset_bonuses()
	GameEvents.IncreaseClassTyreLife.emit(0.1, &"GT3")
	GameEvents.IncreaseClassFuelRange.emit(0.1, &"GT3")
	var gt3: Kart = _track._spawn_kart(false, &"GT3")
	var lmp2: Kart = _track._spawn_kart(false, &"LMP2")
	_check_near("a car bought later gets tyre life", gt3.tyre_life_multiplier, 1.1)
	_check_near("a car bought later gets fuel range", gt3.fuel_range_multiplier, 1.1)
	_check_near("other cars keep their tyre life", lmp2.tyre_life_multiplier, 1.0)
	_check_near("other cars keep their fuel range", lmp2.fuel_range_multiplier, 1.0)


func _test_stock_order() -> void:
	_reset_bonuses()
	for car: VehicleClassData in _track.vehicle_classes:
		_check_near("%s earns its stock pay" % car.class_id, _track._class_earning(car.class_id), car.paid_px_per_sec * car.pay_multiplier)


func _test_maxed_car_keeps_place() -> void:
	_fill_club_track_with_mx5s()
	_check("a stock S2000 takes the place of a stock MX-5", _track.would_race(&"S2000"))
	_raise_all_stats(&"MX5", 0.24)
	_check("a maxed MX-5 keeps its place against a stock S2000", not _track.would_race(&"S2000"))
	_check("a stock GT4 still takes the place of a maxed MX-5", _track.would_race(&"GT4"))


func _test_part_brings_waiting_car_in() -> void:
	_fill_club_track_with_mx5s()
	var sim: RaceSimulator = _track.club_track.simulator
	_raise_all_stats(&"MX5", 0.24)
	GameEvents.IncreaseCarAmountForClass.emit(1, &"S2000")
	_run_race(sim, 10.0)
	_check("a stock S2000 waits", _count(sim, &"S2000") == 0 and _track.get_pending_spawn_count() == 1)
	_raise_all_stats(&"S2000", 0.05)
	_run_race(sim, 10.0)
	_check("a part brings the S2000 in", _count(sim, &"S2000") == 1 and _count(sim, &"MX5") == 7)
	_check("the replaced MX-5 waits", _track._pending_pit_spawn_classes == ([&"MX5"] as Array[StringName]))


func _test_part_data() -> void:
	var seen: Dictionary = {}
	for upgrade in _manager.GetUpgrades():
		_check("%s has its own saveID" % upgrade.saveID, not seen.has(upgrade.saveID))
		seen[upgrade.saveID] = true
	var parts: Dictionary = _parts_by_class()
	_check("14 cars have parts", parts.size() == STAT_TOTALS.size())
	for class_id: StringName in STAT_TOTALS:
		var found: Array = parts.get(class_id, [])
		_check("%s has 5 parts" % class_id, found.size() == PARTS_PER_CAR)
		var on_car: Array = found.filter(func(part: UpgradeData) -> bool: return CarCard.class_of(part.prerequisites[0]) == class_id)
		_check("%s opens 3 parts at once: %d" % [class_id, on_car.size()], on_car.size() == 3)
		for part: UpgradeData in found:
			_check("%s has 3 named tiers" % part.saveID, part.maxLevel == TIERS and part.tierNames.size() == TIERS)
			_check("%s has a text for every tier" % part.saveID, part.tierTexts.size() == TIERS)
			for text in part.tierTexts:
				_check("only one so in a sentence: %s" % text, not text.contains(" so "))
				_check("text is used once: %s" % text, not text.is_empty() and not seen.has(text))
				seen[text] = true
			_check("%s doubles its price" % part.saveID, part.baseCost == TIER_1_PRICES[class_id] and part.costGrowth == 2.0)
			_check("%s hangs behind one card" % part.saveID, part.prerequisites.size() == 1)
			_check("%s does not reuse a kit id" % part.saveID, not String(part.saveID).ends_with("Power") and not String(part.saveID).ends_with("Corner"))


func _test_icons_differ() -> void:
	var owners: Dictionary = {}
	for upgrade in _manager.GetUpgrades():
		if _menu._is_kart_purchase(upgrade):
			continue
		_check("%s has an icon" % upgrade.saveID, upgrade.icon != null)
		_check("%s has its own icon, not that of %s" % [upgrade.saveID, owners.get(upgrade.icon, "")], not owners.has(upgrade.icon))
		owners[upgrade.icon] = upgrade.saveID


func _test_stat_totals() -> void:
	var parts: Dictionary = _parts_by_class()
	for class_id: StringName in STAT_TOTALS:
		for stat in RACE_STATS:
			var total: float = 0.0
			for part: UpgradeData in parts.get(class_id, []):
				for effect in part.effects:
					if effect.attributeType == stat:
						_check("%s only helps its own car" % part.saveID, effect.targetClassId == class_id)
						total += effect.valuePerLevel * TIERS
			_check("%s stat %d adds up to %.1f: got %.3f" % [class_id, stat, STAT_TOTALS[class_id], total], absf(total - STAT_TOTALS[class_id]) < 0.01)


func _test_convert_kits() -> void:
	var upgrades: Array[UpgradeData] = _manager.GetUpgrades()
	var saved: Dictionary = {"MX5Power": 1, "BuyNextMX5": 2}
	_check("a power kit becomes go parts", CarParts.convert_kits(saved, upgrades) == {"BuyNextMX5": 2, "MX5IntakeExhaust": 1, "MX5Gearbox": 1})
	_check("the save itself is not changed", saved == {"MX5Power": 1, "BuyNextMX5": 2})
	_check("a corner kit becomes corner parts", CarParts.convert_kits({"LMP2Corner": 1}, upgrades) == {"LMP2CarbonDiscs": 1, "LMP2LowDragBody": 1})
	_check("a power kit gives no corner parts", not CarParts.convert_kits({"LMP2Power": 1}, upgrades).has("LMP2LowDragBody"))
	_check("a higher tier stays", CarParts.convert_kits({"MX5Power": 1, "MX5Gearbox": 2}, upgrades)["MX5Gearbox"] == 2)
	_check("an unbought kit gives nothing", CarParts.convert_kits({"MX5Power": 0}, upgrades).is_empty())


func _test_tier_text() -> void:
	_own_car_with_part("BuyNextMX5", "MX5BigBrakes")
	_manager.levels[_upgrade("MX5Coilovers")] = 1
	_expect_panel("MX5Tyres", 0, "Tier 1 of 3", "Street\n+4% grip, +10% tyre life")
	_expect_panel("MX5Tyres", 1, "Tier 2 of 3", "Semi-Slick\n+4% grip, +10% tyre life")
	_expect_panel("MX5Tyres", 3, "Fitted: tier 3 of 3", "Race Slick\n+12% grip, +30% tyre life")
	_manager.levels[_upgrade("BuyNextRental")] = 1
	var texts: Array[String] = []
	for level in range(3):
		_manager.levels[_upgrade("RentalBrakeDiscs")] = level
		_menu.selected_data = _upgrade("RentalBrakeDiscs")
		_menu.RefreshAll()
		texts.append(_menu.detailDescLabel.text)
		_check("no status clutter on a card you can read from the button", not _menu.detailStatusLabel.visible)
	_check("the effect comes before the text", _menu._effect_box().get_index() < _menu.detailDescLabel.get_index())
	_check("no tip on parts", not _menu.detailTipLabel.is_visible_in_tree())
	_menu.selected_data = _upgrade("BuyNextRental")
	_menu.RefreshAll()
	_check("other cards keep their own text", _menu.detailDescLabel.text == "Adds a Rental Kart to the race")
	_check("each tier tells what gets swapped: %s" % [texts], texts == ["Fits budget discs that at least stop straight, so your Rental Karts brake later into corners", "Swaps the budget discs for bigger sport discs, so your Rental Karts brake later into corners", "Swaps the sport discs for drilled race discs, so your Rental Karts brake later into corners"])
	_own_car_with_part("BuyNextJunk", "JunkLawnmowerEngine")
	_manager.levels[_upgrade("JunkChain")] = 1
	_expect_panel("JunkFuelCan", 0, "Tier 1 of 3", "Jerry Can\n+10% fuel range")
	_manager.levels[_upgrade("BasePayStep")] = 1
	_expect_panel("EcoSponsorStickers", 0, "Each level", "+10% lap pay")


func _test_waiting_car_text() -> void:
	_fill_club_track_with_mx5s()
	_raise_all_stats(&"MX5", 0.24)
	var s2000: UpgradeData = _upgrade("BuyNextS2000")
	_own_car_with_part("BuyNextMX5", "MX5Gearbox")
	_manager.levels[s2000] = 1
	_menu.selected_data = s2000
	_menu.RefreshAll()
	var needed: int = CarParts.tiers_needed(&"S2000", _manager.GetUpgrades(), _manager.levels, _track.would_race_with_stat_bonus)
	_check("an S2000 needs several tiers: %d" % needed, needed > 1)
	_check("a waiting car says how many tiers it needs: %s" % _menu.detailStatusLabel.text, _menu.detailStatusLabel.text == "Needs %d more part tiers to race" % needed)
	var tiers: Array[float] = CarParts.open_tier_bonuses(&"S2000", _manager.GetUpgrades(), _manager.levels)
	var bonus: float = 0.0
	for index in range(needed - 1):
		bonus += tiers[index]
	_check("one tier fewer is not enough", not _track.would_race_with_stat_bonus(&"S2000", bonus))
	_check("that many tiers are enough", _track.would_race_with_stat_bonus(&"S2000", bonus + tiers[needed - 1]))
	for upgrade in _manager.GetUpgrades():
		if CarParts.is_part(upgrade) and UpgradeTreeLayout.group_key(upgrade) == &"S2000":
			_manager.levels[upgrade] = 1
	_check("fitted tiers count", CarParts.tiers_needed(&"S2000", _manager.GetUpgrades(), _manager.levels, _track.would_race_with_stat_bonus) < needed)


func _test_hopeless_car_text() -> void:
	_fill_club_track_with_mx5s()
	GameEvents.GpTrackUnlocked.emit()
	for car in range(_track.get_field_capacity()):
		_track._spawn_kart(false, &"Formula1").distance_along_track = 200.0 + car * 90.0
	var gt3: UpgradeData = _upgrade("BuyNextGT3")
	_manager.levels[_upgrade("GPTrack")] = 1
	_manager.levels[gt3] = 1
	_menu.selected_data = gt3
	_menu.RefreshAll()
	_check("no parts can bring a GT3 past Formula 1 cars: %s" % _menu.detailStatusLabel.text, _menu.detailStatusLabel.text == "Make room for more cars first")
	_fill_club_track_with_mx5s()
	var mx5: UpgradeData = _upgrade("BuyNextMX5")
	_manager.levels[mx5] = 4
	_menu.selected_data = mx5
	_menu.RefreshAll()
	_check("parts do not make room when your own cars fill the track: %s" % _menu.detailStatusLabel.text, _menu.detailStatusLabel.text == "Make room for more cars first")
	_check_near("a maxed MX-5 has 24 percent on all stats", CarParts.open_tier_bonuses(&"MX5", _manager.GetUpgrades(), {}).reduce(func(sum: float, tier: float) -> float: return sum + tier, 0.0), 0.24)


func _test_part_names_fit() -> void:
	for upgrade in _manager.GetUpgrades():
		if not CarParts.is_part(upgrade):
			continue
		var card: UpgradeNode = _menu.buttonMap[upgrade]
		card.cluster_owned = true
		card.UpdateVisuals(UpgradeNode.RevealTier.AVAILABLE, 0, true)
		for needed in upgrade.prerequisites:
			_manager.levels[needed] = maxi(int(_manager.levels[needed]), 1)
		for level in range(upgrade.maxLevel + 1):
			_manager.levels[upgrade] = level
			_menu.selected_data = upgrade
			_menu.RefreshAll()
			var area: Vector2 = _menu._panel_content_size()
			_check("%s tier %d is not locked" % [upgrade.displayName, level + 1], _menu.detailDescLabel.text.begins_with(upgrade.tierTexts[mini(level, 2)] + ", so your "))
			_check("%s tier %d fits the panel" % [upgrade.displayName, level + 1], _menu._panel_content_height(area.x) <= area.y)
		_check("%s fits its card" % upgrade.displayName, card._name_fits(card.upgradeNameNode.get_theme_font_size("font_size")))


func _own_car_with_part(car_id: String, part_id: String) -> void:
	_manager.levels[_upgrade("ClubTrack")] = 1
	_manager.levels[_upgrade(car_id)] = 1
	_manager.levels[_upgrade(part_id)] = 1


func _expect_panel(save_id: String, level: int, head: String, effect: String) -> void:
	var upgrade: UpgradeData = _upgrade(save_id)
	_manager.levels[upgrade] = level
	_menu.selected_data = upgrade
	_menu.RefreshAll()
	_check("%s level %d head: %s" % [save_id, level, _menu.detailEffectHeadLabel.text], _menu.detailEffectHeadLabel.text == head)
	_check("%s level %d effect: %s" % [save_id, level, _menu.detailEffectLabel.text], _menu.detailEffectLabel.text == effect)


func _upgrade(save_id: String) -> UpgradeData:
	for upgrade in _manager.GetUpgrades():
		if String(upgrade.saveID) == save_id:
			return upgrade
	return null


func _parts_by_class() -> Dictionary:
	var found: Dictionary = {}
	for upgrade in _manager.GetUpgrades():
		if CarParts.is_part(upgrade):
			found.get_or_add(UpgradeTreeLayout.group_key(upgrade), []).append(upgrade)
	return found


func _fill_club_track_with_mx5s() -> void:
	_reset_bonuses()
	_track._pending_pit_spawn_classes.clear()
	for sim: RaceSimulator in _track._simulators():
		for kart: Kart in sim.karts.duplicate():
			sim.remove_kart(kart)
			kart.queue_free()
	GameEvents.ClubTrackUnlocked.emit()
	for car in range(_track.get_field_capacity()):
		var kart: Kart = _track._spawn_kart(false, &"MX5")
		kart.distance_along_track = 200.0 + car * 90.0


func _raise_all_stats(class_id: StringName, amount: float) -> void:
	GameEvents.IncreaseClassSpeedMultiplier.emit(amount, class_id)
	GameEvents.IncreaseClassAccelerationMultiplier.emit(amount, class_id)
	GameEvents.IncreaseClassBrakingMultiplier.emit(amount, class_id)
	GameEvents.IncreaseClassGripMultiplier.emit(amount, class_id)


func _run_race(sim: RaceSimulator, seconds: float) -> void:
	for step in range(roundi(seconds / DT)):
		_track._process(DT)
		sim._step_guide(DT)
		sim._step_body(DT)
		sim._resolve_bumps()


func _count(sim: RaceSimulator, class_id: StringName) -> int:
	return sim.karts.filter(func(kart: Kart) -> bool: return kart.vehicle_class.class_id == class_id).size()


func _reset_bonuses() -> void:
	for stat: String in ["speed", "acceleration", "braking", "grip", "tyre_life", "fuel_range"]:
		(_track.get("_class_%s_multipliers" % stat) as Dictionary).clear()
	_track._class_earnings.clear()


func _check(label: String, passed: bool) -> void:
	if not passed:
		_failures += 1
		print("PARTS FAIL ", label)


func _check_near(label: String, got: float, want: float) -> void:
	_check("%s: got %f, want %f" % [label, got, want], absf(got - want) < 0.001)
