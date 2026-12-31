class_name CarParts
extends RefCounted

const GO_STATS: Array[GameEnums.AttributeType] = [GameEnums.AttributeType.CAR_SPEED, GameEnums.AttributeType.CAR_ACCELERATION]
const CORNER_STATS: Array[GameEnums.AttributeType] = [GameEnums.AttributeType.CAR_BRAKING, GameEnums.AttributeType.CAR_GRIP]
const RETIRED_KITS: Dictionary = {
	"Junk": &"JunkKart",
	"Rental": &"RentalKart",
	"Sport": &"SportKart",
	"MX5": &"MX5",
	"S2000": &"S2000",
	"GT4": &"GT4",
	"Formula4": &"Formula4",
	"Super": &"SuperKart",
	"GT3": &"GT3",
	"LMP2": &"LMP2",
	"Hypercar": &"Hypercar",
	"Formula2": &"Formula2",
	"MP4": &"MP4_4",
	"Formula1": &"Formula1",
}


static func is_part(upgrade: UpgradeData) -> bool:
	return not upgrade.tierNames.is_empty()


static func convert_kits(saved: Dictionary, upgrades: Array[UpgradeData]) -> Dictionary:
	var levels: Dictionary = saved.duplicate()
	for prefix: String in RETIRED_KITS:
		for is_corner: bool in [false, true]:
			var kit_id: String = prefix + ("Corner" if is_corner else "Power")
			var owned: bool = int(levels.get(kit_id, 0)) > 0
			levels.erase(kit_id)
			if owned:
				_grant_first_tiers(levels, upgrades, RETIRED_KITS[prefix], is_corner)
	return levels


static func _grant_first_tiers(levels: Dictionary, upgrades: Array[UpgradeData], class_id: StringName, is_corner: bool) -> void:
	for upgrade in upgrades:
		if not is_part(upgrade) or UpgradeTreeLayout.group_key(upgrade) != class_id:
			continue
		var is_corner_part: bool = _has_any(upgrade, CORNER_STATS)
		if is_corner_part == is_corner and (is_corner_part or _has_any(upgrade, GO_STATS)):
			var save_id := String(upgrade.saveID)
			levels[save_id] = maxi(int(levels.get(save_id, 0)), 1)


static func _has_any(upgrade: UpgradeData, stats: Array[GameEnums.AttributeType]) -> bool:
	return upgrade.effects.any(func(effect: UpgradeEffect) -> bool: return stats.has(effect.attributeType))


static func full_name(upgrade: UpgradeData) -> String:
	var car: VehicleClassData = CarCard.vehicle(UpgradeTreeLayout.group_key(upgrade)) if is_part(upgrade) else null
	return "%s %s" % [car.display_name, upgrade.displayName] if car != null else upgrade.displayName.trim_prefix("Buy ")


static func open_tier_bonuses(class_id: StringName, upgrades: Array[UpgradeData], levels: Dictionary) -> Array[float]:
	var bonuses: Array[float] = []
	for upgrade in upgrades:
		if is_part(upgrade) and UpgradeTreeLayout.group_key(upgrade) == class_id:
			for tier in range(int(levels.get(upgrade, 0)), upgrade.maxLevel):
				bonuses.append(_tier_stat_bonus(upgrade))
	bonuses.sort()
	bonuses.reverse()
	return bonuses


## `races_with` gets the class id and its total stat bonus. Returns 0 when no number of tiers is enough.
static func tiers_needed(class_id: StringName, upgrades: Array[UpgradeData], levels: Dictionary, races_with: Callable) -> int:
	var bonus: float = 0.0
	for upgrade in upgrades:
		if is_part(upgrade) and UpgradeTreeLayout.group_key(upgrade) == class_id:
			bonus += _tier_stat_bonus(upgrade) * int(levels.get(upgrade, 0))
	var open_tiers: Array[float] = open_tier_bonuses(class_id, upgrades, levels)
	for index in range(open_tiers.size()):
		bonus += open_tiers[index]
		if races_with.call(class_id, bonus):
			return index + 1
	return 0


static func _tier_stat_bonus(upgrade: UpgradeData) -> float:
	var stats: Array[GameEnums.AttributeType] = GO_STATS + CORNER_STATS
	var percent: float = 0.0
	for effect in upgrade.effects:
		if stats.has(effect.attributeType):
			percent += effect.valuePerLevel
	return percent / 100.0 / stats.size()
