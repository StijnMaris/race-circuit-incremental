extends Node

const CONFIG: ConfigData = preload("res://Resources/ConfigData.tres")
const PASSES_PER_KART: Dictionary = {8: 0.7, 12: 1.8, 16: 3.2, 20: 3.4}
const MILESTONES: Array[String] = ["BuyNextSport", "ClubTrack", "BuyNextGT4", "GPTrack", "BuyNextGT3", "BuyNextHypercar", "BuyNextFormula1", "EcoTitleSponsor"]
const MAX_MINUTES: float = 100000.0

enum Buyer { CHEAPEST, UNLOCKS_ONLY, PANEL }

var _upgrades: Array[UpgradeData] = []


func _ready() -> void:
	_upgrades = (load("res://Resources/UpgradeDatabase.tres") as UpgradeDatabase).upgrades
	for buyer: Buyer in Buyer.values():
		_play(buyer)
	get_tree().quit()


func _play(buyer: Buyer) -> void:
	var levels: Dictionary = {}
	var minutes: float = 0.0
	var reached: Array[String] = []
	var cars_at_club: int = 0
	var pass_share: Array[String] = []
	var income_at: Array[String] = []
	while minutes < MAX_MINUTES:
		var pick: UpgradeData = _pick(buyer, levels)
		if pick == null:
			break
		var level: int = int(levels.get(pick, 0))
		minutes += float(pick.cost_at(level)) / _income(levels)
		levels[pick] = level + 1
		var save_id := String(pick.saveID)
		if MILESTONES.has(save_id) and level == 0:
			reached.append("%s=%d" % [save_id.trim_prefix("BuyNext").trim_prefix("Eco"), roundi(minutes)])
			pass_share.append("%s=%d%%" % [save_id.trim_prefix("BuyNext").trim_prefix("Eco"), roundi(100.0 * _pass_income(levels) / _income(levels))])
			income_at.append("%s=%d" % [save_id.trim_prefix("BuyNext").trim_prefix("Eco"), roundi(_income(levels))])
			if save_id == "ClubTrack":
				cars_at_club = _car_count(levels)
	print("PACE %s all=%dmin end_income=%d cars_at_club=%d | %s" % [Buyer.keys()[buyer], roundi(minutes), roundi(_income(levels)), cars_at_club, " ".join(reached)])
	print("PACE %s income per min | %s" % [Buyer.keys()[buyer], " ".join(income_at)])
	print("PACE %s pass share of income | %s" % [Buyer.keys()[buyer], " ".join(pass_share)])


func _pick(buyer: Buyer, levels: Dictionary) -> UpgradeData:
	if buyer != Buyer.CHEAPEST:
		for goal_id in GoalPanel.GOAL_IDS:
			var goal: UpgradeData = _by_id(goal_id)
			if int(levels.get(goal, 0)) == 0:
				var step: UpgradeData = _next_step(goal, levels)
				return step if buyer == Buyer.UNLOCKS_ONLY else BuyAdvisor.next_buy(step, levels, _upgrades)
		return BuyAdvisor.next_buy(null, levels, _upgrades)
	var best: UpgradeData = null
	for upgrade in _upgrades:
		if BuyAdvisor.is_buyable(upgrade, levels) and (best == null or upgrade.cost_at(int(levels.get(upgrade, 0))) < best.cost_at(int(levels.get(best, 0)))):
			best = upgrade
	return best


func _next_step(upgrade: UpgradeData, levels: Dictionary) -> UpgradeData:
	for prerequisite in upgrade.prerequisites:
		if int(levels.get(prerequisite, 0)) == 0:
			return _next_step(prerequisite, levels)
	return upgrade


func _by_id(save_id: StringName) -> UpgradeData:
	for upgrade in _upgrades:
		if upgrade.saveID == save_id:
			return upgrade
	return null


func _income(levels: Dictionary) -> float:
	return BuyAdvisor.lap_income(levels) + _pass_income(levels)


func _pass_income(levels: Dictionary) -> float:
	var capacity: int = CONFIG.field_cap_base
	var pass_pay: float = float(CONFIG.pass_bonus_amount)
	var cars: Array[int] = [1, 0, 0]
	for upgrade: UpgradeData in levels:
		for effect in upgrade.effects:
			var amount: float = effect.valuePerLevel * float(levels[upgrade])
			if effect.attributeType == GameEnums.AttributeType.FIELD_CAPACITY:
				capacity += int(amount)
			elif effect.attributeType == GameEnums.AttributeType.PASS_PAY:
				pass_pay += amount
			elif effect.attributeType == GameEnums.AttributeType.CAR_AMOUNT:
				cars[UpgradeNode.track_level_of_class(effect.targetClassId)] += int(amount)
	var passes: float = 0.0
	for count in cars:
		var racing: int = mini(count, capacity)
		if racing > 1:
			passes += float(racing) * float(PASSES_PER_KART.get(racing, 0.7))
	return passes * pass_pay


func _car_count(levels: Dictionary) -> int:
	var count: int = 1
	for upgrade: UpgradeData in levels:
		if CarCard.class_of(upgrade) != &"":
			count += int(levels[upgrade])
	return count
