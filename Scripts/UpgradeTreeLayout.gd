class_name UpgradeTreeLayout
extends RefCounted

const BLOCK_PITCH: float = 192.0
const RING_PITCH: float = 380.0
const TREE_CENTER: Vector2 = Vector2(672.0, 576.0)
const LEAF_OFFSET: float = 340.0
const BRANCH_GAP: float = 1150.0
const SPLIT_LEAF_BACK: float = 120.0
const SPLIT_LEAF_SIDE: float = 460.0
const COLUMN_PITCH: float = 288.0
const FIRST_COLUMN_X: float = 96.0
const FIRST_ROW_Y: float = 96.0

const GROUP_PROGRESSION := ["JunkKart", "RentalKart", "SportKart", "MX5", "S2000", "GT4", "GT3", "Formula4", "Formula2", "MP4_4", "Formula1", "SuperKart"]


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

	for u in nodes:
		var arr: Array = children.get(u, []) as Array
		arr.sort_custom(func(a, b):
			return String((a as UpgradeData).saveID) < String((b as UpgradeData).saveID)
		)
		children[u] = arr

	var positions: Dictionary = {}
	positions[root] = TREE_CENTER

	var root_children: Array = children.get(root, []) as Array
	var n_root: int = root_children.size()
	var min_span_root: float = 0.0
	if RING_PITCH > 0.0:
		min_span_root = BLOCK_PITCH / (RING_PITCH * 1.0)
	var step_root: float = 0.0
	if n_root == 1:
		step_root = 0.0
	else:
		step_root = max(min_span_root, min(PI / 4.0, TAU / float(n_root + 1)))
	var start_root: float = -(n_root - 1) * step_root / 2.0
	for i in range(n_root):
		_place_radial(root_children[i] as UpgradeData, children, depth_final, positions, start_root + float(i) * step_root)

	for u in nodes:
		if not positions.has(u):
			positions[u] = TREE_CENTER

	return positions


static func _place_radial(node: UpgradeData, children: Dictionary, depth: Dictionary, positions: Dictionary, angle: float) -> void:
	var ring: int = int(depth.get(node, 0))
	var radius: float = RING_PITCH * float(ring)
	if ring == 0:
		positions[node] = TREE_CENTER
	else:
		positions[node] = TREE_CENTER + Vector2(cos(angle), sin(angle)) * radius

	var ch: Array = children.get(node, []) as Array
	if ch.is_empty():
		return

	var leaves: Array = []
	var branches: Array = []
	for c in ch:
		var child := c as UpgradeData
		var is_leaf: bool = (children.get(child, []) as Array).is_empty() and not String(child.saveID).begins_with("BuyNext")
		if is_leaf:
			leaves.append(child)
		else:
			branches.append(child)

	var direction: Vector2 = Vector2(cos(angle), sin(angle))
	var sideways: Vector2 = Vector2(-direction.y, direction.x)
	var node_pos: Vector2 = positions[node] as Vector2
	var splits: bool = branches.size() > 1
	for k in range(leaves.size()):
		var side: float = 1.0 if k % 2 == 0 else -1.0
		var tier: int = k / 2
		var distance: float = LEAF_OFFSET * (1.0 + 0.8 * float(tier))
		if splits:
			positions[leaves[k]] = node_pos - direction * SPLIT_LEAF_BACK + sideways * side * (SPLIT_LEAF_SIDE + LEAF_OFFSET * 0.8 * float(tier))
		else:
			positions[leaves[k]] = node_pos + sideways * side * distance

	var n: int = branches.size()
	if n == 0:
		return
	var chain_idx: int = -1
	var chain_size: int = -1
	for i in range(n):
		if String((branches[i] as UpgradeData).saveID).begins_with("BuyNext"):
			var size: int = _subtree_size(branches[i] as UpgradeData, children)
			if size > chain_size:
				chain_size = size
				chain_idx = i
	if chain_idx >= 0 and chain_idx != n >> 1:
		var tmp = branches[chain_idx]
		branches[chain_idx] = branches[n / 2]
		branches[n / 2] = tmp

	var child_radius: float = RING_PITCH * float(ring + 1)
	var step: float = 0.0
	if n > 1:
		step = min(PI / 3.0, BRANCH_GAP / child_radius)
	var start: float = angle - float(n - 1) * step / 2.0
	for i in range(n):
		_place_radial(branches[i] as UpgradeData, children, depth, positions, start + float(i) * step)


static func _subtree_size(node: UpgradeData, children: Dictionary) -> int:
	var total: int = 1
	for c in children.get(node, []) as Array:
		total += _subtree_size(c as UpgradeData, children)
	return total


static func _level_of(upgrade: UpgradeData, owned: Dictionary) -> int:
	if owned == null or not owned.has(upgrade):
		return 0
	var value = owned.get(upgrade, 0)
	if value is bool:
		return 1 if bool(value) else 0
	return int(value)


static func _is_owned(upgrade: UpgradeData, owned: Dictionary) -> bool:
	return _level_of(upgrade, owned) > 0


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
	if steps == 1:
		return 1
	if steps == 2:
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
