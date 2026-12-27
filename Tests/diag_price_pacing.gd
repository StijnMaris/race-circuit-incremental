extends Node

const CONFIG: ConfigData = preload("res://Resources/ConfigData.tres")
const TRACK := preload("res://Scripts/Track.gd")
const PASSES_PER_KART: Dictionary = {8: 0.7, 12: 1.8, 16: 3.2, 20: 3.4}
const MILESTONES: Array[String] = ["BuyNextSport", "ClubTrack", "BuyNextGT4", "GPTrack", "BuyNextGT3", "BuyNextHypercar", "BuyNextFormula1"]
const MAX_MINUTES: float = 100000.0
const ONE_EACH: Array[int] = [1, 6]

var _upgrades: Array[UpgradeData] = []


func _ready() -> void:
	_upgrades = (load("res://Resources/UpgradeDatabase.tres") as UpgradeDatabase).upgrades
	for karts_per_type in ONE_EACH:
		for price_factor: float in [0.5, 1.0]:
			_play(false, price_factor, karts_per_type)
			_play(true, price_factor, karts_per_type)
	get_tree().quit()


func _play(with_economy: bool, price_factor: float, karts_per_type: int) -> void:
	var levels: Dictionary = {}
	var minutes: float = 0.0
	var reached: Array[String] = []
	var all_time: float = -1.0
	while minutes < MAX_MINUTES:
		var best: UpgradeData = null
		var best_cost: int = 0
		for upgrade in _upgrades:
			var level: int = int(levels.get(upgrade, 0))
			var is_economy: bool = String(upgrade.saveID).begins_with("Eco")
			var limit: int = mini(upgrade.maxLevel, karts_per_type) if CarCard.class_of(upgrade) != &"" else upgrade.maxLevel
			if level >= limit or (is_economy and not with_economy) or not _unlocked(upgrade, levels):
				continue
			var cost: int = _cost(upgrade, level, price_factor)
			if best == null or cost < best_cost:
				best = upgrade
				best_cost = cost
		if best == null:
			all_time = minutes
			break
		minutes += float(best_cost) / _income(levels)
		levels[best] = int(levels.get(best, 0)) + 1
		if MILESTONES.has(String(best.saveID)) and int(levels[best]) == 1:
			reached.append("%s=%d" % [String(best.saveID).trim_prefix("BuyNext"), roundi(minutes)])
	print("PACE economy=%s price=x%.1f per_type=%d end_income=%d all=%dmin | %s" % [with_economy, price_factor, karts_per_type, roundi(_income(levels)), roundi(all_time), " ".join(reached)])


func _cost(upgrade: UpgradeData, level: int, price_factor: float) -> int:
	var cost: int = upgrade.cost_at(level)
	return roundi(cost * price_factor) if _is_gp_class(upgrade) else cost


func _is_gp_class(upgrade: UpgradeData) -> bool:
	var class_id: StringName = UpgradeTreeLayout.group_key(upgrade)
	return class_id != &"Global" and not TRACK.KART_TRACK_CLASSES.has(class_id) and not TRACK.CLUB_TRACK_CLASSES.has(class_id)


func _unlocked(upgrade: UpgradeData, levels: Dictionary) -> bool:
	for prerequisite in upgrade.prerequisites:
		if int(levels.get(prerequisite, 0)) == 0:
			return false
	return true


func _income(levels: Dictionary) -> float:
	var tier: float = 1.0
	var bonus: Dictionary = {}
	var capacity: int = 8
	var earners: Array = [[CarCard.per_minute(CarCard.vehicle(&"JunkKart"), 1.0)], [], []]
	for upgrade: UpgradeData in levels:
		for effect in upgrade.effects:
			var amount: float = effect.valuePerLevel * float(levels[upgrade])
			if effect.attributeType == GameEnums.AttributeType.INCOME_PER_LAP:
				tier += amount
			elif effect.attributeType == GameEnums.AttributeType.FIELD_CAPACITY:
				capacity += int(amount)
			elif effect.attributeType >= GameEnums.AttributeType.LAP_PAY:
				bonus[effect.attributeType] = float(bonus.get(effect.attributeType, 0.0)) + amount
			elif effect.attributeType == GameEnums.AttributeType.CAR_AMOUNT:
				for i in range(int(amount)):
					(earners[UpgradeNode.track_level_for(upgrade)] as Array).append(CarCard.per_minute(CarCard.vehicle(effect.targetClassId), 1.0))
	var lap: float = 0.0
	var passes: float = 0.0
	for track_earners: Array in earners:
		track_earners.sort()
		var racing: Array = track_earners.slice(maxi(0, track_earners.size() - capacity))
		for earned: float in racing:
			lap += earned
		if racing.size() > 1:
			passes += float(racing.size()) * float(PASSES_PER_KART.get(racing.size() if PASSES_PER_KART.has(racing.size()) else 8, 0.7))
	lap *= tier * (1.0 + float(bonus.get(GameEnums.AttributeType.LAP_PAY, 0.0)) / 100.0)
	return lap * (1.0 + float(bonus.get(GameEnums.AttributeType.PIT_STOP_PAY, 0.0)) / 100.0) + passes * (float(CONFIG.pass_bonus_amount) + float(bonus.get(GameEnums.AttributeType.PASS_PAY, 0.0)))
