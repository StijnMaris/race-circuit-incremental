class_name SimLineOptimiser
extends RefCounted

const CONTROL_SPACING: int = 4
const STEP_SIZES: Array[float] = [6.0, 3.0, 1.5, 0.75]
const SWEEPS_PER_STEP: int = 2

var sim: RaceSimulator
var _line_slices: Array[TrackSlice] = []
var _points: Array[Vector2] = []
var _raw_curvature: Array[float] = []
var _min_offsets: PackedFloat32Array = PackedFloat32Array()
var _max_offsets: PackedFloat32Array = PackedFloat32Array()


func _init(owner: RaceSimulator) -> void:
	sim = owner


func optimise(offsets: PackedFloat32Array) -> void:
	var count: int = offsets.size()
	_prepare(count)
	var control_indices: Array[int] = []
	for slice_index in range(0, count, CONTROL_SPACING):
		control_indices.append(slice_index)
	var best_time: float = lap_time(offsets)
	for step in STEP_SIZES:
		for _sweep in range(SWEEPS_PER_STEP):
			for control_index in control_indices:
				best_time = _try_control(offsets, control_indices, control_index, step, best_time)


func lap_time(offsets: PackedFloat32Array) -> float:
	var count: int = offsets.size()
	for i in range(count):
		var slice: TrackSlice = sim.slices[i]
		_points[i] = slice.center_pos + slice.normal * offsets[i]
		_line_slices[i].center_pos = _points[i]
	for i in range(count):
		var incoming: Vector2 = _points[i] - _points[(i - 1 + count) % count]
		var outgoing: Vector2 = _points[(i + 1) % count] - _points[i]
		var step: float = (incoming.length() + outgoing.length()) * 0.5
		_raw_curvature[i] = incoming.normalized().angle_to(outgoing.normalized()) / maxf(step, 0.001)
	var radius: int = CircuitBuilder.CURVATURE_SMOOTHING_RADIUS
	var window: float = float(2 * radius + 1)
	for i in range(count):
		var total: float = 0.0
		for offset in range(-radius, radius + 1):
			total += _raw_curvature[posmod(i + offset, count)]
		_line_slices[i].curvature = total / window
	CircuitBuilder._compute_speed_profile(_line_slices)
	var time: float = 0.0
	for i in range(count):
		var next_i: int = (i + 1) % count
		var speed: float = (_line_slices[i].target_speed + _line_slices[next_i].target_speed) * 0.5
		time += _points[i].distance_to(_points[next_i]) / speed
	return time


func _prepare(count: int) -> void:
	_line_slices.clear()
	_points.clear()
	_raw_curvature.clear()
	_min_offsets.resize(count)
	_max_offsets.resize(count)
	for i in range(count):
		_line_slices.append(TrackSlice.new())
		_points.append(Vector2.ZERO)
		_raw_curvature.append(0.0)
		var slice: TrackSlice = sim.slices[i]
		_min_offsets[i] = minf(slice.path_v[0], slice.path_v[2])
		_max_offsets[i] = maxf(slice.path_v[0], slice.path_v[2])


func _try_control(offsets: PackedFloat32Array, control_indices: Array[int], control_index: int, step: float, best_time: float) -> float:
	var count: int = offsets.size()
	var reach: int = CONTROL_SPACING
	var original: PackedFloat32Array = offsets.duplicate()
	var best_direction: float = 0.0
	var result_time: float = best_time
	for direction in [-1.0, 1.0]:
		var moved: bool = _shift_control(offsets, original, control_index, direction * step, reach, count)
		if not moved:
			continue
		var candidate_time: float = lap_time(offsets)
		if candidate_time < result_time - 0.000001:
			result_time = candidate_time
			best_direction = direction
		_restore(offsets, original, control_index, reach, count)
	if best_direction != 0.0:
		_shift_control(offsets, original, control_index, best_direction * step, reach, count)
	return result_time


func _shift_control(offsets: PackedFloat32Array, original: PackedFloat32Array, control_index: int, delta: float, reach: int, count: int) -> bool:
	var moved: bool = false
	for k in range(-reach + 1, reach):
		var slice_index: int = posmod(control_index + k, count)
		var tent: float = 1.0 - absf(float(k)) / float(reach)
		var target: float = clampf(original[slice_index] + delta * tent, _min_offsets[slice_index], _max_offsets[slice_index])
		if absf(target - original[slice_index]) > 0.0001:
			moved = true
		offsets[slice_index] = target
	return moved


func _restore(offsets: PackedFloat32Array, original: PackedFloat32Array, control_index: int, reach: int, count: int) -> void:
	for k in range(-reach + 1, reach):
		var slice_index: int = posmod(control_index + k, count)
		offsets[slice_index] = original[slice_index]
