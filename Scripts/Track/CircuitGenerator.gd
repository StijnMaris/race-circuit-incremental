class_name CircuitGenerator extends RefCounted

# Session 5.1 procedural circuit generator (Design Sections 2.1 and 2.6).
#
# Method: a parametric closed loop, which guarantees closure, smoothness
# and viewport bounds by construction (unlike stitching free-form local
# pieces, which can fail to join up):
# - 36 control points are sampled at uniform theta steps around an
#   ellipse centred on the viewport.
# - The angle range is divided into 4-7 contiguous "corner complex"
#   sectors with jittered boundaries. Each sector has a type whose
#   radius-multiplier profile (see _complex_profile) tightens or loosens
#   the loop locally: hairpins pull in deep, sweepers only dip gently.
# - A low-order harmonic wobble is added so the loop is an organic
#   non-ellipse shape rather than a plain oval.
# - The final multiplier is clamped to MAX_RADIUS_MULTIPLIER, and the
#   control points are connected with a closed Catmull-Rom spline
#   (relative Bezier handles of +/- (next - prev) / 6 with wrapped
#   indices, the standard Catmull-Rom to Bezier conversion; the idea
#   is recouped from WaypointPathGenerator.SampleCatmullRom and the
#   wrapped-index closure of SteeringTrack.CreateClosedCurve, but
#   Curve2D handles here are relative offsets as its API requires).
#
# Depends only on CircuitBuilder (for validation slices) and TrackSlice
# (the elements CircuitBuilder returns).

# --- Corner complex types (values are the sector type ids) ---
const FAST_ESSES: int = 0
const STRAIGHT_CHICANE: int = 1
const HAIRPIN_COMPLEX: int = 2
const DOUBLE_APEX_CAROUSEL: int = 3
const SWEEPER_BEND: int = 4
const COMPLEX_NAMES: Array = ["FAST_ESSES", "STRAIGHT_CHICANE", "HAIRPIN_COMPLEX", "DOUBLE_APEX_CAROUSEL", "SWEEPER_BEND"]

# --- Loop shape and viewport bounds (1152x648 with margins) ---
# Worst case x: 576 +/- 450 * 1.05 = 103.5 .. 1048.5.
# Worst case y: 324 +/- 210 * 1.05 = 103.5 .. 544.5.
const CONTROL_COUNT: int = 36
const CENTER: Vector2 = Vector2(576.0, 324.0)
const BASE_RX: float = 450.0
const BASE_RY: float = 210.0
const MIN_GLOBAL_SCALE: float = 0.85
const MAX_GLOBAL_SCALE: float = 1.0
const MAX_RADIUS_MULTIPLIER: float = 1.05
# The lowest multiplier the profiles below can produce is about
# 0.85 (global) * 0.72 (hairpin) * 0.94 (harmonic) = 0.58, so this
# floor only guards against degenerate values; it keeps points
# strictly on the positive-radius side of the centre.
const MIN_RADIUS_MULTIPLIER: float = 0.35
# Small cap so the harmonic wobble adds less curvature noise to the
# resampled centreline (sharper wobble made karts weave).
const MAX_HARMONIC_AMPLITUDE: float = 0.03
const MIN_COMPLEX_COUNT: int = 4
const MAX_COMPLEX_COUNT: int = 7
const MIN_SECTOR_WEIGHT: float = 0.7
const MAX_SECTOR_WEIGHT: float = 1.3

# --- Widths and generation retries ---
const MIN_WIDTH: float = 28.0
const MAX_WIDTH: float = 34.0
const MAX_ATTEMPTS: int = 8
const ATTEMPT_SEED_STEP: int = 1013

# --- Validation (Design Section 2.6) ---
const VALIDATION_SLICE_SPACING: float = 10.0
# A loop around a 1152x648 viewport (base ellipse radii 450x210,
# global scale 0.85-1.0, profiles averaging around 0.9) has a
# perimeter of roughly 1600-2100 px, so 800 px is a generous floor
# that still rejects collapsed or degenerate loops.
const MIN_LAP_LENGTH: float = 800.0
# Generous bounds: the generation clamp already keeps control points
# inside roughly (104, 104) .. (1048, 544); this rect only fails
# points that ended up well outside the viewport.
const VALIDATION_BOUNDS: Rect2 = Rect2(-40.0, -40.0, 1232.0, 728.0)
# Slice pairs farther apart than this along the loop whose centres
# come within MIN_CENTER_SEPARATION px are treated as the corridor
# overlapping itself (Section 2.6). Track half-widths are 28-34 px,
# so centres 52 px apart on the same elevation layer mean the
# asphalt ribbons themselves overlap.
const SELF_OVERLAP_MIN_INDEX_GAP: int = 12
const MIN_CENTER_SEPARATION: float = 52.0
# Reject any slice bending tighter than this (radius < ~28 px = a
# spline overshoot spike rather than a real corner).
const MAX_ABS_CURVATURE: float = 0.035


