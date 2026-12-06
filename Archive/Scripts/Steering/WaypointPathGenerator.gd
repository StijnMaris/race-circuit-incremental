class_name WaypointPathGenerator

const SAMPLES_PER_SEGMENT: int = 8

static func Generate(waypoints: PackedVector2Array) -> Curve2D:
	var curve := Curve2D.new()
	if waypoints.size() < 2:
		return curve
	var samples := SampleCatmullRom(waypoints, SAMPLES_PER_SEGMENT)
	for i in range(samples.size()):
		var previous: Vector2 = samples[i - 1] if i > 0 else samples[0]
		var next: Vector2 = samples[i + 1] if i < samples.size() - 1 else samples[samples.size() - 1]
		var radius: float = 8.0
		var in_direction: Vector2 = (samples[i] - previous).normalized()
		var out_direction: Vector2 = (next - samples[i]).normalized()
		curve.add_point(samples[i], samples[i] - (in_direction * radius), samples[i] + (out_direction * radius))
	return curve

static func SampleCatmullRom(waypoints: PackedVector2Array, samplesPerSegment: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	if waypoints.size() < 2:
		return result
	for i in range(waypoints.size() - 1):
		var p0: Vector2 = waypoints[i - 1] if i > 0 else waypoints[0]
		var p1: Vector2 = waypoints[i]
		var p2: Vector2 = waypoints[i + 1]
		var p3: Vector2 = waypoints[i + 2] if i + 2 < waypoints.size() else waypoints[waypoints.size() - 1]
		for j in range(samplesPerSegment):
			var t: float = float(j) / float(samplesPerSegment)
			var t2 := t * t
			var t3 := t2 * t
			var pt := (p1 * 2.0) + ((p2 - p0) * t) + ((p0 * 2.0 - p1 * 5.0 + p2 * 4.0 - p3) * t2) + (((-p0) + (p1 * 3.0) + (-(p2 * 3.0)) + (p3 * 1.0)) * t3)
			pt = pt * 0.5
			result.append(pt)
	result.append(waypoints[waypoints.size() - 1])
	return result
