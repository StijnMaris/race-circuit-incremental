class_name CircuitGenerator extends RefCounted

const FAST_ESSES: int = 0
const STRAIGHT_CHICANE: int = 1
const HAIRPIN_COMPLEX: int = 2
const DOUBLE_APEX_CAROUSEL: int = 3
const SWEEPER_BEND: int = 4
const COMPLEX_NAMES: Array = ["FAST_ESSES", "STRAIGHT_CHICANE", "HAIRPIN_COMPLEX", "DOUBLE_APEX_CAROUSEL", "SWEEPER_BEND"]

const CONTROL_COUNT: int = 36
const CENTER: Vector2 = Vector2(576.0, 324.0)
const BASE_RX: float = 450.0
const BASE_RY: float = 210.0
const MIN_GLOBAL_SCALE: float = 0.85
const MAX_GLOBAL_SCALE: float = 1.0
const MAX_RADIUS_MULTIPLIER: float = 1.05
const MIN_RADIUS_MULTIPLIER: float = 0.35
const MAX_HARMONIC_AMPLITUDE: float = 0.03
const MIN_COMPLEX_COUNT: int = 4
const MAX_COMPLEX_COUNT: int = 7
const MIN_SECTOR_WEIGHT: float = 0.7
const MAX_SECTOR_WEIGHT: float = 1.3

const MIN_WIDTH: float = 28.0
const MAX_WIDTH: float = 34.0
const MAX_ATTEMPTS: int = 8
const ATTEMPT_SEED_STEP: int = 1013

const VALIDATION_SLICE_SPACING: float = 10.0
const MIN_LAP_LENGTH: float = 800.0
const VALIDATION_BOUNDS: Rect2 = Rect2(-40.0, -40.0, 1232.0, 728.0)
const SELF_OVERLAP_MIN_INDEX_GAP: int = 12
const MIN_CENTER_SEPARATION: float = 52.0
const MAX_ABS_CURVATURE: float = 0.035


## Returns {"curve": Curve2D, "width_left": float, "width_right": float,
## "seed": int, "valid": bool}. "seed" echoes the requested seed_val;
## the same seed always reproduces the same circuit. Attempt 0 uses
## seed_val, later attempts seed_val + attempt * ATTEMPT_SEED_STEP; if
## none validates, the last circuit is returned with "valid": false. The
## curve is never null on any path.
static func generate_circuit(seed_val: int) -> Dictionary:
	var last_result: Dictionary = {"curve": Curve2D.new(), "width_left": 30.0, "width_right": 30.0, "seed": seed_val, "valid": false}
	for attempt in range(MAX_ATTEMPTS):
		var attempt_seed: int = seed_val + attempt * ATTEMPT_SEED_STEP
		var result: Dictionary = _generate_attempt(attempt_seed)
		result["seed"] = seed_val
		var circuit_curve: Curve2D = result["curve"] as Curve2D
		var width_left: float = float(result["width_left"])
		var width_right: float = float(result["width_right"])
		result["valid"] = _validate(circuit_curve, width_left, width_right)
		last_result = result
		if bool(result["valid"]):
			return result
	return last_result


