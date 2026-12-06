class_name ProceduralTrackRenderer extends Node2D

# Session 5.2 procedural track renderer.
# Renders purely from TrackSlice data (the same slices data that the
# Mugello-built slices feed the simulator), with no Curve2D knowledge:
# runoff, asphalt, kerbs, the pit strip and the start/finish checker
# are all derived from slice edge and frame values.
# z_index 0 with z_as_relative false keeps this under the karts
# (z_index 2) and under the debug drawer (z_index 100).

var slices: Array[TrackSlice] = []
var pit_lane_offset: float = 54.0
var pit_merge_distance: float = 180.0


func _ready() -> void:
	z_index = 0
	z_as_relative = false


func set_circuit_data(new_slices: Array[TrackSlice], new_pit_lane_offset: float, new_pit_merge_distance: float) -> void:
	slices.clear()
	for slice in new_slices:
		if slice != null:
			slices.append(slice)
	pit_lane_offset = new_pit_lane_offset
	pit_merge_distance = new_pit_merge_distance
	queue_redraw()


func clear_circuit() -> void:
	slices.clear()
	queue_redraw()


func _draw() -> void:
	if slices.size() < 2:
		return

	# 1. Runoff background rect, then the wider runoff ribbon.
	# Ribbons are drawn as thick per-segment lines, NOT one big
	# polygon: on a tight bend the inner edge points can fold back
	# on themselves, which makes the whole polygon self-intersecting
	# and draw_colored_polygon rejects it ("triangulation failed").
	# Segment lines overlap gracefully instead. Line endpoints are
	# offset by (width_right - width_left) / 2 along the normal so a
	# centered thick line spans exactly [-width_left, +width_right]
	# even when the two half-widths differ.
	draw_rect(Rect2(-50, -50, 1252, 748), Color(0.20, 0.26, 0.16))
	for slice_index in range(slices.size()):
		var runoff_from: TrackSlice = slices[slice_index]
		var runoff_to: TrackSlice = slices[(slice_index + 1) % slices.size()]
		if runoff_from == null or runoff_to == null:
			continue
		var runoff_from_pos: Vector2 = runoff_from.center_pos + runoff_from.normal * ((runoff_from.width_right - runoff_from.width_left) * 0.5)
		var runoff_to_pos: Vector2 = runoff_to.center_pos + runoff_to.normal * ((runoff_to.width_right - runoff_to.width_left) * 0.5)
		var runoff_color: Color = Color(0.35, 0.32, 0.22)
		draw_line(runoff_from_pos, runoff_to_pos, runoff_color, runoff_from.width_left + runoff_from.width_right + 40.0)
		draw_circle(runoff_from_pos, (runoff_from.width_left + runoff_from.width_right + 40.0) * 0.5, runoff_color)

	# 2. Asphalt ribbon, same thick-line technique.
	for slice_index in range(slices.size()):
		var asphalt_from: TrackSlice = slices[slice_index]
		var asphalt_to: TrackSlice = slices[(slice_index + 1) % slices.size()]
		if asphalt_from == null or asphalt_to == null:
			continue
		var asphalt_from_pos: Vector2 = asphalt_from.center_pos + asphalt_from.normal * ((asphalt_from.width_right - asphalt_from.width_left) * 0.5)
		var asphalt_to_pos: Vector2 = asphalt_to.center_pos + asphalt_to.normal * ((asphalt_to.width_right - asphalt_to.width_left) * 0.5)
		var asphalt_color: Color = Color(0.23, 0.23, 0.25)
		draw_line(asphalt_from_pos, asphalt_to_pos, asphalt_color, asphalt_from.width_left + asphalt_from.width_right)
		draw_circle(asphalt_from_pos, (asphalt_from.width_left + asphalt_from.width_right) * 0.5, asphalt_color)

	# 3. Kerbs on both edges, alternating colour every 3 slices.
	# In GDScript 4, int / int is int division, so (slice_index / 3) is the
	# 3-slice block index and % 2 picks the colour for that block.
	var kerb_red := Color(0.85, 0.2, 0.2)
	var kerb_white := Color(0.9, 0.9, 0.9)
	for slice_index in range(slices.size()):
		var next_i: int = (slice_index + 1) % slices.size()
		var from_slice: TrackSlice = slices[slice_index]
		var to_slice: TrackSlice = slices[next_i]
		if from_slice == null or to_slice == null:
			continue
		var kerb_color: Color = kerb_red if (slice_index / 3) % 2 == 0 else kerb_white
		draw_line(from_slice.edge_left_pos, to_slice.edge_left_pos, kerb_color, 5.0)
		draw_line(from_slice.edge_right_pos, to_slice.edge_right_pos, kerb_color, 5.0)

	# 4. Pit lane strip from distance_along_track=0 to pit_merge_distance, on the right side.
	# The segment starting at slice slice_index is drawn only while that slice
	# is within the merge zone, so the wrap segment from the last
	# slice (distance_along_track near lap_length) back to slice 0 is never drawn, while
	# the 0 -> 1 segment at distance_along_track=0 is.
	var pit_outer_offset: float = pit_lane_offset + 12.0
	for slice_index in range(slices.size()):
		var pit_from_slice: TrackSlice = slices[slice_index]
		if pit_from_slice == null or pit_from_slice.distance_along_track > pit_merge_distance:
			continue
		var pit_to_slice: TrackSlice = slices[(slice_index + 1) % slices.size()]
		if pit_to_slice == null:
			continue
		# Thick line instead of a filled quad: in a tight bend the
		# adjacent normals converge and a quad can fold into a bowtie,
		# which draw_colored_polygon refuses to triangulate.
		var pit_strip_width: float = pit_outer_offset - pit_from_slice.width_right
		var pit_mid_from: Vector2 = pit_from_slice.get_world_pos(pit_from_slice.width_right + pit_strip_width * 0.5)
		var pit_mid_to: Vector2 = pit_to_slice.get_world_pos(pit_to_slice.width_right + pit_strip_width * 0.5)
		draw_line(pit_mid_from, pit_mid_to, Color(0.32, 0.32, 0.34), pit_strip_width)
		draw_line(pit_from_slice.get_world_pos(pit_lane_offset), pit_to_slice.get_world_pos(pit_lane_offset), Color(0.95, 0.8, 0.2), 2.0)

	# 5. Start/finish checker across slice[0]: 8 columns across the
	# track width, 2 strips along the forward offset from -6 to +6.
	var start_slice: TrackSlice = slices[0]
	if start_slice != null:
		var column_count: int = 8
		var row_count: int = 2
		for column_index in range(column_count):
			var offset_from: float = lerpf(-start_slice.width_left, start_slice.width_right, float(column_index) / float(column_count))
			var offset_to: float = lerpf(-start_slice.width_left, start_slice.width_right, float(column_index + 1) / float(column_count))
			for row_index in range(row_count):
				var forward_offset_from: float = lerpf(-6.0, 6.0, float(row_index) / float(row_count))
				var forward_offset_to: float = lerpf(-6.0, 6.0, float(row_index + 1) / float(row_count))
				var checker_quad := PackedVector2Array([
					start_slice.get_world_pos(offset_from) + start_slice.forward * forward_offset_from,
					start_slice.get_world_pos(offset_to) + start_slice.forward * forward_offset_from,
					start_slice.get_world_pos(offset_to) + start_slice.forward * forward_offset_to,
					start_slice.get_world_pos(offset_from) + start_slice.forward * forward_offset_to,
				])
				var checker_color: Color = Color.BLACK if (row_index + column_index) % 2 == 0 else Color.WHITE
				draw_colored_polygon(checker_quad, checker_color)
