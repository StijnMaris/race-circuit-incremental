class_name CarCard
extends RefCounted

const VEHICLE_PATH: String = "res://Resources/Vehicles/%s.tres"
const CONFIG: ConfigData = preload("res://Resources/ConfigData.tres")
const STATS: Dictionary = {
	"Top speed": &"top_speed",
	"Acceleration": &"acceleration",
	"Braking": &"braking",
	"Grip": &"grip",
}


static func class_of(upgrade: UpgradeData) -> StringName:
	for effect in upgrade.effects:
		if effect.attributeType == GameEnums.AttributeType.CAR_AMOUNT:
			return effect.targetClassId
	return &""


static func vehicle(class_id: StringName) -> VehicleClassData:
	var path: String = VEHICLE_PATH % class_id
	return load(path) as VehicleClassData if class_id != &"" and ResourceLoader.exists(path) else null


static func previous_class(upgrade: UpgradeData) -> StringName:
	var own: StringName = class_of(upgrade)
	var queue: Array = upgrade.prerequisites.duplicate()
	while not queue.is_empty():
		var candidate: UpgradeData = queue.pop_front()
		var found: StringName = class_of(candidate)
		if found != &"" and found != own:
			return found
		queue.append_array(candidate.prerequisites)
	return &""


static func kart_earnings_text(upgrade: UpgradeData, owned: Array[StringName], income_tier: int, has_room: bool, maxed: bool) -> String:
	var car: VehicleClassData = vehicle(class_of(upgrade))
	if car == null:
		return ""
	var now: float = fleet_per_minute(owned, income_tier)
	var lines: Array[String] = ["All your karts earn: %s/min" % money(now)]
	if not maxed and has_room:
		var added: float = per_minute(car, income_tier)
		lines.append("After buying: %s/min (+%s)" % [money(now + added), money(added)])
	elif not maxed:
		lines.append("Track is full: a new kart earns nothing until there is room")
	lines.append("One %s: %s/min" % [car.display_name, money(per_minute(car, income_tier))])
	var previous: VehicleClassData = vehicle(previous_class(upgrade))
	if previous != null:
		lines.append("One %s: %s/min" % [previous.display_name, money(per_minute(previous, income_tier))])
	return "\n".join(lines)


static func income_upgrade_text(owned: Array[StringName], income_tier: int, added_tiers: int) -> String:
	var now: float = fleet_per_minute(owned, income_tier)
	var lines: Array[String] = ["All your karts earn: %s/min" % money(now)]
	if added_tiers > 0:
		var after: float = fleet_per_minute(owned, income_tier + added_tiers)
		lines.append("After buying: %s/min (+%s)" % [money(after), money(after - now)])
	return "\n".join(lines)


static func fleet_per_minute(owned: Array[StringName], income_tier: int) -> float:
	var total: float = 0.0
	for class_id: StringName in owned:
		var car: VehicleClassData = vehicle(class_id)
		if car != null:
			total += per_minute(car, income_tier)
	return total


static func per_minute(car: VehicleClassData, income_tier: int) -> float:
	return car.paid_px_per_sec * car.pay_multiplier * CONFIG.base_pay_rate_per_px * float(income_tier) * 60.0


static func money(amount: float) -> String:
	return "$%.1f" % amount if amount < 10.0 else "$%d" % roundi(amount)


static func stats_text(upgrade: UpgradeData) -> String:
	var car: VehicleClassData = vehicle(class_of(upgrade))
	var previous: VehicleClassData = vehicle(previous_class(upgrade))
	if car == null or previous == null:
		return ""
	var lines: Array[String] = ["Compared with %s:" % previous.display_name]
	for label: String in STATS:
		var change: float = float(car.get(STATS[label])) / float(previous.get(STATS[label])) - 1.0
		if roundi(change * 100.0) != 0:
			lines.append("%s %+d%%" % [label, roundi(change * 100.0)])
	return "\n".join(lines)