static func generate_circuit(seed_val: int) -> Dictionary:
	# Returns {"curve": Curve2D, "width_left": float, "width_right": float,
	# "seed": int, "valid": bool}. "seed" echoes the requested seed_val;
	# because generation is fully determined by that seed (including the
	# retry sequence below), the same seed always reproduces the same
	# circuit, curve included.
	#
	# Retry behaviour: attempt 0 uses seed_val directly. If validation
	# rejects it, attempts 1..MAX_ATTEMPTS-1 use
	# seed_val + attempt * ATTEMPT_SEED_STEP, and the first valid
	# circuit wins. If no attempt validates, the last generated circuit
	# is returned with "valid": false so the caller (Session 5.2 in
	# Track.gd) can decide whether to use it anyway, fall back to the
	# authored curve, or regenerate with a different seed. The curve
	# is never null on any path.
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

	# Corner-complex sectors: jittered weights normalised into
	# contiguous arcs that tile [0, TAU) exactly. The last boundary is
	# pinned to TAU so floating-point drift cannot leave a gap.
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

	# Low-order harmonic wobble (orders 2 and 3), amplitudes seeded in
	# [0, 0.03] each. Both are whole numbers of cycles over [0, TAU),
	# so the wobble is continuous across the theta = 0 seam.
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
	# Closed Catmull-Rom through the control points: for uniformly
	# spaced points the equivalent cubic Bezier handles are
	# +/- (next - prev) / 6 relative to each point, with indices
	# wrapped so the last point tangents correctly into the first.
	# A duplicate of points[0] with zero handles is appended at the
	# end to close the loop, matching Scenes/track.tscn. Note the
	# seam therefore arrives with a zero end-tangent (the closing
	# point's in-handle is zero); CircuitBuilder wraps its sampling
	# with posmod(lap_length), so no tail slice is created there.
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
	# Evaluate the corner-complex profile for one angle. boundaries has
	# sector_types.size() + 1 entries and tiles [0, TAU). A linear scan
	# is fine: at most 7 sectors per point.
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
	# Radius multiplier over one sector, sector_progress in [0, 1]. Every profile
	# returns 1.0 at both ends (the dips below are exactly 0 at the
	# edges, FAST_ESSES' sine ends at 0, and STRAIGHT_CHICANE raises
	# its 1.02 plateau only after sector_progress = 0 and fades back to 1.0 at the
	# end), so neighbouring sectors join with a continuous value; only
	# the slope can differ at a boundary, and the Catmull-Rom spline
	# through the sampled points smooths that out.
	var clamped_sector_progress: float = clampf(sector_progress, 0.0, 1.0)
	if complex_type == FAST_ESSES:
		# Flowing oscillation: 1.5 sine periods across the sector.
		return 1.0 + 0.07 * sin(clamped_sector_progress * TAU * 1.5)
	elif complex_type == STRAIGHT_CHICANE:
		# Long 1.02 plateau (the fast straight), then a quick dip to
		# 0.86 centred near sector_progress = 0.65 (the chicane flick at the end of
		# the straight), recovering before the sector ends.
		var chicane_value: float = 1.0 + 0.02 * smoothstep(0.0, 0.15, clamped_sector_progress)
		var chicane_dip: float = smoothstep(0.45, 0.60, clamped_sector_progress) * (1.0 - smoothstep(0.70, 0.85, clamped_sector_progress))
		chicane_value = lerpf(chicane_value, 0.86, chicane_dip)
		chicane_value = lerpf(chicane_value, 1.0, smoothstep(0.85, 1.0, clamped_sector_progress))
		return chicane_value
	elif complex_type == HAIRPIN_COMPLEX:
		# Deep dip to 0.72, centred at sector_progress = 0.5, smoothstepped in over
		# [0.25, 0.50] and back out over [0.50, 0.75].
		var hairpin_dip: float = smoothstep(0.25, 0.50, clamped_sector_progress) * (1.0 - smoothstep(0.50, 0.75, clamped_sector_progress))
		return lerpf(1.0, 0.72, hairpin_dip)
	elif complex_type == DOUBLE_APEX_CAROUSEL:
		# Broad dip to 0.85 centred at sector_progress = 0.5 with wide, gentle
		# shoulders (in over [0.15, 0.45], out over [0.55, 0.85]).
		var carousel_dip: float = smoothstep(0.15, 0.45, clamped_sector_progress) * (1.0 - smoothstep(0.55, 0.85, clamped_sector_progress))
		return lerpf(1.0, 0.85, carousel_dip)
	elif complex_type == SWEEPER_BEND:
		# Gentle dip to 0.92, wide and smooth (in over [0.10, 0.40],
		# out over [0.60, 0.90]): a medium-speed linking bend.
		var sweeper_dip: float = smoothstep(0.10, 0.40, clamped_sector_progress) * (1.0 - smoothstep(0.60, 0.90, clamped_sector_progress))
		return lerpf(1.0, 0.92, sweeper_dip)
	return 1.0


static func _validate(circuit_curve: Curve2D, width_left: float, width_right: float) -> bool:
	# Automated validation (Design Section 2.6): build real slices via
	# CircuitBuilder and reject the circuit if any check below fails.
	# Checks: non-empty slices, sane lap length, finite in-bounds
	# centres, no curvature spike above MAX_ABS_CURVATURE, non-inverted
	# usable bounds, and no self-overlap of the corridor on the same
	# elevation layer.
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
		# CircuitBuilder clamps usable bounds inside bends but always
		# keeps them straddling 0; verify anyway in case that changes.
		if not (slice.usable_min_v < 0.0 and slice.usable_max_v > 0.0):
			return false
		if absf(slice.curvature) > MAX_ABS_CURVATURE:
			return false
		centers[slice_index] = center_pos
		layers[slice_index] = slice.elevation_layer

	# Self-overlap: pairs whose distance along the loop (wrapped) is
	# more than SELF_OVERLAP_MIN_INDEX_GAP slices but whose centres
	# are closer than MIN_CENTER_SEPARATION px would merge their
	# corridors. CircuitBuilder produces elevation_layer 0 for every
	# slice today; pairs on different layers are skipped so a future
	# bridge crossover (Design Section 2.1) would not be rejected.
	# O(n^2) on roughly 180-210 slices is about 20k pairs, trivial.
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
