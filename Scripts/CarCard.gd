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


static func earnings_text(upgrade: UpgradeData, income_tier: int) -> String:
	var car: VehicleClassData = vehicle(class_of(upgrade))
	if car == null:
		return ""
	var text: String = "Each earns about %s/min" % _money_per_minute(car, income_tier)
	var previous: VehicleClassData = vehicle(previous_class(upgrade))
	if previous != null:
		text += " (%s: %s)" % [previous.display_name, _money_per_minute(previous, income_tier)]
	return text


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


static func _money_per_minute(car: VehicleClassData, income_tier: int) -> String:
	var amount: float = car.paid_px_per_sec * car.pay_multiplier * CONFIG.base_pay_rate_per_px * float(income_tier) * 60.0
	return "$%.1f" % amount if amount < 10.0 else "$%d" % roundi(amount)
