extends Node

const CARD_SIZE := Vector2(216, 244)
const CARD_SPACE: float = 8.0
const ROPE_HALF_WIDTH: float = 6.0
const MAX_PRINTED_HITS: int = 10
const FIRST_VIEW := Vector2(1352, 980)

var _failures: int = 0
var _positions: Dictionary = {}
var _by_id: Dictionary = {}


func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("TREE LAYOUT WATCHDOG TIMEOUT")
		get_tree().quit(1)
	)
	call_deferred("_run")


func _run() -> void:
	var upgrades: Array[UpgradeData] = (load("res://Resources/UpgradeDatabase.tres") as UpgradeDatabase).upgrades
	_positions = UpgradeTreeLayout.compute(upgrades)
	for upgrade in upgrades:
		_by_id[String(upgrade.saveID)] = upgrade
	_check("every upgrade has a place", _positions.size() == upgrades.size())
	_check("the same upgrades give the same places", _positions == UpgradeTreeLayout.compute(upgrades))
	_check("no upgrade is missing from the map", UpgradeTreeLayout.unplaced(upgrades).is_empty())
	_test_cards_and_ropes(_positions)
	_test_shape()
	_test_parts_stay_with_their_car(upgrades)
	_test_new_car(upgrades)
	print("TREE LAYOUT DONE cards=%d failures=%d" % [upgrades.size(), _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_shape() -> void:
	var centre: Vector2 = _place("BasePayStep")
	var left: float = 0.0
	var right: float = 0.0
	for place: Vector2 in _positions.values():
		left = maxf(left, centre.x - place.x)
		right = maxf(right, place.x - centre.x)
	_check("left and right are equally wide: %d and %d" % [left, right], is_equal_approx(left, right))
	_check("cars grow up", _place("BuyNextJunk").y < centre.y and _place("GPTrack").y < _place("ClubTrack").y)
	_check("money is left", _place("EcoSponsorStickers").x < centre.x)
	_check("drivers are right", _place("DriverSchool").x > centre.x)
	_check("pits are down", _place("PitFuelBay2").y > centre.y and _place("VenueCapacity12").y > centre.y)
	var view := Rect2(centre - FIRST_VIEW * 0.5, FIRST_VIEW)
	for save_id: String in ["BuyNextJunk", "EcoSponsorStickers", "DriverSchool", "PitFuelBay2", "PitTyreBay2", "VenueCapacity12"]:
		_check("%s is on screen when the garage opens" % save_id, view.encloses(_card_rect(_place(save_id))))


func _test_parts_stay_with_their_car(upgrades: Array[UpgradeData]) -> void:
	var cars: Dictionary = {}
	for upgrade in upgrades:
		if CarCard.class_of(upgrade) != &"":
			cars[CarCard.class_of(upgrade)] = upgrade
	for upgrade in upgrades:
		if not CarParts.is_part(upgrade):
			continue
		var away: Vector2 = (_positions[upgrade] - _positions[cars[UpgradeTreeLayout.group_key(upgrade)]]).abs()
		_check("%s is next to its car" % upgrade.saveID, away.x <= 2.0 * UpgradeTreeLayout.COLUMN_PITCH and away.y <= 2.0 * UpgradeTreeLayout.ROW_PITCH)


func _test_new_car(upgrades: Array[UpgradeData]) -> void:
	var car := (_by_id["BuyNextHypercar"] as UpgradeData).duplicate(true) as UpgradeData
	car.saveID = &"BuyNextMadeUp"
	car.effects[0].targetClassId = &"MadeUpCar"
	var with_car: Array[UpgradeData] = upgrades.duplicate()
	with_car.append(car)
	_check("a car without a place is reported", UpgradeTreeLayout.unplaced(with_car) == [car])
	var positions: Dictionary = UpgradeTreeLayout.compute(with_car)
	for other: UpgradeData in positions:
		_check("a car without a place does not cover %s" % other.saveID, other == car or not _card_rect(positions[car]).intersects(_card_rect(positions[other])))


func _test_cards_and_ropes(positions: Dictionary) -> void:
	var cards: Array = positions.keys()
	var overlaps: PackedStringArray = []
	for i in range(cards.size()):
		for j in range(i + 1, cards.size()):
			if _card_rect(positions[cards[i]]).grow(CARD_SPACE).intersects(_card_rect(positions[cards[j]]).grow(CARD_SPACE)):
				overlaps.append("%s + %s" % [cards[i].saveID, cards[j].saveID])
	var names: PackedStringArray = []
	var ropes: Array[PackedVector2Array] = []
	var card_hits: PackedStringArray = []
	for unlocked: UpgradeData in cards:
		for needed: UpgradeData in unlocked.prerequisites:
			var rope: PackedVector2Array = [
				positions[needed] + UpgradeNode.edge_offset(positions[unlocked] - positions[needed]),
				positions[unlocked] + UpgradeNode.edge_offset(positions[needed] - positions[unlocked]),
			]
			var rope_name := "%s->%s" % [needed.saveID, unlocked.saveID]
			ropes.append(rope)
			names.append(rope_name)
			for card: UpgradeData in cards:
				var margin: float = -1.0 if card == needed or card == unlocked else ROPE_HALF_WIDTH
				if _segment_hits_rect(rope[0], rope[1], _card_rect(positions[card]).grow(margin)):
					card_hits.append("%s over %s" % [rope_name, card.saveID])
	var crossings: PackedStringArray = []
	for i in range(ropes.size()):
		for j in range(i + 1, ropes.size()):
			var a := ropes[i]
			var b := ropes[j]
			if a[0] != b[0] and a[0] != b[1] and a[1] != b[0] and a[1] != b[1] and _segments_intersect(a[0], a[1], b[0], b[1]):
				crossings.append("%s x %s" % [names[i], names[j]])
	_check_none("cards overlap", overlaps)
	_check_none("ropes run over cards", card_hits)
	_check_none("ropes cross", crossings)


func _place(save_id: String) -> Vector2:
	return _positions[_by_id[save_id]]


func _card_rect(centre: Vector2) -> Rect2:
	return Rect2(centre - CARD_SIZE * 0.5, CARD_SIZE)


func _check_none(label: String, hits: PackedStringArray) -> void:
	_check("%s %d times: %s" % [label, hits.size(), ", ".join(hits.slice(0, MAX_PRINTED_HITS))], hits.is_empty())


func _check(label: String, passed: bool) -> void:
	if not passed:
		_failures += 1
		print("TREE LAYOUT FAIL ", label)


func _segment_hits_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	if rect.has_point(a) or rect.has_point(b):
		return true
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in range(corners.size()):
		if _segments_intersect(a, b, corners[i], corners[(i + 1) % corners.size()]):
			return true
	return false


func _segments_intersect(a1: Vector2, b1: Vector2, a2: Vector2, b2: Vector2) -> bool:
	var d1: float = _cross(b1 - a1, a2 - a1)
	var d2: float = _cross(b1 - a1, b2 - a1)
	var d3: float = _cross(b2 - a2, a1 - a2)
	var d4: float = _cross(b2 - a2, b1 - a2)
	if d1 * d2 < 0.0 and d3 * d4 < 0.0:
		return true
	if d1 == 0.0 and _on_segment(a1, b1, a2):
		return true
	if d2 == 0.0 and _on_segment(a1, b1, b2):
		return true
	if d3 == 0.0 and _on_segment(a2, b2, a1):
		return true
	if d4 == 0.0 and _on_segment(a2, b2, b1):
		return true
	return false


func _cross(a: Vector2, b: Vector2) -> float:
	return a.x * b.y - a.y * b.x


func _on_segment(a: Vector2, b: Vector2, c: Vector2) -> bool:
	if c.x < minf(a.x, b.x) - 0.0001 or c.x > maxf(a.x, b.x) + 0.0001:
		return false
	if c.y < minf(a.y, b.y) - 0.0001 or c.y > maxf(a.y, b.y) + 0.0001:
		return false
	return true
