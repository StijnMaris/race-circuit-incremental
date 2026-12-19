# Archive: three-path cruise lane rules copied verbatim from Scripts/Track/RaceSimulator.gd.
# Archive date: 2026-12-19
# Superseded by the minimum-curvature shared racing line
# (RaceSimulator._build_racing_line / cruise_line_v) - not called by live code.
# Why: builder APEX zones are only 1-6 slices long, so these rules kept karts
# on the outside lane for almost every bend (measured 2026-12-19: 0 of 72
# Mugello APEX slices on the inside once blended into a continuous line), and
# the visible body only followed ~30% of the lane offsets.
# Source ranges copied verbatim: constants (RaceSimulator.gd lines 175-196)
# and functions (lines 1415-1690). Archive scaffolding only: the extends line
# and the stand-in vars below, so the copy parses on its own.
extends RefCounted

const CORNER_CURVATURE_EPSILON: float = 0.001
const LATERAL_SPEED: float = 200.0
var slices: Array[TrackSlice] = []
var slice_spacing: float = 10.0


func _slice_index_at_distance(_distance_along_track: float) -> int:
	return 0

const CRUISE_CORNER_LOOKAHEAD_DISTANCE: float = 320.0
# EXIT keeps the inside cruise lane until the slice severity falls
# below this fraction of the current bend run's peak severity; only
# then does the lane switch outside. The peak is taken over the
# bend run (contiguous same-sign non-straight slices) rather than a
# +/-10 slice window: a weak bend next to a stronger one used to
# inherit the neighbour's peak and release early. See
# _cruise_lane_index.
const CRUISE_EXIT_SWITCH_SEVERITY_FRACTION: float = 0.5
# Corner-complex gap: when the straight between two opposite bends
# is at most this long (previous bend end to next bend start), the
# complex holds the previous corner's outside side through the
# straight and the next bend's entry/apex - that side equals the
# next bend's inside, so the kart flows through on one side and
# crosses once on the exit. See _cruise_lane_index.
const CRUISE_COMPLEX_GAP_DISTANCE: float = 40.0
# Apex crossing lead aim: the lane switches to the inside early
# enough that the slide (path separation / LATERAL_SPEED) finishes
# about this far into the bend run's first APEX zone island. 0.5
# aims at that island's midpoint; 0.0 would finish exactly at its
# start. See _cruise_apex_lead_distance.
const CRUISE_APEX_LEAD_AIM_FRACTION: float = 0.5


## Cruise lane index (0, 1, or 2): outside-inside-outside per bend
## run. Bends are contiguous runs of non-straight, same-sign slices
## that contain at least one builder APEX slice; runs with no APEX
## (tiny near-straight wiggles above the straight threshold) are
## ignored for lane choice so they cannot make the kart weave. Per
## significant run:
## - before the run's first APEX slice: outside (wide entry), or
##   this bend's inside when a short opposite complex precedes it
##   (the esse holds one side); switches to the inside once the
##   remaining distance to the first APEX slice is within the dynamic
##   crossing lead (see _cruise_apex_lead_distance) so the lateral
##   slide finishes inside that first APEX zone;
## - from the first to the last APEX slice of the run: inside;
## - past the last APEX slice: release to the exit lane immediately
##   (wide exit). Esse complexes hold inside for flow; see below.
##   (The old severity hold kept karts hugging the apex on exits
##   where there was room to go wide.)
##   * same-sign next bend within CRUISE_CORNER_LOOKAHEAD_DISTANCE:
##     unwind to outside, then cross inside again when the next
##     bend's own apex lead is reached;
##   * opposite next bend within the gap distance
##     (CRUISE_COMPLEX_GAP_DISTANCE): cross to the next bend's inside
##     (= this bend's outside) and hold it through the complex;
##   * opposite next bend farther away: stay on this bend's inside,
##     which is already the next bend's outside, until the next
##     bend's apex lead is reached;
##   * no bend in lookahead: unwind to this bend's outside.
## On a straight (or insignificant wiggle): next significant bend
## inside lookahead -> its outside, unless a previous opposite bend
## within the complex gap holds its own outside (= next inside); else
## the previous bend's outside while it is still inside lookahead (so
## medium straights never dip outside->centre->outside between
## same-side bends); else the centre (1). The lookup wraps
## around the lap, so the start/finish seam is safe.
## Only depends on the slice, so _build_racing_line evaluates it once
## per slice when a circuit loads.
func _cruise_lane_index_at(current_index: int) -> int:
	if slices.is_empty():
		return 1
	current_index = posmod(current_index, slices.size())
	var spacing: float = slice_spacing if slice_spacing > 0.0 else 10.0
	var current_slice: TrackSlice = slices[current_index]
	if _is_bend_slice(current_slice):
		var run: Dictionary = _bend_run_info(current_index)
		if bool(run["has_apex"]):
			return _cruise_lane_in_bend(current_index, spacing, run)
	return _cruise_lane_on_straight(current_index, spacing)


