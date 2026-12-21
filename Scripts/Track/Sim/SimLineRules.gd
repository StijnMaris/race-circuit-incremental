class_name SimLineRules
extends RefCounted

const BEND_SMOOTHING: float = 1.5
const BEND_SMOOTHING_RADIUS: int = 4
const BEND_RATE_MIN_DEG: float = 1.2
const STRAIGHT_SEARCH: int = 30
const CORNER_ANGLE_MIN_DEG: float = 40.0
const CORNER_MERGE_GAP: int = 3
const SIDE_SAMPLE_RADIUS: int = 3
const PEAK_RADIUS: int = 3
const SECOND_APEX_DIP: float = 0.55
const SECOND_APEX_SPACING: int = 8
const LATE_APEX_BASE: float = 0.08
const LATE_APEX_STRAIGHT: float = 0.12
const STRAIGHT_FULL: int = 40
const TURN_IN_LEAD: int = 3
const TURN_IN_LEAD_SHARE: float = 0.25
const EXIT_LAG: int = 4
const EXIT_LAG_SHARE: float = 0.4
const LINK_GAP: int = 10
const SPLIT_EXIT_MIN: int = 12
const PIN_PULL: float = 30.0
const PIN_NEIGHBOUR_SHARE: float = 0.4

var sim: RaceSimulator


func _init(owner: RaceSimulator) -> void:
	sim = owner


func corner_pins() -> Array[PackedFloat32Array]:
	var count: int = sim.slices.size()
	var targets := PackedFloat32Array()
	targets.resize(count)
	var pulls := PackedFloat32Array()
	pulls.resize(count)
	var turn: PackedFloat32Array = _turn_per_slice()
	var rate: PackedFloat32Array = _smoothed(turn)
	var start: int = _straightest_start(rate)
	var corners: Array[Dictionary] = _find_corners(turn, rate, start)
	_plan_corners(corners, rate, start)
	for pin in _place_pins(corners):
		_apply_pin(posmod(start + pin.x, count), float(pin.y), targets, pulls)
	return [targets, pulls]


func _turn_per_slice() -> PackedFloat32Array:
	var count: int = sim.slices.size()
	var headings := PackedFloat32Array()
	headings.resize(count)
	for i in range(count):
		headings[i] = (sim.slices[(i + 1) % count].center_pos - sim.slices[i].center_pos).angle()
	var turn := PackedFloat32Array()
	turn.resize(count)
	for i in range(count):
		turn[i] = wrapf(headings[i] - headings[posmod(i - 1, count)], -PI, PI)
	return turn


func _smoothed(values: PackedFloat32Array) -> PackedFloat32Array:
	var count: int = values.size()
	var result := PackedFloat32Array()
	result.resize(count)
	for i in range(count):
		var total: float = 0.0
		var weight_sum: float = 0.0
		for k in range(-BEND_SMOOTHING_RADIUS, BEND_SMOOTHING_RADIUS + 1):
			var weight: float = exp(-float(k * k) / (2.0 * BEND_SMOOTHING * BEND_SMOOTHING))
			total += weight * values[posmod(i + k, count)]
			weight_sum += weight
		result[i] = total / weight_sum
	return result


func _straightest_start(rate: PackedFloat32Array) -> int:
	var count: int = rate.size()
	var limit: float = deg_to_rad(BEND_RATE_MIN_DEG)
	var best_index: int = 0
	var best_score: int = -1
	for i in range(count):
		var score: int = 0
		for k in range(STRAIGHT_SEARCH):
			if absf(rate[(i + k) % count]) < limit:
				score += 1
		if score > best_score:
			best_score = score
			best_index = i
	return best_index


func _find_corners(turn: PackedFloat32Array, rate: PackedFloat32Array, start: int) -> Array[Dictionary]:
	var count: int = rate.size()
	var limit: float = deg_to_rad(BEND_RATE_MIN_DEG)
	var runs: Array[Dictionary] = []
	var current: Dictionary = {}
	for j in range(count):
		var value: float = rate[(start + j) % count]
		if absf(value) < limit:
			continue
		var direction: int = 1 if value > 0.0 else -1
		if not current.is_empty() and current["dir"] == direction and j - int(current["end"]) <= CORNER_MERGE_GAP + 1:
			current["end"] = j
			continue
		if not current.is_empty():
			runs.append(current)
		current = {"dir": direction, "start": j, "end": j}
	if not current.is_empty():
		runs.append(current)
	var corners: Array[Dictionary] = []
	for run in runs:
		var angle: float = 0.0
		for j in range(int(run["start"]), int(run["end"]) + 1):
			angle += turn[(start + j) % count]
		if absf(angle) < deg_to_rad(CORNER_ANGLE_MIN_DEG):
			continue
		run["side"] = _inside_side((start + (int(run["start"]) + int(run["end"])) / 2) % count)
		corners.append(run)
	return corners


