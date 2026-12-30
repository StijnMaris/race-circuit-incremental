class_name SimDefense
extends RefCounted

const GuideState = GameEnums.GuideState

const START_MIN_GAP: float = 30.0
const START_MAX_GAP: float = 200.0
const RELEASE_GAP: float = 240.0
const MIN_SPEED_ADVANTAGE: float = -0.05
const PACE_SAMPLES: int = 5
const PACE_SAMPLE_SPACING: float = 100.0
const FREEZE_GAP: float = 12.0
const SHIFT_SPEED: float = 40.0
const CORNER_SEVERITY_MIN: float = 0.008
const CORNER_LEAD_MIN: float = 60.0
const CORNER_LEAD_MAX: float = 220.0
const DOOR_CLOSED_MARGIN: float = 2.0
const MIN_SHIFT_WIDTHS: float = 0.4

var sim: RaceSimulator
var enabled: bool = true
var _duels: Dictionary = {}
var _cooldowns: Dictionary = {}
var _pace_serial: int = 0
var _pace_cache_open: bool = false
var _lap_length: float = 0.0
var _slice_spacing: float = 10.0
var _target_speeds := PackedFloat64Array()
var _fallback_config := ConfigData.new()


func _init(owner: RaceSimulator) -> void:
	sim = owner


func cache_track() -> void:
	_lap_length = sim.lap_length
	_slice_spacing = sim.slice_spacing
	_target_speeds.resize(sim.slices.size())
	for index in range(sim.slices.size()):
		_target_speeds[index] = sim.slices[index].target_speed


func update(ordered: Array[Kart]) -> void:
	_tick_cooldowns()
	if enabled and _config().defense_enabled:
		for attacker in ordered:
			_try_start(attacker)
	for leader: Kart in _duels.keys():
		_step_duel(leader)


func clear() -> void:
	_duels.clear()
	_cooldowns.clear()
	sim._defense_offsets.clear()


func forget_kart(kart: Kart) -> void:
	_drop(kart)
	_cooldowns.erase(kart)
	for leader: Kart in _duels.keys():
		if _duels[leader]["attacker"] == kart:
			_drop(leader)


func attacker_of(leader: Kart) -> Kart:
	return _duels[leader]["attacker"] if _duels.has(leader) else null


func speed_advantage(attacker: Kart, leader: Kart) -> float:
	var closing_advantage: float = attacker.velocity.length() / maxf(leader.velocity.length(), 1.0) - 1.0
	return maxf(pace_advantage(attacker, leader), closing_advantage)


func open_pace_cache() -> void:
	_pace_serial += 1
	_pace_cache_open = true


func close_pace_cache() -> void:
	_pace_cache_open = false


func pace_advantage(attacker: Kart, leader: Kart) -> float:
	if not _pace_cache_open:
		return _time_ahead(leader, leader) / _time_ahead(attacker, leader) - 1.0
	var leader_id: int = leader.get_instance_id()
	if attacker.pace_serial == _pace_serial and attacker.pace_leader_id == leader_id:
		return attacker.pace_value
	if leader.own_time_serial != _pace_serial:
		leader.own_time_ahead = _time_ahead(leader, leader)
		leader.own_time_serial = _pace_serial
	attacker.pace_value = leader.own_time_ahead / _time_ahead(attacker, leader) - 1.0
	attacker.pace_leader_id = leader_id
	attacker.pace_serial = _pace_serial
	return attacker.pace_value


func _config() -> ConfigData:
	return sim.config_data if sim.config_data != null else _fallback_config


func _time_ahead(kart: Kart, leader: Kart) -> float:
	if not _pace_cache_open:
		sim._guide.refresh_step_cache(kart)
	var fuel_factor: float = kart.step_fuel_factor
	var tyre_factor: float = kart.step_tyre_factor
	var form: float = kart.form_factor
	var boost: float = kart.boost_multiplier
	var top_speed: float = kart.step_top_speed * form * boost
	var grip_scale: float = kart.step_grip_scale
	var corner_factor: float = kart.corner_speed_factor
	var confidence: float = kart.corner_confidence
	var origin: float = leader.distance_along_track
	var seconds: float = 0.0
	if _target_speeds.is_empty() or _lap_length <= 0.0:
		return PACE_SAMPLES * PACE_SAMPLE_SPACING / maxf(top_speed * fuel_factor * tyre_factor, 1.0)
	for sample in range(1, PACE_SAMPLES + 1):
		var index: int = int(fposmod(origin + float(sample) * PACE_SAMPLE_SPACING, _lap_length) / _slice_spacing) % _target_speeds.size()
		var pace: float = minf(top_speed, _target_speeds[index] * grip_scale * corner_factor * confidence * form * boost)
		seconds += PACE_SAMPLE_SPACING / maxf(pace * fuel_factor * tyre_factor, 1.0)
	return seconds


func _tick_cooldowns() -> void:
	for leader: Kart in _cooldowns.keys():
		_cooldowns[leader] = float(_cooldowns[leader]) - RaceSimulator.FIXED_DT
		if float(_cooldowns[leader]) <= 0.0:
			_cooldowns.erase(leader)