## True when the slice belongs to a bend: non-straight zone and
## curvature above the bend epsilon, so its curvature sign is
## meaningful. See _bend_run_info.
func _is_bend_slice(slice: TrackSlice) -> bool:
	return slice != null and slice.corner_zone != int(GameEnums.CornerZone.STRAIGHT) and absf(slice.curvature) > CORNER_CURVATURE_EPSILON


## Lane choice while the kart is inside a significant bend run. See
## _cruise_lane_index for the rule summary.
func _cruise_lane_in_bend(current_index: int, spacing: float, run: Dictionary) -> int:
	var inside_lane: int = int(run["inside_lane"])
	var outside_lane: int = 2 - inside_lane
	# Zone-based racing line: ENTRY -> outside (wide approach),
	# APEX -> inside, EXIT -> outside (wide exit), except in a short
	# esse complex where holding inside flows into the next bend.
	var _n: int = slices.size()
	var cur_slice: TrackSlice = slices[posmod(current_index, _n)]
	var zone: int = int(cur_slice.corner_zone)
	if zone == int(GameEnums.CornerZone.APEX):
		return inside_lane
	if zone == int(GameEnums.CornerZone.EXIT):
		# Esse flow: if an opposite bend starts within the complex
		# gap, hold inside (= next bend's outside) to avoid a cross.
		var max_steps: int = int(ceilf((CRUISE_COMPLEX_GAP_DISTANCE + spacing) / spacing)) + 1
		var next_info: Dictionary = _scan_bend_from_offset(current_index, 0, 1, max_steps)
		var next_found: bool = bool(next_info["found"]) and float(int(next_info["offset"])) * spacing <= CRUISE_COMPLEX_GAP_DISTANCE
		if next_found and int(next_info["lane"]) == inside_lane:
			return inside_lane
	return outside_lane


## Lane choice on a straight slice (or an insignificant wiggle):
## next bend within the lookahead is approached on its outside (or
## held on the previous bend's outside for a short opposite complex);
## with no bend in reach, the previous bend's outside is held while it
## is still within the lookahead before falling back to the
## centre/preferred lane.
func _cruise_lane_on_straight(current_index: int, spacing: float) -> int:
	var max_steps: int = int(ceilf(maxf(CRUISE_CORNER_LOOKAHEAD_DISTANCE, CRUISE_COMPLEX_GAP_DISTANCE + spacing) / spacing)) + 1
	pass
	var next_info: Dictionary = _scan_bend_from_offset(current_index, 0, 1, max_steps)
	var prev_info: Dictionary = _scan_bend_from_offset(current_index, 0, -1, max_steps)
	var next_found: bool = bool(next_info["found"]) and float(int(next_info["offset"])) * spacing <= CRUISE_CORNER_LOOKAHEAD_DISTANCE
	var prev_found: bool = bool(prev_info["found"]) and float(-int(prev_info["offset"])) * spacing <= CRUISE_CORNER_LOOKAHEAD_DISTANCE
	if next_found:
		var next_lane: int = int(next_info["lane"])
		if prev_found:
			var prev_lane: int = int(prev_info["lane"])
			var gap: float = float(int(next_info["offset"]) - int(prev_info["offset"]) - 1) * spacing
			if prev_lane != next_lane and gap <= CRUISE_COMPLEX_GAP_DISTANCE:
				return prev_lane
		return next_lane
	if prev_found:
		return int(prev_info["lane"])
	return 1


