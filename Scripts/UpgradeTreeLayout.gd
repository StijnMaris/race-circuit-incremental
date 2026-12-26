class_name UpgradeTreeLayout
extends RefCounted

const BLOCK_PITCH: float = 192.0
const TREE_ROW_PITCH: float = 320.0
const TREE_COLUMN_PITCH: float = 260.0
const TREE_CENTER: Vector2 = Vector2(672.0, 576.0)
const COLUMN_PITCH: float = 288.0
const FIRST_COLUMN_X: float = 96.0
const FIRST_ROW_Y: float = 96.0

const GROUP_PROGRESSION := ["JunkKart", "RentalKart", "SportKart", "MX5", "S2000", "GT4", "GT3", "LMP2", "Hypercar", "Formula4", "Formula2", "MP4_4", "Formula1", "SuperKart"]


static func group_key(upgrade: UpgradeData) -> StringName:
	if upgrade == null:
		return &"Global"
	if upgrade.effects.is_empty():
		return &"Global"
	var first_effect: UpgradeEffect = upgrade.effects[0] as UpgradeEffect
	if first_effect == null:
		return &"Global"
	var id: StringName = first_effect.targetClassId
	if id == &"":
		return &"Global"
	return id


static func compute(upgrades: Array) -> Dictionary:
	var nodes: Array[UpgradeData] = []
	for entry in upgrades:
		var upgrade := entry as UpgradeData
		if upgrade != null:
			nodes.append(upgrade)

	var base_pay: UpgradeData = null
	for u in nodes:
		if String(u.saveID) == "BasePayStep":
			base_pay = u
			break

	if base_pay == null:
		var groups: Dictionary = {}
		for entry in upgrades:
			var upgrade := entry as UpgradeData
			if upgrade == null:
				continue
			var key: StringName = group_key(upgrade)
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(upgrade)

		var keys: Array = groups.keys()
		var sorted_keys: Array[StringName] = []
		var known: Array[String] = []
		var unknown: Array[String] = []
		var has_global: bool = false
		for key in keys:
			var ks: String = String(key)
			if ks == "Global":
				has_global = true
			elif GROUP_PROGRESSION.has(ks):
				known.append(ks)
			else:
				unknown.append(ks)
		known.sort_custom(func(a, b):
			return GROUP_PROGRESSION.find(a) < GROUP_PROGRESSION.find(b)
		)
		unknown.sort()
		for ks in known:
			sorted_keys.append(StringName(ks))
		for ks in unknown:
			sorted_keys.append(StringName(ks))
		if has_global:
			sorted_keys.append(&"Global")

		var result: Dictionary = {}
		var col_index: int = 0
		for key in sorted_keys:
			var nodes_col: Array = groups[key] as Array
			nodes_col.sort_custom(func(a, b):
				return String((a as UpgradeData).saveID) < String((b as UpgradeData).saveID)
			)
			var x: float = FIRST_COLUMN_X + float(col_index) * COLUMN_PITCH
			var row: int = 0
			for node in nodes_col:
				var upgrade := node as UpgradeData
				var y: float = FIRST_ROW_Y + float(row) * BLOCK_PITCH
				result[upgrade] = Vector2(x, y)
				row += 1
			col_index += 1
		return result

	var node_set: Dictionary = {}
	for u in nodes:
		node_set[u] = true

	var parents: Dictionary = {}
	for u in nodes:
		var node_parents: Array = []
		for prerequisite in u.prerequisites:
			var p := prerequisite as UpgradeData
			if p != null and node_set.has(p) and not node_parents.has(p):
				node_parents.append(p)
		parents[u] = node_parents

	var graph_children: Dictionary = {}
	for u in nodes:
		graph_children[u] = []
	for u in nodes:
		var node_parents: Array = parents[u] as Array
		if u != base_pay and node_parents.is_empty():
			node_parents.append(base_pay)
		for p in node_parents:
			var arr: Array = graph_children[p] as Array
			if not arr.has(u):
				arr.append(u)
			graph_children[p] = arr

	var depth: Dictionary = _breadth_depths(base_pay, graph_children)
	for u in nodes:
		if depth.has(u):
			continue
		var node_parents: Array = parents[u] as Array
		if not node_parents.has(base_pay):
			node_parents.append(base_pay)
		var root_arr: Array = graph_children[base_pay] as Array
		if not root_arr.has(u):
			root_arr.append(u)
		graph_children[base_pay] = root_arr
	if depth.size() < nodes.size():
		depth = _breadth_depths(base_pay, graph_children)

	var children: Dictionary = {}
	for u in nodes:
		children[u] = []
	for u in nodes:
		if u == base_pay:
			continue
		var layout_parent: UpgradeData = base_pay
		var best_depth: int = 1000000
		for p in parents[u] as Array:
			var parent := p as UpgradeData
			var parent_depth: int = int(depth.get(parent, 1000000))
			if parent_depth < best_depth or (parent_depth == best_depth and String(parent.saveID) < String(layout_parent.saveID)):
				best_depth = parent_depth
				layout_parent = parent
		var arr: Array = children[layout_parent] as Array
		if not arr.has(u):
			arr.append(u)
		children[layout_parent] = arr

	for u in nodes:
		var arr: Array = children.get(u, []) as Array
		children[u] = _order_children(arr, children)

	var layout_parents: Dictionary = {}
	for u in nodes:
		for c in children.get(u, []) as Array:
			layout_parents[c as UpgradeData] = u

	var levels: Array = []
	_collect_levels(base_pay, children, depth, levels)

	var xs: Dictionary = {}
	for d in range(levels.size()):
		var row: Array = levels[d] as Array
		for i in range(row.size()):
			xs[row[i]] = TREE_CENTER.x + (float(i) - float(row.size() - 1) * 0.5) * TREE_COLUMN_PITCH
	xs[base_pay] = TREE_CENTER.x

	for _iter in range(240):
		for u in nodes:
			if u == base_pay:
				continue
			var sum: float = 0.0
			var count: int = 0
			if layout_parents.has(u):
				sum += float(xs[layout_parents[u]])
				count += 1
			for c in children.get(u, []) as Array:
				sum += float(xs[c as UpgradeData])
				count += 1
			if count > 0:
				xs[u] = lerpf(float(xs[u]), sum / float(count), 0.5)
		for d in range(1, levels.size()):
			_space_row(levels[d] as Array, xs)

	var positions: Dictionary = {}
	for u in nodes:
		var node_depth: int = int(depth.get(u, 0))
		positions[u] = Vector2(float(xs.get(u, TREE_CENTER.x)), TREE_CENTER.y - float(node_depth) * TREE_ROW_PITCH)

	return positions


