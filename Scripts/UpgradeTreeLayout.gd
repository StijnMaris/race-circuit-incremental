class_name UpgradeTreeLayout
extends RefCounted

const COLUMN_PITCH: float = 260.0
const ROW_PITCH: float = 325.0
const TREE_CENTER: Vector2 = Vector2(672.0, 576.0)
const SPARE_ROW: float = -5.0

const GROUP_PROGRESSION := ["JunkKart", "RentalKart", "SportKart", "MX5", "S2000", "GT4", "GT3", "LMP2", "Hypercar", "Formula4", "Formula2", "MP4_4", "Formula1", "SuperKart"]

## Cells are columns to the right and rows up from Better Base Pay.
const CAR_CELLS: Dictionary[StringName, Vector2] = {
	&"JunkKart": Vector2(0, 1),
	&"RentalKart": Vector2(0, 3),
	&"SportKart": Vector2(0, 5),
	&"Formula4": Vector2(0, 9),
	&"MX5": Vector2(-3, 7),
	&"S2000": Vector2(-5, 7),
	&"GT4": Vector2(-7, 7),
	&"SuperKart": Vector2(3, 7),
	&"GT3": Vector2(-3, 12),
	&"LMP2": Vector2(-5, 12),
	&"Hypercar": Vector2(-7, 12),
	&"Formula2": Vector2(3, 12),
	&"MP4_4": Vector2(5, 12),
	&"Formula1": Vector2(7, 12),
}
const SHARED_CELLS: Dictionary[StringName, Vector2] = {
	&"BasePayStep": Vector2(0, 0),
	&"ClubTrack": Vector2(0, 7),
	&"GPTrack": Vector2(0, 12),
	&"EcoSponsorStickers": Vector2(-2, 0),
	&"EcoOvertakeBonus": Vector2(-3, 1),
	&"EcoHighlightReel": Vector2(-4, 1),
	&"EcoTracksideBanners": Vector2(-3, 0),
	&"EcoTvDeal": Vector2(-4, 0),
	&"EcoTitleSponsor": Vector2(-5, 0),
	&"EcoWorldBroadcast": Vector2(-6, 0),
	&"EcoMerchandise": Vector2(-4, -1),
	&"EcoPitShop": Vector2(-2, -1),
	&"EcoTyreSupplier": Vector2(-3, -1),
	&"EcoFuelSupplier": Vector2(-3, -2),
	&"EcoPerfectStop": Vector2(-2, -2),
	&"DriverSchool": Vector2(2, 0),
	&"DriverFitness": Vector2(3, 1),
	&"DriverThrottle": Vector2(4, 1),
	&"DriverCornering": Vector2(5, 1),
	&"DriverBraking": Vector2(6, 1),
	&"DriverWeightTransfer": Vector2(3, 0),
	&"DriverTrailBraking": Vector2(4, 0),
	&"DriverAwareness": Vector2(5, 0),
	&"DriverRecovery": Vector2(6, 0),
	&"DriverProCoaching": Vector2(7, 0),
	&"DriverSlipstream": Vector2(3, -1),
	&"DriverOvertaking": Vector2(4, -1),
	&"DriverSlingshot": Vector2(5, -1),
	&"DriverTyres": Vector2(2, -1),
	&"DriverFuel": Vector2(2, -2),
	&"DriverPitLane": Vector2(2.5, -3),
	&"PitFuelBay2": Vector2(-1, -1),
	&"PitFuelSpeed": Vector2(-1, -2),
	&"PitFuelBay3": Vector2(-1.5, -3),
	&"PitMultiBay": Vector2(-0.5, -3),
	&"PitTyreBay2": Vector2(0, -1),
	&"PitTyreSpeed": Vector2(0, -2),
	&"PitTyreBay3": Vector2(0.5, -3),
	&"VenueCapacity12": Vector2(1, -1),
	&"VenueCapacity16": Vector2(1, -2),
	&"VenueCapacity20": Vector2(1.5, -3),
}