## Geometry of the bend run containing slice_index: walks back and
## forward over contiguous non-straight, same-sign slices, finds the
## run's peak severity, the first/last builder APEX slices in the
## run, the length of the first contiguous APEX island, and the first
## offset after the last APEX slice where severity drops below
## CRUISE_EXIT_SWITCH_SEVERITY_FRACTION of the run's peak (the
## monotonic release point; end_offset + 1 when it never drops).
## Offsets are relative to slice_index. Returns {"valid", "has_apex",
## "sign", "inside_lane", "start_offset", "end_offset", "peak",
## "apex_start_offset", "apex_end_offset", "first_apex_length",
## "release_offset"}. See _cruise_lane_index.
func _bend_run_info(slice_index: int) -> Dictionary:
	var result: Dictionary = {"valid": false, "has_apex": false, "sign": 0.0, "inside_lane": 1, "start_offset": 0, "end_offset": 0, "peak": 0.0, "apex_start_offset": 0, "apex_end_offset": 0, "first_apex_length": 0, "release_offset": 0}
	var n: int = slices.size()
	if n == 0:
		return result
	var first_slice: TrackSlice = slices[posmod(slice_index, n)]
	if not _is_bend_slice(first_slice):
		return result
	var sign_val: float = signf(first_slice.curvature)
	var back: int = 0
	while back < n - 1:
		var prev_slice: TrackSlice = slices[posmod(slice_index - back - 1, n)]
		if not _is_bend_slice(prev_slice) or signf(prev_slice.curvature) != sign_val:
			break
		back += 1
	var forward: int = 0
	while forward < n - 1:
		var next_slice: TrackSlice = slices[posmod(slice_index + forward + 1, n)]
		if not _is_bend_slice(next_slice) or signf(next_slice.curvature) != sign_val:
			break
		forward += 1
	var start_off: int = -back
	var end_off: int = forward
	var peak: float = 0.0
	for off in range(start_off, end_off + 1):
		var slice: TrackSlice = slices[posmod(slice_index + off, n)]
		peak = maxf(peak, slice.corner_severity)
	var found_apex: bool = false
	var apex_start: int = 0
	var first_apex_end: int = 0
	var apex_end: int = 0
	for off in range(start_off, end_off + 1):
		var slice: TrackSlice = slices[posmod(slice_index + off, n)]
		if slice.corner_zone == int(GameEnums.CornerZone.APEX):
			if not found_apex:
				apex_start = off
				first_apex_end = off
				found_apex = true
			elif off == first_apex_end + 1:
				first_apex_end = off
			apex_end = off
	if not found_apex:
		result["valid"] = true
		result["sign"] = sign_val
		result["inside_lane"] = 2 if sign_val > 0.0 else 0
		result["start_offset"] = start_off
		result["end_offset"] = end_off
		result["peak"] = peak
		return result
	var release_offset: int = end_off + 1
	for off in range(apex_end + 1, end_off + 1):
		var slice: TrackSlice = slices[posmod(slice_index + off, n)]
		if slice.corner_severity < peak * CRUISE_EXIT_SWITCH_SEVERITY_FRACTION:
			release_offset = off
			break
	return {
		"valid": true,
		"has_apex": true,
		"sign": sign_val,
		"inside_lane": 2 if sign_val > 0.0 else 0,
		"start_offset": start_off,
		"end_offset": end_off,
		"peak": peak,
		"apex_start_offset": apex_start,
		"apex_end_offset": apex_end,
		"first_apex_length": first_apex_end - apex_start + 1,
		"release_offset": release_offset,
	}


## True when the bend run containing the kart is immediately preceded
## (within CRUISE_COMPLEX_GAP_DISTANCE straight px, or contiguously)
## by an opposite-sign bend. The held side is this bend's inside lane
## (equal to the previous bend's outside lane).
func _is_opposite_complex_before(current_index: int, run_start: int, inside_lane: int, spacing: float) -> bool:
	var max_steps: int = int(ceilf(CRUISE_COMPLEX_GAP_DISTANCE / spacing)) + 2
	var prev_info: Dictionary = _scan_bend_from_offset(current_index, run_start, -1, max_steps)
	if not bool(prev_info["found"]):
		return false
	if int(prev_info["lane"]) != inside_lane:
		return false
	return float(int(prev_info["steps"]) - 1) * spacing <= CRUISE_COMPLEX_GAP_DISTANCE