static func _order_children(ch: Array, children: Dictionary) -> Array:
	var leaves: Array = []
	var branched: Array = []
	for c in ch:
		var child := c as UpgradeData
		if child == null:
			continue
		if (children.get(child, []) as Array).is_empty():
			leaves.append(child)
		else:
			branched.append(child)
	var by_id := func(a, b):
		return String((a as UpgradeData).saveID) < String((b as UpgradeData).saveID)
	leaves.sort_custom(by_id)
	branched.sort_custom(by_id)
	var ordered: Array = []
	var prefix: int = leaves.size() / 2
	for i in range(prefix):
		ordered.append(leaves[i])
	for child in branched:
		ordered.append(child)
	for i in range(prefix, leaves.size()):
		ordered.append(leaves[i])
	return ordered


static func _collect_levels(node: UpgradeData, children: Dictionary, depth: Dictionary, levels: Array) -> void:
	var node_depth: int = int(depth.get(node, 0))
	while levels.size() <= node_depth:
		levels.append([])
	(levels[node_depth] as Array).append(node)
	for c in children.get(node, []) as Array:
		_collect_levels(c as UpgradeData, children, depth, levels)


static func _space_row(row: Array, xs: Dictionary) -> void:
	if row.size() <= 1:
		return
	var block_sums: Array[float] = []
	var block_counts: Array[int] = []
	for i in range(row.size()):
		var node := row[i] as UpgradeData
		var value: float = float(xs[node]) - float(i) * TREE_COLUMN_PITCH
		block_sums.append(value)
		block_counts.append(1)
		while block_sums.size() > 1:
			var last: int = block_sums.size() - 1
			if block_sums[last - 1] / float(block_counts[last - 1]) <= block_sums[last] / float(block_counts[last]):
				break
			block_sums[last - 1] += block_sums[last]
			block_counts[last - 1] += block_counts[last]
			block_sums.pop_back()
			block_counts.pop_back()
	var index: int = 0
	for b in range(block_sums.size()):
		var mean: float = block_sums[b] / float(block_counts[b])
		for _k in range(block_counts[b]):
			xs[row[index] as UpgradeData] = mean + float(index) * TREE_COLUMN_PITCH
			index += 1