static func group_key(upgrade: UpgradeData) -> StringName:
	if upgrade == null:
		return &"Global"
	if upgrade.effects.is_empty():
		return &"Global"
	var first_effect: UpgradeEffect = upgrade.effects[0] as UpgradeEffect
	if first_effect == null:
		return &"Global"
	var id: StringName = first_effect.targetClassId
	if id == &"":
		return &"Global"
	return id


static func compute(upgrades: Array[UpgradeData]) -> Dictionary:
	var cells: Dictionary = _cells(upgrades)
	var spare: Array[UpgradeData] = unplaced(upgrades)
	for index in range(spare.size()):
		cells[spare[index]] = Vector2(index - floorf(spare.size() / 2.0), SPARE_ROW)
	var positions: Dictionary = {}
	for upgrade: UpgradeData in cells:
		positions[upgrade] = TREE_CENTER + cells[upgrade] * Vector2(COLUMN_PITCH, -ROW_PITCH)
	return positions


## Upgrades with no cell of their own. `compute` puts them in one row under the map so they stay buyable.
static func unplaced(upgrades: Array[UpgradeData]) -> Array[UpgradeData]:
	var cells: Dictionary = _cells(upgrades)
	return upgrades.filter(func(upgrade: UpgradeData) -> bool: return not cells.has(upgrade))


static func _cells(upgrades: Array[UpgradeData]) -> Dictionary:
	var cells: Dictionary = {}
	for upgrade in upgrades:
		var class_id: StringName = CarCard.class_of(upgrade)
		if SHARED_CELLS.has(upgrade.saveID):
			cells[upgrade] = SHARED_CELLS[upgrade.saveID]
		elif CAR_CELLS.has(class_id):
			cells[upgrade] = CAR_CELLS[class_id]
			_place_parts(upgrade, CAR_CELLS[class_id], upgrades, cells)
	return cells


static func _place_parts(car: UpgradeData, car_cell: Vector2, upgrades: Array[UpgradeData], cells: Dictionary) -> void:
	var outward: float = -1.0 if car_cell.x < 0.0 else 1.0
	var branches: Array[Vector2] = [Vector2.UP, Vector2.DOWN]
	if car_cell.x == 0.0:
		branches = [Vector2.LEFT, Vector2.RIGHT]
	for part in _parts_behind(car, upgrades):
		var next: Array[UpgradeData] = _parts_behind(part, upgrades)
		if next.is_empty():
			cells[part] = car_cell + Vector2(outward, 1.0)
		elif not branches.is_empty():
			var step: Vector2 = branches.pop_front() * Vector2(1.0, -1.0)
			cells[part] = car_cell + step
			cells[next[0]] = car_cell + step * 2.0


static func _parts_behind(needed: UpgradeData, upgrades: Array[UpgradeData]) -> Array[UpgradeData]:
	return upgrades.filter(func(upgrade: UpgradeData) -> bool: return CarParts.is_part(upgrade) and upgrade.prerequisites.has(needed))


static func _level_of(upgrade: UpgradeData, owned: Dictionary) -> int:
	if owned == null or not owned.has(upgrade):
		return 0
	var value = owned.get(upgrade, 0)
	if value is bool:
		return 1 if bool(value) else 0
	return int(value)


static func _is_owned(upgrade: UpgradeData, owned: Dictionary) -> bool:
	return _level_of(upgrade, owned) > 0


static func _is_unlocked(upgrade: UpgradeData, owned: Dictionary) -> bool:
	if upgrade == null:
		return false
	for prerequisite in upgrade.prerequisites:
		if not _is_owned(prerequisite, owned):
			return false
	return true


static func _steps_away(upgrade: UpgradeData, owned: Dictionary, seen: Dictionary = {}) -> int:
	if upgrade == null:
		return 99
	if seen == null:
		seen = {}
	if _is_owned(upgrade, owned) or _is_unlocked(upgrade, owned):
		return 0
	if seen.has(upgrade):
		return 99
	seen[upgrade] = true
	var best: int = 99
	for prerequisite in upgrade.prerequisites:
		best = mini(best, _steps_away(prerequisite, owned, seen))
	seen.erase(upgrade)
	return best + 1


static func tier_for_steps(steps: int) -> int:
	if steps <= 0:
		return 0
	if steps <= 1:
		return 2
	return 3