static func _generate_attempt(attempt_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = attempt_seed

	var global_scale: float = rng.randf_range(MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)

	var complex_count: int = rng.randi_range(MIN_COMPLEX_COUNT, MAX_COMPLEX_COUNT)
	var weights: Array[float] = []
	weights.resize(complex_count)
	var total_weight: float = 0.0
	for complex_index in range(complex_count):
		var weight: float = rng.randf_range(MIN_SECTOR_WEIGHT, MAX_SECTOR_WEIGHT)
		weights[complex_index] = weight
		total_weight += weight
	var boundaries: Array[float] = []
	boundaries.resize(complex_count + 1)
	boundaries[0] = 0.0
	var cumulative: float = 0.0
	for complex_index in range(complex_count):
		cumulative += weights[complex_index]
		boundaries[complex_index + 1] = TAU * cumulative / total_weight
	boundaries[complex_count] = TAU
	var sector_types: Array[int] = []
	sector_types.resize(complex_count)
	for complex_index in range(complex_count):
		sector_types[complex_index] = rng.randi_range(0, COMPLEX_NAMES.size() - 1)

	var amplitude_1: float = rng.randf_range(0.0, MAX_HARMONIC_AMPLITUDE)
	var phase_1: float = rng.randf_range(0.0, TAU)
	var amplitude_2: float = rng.randf_range(0.0, MAX_HARMONIC_AMPLITUDE)
	var phase_2: float = rng.randf_range(0.0, TAU)

	var points: Array[Vector2] = []
	points.resize(CONTROL_COUNT)
	for control_point_index in range(CONTROL_COUNT):
		var theta: float = TAU * float(control_point_index) / float(CONTROL_COUNT)
		var profile: float = _profile_at(theta, boundaries, sector_types)
		var harmonic: float = 1.0 + amplitude_1 * sin(theta * 2.0 + phase_1) + amplitude_2 * sin(theta * 3.0 + phase_2)
		var radius_mult: float = clampf(global_scale * profile * harmonic, MIN_RADIUS_MULTIPLIER, MAX_RADIUS_MULTIPLIER)
		var ellipse_point: Vector2 = Vector2(cos(theta) * BASE_RX, sin(theta) * BASE_RY)
		points[control_point_index] = CENTER + ellipse_point * radius_mult

	var width_left: float = rng.randf_range(MIN_WIDTH, MAX_WIDTH)
	var width_right: float = rng.randf_range(MIN_WIDTH, MAX_WIDTH)
	var curve: Curve2D = _build_closed_curve(points)
	return {"curve": curve, "width_left": width_left, "width_right": width_right, "seed": attempt_seed, "valid": false}


static func _build_closed_curve(points: Array[Vector2]) -> Curve2D:
	var curve := Curve2D.new()
	var count: int = points.size()
	if count == 0:
		return curve
	for control_point_index in range(count):
		var prev_point: Vector2 = points[(control_point_index - 1 + count) % count]
		var next_point: Vector2 = points[(control_point_index + 1) % count]
		var tangent: Vector2 = (next_point - prev_point) / 6.0
		curve.add_point(points[control_point_index], -tangent, tangent)
	curve.add_point(points[0])
	return curve


static func _profile_at(theta: float, boundaries: Array[float], sector_types: Array[int]) -> float:
	var wrapped_theta: float = fposmod(theta, TAU)
	var sector_count: int = sector_types.size()
	for sector_index in range(sector_count):
		var start_theta: float = boundaries[sector_index]
		var end_theta: float = boundaries[sector_index + 1]
		if wrapped_theta < end_theta or sector_index == sector_count - 1:
			var span: float = end_theta - start_theta
			var sector_progress: float = 0.0
			if span > 0.0:
				sector_progress = clampf((wrapped_theta - start_theta) / span, 0.0, 1.0)
			return _complex_profile(sector_types[sector_index], sector_progress)
	return 1.0


static func _complex_profile(complex_type: int, sector_progress: float) -> float:
	var clamped_sector_progress: float = clampf(sector_progress, 0.0, 1.0)
	if complex_type == FAST_ESSES:
		return 1.0 + 0.07 * sin(clamped_sector_progress * TAU * 1.5)
	elif complex_type == STRAIGHT_CHICANE:
		var chicane_value: float = 1.0 + 0.02 * smoothstep(0.0, 0.15, clamped_sector_progress)
		var chicane_dip: float = smoothstep(0.45, 0.60, clamped_sector_progress) * (1.0 - smoothstep(0.70, 0.85, clamped_sector_progress))
		chicane_value = lerpf(chicane_value, 0.86, chicane_dip)
		chicane_value = lerpf(chicane_value, 1.0, smoothstep(0.85, 1.0, clamped_sector_progress))
		return chicane_value
	elif complex_type == HAIRPIN_COMPLEX:
		var hairpin_dip: float = smoothstep(0.25, 0.50, clamped_sector_progress) * (1.0 - smoothstep(0.50, 0.75, clamped_sector_progress))
		return lerpf(1.0, 0.72, hairpin_dip)
	elif complex_type == DOUBLE_APEX_CAROUSEL:
		var carousel_dip: float = smoothstep(0.15, 0.45, clamped_sector_progress) * (1.0 - smoothstep(0.55, 0.85, clamped_sector_progress))
		return lerpf(1.0, 0.85, carousel_dip)
	elif complex_type == SWEEPER_BEND:
		var sweeper_dip: float = smoothstep(0.10, 0.40, clamped_sector_progress) * (1.0 - smoothstep(0.60, 0.90, clamped_sector_progress))
		return lerpf(1.0, 0.92, sweeper_dip)
	return 1.0


static func _validate(circuit_curve: Curve2D, width_left: float, width_right: float) -> bool:
	if circuit_curve == null:
		return false
	if width_left <= 0.0 or width_right <= 0.0:
		return false
	var built: Dictionary = CircuitBuilder.build_from_curve(circuit_curve, VALIDATION_SLICE_SPACING, width_left, width_right, Transform2D.IDENTITY, false, false)
	if not built.has("slices") or not built.has("lap_length"):
		return false
	var raw_slices: Array = built["slices"] as Array
	if raw_slices.is_empty():
		return false
	var lap_length: float = float(built["lap_length"])
	if lap_length <= MIN_LAP_LENGTH:
		return false

	var centers: Array[Vector2] = []
	centers.resize(raw_slices.size())
	var layers: Array[int] = []
	layers.resize(raw_slices.size())
	for slice_index in range(raw_slices.size()):
		var slice: TrackSlice = raw_slices[slice_index] as TrackSlice
		if slice == null:
			return false
		var center_pos: Vector2 = slice.center_pos
		if is_nan(center_pos.x) or is_inf(center_pos.x) or is_nan(center_pos.y) or is_inf(center_pos.y):
			return false
		if not VALIDATION_BOUNDS.has_point(center_pos):
			return false
		if not (slice.usable_min_v < 0.0 and slice.usable_max_v > 0.0):
			return false
		if absf(slice.curvature) > MAX_ABS_CURVATURE:
			return false
		centers[slice_index] = center_pos
		layers[slice_index] = slice.elevation_layer

	var slice_count: int = centers.size()
	var min_separation_sq: float = MIN_CENTER_SEPARATION * MIN_CENTER_SEPARATION
	for slice_index in range(slice_count):
		for neighbor_slice_index in range(slice_index + 1, slice_count):
			if layers[slice_index] != layers[neighbor_slice_index]:
				continue
			var index_gap: int = neighbor_slice_index - slice_index
			var wrapped_gap: int = mini(index_gap, slice_count - index_gap)
			if wrapped_gap <= SELF_OVERLAP_MIN_INDEX_GAP:
				continue
			if centers[slice_index].distance_squared_to(centers[neighbor_slice_index]) < min_separation_sq:
				return false
	return true