static func _breadth_depths(root: UpgradeData, graph_children: Dictionary) -> Dictionary:
	var depth: Dictionary = {root: 0}
	var queue: Array = [root]
	while not queue.is_empty():
		var cur: UpgradeData = queue.pop_front() as UpgradeData
		for c in graph_children.get(cur, []) as Array:
			var child := c as UpgradeData
			if child == null or depth.has(child):
				continue
			depth[child] = int(depth.get(cur, 0)) + 1
			queue.append(child)
	return depth


static func _level_of(upgrade: UpgradeData, owned: Dictionary) -> int:
	if owned == null or not owned.has(upgrade):
		return 0
	var value = owned.get(upgrade, 0)
	if value is bool:
		return 1 if bool(value) else 0
	return int(value)


static func _is_owned(upgrade: UpgradeData, owned: Dictionary) -> bool:
	return _level_of(upgrade, owned) > 0


static func has_any_owned(owned: Dictionary) -> bool:
	for upgrade in owned:
		if _is_owned(upgrade, owned):
			return true
	return false


static func _is_unlocked(upgrade: UpgradeData, owned: Dictionary) -> bool:
	if upgrade == null:
		return false
	for prerequisite in upgrade.prerequisites:
		if not _is_owned(prerequisite, owned):
			return false
	return true


static func _steps_away(upgrade: UpgradeData, owned: Dictionary, seen: Dictionary = {}) -> int:
	if upgrade == null:
		return 99
	if seen == null:
		seen = {}
	if _is_owned(upgrade, owned) or _is_unlocked(upgrade, owned):
		return 0
	if seen.has(upgrade):
		return 99
	seen[upgrade] = true
	var best: int = 99
	for prerequisite in upgrade.prerequisites:
		best = mini(best, _steps_away(prerequisite, owned, seen))
	seen.erase(upgrade)
	return best + 1


static func tier_for_steps(steps: int) -> int:
	if steps <= 0:
		return 0
	if steps <= 2:
		return 2
	return 3


static func rings(upgrades: Array) -> Dictionary:
	var nodes: Array[UpgradeData] = []
	for entry in upgrades:
		var upgrade := entry as UpgradeData
		if upgrade != null:
			nodes.append(upgrade)

	var base_pay: UpgradeData = null
	for u in nodes:
		if String(u.saveID) == "BasePayStep":
			base_pay = u
			break

	if base_pay == null:
		return {}

	var children: Dictionary = {}
	for u in nodes:
		children[u] = []
	for u in nodes:
		for prerequisite in u.prerequisites:
			var p := prerequisite as UpgradeData
			if p == null:
				continue
			if not children.has(p):
				children[p] = []
			var arr: Array = children[p] as Array
			if not arr.has(u):
				arr.append(u)
			children[p] = arr

	var root_candidates: Array[UpgradeData] = []
	for u in nodes:
		if u.prerequisites.is_empty():
			root_candidates.append(u)
	root_candidates.sort_custom(func(a, b):
		return String(a.saveID) < String(b.saveID)
	)

	var root: UpgradeData = base_pay
	for r in root_candidates:
		if r == root:
			continue
		var arr: Array = children.get(root, []) as Array
		if not arr.has(r):
			arr.append(r)
		children[root] = arr

	var changed: bool = true
	while changed:
		changed = false
		var depth: Dictionary = {}
		var queue: Array = []
		depth[root] = 0
		queue.append(root)
		while not queue.is_empty():
			var cur: UpgradeData = queue.pop_front() as UpgradeData
			var ch_arr: Array = children.get(cur, []) as Array
			for c in ch_arr:
				var child := c as UpgradeData
				if child == null:
					continue
				if not depth.has(child):
					depth[child] = int(depth.get(cur, 0)) + 1
					queue.append(child)
		for u in nodes:
			if depth.has(u):
				continue
			var has_reached_prereq: bool = false
			for p in u.prerequisites:
				var pp := p as UpgradeData
				if pp != null and depth.has(pp):
					has_reached_prereq = true
					break
			if not has_reached_prereq:
				var arr2: Array = children.get(root, []) as Array
				if not arr2.has(u):
					arr2.append(u)
					children[root] = arr2
					changed = true

	var depth_final: Dictionary = {}
	var queue2: Array = []
	depth_final[root] = 0
	queue2.append(root)
	while not queue2.is_empty():
		var cur: UpgradeData = queue2.pop_front() as UpgradeData
		var ch_arr: Array = children.get(cur, []) as Array
		for c in ch_arr:
			var child := c as UpgradeData
			if child == null:
				continue
			if not depth_final.has(child):
				depth_final[child] = int(depth_final.get(cur, 0)) + 1
				queue2.append(child)
	for u in nodes:
		if not depth_final.has(u):
			depth_final[u] = 1

	return depth_final