## Dynamic lead distance (px before the first APEX slice starts) that
## makes the lateral slide onto the inside path finish
## CRUISE_APEX_LEAD_AIM_FRACTION of the first APEX island in: slide
## travel = path separation * guide_speed / LATERAL_SPEED, minus the
## aimed part of that island's length. Uses the apex-start slice's
## path separation so it adapts to Mugello ~22 px and generated
## ~36 px.
func _cruise_apex_lead_distance(kart: Kart, current_index: int, run: Dictionary, spacing: float) -> float:
	var apex_start: int = int(run["apex_start_offset"])
	var apex_slice: TrackSlice = slices[posmod(current_index + apex_start, slices.size())]
	return _cruise_apex_lead_for_slice(kart, apex_slice, int(run["first_apex_length"]), spacing)


## Lead distance for the next bend (apex offsets in next_run are
## relative to next_bend_index, not the kart).
func _cruise_apex_lead_for_next(kart: Kart, next_bend_index: int, next_run: Dictionary, spacing: float) -> float:
	var apex_start: int = int(next_run["apex_start_offset"])
	var apex_slice: TrackSlice = slices[posmod(next_bend_index + apex_start, slices.size())]
	return _cruise_apex_lead_for_slice(kart, apex_slice, int(next_run["first_apex_length"]), spacing)


## Shared lead calculation for _cruise_apex_lead_distance and
## _cruise_apex_lead_for_next.
func _cruise_apex_lead_for_slice(kart: Kart, apex_slice: TrackSlice, apex_slice_count: int, spacing: float) -> float:
	if apex_slice == null or kart == null:
		return 0.0
	var inside_lane: int = 2 if apex_slice.curvature > 0.0 else 0
	var separation: float = absf(apex_slice.get_path_v(inside_lane) - apex_slice.get_path_v(2 - inside_lane))
	var speed: float = maxf(kart.guide_speed, 0.0)
	var slide_travel: float = separation * speed / LATERAL_SPEED if LATERAL_SPEED > 0.0 else 0.0
	var apex_length_px: float = float(apex_slice_count) * spacing
	return maxf(slide_travel - apex_length_px * CRUISE_APEX_LEAD_AIM_FRACTION, 0.0)


## First significant bend slice (a bend run containing at least one
## builder APEX slice; runs without one are skipped whole) in one
## direction from current_index, starting just past base_offset
## (base_offset = 0 on a straight, or the run's start/end offset
## inside a bend) and scanning at most max_steps slices. Returns
## {"found", "lane" (that bend's outside path: 0 for positive
## curvature, 2 for negative), "offset" (signed offset from
## current_index), "steps" (steps taken from base_offset), "gap_px"
## (straight px between base_offset and the found bend slice)}.
## See _cruise_lane_index.
func _scan_bend_from_offset(current_index: int, base_offset: int, direction: int, max_steps: int) -> Dictionary:
	var result: Dictionary = {"found": false, "lane": 1, "offset": 0, "steps": 0, "gap_px": 0.0}
	var n: int = slices.size()
	if n == 0 or max_steps <= 0:
		return result
	var spacing: float = slice_spacing if slice_spacing > 0.0 else 10.0
	var step: int = 1
	while step <= max_steps:
		var offset: int = base_offset + direction * step
		var slice: TrackSlice = slices[posmod(current_index + offset, n)]
		if not _is_bend_slice(slice):
			step += 1
			continue
		var candidate_index: int = posmod(current_index + offset, n)
		var run: Dictionary = _bend_run_info(candidate_index)
		if not bool(run["has_apex"]):
			if direction > 0:
				step += int(run["end_offset"]) + 1
			else:
				step += -int(run["start_offset"]) + 1
			continue
		return {
			"found": true,
			"lane": 0 if slice.curvature > 0.0 else 2,
			"offset": offset,
			"steps": step,
			"gap_px": float(step - 1) * spacing,
		}
	return result
