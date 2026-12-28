extends Node

const NODE_BLOCK_RADIUS: float = 96.0
const CARD_SIZE := Vector2(216, 244)
const CARD_SPACE: float = 8.0
const ROPE_HALF_WIDTH: float = 6.0
const MAX_PRINTED_HITS: int = 30


func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void:
		print("TREE LAYOUT WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var db: UpgradeDatabase = load("res://Resources/UpgradeDatabase.tres") as UpgradeDatabase
	if db == null or db.upgrades == null:
		print("TREE LAYOUT ERROR: could not load UpgradeDatabase.tres")
		get_tree().quit()
		return

	var upgrades: Array = db.upgrades
	var positions: Dictionary = UpgradeTreeLayout.compute(upgrades)
	var rings_map: Dictionary = UpgradeTreeLayout.rings(upgrades)

	var node_list: Array = []
	for entry in upgrades:
		var upgrade := entry as UpgradeData
		if upgrade == null:
			continue
		if not positions.has(upgrade):
			continue
		node_list.append(upgrade)
	node_list.sort_custom(func(a, b):
		return String((a as UpgradeData).saveID) < String((b as UpgradeData).saveID)
	)
	for node in node_list:
		var u := node as UpgradeData
		var pos: Vector2 = positions[u] as Vector2
		var ring: int = int(rings_map.get(u, 0))
		var grp: StringName = UpgradeTreeLayout.group_key(u)
		print("TREE LAYOUT node=%s group=%s ring=%d x=%.1f y=%.1f" % [String(u.saveID), String(grp), ring, pos.x, pos.y])

	var pos_keys: Array = positions.keys()
	var min_pairwise: float = INF
	for i in range(pos_keys.size()):
		for j in range(i + 1, pos_keys.size()):
			var a: Vector2 = positions[pos_keys[i]] as Vector2
			var b: Vector2 = positions[pos_keys[j]] as Vector2
			var d: float = a.distance_to(b)
			if d < min_pairwise:
				min_pairwise = d
	print("TREE LAYOUT min_pairwise_distance=%.3f" % min_pairwise)

	var counts: Dictionary = {}
	for node in pos_keys:
		var r: int = int(rings_map.get(node, 0))
		counts[r] = int(counts.get(r, 0)) + 1
	var ring_keys: Array = counts.keys()
	ring_keys.sort()
	var rc_str: String = ""
	for idx in range(ring_keys.size()):
		if idx > 0:
			rc_str += " "
		rc_str += "ring%d=%d" % [int(ring_keys[idx]), int(counts[ring_keys[idx]])]
	print("TREE LAYOUT ring_counts=%s" % rc_str)

	var edges: Array = []
	var edge_set: Dictionary = {}
	for node in pos_keys:
		var u := node as UpgradeData
		for prereq in u.prerequisites:
			var p := prereq as UpgradeData
			if p == null:
				continue
			if not positions.has(p):
				continue
			var key: String = String(p.saveID) + "->" + String(u.saveID)
			if not edge_set.has(key):
				edge_set[key] = true
				edges.append([p, u])
	var base_pay: UpgradeData = null
	for entry in upgrades:
		var u := entry as UpgradeData
		if u != null and String(u.saveID) == "BasePayStep":
			base_pay = u
			break
	if base_pay != null and positions.has(base_pay):
		for entry in upgrades:
			var u := entry as UpgradeData
			if u == null:
				continue
			if u == base_pay:
				continue
			if not u.prerequisites.is_empty():
				continue
			if not positions.has(u):
				continue
			var key: String = String(base_pay.saveID) + "->" + String(u.saveID)
			if not edge_set.has(key):
				edge_set[key] = true
				edges.append([base_pay, u])

	var crossing_count: int = 0
	for i in range(edges.size()):
		for j in range(i + 1, edges.size()):
			var e1: Array = edges[i] as Array
			var e2: Array = edges[j] as Array
			var a1: UpgradeData = e1[0] as UpgradeData
			var b1: UpgradeData = e1[1] as UpgradeData
			var a2: UpgradeData = e2[0] as UpgradeData
			var b2: UpgradeData = e2[1] as UpgradeData
			if a1 == a2 or a1 == b2 or b1 == a2 or b1 == b2:
				continue
			var p1: Vector2 = positions[a1] as Vector2
			var q1: Vector2 = positions[b1] as Vector2
			var p2: Vector2 = positions[a2] as Vector2
			var q2: Vector2 = positions[b2] as Vector2
			if _segments_intersect(p1, q1, p2, q2):
				crossing_count += 1
	var edge_tile_hit_count: int = 0
	for e in edges:
		var edge: Array = e as Array
		var a := edge[0] as UpgradeData
		var b := edge[1] as UpgradeData
		var pa: Vector2 = positions[a] as Vector2
		var pb: Vector2 = positions[b] as Vector2
		for node in pos_keys:
			var u := node as UpgradeData
			if u == a or u == b:
				continue
			if _point_segment_distance(positions[u] as Vector2, pa, pb) < NODE_BLOCK_RADIUS:
				edge_tile_hit_count += 1
				print("TREE LAYOUT edge_tile_hit %s->%s passes %s" % [a.saveID, b.saveID, u.saveID])
	print("TREE LAYOUT crossing_count=%d edge_tile_hit_count=%d" % [crossing_count, edge_tile_hit_count])
	_check_cards_and_ropes(positions, edges)

	var extra_root_count: int = 0
	for entry in upgrades:
		var u := entry as UpgradeData
		if u != null and String(u.saveID) != "BasePayStep" and u.prerequisites.is_empty():
			extra_root_count += 1
	print("TREE LAYOUT extra_root_count=%d" % extra_root_count)

	var min_x: float = INF
	var max_x: float = -INF
	var min_y: float = INF
	var max_y: float = -INF
	for node in pos_keys:
		var pos: Vector2 = positions[node] as Vector2
		min_x = minf(min_x, pos.x)
		max_x = maxf(max_x, pos.x)
		min_y = minf(min_y, pos.y)
		max_y = maxf(max_y, pos.y)
	var total_width: float = (max_x - min_x) + 2.0 * NODE_BLOCK_RADIUS
	var total_height: float = (max_y - min_y) + 2.0 * NODE_BLOCK_RADIUS

	var global_overlap: int = 0
	for i in range(pos_keys.size()):
		for j in range(i + 1, pos_keys.size()):
			var a: Vector2 = positions[pos_keys[i]] as Vector2
			var b: Vector2 = positions[pos_keys[j]] as Vector2
			if a.distance_to(b) < 192.0:
				global_overlap += 1
	var visual_overlap: int = 0
	for i in range(pos_keys.size()):
		for j in range(i + 1, pos_keys.size()):
			var a: Vector2 = positions[pos_keys[i]] as Vector2
			var b: Vector2 = positions[pos_keys[j]] as Vector2
			if absf(a.x - b.x) < 242.0 and absf(a.y - b.y) < 210.0:
				visual_overlap += 1
	print("TREE LAYOUT total_nodes=%d total_width=%.1f total_height=%.1f global_overlap_count=%d visual_overlap_count=%d" % [positions.size(), total_width, total_height, global_overlap, visual_overlap])

	var worst_min_zoom: float = minf(896.0 / total_width, 720.0 / total_height)
	var label_readability_px: float = UpgradeTreeLayout.BLOCK_PITCH * worst_min_zoom
	print("TREE LAYOUT worst_min_zoom=%.6f label_readability_px=%.3f" % [worst_min_zoom, label_readability_px])

	var positions2: Dictionary = UpgradeTreeLayout.compute(upgrades)
	var det: int = 1
	if positions.size() != positions2.size():
		det = 0
	else:
		for k in positions.keys():
			if not positions2.has(k):
				det = 0
				break
			if positions[k] != positions2[k]:
				det = 0
				break
	print("TREE LAYOUT deterministic=%d" % det)

	var synth: Array = []
	var synth_base_pay: UpgradeData = null
	for entry in upgrades:
		var u := entry as UpgradeData
		if u != null and String(u.saveID) == "BasePayStep":
			synth_base_pay = u
			break
	if synth_base_pay != null:
		synth.append(synth_base_pay)
	for entry in upgrades:
		var u := entry as UpgradeData
		if u == null or u == synth_base_pay:
			continue
		if synth.size() >= 13:
			break
		synth.append(u)
	for i in range(7):
		var src := synth[i % synth.size()] as UpgradeData
		var dup := src.duplicate() as UpgradeData
		dup.saveID = StringName(String(src.saveID) + "_dup" + str(i + 1))
		synth.append(dup)
	var synth_positions: Dictionary = UpgradeTreeLayout.compute(synth)
	var _synth_rings: Dictionary = UpgradeTreeLayout.rings(synth)
	var synth_keys: Array = synth_positions.keys()
	var synth_min_pairwise: float = INF
	for i in range(synth_keys.size()):
		for j in range(i + 1, synth_keys.size()):
			var a: Vector2 = synth_positions[synth_keys[i]] as Vector2
			var b: Vector2 = synth_positions[synth_keys[j]] as Vector2
			var d: float = a.distance_to(b)
			if d < synth_min_pairwise:
				synth_min_pairwise = d
	var synth_min_x: float = INF
	var synth_max_x: float = -INF
	var synth_min_y: float = INF
	var synth_max_y: float = -INF
	for node in synth_keys:
		var pos: Vector2 = synth_positions[node] as Vector2
		synth_min_x = minf(synth_min_x, pos.x)
		synth_max_x = maxf(synth_max_x, pos.x)
		synth_min_y = minf(synth_min_y, pos.y)
		synth_max_y = maxf(synth_max_y, pos.y)
	var synth_width: float = (synth_max_x - synth_min_x) + 2.0 * NODE_BLOCK_RADIUS
	var synth_height: float = (synth_max_y - synth_min_y) + 2.0 * NODE_BLOCK_RADIUS
	var synth_zoom: float = minf(896.0 / synth_width, 720.0 / synth_height)
	print("TREE LAYOUT synthetic_20_min_pairwise=%.3f synthetic_20_worst_min_zoom=%.6f" % [synth_min_pairwise, synth_zoom])

	print("TREE LAYOUT ALL DONE")
	get_tree().quit()


func _check_cards_and_ropes(positions: Dictionary, edges: Array) -> void:
	var cards: Array = positions.keys()
	var overlaps: PackedStringArray = []
	for i in range(cards.size()):
		for j in range(i + 1, cards.size()):
			var first := cards[i] as UpgradeData
			var second := cards[j] as UpgradeData
			if _card_rect(positions[first]).grow(CARD_SPACE).intersects(_card_rect(positions[second]).grow(CARD_SPACE)):
				overlaps.append("%s + %s" % [first.saveID, second.saveID])

	var names: PackedStringArray = []
	var ropes: Array[PackedVector2Array] = []
	var card_hits: PackedStringArray = []
	var own_hits: PackedStringArray = []
	for edge in edges:
		var needed := edge[0] as UpgradeData
		var unlocked := edge[1] as UpgradeData
		var rope := _rope_points(positions[needed], positions[unlocked])
		var rope_name := "%s->%s" % [needed.saveID, unlocked.saveID]
		ropes.append(rope)
		names.append(rope_name)
		for node in cards:
			var card := node as UpgradeData
			if card == needed or card == unlocked:
				if _segment_hits_rect(rope[0], rope[1], _card_rect(positions[card]).grow(-1.0)):
					own_hits.append("%s over %s" % [rope_name, card.saveID])
			elif _segment_hits_rect(rope[0], rope[1], _card_rect(positions[card]).grow(ROPE_HALF_WIDTH)):
				card_hits.append("%s over %s" % [rope_name, card.saveID])

	var crossings: PackedStringArray = []
	for i in range(ropes.size()):
		for j in range(i + 1, ropes.size()):
			var a := ropes[i]
			var b := ropes[j]
			if a[0] == b[0] or a[0] == b[1] or a[1] == b[0] or a[1] == b[1]:
				continue
			if _segments_intersect(a[0], a[1], b[0], b[1]):
				crossings.append("%s x %s" % [names[i], names[j]])

	_print_hits("card_overlap", overlaps)
	_print_hits("rope_card_hits", card_hits)
	_print_hits("rope_crossings", crossings)
	_print_hits("rope_own_card_hits", own_hits)


func _card_rect(centre: Vector2) -> Rect2:
	return Rect2(centre - CARD_SIZE * 0.5, CARD_SIZE)


func _rope_points(needed: Vector2, unlocked: Vector2) -> PackedVector2Array:
	var half := CARD_SIZE * 0.5
	var to_needed := needed - unlocked
	var end := unlocked + Vector2(signf(to_needed.x) * half.x, 0.0)
	if absf(to_needed.y) > half.y:
		end = unlocked + Vector2(0.0, signf(to_needed.y) * half.y)
	return PackedVector2Array([needed + Vector2(0.0, -half.y), end])


func _segment_hits_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	if rect.has_point(a) or rect.has_point(b):
		return true
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in range(corners.size()):
		if _segments_intersect(a, b, corners[i], corners[(i + 1) % corners.size()]):
			return true
	return false


func _print_hits(label: String, hits: PackedStringArray) -> void:
	print("TREE LAYOUT %s=%d" % [label, hits.size()])
	for i in range(mini(hits.size(), MAX_PRINTED_HITS)):
		print("TREE LAYOUT   %s: %s" % [label, hits[i]])


func _point_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var length_squared: float = ab.length_squared()
	if length_squared == 0.0:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / length_squared, 0.0, 1.0)
	return p.distance_to(a + ab * t)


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