func _inside_side(slice_index: int) -> int:
	var count: int = sim.slices.size()
	var bend := Vector2.ZERO
	for k in range(-SIDE_SAMPLE_RADIUS, SIDE_SAMPLE_RADIUS + 1):
		var before: Vector2 = sim.slices[posmod(slice_index + k - 1, count)].center_pos
		var here: Vector2 = sim.slices[posmod(slice_index + k, count)].center_pos
		var after: Vector2 = sim.slices[posmod(slice_index + k + 1, count)].center_pos
		bend += before + after - 2.0 * here
	return 1 if bend.dot(sim.slices[slice_index].normal) > 0.0 else -1


func _plan_corners(corners: Array[Dictionary], rate: PackedFloat32Array, start: int) -> void:
	var count: int = rate.size()
	for corner_index in range(corners.size()):
		var corner: Dictionary = corners[corner_index]
		var next_corner: Dictionary = corners[(corner_index + 1) % corners.size()]
		var first: int = int(corner["start"])
		var last: int = int(corner["end"])
		var length: int = last - first + 1
		var straight_after: int = posmod(int(next_corner["start"]) - last, count)
		var apexes: Array[int] = _two_peak_apexes(first, last, rate, start)
		if apexes.size() < 2:
			apexes = [_late_apex(first, last, straight_after, rate, start)]
		apexes.sort()
		corner["apexes"] = apexes
		corner["turn_in"] = first - TURN_IN_LEAD - int(TURN_IN_LEAD_SHARE * float(length))
		corner["exit"] = last + EXIT_LAG + int(EXIT_LAG_SHARE * float(length))


func _two_peak_apexes(first: int, last: int, rate: PackedFloat32Array, start: int) -> Array[int]:
	var count: int = rate.size()
	var peaks: Array[int] = []
	for j in range(first, last + 1):
		var magnitude: float = absf(rate[(start + j) % count])
		var is_peak: bool = true
		for m in range(maxi(first, j - PEAK_RADIUS), mini(last, j + PEAK_RADIUS) + 1):
			if absf(rate[(start + m) % count]) > magnitude:
				is_peak = false
				break
		if is_peak:
			peaks.append(j)
	peaks.sort_custom(func(a: int, b: int) -> bool: return absf(rate[(start + a) % count]) > absf(rate[(start + b) % count]))
	var apexes: Array[int] = []
	for j in peaks:
		var accepted: bool = true
		for other in apexes:
			var low: int = mini(other, j)
			var high: int = maxi(other, j)
			var dip: float = INF
			for m in range(low, high + 1):
				dip = minf(dip, absf(rate[(start + m) % count]))
			var weaker: float = minf(absf(rate[(start + other) % count]), absf(rate[(start + j) % count]))
			if high - low < SECOND_APEX_SPACING or dip > SECOND_APEX_DIP * weaker:
				accepted = false
		if accepted:
			apexes.append(j)
		if apexes.size() == 2:
			break
	return apexes


func _late_apex(first: int, last: int, straight_after: int, rate: PackedFloat32Array, start: int) -> int:
	var count: int = rate.size()
	var weighted: float = 0.0
	var weight_sum: float = 0.0
	for j in range(first, last + 1):
		var magnitude: float = absf(rate[(start + j) % count])
		weighted += float(j) * magnitude
		weight_sum += magnitude
	var length: float = float(last - first + 1)
	var late: float = LATE_APEX_BASE + LATE_APEX_STRAIGHT * minf(1.0, float(straight_after) / float(STRAIGHT_FULL))
	return roundi(weighted / maxf(weight_sum, 0.000001) + late * length)


func _place_pins(corners: Array[Dictionary]) -> Array[Vector2i]:
	var pins: Array[Vector2i] = []
	for corner_index in range(corners.size()):
		var corner: Dictionary = corners[corner_index]
		var side: int = int(corner["side"])
		var apexes: Array[int] = corner["apexes"]
		var has_previous: bool = corner_index > 0
		var has_next: bool = corner_index + 1 < corners.size()
		var linked_before: bool = has_previous and int(corner["turn_in"]) - int(corners[corner_index - 1]["exit"]) < LINK_GAP
		var linked_after: bool = has_next and int(corners[corner_index + 1]["turn_in"]) - int(corner["exit"]) < LINK_GAP
		if not linked_before:
			pins.append(Vector2i(int(corner["turn_in"]), -side))
		for apex in apexes:
			pins.append(Vector2i(apex, side))
		if not linked_after:
			pins.append(Vector2i(int(corner["exit"]), -side))
		elif int(corners[corner_index + 1]["side"]) == side:
			var next_apexes: Array[int] = corners[corner_index + 1]["apexes"]
			if next_apexes[0] - apexes[-1] >= SPLIT_EXIT_MIN:
				pins.append(Vector2i((apexes[-1] + next_apexes[0]) / 2, -side))
	pins.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	return pins


func _apply_pin(slice_index: int, side: float, targets: PackedFloat32Array, pulls: PackedFloat32Array) -> void:
	var count: int = sim.slices.size()
	for offset in range(-1, 2):
		var target_index: int = posmod(slice_index + offset, count)
		var strength: float = PIN_PULL * (1.0 if offset == 0 else PIN_NEIGHBOUR_SHARE)
		if strength > pulls[target_index]:
			pulls[target_index] = strength
			targets[target_index] = sim.slices[target_index].get_line_v(side)
