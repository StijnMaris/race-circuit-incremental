class_name BuyAdvisor
extends RefCounted

const CONFIG: ConfigData = preload("res://Resources/ConfigData.tres")
const BETTER_CAR_WAIT_MINUTES: float = 1.0
const STARTING_CLASS: StringName = &"JunkKart"
const RACE_STATS: Array[GameEnums.AttributeType] = [
	GameEnums.AttributeType.CAR_SPEED,
	GameEnums.AttributeType.CAR_ACCELERATION,
	GameEnums.AttributeType.CAR_BRAKING,
	GameEnums.AttributeType.CAR_GRIP,
]


static func lap_income(owned: Dictionary) -> float:
	var base_pay: float = 1.0
	var lap_bonus: float = 0.0
	var pit_bonus: float = 0.0
	var capacity: int = CONFIG.field_cap_base
	var cars: Dictionary = {STARTING_CLASS: 1}
	var stat_bonuses: Dictionary = {}
	for upgrade: UpgradeData in owned:
		var level: int = int(owned[upgrade])
		if level <= 0:
			continue
		for effect in upgrade.effects:
			var amount: float = effect.valuePerLevel * float(level)
			if effect.attributeType == GameEnums.AttributeType.CAR_AMOUNT:
				cars[effect.targetClassId] = int(cars.get(effect.targetClassId, 0)) + int(amount)
			elif effect.attributeType == GameEnums.AttributeType.INCOME_PER_LAP:
				base_pay += amount
			elif effect.attributeType == GameEnums.AttributeType.FIELD_CAPACITY:
				capacity += int(amount)
			elif effect.attributeType == GameEnums.AttributeType.LAP_PAY:
				lap_bonus += amount / 100.0
			elif effect.attributeType == GameEnums.AttributeType.PIT_STOP_PAY:
				pit_bonus += amount / 100.0
			elif RACE_STATS.has(effect.attributeType) and effect.targetClassId != &"":
				stat_bonuses[effect.targetClassId] = float(stat_bonuses.get(effect.targetClassId, 0.0)) + amount / 100.0 / RACE_STATS.size()
	return _racing_pay(cars, stat_bonuses, capacity) * base_pay * (1.0 + lap_bonus) * (1.0 + pit_bonus)


static func is_buyable(upgrade: UpgradeData, owned: Dictionary) -> bool:
	if int(owned.get(upgrade, 0)) >= upgrade.maxLevel:
		return false
	return upgrade.prerequisites.all(func(needed: UpgradeData) -> bool: return int(owned.get(needed, 0)) > 0)


static func next_buy(step: UpgradeData, owned: Dictionary, upgrades: Array[UpgradeData]) -> UpgradeData:
	var income: float = lap_income(owned)
	var best: UpgradeData = step
	var best_payback: float = INF
	var cheapest: UpgradeData = null
	for upgrade in upgrades:
		if upgrade == step or not is_buyable(upgrade, owned):
			continue
		var cost: float = _cost(upgrade, owned)
		if cheapest == null or cost < _cost(cheapest, owned):
			cheapest = upgrade
		var gain: float = lap_income(_with_one_more(owned, upgrade)) - income
		if gain <= 0.0 or cost / gain >= best_payback or _better_car_is_close(upgrade, owned, upgrades, income):
			continue
		if step == null or _saves_time(cost, gain, _cost(step, owned), income):
			best = upgrade
			best_payback = cost / gain
	return cheapest if best == null else best


static func _saves_time(cost: float, gain: float, step_cost: float, income: float) -> bool:
	return cost / income + step_cost / (income + gain) < step_cost / income


static func _better_car_is_close(upgrade: UpgradeData, owned: Dictionary, upgrades: Array[UpgradeData], income: float) -> bool:
	var car: VehicleClassData = CarCard.vehicle(CarCard.class_of(upgrade))
	if car == null:
		return false
	var track: int = UpgradeNode.track_level_of_class(car.class_id)
	for other in upgrades:
		var better: VehicleClassData = CarCard.vehicle(CarCard.class_of(other))
		if better == null or UpgradeNode.track_level_of_class(better.class_id) != track or not is_buyable(other, owned):
			continue
		if CarCard.per_minute(better, 1.0) > CarCard.per_minute(car, 1.0) and _cost(other, owned) <= income * BETTER_CAR_WAIT_MINUTES:
			return true
	return false


static func _racing_pay(cars: Dictionary, stat_bonuses: Dictionary, capacity: int) -> float:
	var pay_by_track: Dictionary = {}
	for class_id: StringName in cars:
		var car: VehicleClassData = CarCard.vehicle(class_id)
		if car == null:
			continue
		var pays: Array = pay_by_track.get_or_add(UpgradeNode.track_level_of_class(class_id), [])
		for index in range(int(cars[class_id])):
			pays.append(CarCard.per_minute(car, 1.0, float(stat_bonuses.get(class_id, 0.0))))
	var total: float = 0.0
	for pays: Array in pay_by_track.values():
		pays.sort()
		for pay: float in pays.slice(maxi(0, pays.size() - capacity)):
			total += pay
	return total


static func _with_one_more(owned: Dictionary, upgrade: UpgradeData) -> Dictionary:
	var after: Dictionary = owned.duplicate()
	after[upgrade] = int(owned.get(upgrade, 0)) + 1
	return after


static func _cost(upgrade: UpgradeData, owned: Dictionary) -> float:
	return float(upgrade.cost_at(int(owned.get(upgrade, 0))))