func _try_start(attacker: Kart) -> void:
	if attacker == null or attacker.state != GuideState.PASS_SETUP or attacker.chosen_pass_side == 0.0:
		return
	var leader: Kart = attacker.pass_target if is_instance_valid(attacker.pass_target) else null
	if leader == null or _duels.has(leader) or _cooldowns.has(leader) or not _can_defend(leader):
		return
	var gap: float = sim._overtaking._body_gap_ahead(attacker, leader)
	if gap < START_MIN_GAP or gap > START_MAX_GAP:
		return
	if not _is_approaching_corner(leader):
		return
	var advantage: float = speed_advantage(attacker, leader)
	if advantage < MIN_SPEED_ADVANTAGE or advantage > _config().defense_max_speed_advantage:
		return
	var side: float = attacker.chosen_pass_side
	var needed: float = _closing_shift(leader, attacker, side)
	if needed > _config().defense_max_shift:
		return
	var shift: float = _fitting_shift(leader, attacker, side, needed)
	if absf(shift) < sim._kart_width(leader) * MIN_SHIFT_WIDTHS or _is_shift_blocked(leader, attacker, shift):
		return
	_cooldowns[leader] = _config().defense_cooldown
	if sim.random.unit() >= leader.defensive_tendency:
		return
	_duels[leader] = {"attacker": attacker, "side": side, "travelled": 0.0, "holding": true, "reached_corner": false, "amount": absf(shift)}


func _step_duel(leader: Kart) -> void:
	var duel: Dictionary = _duels[leader]
	if not _can_defend(leader):
		_drop(leader)
		return
	_cooldowns[leader] = _config().defense_cooldown
	var attacker: Kart = duel["attacker"]
	var offset: float = float(sim._defense_offsets.get(leader, 0.0))
	duel["travelled"] = float(duel["travelled"]) + leader.velocity.length() * RaceSimulator.FIXED_DT
	var in_corner: bool = _is_corner_at(leader, 0.0)
	if in_corner:
		duel["reached_corner"] = true
	var has_left_corner: bool = bool(duel["reached_corner"]) and not in_corner
	if has_left_corner or not _is_still_attacking(attacker, leader) or float(duel["travelled"]) >= _config().defense_hold_distance:
		duel["holding"] = false
	if _is_alongside(attacker, leader):
		return
	var target: float = 0.0
	if bool(duel["holding"]):
		duel["amount"] = clampf(_closing_shift(leader, attacker, float(duel["side"])), float(duel["amount"]), _config().defense_max_shift)
		target = _fitting_shift(leader, attacker, float(duel["side"]), float(duel["amount"]))
	if _is_shift_blocked(leader, attacker, target):
		return
	offset = move_toward(offset, target, SHIFT_SPEED * RaceSimulator.FIXED_DT)
	if not bool(duel["holding"]) and is_zero_approx(offset):
		_drop(leader)
		return
	sim._defense_offsets[leader] = offset


func _drop(leader: Kart) -> void:
	_duels.erase(leader)
	sim._defense_offsets.erase(leader)


func _can_defend(leader: Kart) -> bool:
	return leader.state == GuideState.CRUISE or leader.state == GuideState.FOLLOW


func _is_corner_at(leader: Kart, distance_ahead: float) -> bool:
	var slice: TrackSlice = sim._slice_at_offset(leader, distance_ahead)
	return slice != null and slice.corner_severity >= CORNER_SEVERITY_MIN


func _is_approaching_corner(leader: Kart) -> bool:
	if _is_corner_at(leader, 0.0):
		return false
	var lead: float = clampf(leader.velocity.length() * _config().defense_corner_lead_seconds, CORNER_LEAD_MIN, CORNER_LEAD_MAX)
	var distance: float = sim.slice_spacing
	while distance <= lead:
		if _is_corner_at(leader, distance):
			return true
		distance += sim.slice_spacing
	return false


func _is_still_attacking(attacker: Kart, leader: Kart) -> bool:
	return attacker.pass_target == leader and sim._overtaking._body_gap_ahead(attacker, leader) <= RELEASE_GAP


func _is_alongside(attacker: Kart, leader: Kart) -> bool:
	return sim._overtaking._body_gap_ahead(attacker, leader) < FREEZE_GAP and sim._overtaking._body_gap_ahead(leader, attacker) < FREEZE_GAP


func _line_v(leader: Kart) -> float:
	if leader.state == GuideState.FOLLOW and is_instance_valid(leader.pass_target):
		return leader.pass_target.lateral_offset
	return sim.cruise_line_v(leader, leader.distance_along_track)


func _closing_shift(leader: Kart, attacker: Kart, side: float) -> float:
	var slice: TrackSlice = sim.get_slice_at_distance(leader.distance_along_track)
	if slice == null:
		return 0.0
	var bounds: Vector2 = sim._overtaking._pass_lane_bounds(slice, attacker)
	var covered_edge: float = bounds.y if side > 0.0 else bounds.x
	return absf(covered_edge - _line_v(leader)) - sim._overtaking._pass_clearance(attacker, leader) + DOOR_CLOSED_MARGIN


func _fitting_shift(leader: Kart, attacker: Kart, side: float, amount: float) -> float:
	var slice: TrackSlice = sim.get_slice_at_distance(leader.distance_along_track)
	if slice == null:
		return 0.0
	var bounds: Vector2 = sim._overtaking._pass_lane_bounds(slice, attacker)
	var open_edge: float = bounds.x if side > 0.0 else bounds.y
	var line_v: float = _line_v(leader)
	var covering_v: float = clampf(line_v + side * amount, slice.usable_min_v, slice.usable_max_v)
	if absf(covering_v - open_edge) < sim._overtaking._pass_clearance(attacker, leader) + RaceSimulator.PASS_LANE_SLACK:
		return 0.0
	return side * maxf((covering_v - line_v) * side, 0.0)


func _is_shift_blocked(leader: Kart, attacker: Kart, shift: float) -> bool:
	var target_v: float = _line_v(leader) + shift
	for other in sim.get_nearby_karts(leader, 5):
		if other == null or other == leader or other == attacker or other.elevation_layer != leader.elevation_layer:
			continue
		if _is_alongside(other, leader) and absf(other.body_lateral_offset - target_v) < sim._overtaking._pass_clearance(other, leader):
			return true
	return false
