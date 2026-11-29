@tool
class_name TownStreets
extends RefCounted

const PERIMETER_WIDTH := 72.0
const MAX_NODES := 240
const WALL_INSET := 56.0
const MIN_NODE_SEPARATION := 44.0
const MIN_EDGE_CLEARANCE := 40.0
const MIN_JUNCTION_ANGLE_RAD := deg_to_rad(36.0)

class GraphDraft:
	var pts: Array[Vector2] = []
	var edges: Dictionary[Vector2i, float] = {}
	var pinned: Dictionary[int, bool] = {}
	var protected: Dictionary[int, bool] = {}
	var plazas: Dictionary[int, bool] = {}
	var ring_nodes: Dictionary[int, bool] = {}
	var anchors := PackedInt32Array()

	func add_node(pos: Vector2, is_pinned: bool = false, is_protected: bool = false) -> int:
		var id := pts.size()
		pts.append(pos)
		if is_pinned:
			pinned[id] = true
		if is_protected:
			protected[id] = true
		return id

	func edge_key(a: int, b: int) -> Vector2i:
		return Vector2i(mini(a, b), maxi(a, b))

	func has_edge(a: int, b: int) -> bool:
		return edges.has(edge_key(a, b))

	func add_edge(a: int, b: int, width: float) -> void:
		if a == b:
			return
		var key := edge_key(a, b)
		if edges.has(key):
			edges[key] = maxf(edges[key], width)
		else:
			edges[key] = width

	func erase_edge(a: int, b: int) -> void:
		edges.erase(edge_key(a, b))

	func neighbors(node: int) -> PackedInt32Array:
		var out := PackedInt32Array()
		for key: Vector2i in edges:
			if key.x == node:
				out.append(key.y)
			elif key.y == node:
				out.append(key.x)
		return out

	func degrees() -> PackedInt32Array:
		var deg := PackedInt32Array()
		deg.resize(pts.size())
		for key: Vector2i in edges:
			deg[key.x] += 1
			deg[key.y] += 1
		return deg

static func build(layout: TownLayout, settings: TownGenSettings, rng: RandomNumberGenerator) -> void:
	var wall_outline := _build_wall_outline(layout.bounds, rng)
	layout.wall_outline = wall_outline

	var draft := GraphDraft.new()
	var center_pos := _pick_center(layout.bounds, wall_outline, rng)
	var center_id := draft.add_node(center_pos, true, false)
	layout.center = center_id
	draft.plazas[center_id] = true

	# Step 1: Place two opposing gang hubs near the outer perimeter and form the ring road.
	var axis_angle := rng.randf_range(0.0, TAU)
	var anchor_pair := _build_ring_and_anchors(draft, wall_outline, center_pos, axis_angle, settings, rng)
	if anchor_pair.size() != 2:
		layout.errors.append("Could not place opposing gang anchors inside city wall.")
		return
	draft.anchors = anchor_pair

	# Step 2: Grow main arteries, cross streets, and living-organism side streets.
	_grow_arteries(draft, wall_outline, center_id, anchor_pair, settings, rng)
	_grow_organic_branches(draft, wall_outline, settings, rng)
	_relax_graph(draft, wall_outline, settings, 5)

	# Step 3: Promote selected interior junctions into plazas.
	_assign_plazas(draft, settings, rng)

	# Step 4: Integrate or prune dangling dead-end branches to match dead_end_ratio.
	_resolve_dead_ends(draft, wall_outline, settings, rng)
	_repair_bridges(draft, wall_outline, settings, rng)

	# Step 3.5: Curve winding streets via Chaikin corner cutting on degree-2 bends.
	_chaikin_round_streets(draft, wall_outline, settings)

	var graph := _finalize_graph(draft, settings.max_edge_length)
	if graph.get_node_count() > MAX_NODES:
		layout.errors.append("Organic street graph exceeds %d nodes; increase street spacing." % MAX_NODES)
		return
	layout.graph = graph
	layout.anchor_nodes = draft.anchors

static func _build_wall_outline(bounds: Rect2, rng: RandomNumberGenerator) -> PackedVector2Array:
	var min_side := minf(bounds.size.x, bounds.size.y)
	var margin := minf(44.0, min_side * 0.12)
	var center := bounds.get_center()
	var rx := bounds.size.x * 0.5 - margin
	var ry := bounds.size.y * 0.5 - margin
	var count := clampi(roundi((rx + ry) / 130.0), 12, 18)

	var p2 := rng.randf_range(0.0, TAU)
	var p3 := rng.randf_range(0.0, TAU)
	var p4 := rng.randf_range(0.0, TAU)
	var a2 := rng.randf_range(0.04, 0.09)
	var a3 := rng.randf_range(0.03, 0.08)
	var a4 := rng.randf_range(0.02, 0.05)

	var outline := PackedVector2Array()
	var safe_box := bounds.grow(-margin)
	for i: int in count:
		# Increasing angle in Y-down coordinates yields clockwise order (positive signed area).
		var angle := TAU * float(i) / float(count) + rng.randf_range(-0.04, 0.04)
		var mod := 1.0 + a2 * cos(2.0 * angle + p2) + a3 * cos(3.0 * angle + p3) + a4 * cos(4.0 * angle + p4)
		mod += rng.randf_range(-0.035, 0.035)
		mod = clampf(mod, 0.78, 0.99)
		var pt := center + Vector2(cos(angle) * rx * mod, sin(angle) * ry * mod)
		pt.x = clampf(pt.x, safe_box.position.x, safe_box.end.x)
		pt.y = clampf(pt.y, safe_box.position.y, safe_box.end.y)
		outline.append(pt.round())
	return outline

static func _pick_center(bounds: Rect2, wall_outline: PackedVector2Array, rng: RandomNumberGenerator) -> Vector2:
	var center := bounds.get_center()
	var jitter := Vector2(bounds.size.x, bounds.size.y) * 0.05
	var candidate := (center + Vector2(rng.randf_range(-jitter.x, jitter.x), rng.randf_range(-jitter.y, jitter.y))).round()
	if _inside_wall(candidate, wall_outline, WALL_INSET * 1.5):
		return candidate
	return center.round()

static func _build_ring_and_anchors(draft: GraphDraft, wall_outline: PackedVector2Array,
		center_pos: Vector2, axis_angle: float, settings: TownGenSettings,
		rng: RandomNumberGenerator) -> PackedInt32Array:
	var count := wall_outline.size()
	var anchor_angles := [wrapf(axis_angle + PI, 0.0, TAU), wrapf(axis_angle, 0.0, TAU)]
	var anchor_wall_indices := PackedInt32Array()
	for target_angle: float in anchor_angles:
		var best_idx := 0
		var best_diff := INF
		for i: int in count:
			var ang := wrapf((wall_outline[i] - center_pos).angle(), 0.0, TAU)
			var diff := absf(angle_difference(ang, target_angle))
			if diff < best_diff and not anchor_wall_indices.has(i):
				best_diff = diff
				best_idx = i
		anchor_wall_indices.append(best_idx)

	# Ensure the two gate indices are separated along the wall loop by at least 4 hops when possible.
	if count >= 10:
		var hop := absi(anchor_wall_indices[0] - anchor_wall_indices[1])
		hop = mini(hop, count - hop)
		if hop < 4:
			anchor_wall_indices[1] = (anchor_wall_indices[0] + count / 2) % count

	# Build perimeter ring points inset from wall vertices, deeper along broad flanks for wall-side houses.
	var ring_ids := PackedInt32Array()
	var ring_width := maxf(PERIMETER_WIDTH, settings.street_width)
	var min_span := INF
	for i: int in count:
		min_span = minf(min_span, wall_outline[i].distance_to(center_pos))

	var anchor_a := -1
	var anchor_b := -1
	for i: int in count:
		var prev := wall_outline[(i - 1 + count) % count]
		var curr := wall_outline[i]
		var next := wall_outline[(i + 1) % count]
		var inward := ((center_pos - curr).normalized() * 0.55 \
				+ ((prev - curr).normalized() + (next - curr).normalized()).normalized() * 0.45).normalized()
		if inward.length_squared() < 0.1:
			inward = (center_pos - curr).normalized()

		var is_anchor := (i == anchor_wall_indices[0] or i == anchor_wall_indices[1])
		var inset := WALL_INSET + 4.0
		if not is_anchor and min_span > 260.0 and rng.randf() < 0.42:
			inset = rng.randf_range(96.0, minf(124.0, min_span * 0.34))
		var pos := (curr + inward * inset).round()
		if not _inside_wall(pos, wall_outline, WALL_INSET - 2.0):
			pos = (curr + (center_pos - curr).normalized() * (WALL_INSET + 6.0)).round()

		var node_id := draft.add_node(pos, is_anchor, is_anchor)
		draft.ring_nodes[node_id] = true
		ring_ids.append(node_id)
		if i == anchor_wall_indices[0]:
			anchor_a = node_id
		elif i == anchor_wall_indices[1]:
			anchor_b = node_id

	# Connect ring edges, subdividing segments longer than 0.88 * max_edge_length.
	var edge_cap := minf(settings.max_edge_length * 0.88, 175.0)
	for i: int in count:
		var a := ring_ids[i]
		var b := ring_ids[(i + 1) % count]
		_connect_subdivided(draft, a, b, ring_width, edge_cap,
				a == anchor_a or a == anchor_b or b == anchor_a or b == anchor_b)

	if anchor_a < 0 or anchor_b < 0:
		return PackedInt32Array()
	return PackedInt32Array([anchor_a, anchor_b])

static func _connect_subdivided(draft: GraphDraft, a: int, b: int, width: float,
		edge_cap: float, protect_ends: bool) -> void:
	var pa := draft.pts[a]
	var pb := draft.pts[b]
	var dist := pa.distance_to(pb)
	var pieces := maxi(1, ceili(dist / edge_cap))
	# Keep first hop from anchor >= 95 px whenever total distance allows so gangs fit easily.
	if protect_ends and pieces > 1 and dist / float(pieces) < 92.0 and dist >= 130.0:
		pieces = maxi(1, floori(dist / 92.0))
	var prev := a
	for step: int in range(1, pieces):
		var t := float(step) / float(pieces)
		var pos := pa.lerp(pb, t).round()
		var next := draft.add_node(pos, false, false)
		draft.ring_nodes[next] = true
		draft.add_edge(prev, next, width)
		prev = next
	draft.add_edge(prev, b, width)

static func _grow_arteries(draft: GraphDraft, wall_outline: PackedVector2Array,
		center_id: int, anchors: PackedInt32Array, settings: TownGenSettings,
		rng: RandomNumberGenerator) -> void:
	var center_pos := draft.pts[center_id]
	var step_len := clampf(settings.street_step * 0.84, 72.0, settings.max_edge_length * 0.85)
	var main_width := settings.street_width

	# Primary cross-city arteries from both gang anchors to the central plaza.
	for anchor_id: int in anchors:
		_grow_winding_path(draft, anchor_id, center_id, main_width, step_len, wall_outline, settings, rng, true)

	# Add 2-4 secondary radial spokes from the central plaza out to opposite ring nodes.
	var ring_candidates: Array[int] = []
	for id: int in draft.ring_nodes:
		if id != anchors[0] and id != anchors[1] and draft.neighbors(id).size() == 2:
			ring_candidates.append(id)
	_shuffle(ring_candidates, rng)
	var spoke_target := clampi(roundi(float(wall_outline.size()) / 4.5), 2, 4)
	var placed_spokes := 0
	for target_id: int in ring_candidates:
		if placed_spokes >= spoke_target:
			break
		var dir := (draft.pts[target_id] - center_pos).normalized()
		if not _angle_clear(draft, center_id, dir, deg_to_rad(46.0)):
			continue
		if _grow_winding_path(draft, center_id, target_id, main_width, step_len, wall_outline, settings, rng, false):
			placed_spokes += 1

static func _grow_winding_path(draft: GraphDraft, from_id: int, to_id: int, width: float,
		step_len: float, wall_outline: PackedVector2Array, settings: TownGenSettings,
		rng: RandomNumberGenerator, protect_start: bool) -> bool:
	var max_seg := settings.max_edge_length * 0.90
	var curr := from_id
	var target_pos := draft.pts[to_id]
	var guard := 0
	while curr != to_id and guard < 36:
		guard += 1
		var curr_pos := draft.pts[curr]
		var to_target := target_pos - curr_pos
		var rem := to_target.length()
		if rem <= max_seg:
			if _can_connect(draft, curr, to_id, MIN_JUNCTION_ANGLE_RAD * 0.85):
				draft.add_edge(curr, to_id, width)
				return true
			# Try connecting via intersection/split if crossing blocked direct edge.
			var hit := _first_crossing(draft, curr_pos, target_pos, curr, to_id)
			if not hit.is_empty():
				var split_id := _split_and_connect(draft, curr, hit, width, settings.max_edge_length)
				if split_id >= 0:
					return true
			return false

		var base_dir := to_target / rem
		var wander := rng.randf_range(-0.24, 0.24)
		var first_hop_min := 98.0 if (protect_start and curr == from_id and max_seg >= 105.0) else step_len * 0.85
		var advance := clampf(rng.randf_range(first_hop_min, maxf(first_hop_min, step_len * 1.05)), 56.0, max_seg)
		if rem - advance < 52.0:
			advance = rem * 0.5
		var dir := base_dir.rotated(wander)
		var next_pos := (curr_pos + dir * advance).round()

		# Keep away from wall and prevent acute collisions.
		if not _inside_wall(next_pos, wall_outline, WALL_INSET - 2.0):
			next_pos = (curr_pos + base_dir * advance).round()

		# Snap to existing close node on the way (except too-close hops).
		var snap := _find_snap_node(draft, next_pos, curr, 42.0, max_seg)
		if snap >= 0 and snap != curr:
			if _can_connect(draft, curr, snap, MIN_JUNCTION_ANGLE_RAD * 0.8):
				draft.add_edge(curr, snap, width)
				curr = snap
				continue

		# Check crossing against existing street network.
		var hit := _first_crossing(draft, curr_pos, next_pos, curr, -1)
		if not hit.is_empty():
			var split_id := _split_and_connect(draft, curr, hit, width, settings.max_edge_length)
			if split_id >= 0:
				curr = split_id
				continue
			# Otherwise steer straight toward target without wander.
			next_pos = (curr_pos + base_dir * advance).round()
			if not _first_crossing(draft, curr_pos, next_pos, curr, -1).is_empty():
				return false

		if _too_close_to_other_edges(draft, next_pos, curr, 34.0):
			next_pos = (curr_pos + base_dir * advance).round()
			if _too_close_to_other_edges(draft, next_pos, curr, 28.0):
				return false

		var next_id := draft.add_node(next_pos, false, false)
		draft.add_edge(curr, next_id, width)
		curr = next_id
	return false

static func _grow_organic_branches(draft: GraphDraft, wall_outline: PackedVector2Array,
		settings: TownGenSettings, rng: RandomNumberGenerator) -> void:
	var area := absf(_signed_area(wall_outline))
	var cell_est := maxf(settings.street_step * settings.street_step, 14000.0)
	var target_nodes := clampi(roundi(area / cell_est * 1.15), 26, 95)

	# Frontier buds: {node, dir, gen, width}
	var frontier: Array[Dictionary] = []
	var initial_nodes := range(draft.pts.size())
	for id: int in initial_nodes:
		if draft.protected.has(id):
			continue
		var deg := draft.neighbors(id).size()
		if deg == 2 and rng.randf() < 0.72:
			_seed_side_buds(draft, id, wall_outline, settings, rng, frontier, 1)

	var safety := 0
	while not frontier.is_empty() and draft.pts.size() < target_nodes and safety < 600:
		safety += 1
		# Pick the bud pointing into the most open empty space (living-organism tropism).
		var best_idx := _pick_most_open_bud(draft, frontier, settings.street_step, rng)
		var bud: Dictionary = frontier[best_idx]
		frontier[best_idx] = frontier[-1]
		frontier.pop_back()

		var from_id: int = bud["node"]
		var dir: Vector2 = bud["dir"]
		var gen: int = bud["gen"]
		var width: float = bud["width"]
		if draft.neighbors(from_id).size() >= 4:
			continue

		var max_seg := settings.max_edge_length * 0.88
		var step_len := clampf(settings.street_step * rng.randf_range(0.66, 0.98), 54.0, max_seg)
		var heading := dir.rotated(rng.randf_range(-0.26, 0.26)).normalized()
		if not _angle_clear(draft, from_id, heading, MIN_JUNCTION_ANGLE_RAD):
			continue

		var from_pos := draft.pts[from_id]
		var next_pos := (from_pos + heading * step_len).round()
		if not _inside_wall(next_pos, wall_outline, WALL_INSET):
			continue

		# 1. Check if this step hits an existing edge -> clean T-junction!
		var hit := _first_crossing(draft, from_pos, next_pos, from_id, -1)
		if not hit.is_empty():
			_split_and_connect(draft, from_id, hit, width, settings.max_edge_length)
			continue

		# 2. Check if there is a close existing node to join and close a block!
		var snap := _find_snap_node(draft, next_pos, from_id, settings.street_step * 0.56, max_seg)
		if snap >= 0 and _can_connect(draft, from_id, snap, MIN_JUNCTION_ANGLE_RAD):
			if draft.pts[from_id].distance_to(draft.pts[snap]) >= 46.0:
				draft.add_edge(from_id, snap, width)
			continue

		# 3. Ensure new vertex doesn't crowd another street edge or node.
		if _too_close_to_other_edges(draft, next_pos, from_id, MIN_EDGE_CLEARANCE):
			# Try slightly longer probe to reach across and snap/intersect the adjacent street!
			var reach_pos := (from_pos + heading * minf(step_len * 1.45, max_seg)).round()
			if _inside_wall(reach_pos, wall_outline, WALL_INSET - 4.0):
				var reach_hit := _first_crossing(draft, from_pos, reach_pos, from_id, -1)
				if not reach_hit.is_empty():
					_split_and_connect(draft, from_id, reach_hit, width, settings.max_edge_length)
			continue

		var new_id := draft.add_node(next_pos, false, false)
		draft.add_edge(from_id, new_id, width)

		# Continue growing forward and occasionally spawn perpendicular side lanes.
		if gen < 7:
			frontier.append({
				"node": new_id,
				"dir": heading,
				"gen": gen + 1,
				"width": width,
			})
			if gen >= 1 and rng.randf() < 0.58:
				var side_sign := 1.0 if rng.randf() < 0.5 else -1.0
				var side_width := settings.alley_width if rng.randf() < 0.52 else settings.street_width
				frontier.append({
					"node": new_id,
					"dir": heading.rotated(side_sign * rng.randf_range(1.25, 1.85)),
					"gen": gen + 2,
					"width": side_width,
				})

static func _seed_side_buds(draft: GraphDraft, id: int, wall_outline: PackedVector2Array,
		settings: TownGenSettings, rng: RandomNumberGenerator,
		frontier: Array[Dictionary], gen: int) -> void:
	var nbs := draft.neighbors(id)
	if nbs.size() != 2:
		return
	var p := draft.pts[id]
	var t0 := (draft.pts[nbs[0]] - p).normalized()
	var t1 := (draft.pts[nbs[1]] - p).normalized()
	var tangent := (t1 - t0).normalized()
	if tangent.length_squared() < 0.1:
		tangent = t0.orthogonal()
	for sign: float in [-1.0, 1.0]:
		var dir := tangent.orthogonal() * sign
		var probe := p + dir * (settings.street_step * 0.72)
		if _inside_wall(probe, wall_outline, WALL_INSET):
			var width := settings.alley_width if rng.randf() < 0.35 else settings.street_width
			frontier.append({"node": id, "dir": dir, "gen": gen, "width": width})

static func _pick_most_open_bud(draft: GraphDraft, frontier: Array[Dictionary],
		street_step: float, rng: RandomNumberGenerator) -> int:
	var sample_count := mini(frontier.size(), 8)
	var best_idx := rng.randi_range(0, frontier.size() - 1)
	var best_score := -INF
	for s: int in sample_count:
		var idx := rng.randi_range(0, frontier.size() - 1)
		var bud: Dictionary = frontier[idx]
		var probe: Vector2 = draft.pts[bud["node"]] + (bud["dir"] as Vector2) * (street_step * 0.75)
		var clearance := _nearest_edge_distance(draft, probe, bud["node"])
		var score := clearance - float(bud["gen"]) * 12.0 + rng.randf_range(-8.0, 8.0)
		if score > best_score:
			best_score = score
			best_idx = idx
	return best_idx

static func _relax_graph(draft: GraphDraft, wall_outline: PackedVector2Array,
		settings: TownGenSettings, iterations: int) -> void:
	var min_len := 44.0
	var max_len := settings.max_edge_length * 0.90
	var target_len := clampf(settings.street_step * 0.85, 60.0, max_len * 0.85)
	for _iter: int in iterations:
		var degs := draft.degrees()
		for id: int in draft.pts.size():
			if draft.pinned.has(id) or draft.protected.has(id) or draft.ring_nodes.has(id):
				continue
			if degs[id] < 2:
				continue
			var nbs := draft.neighbors(id)
			var pos := draft.pts[id]
			var force := Vector2.ZERO
			for nb: int in nbs:
				var delta := draft.pts[nb] - pos
				var dist := delta.length()
				if dist > 0.001:
					force += (delta / dist) * (dist - target_len) * 0.32
			# Gentle repulsion from too-close non-neighbor nodes.
			for other: int in draft.pts.size():
				if other == id or nbs.has(other):
					continue
				var away := pos - draft.pts[other]
				var d2 := away.length_squared()
				if d2 > 1.0 and d2 < settings.street_step * settings.street_step * 0.45:
					force += away.normalized() * (settings.street_step * 0.12 / sqrt(d2))
			if force.length() < 0.5:
				continue
			if force.length() > 14.0:
				force = force.normalized() * 14.0
			var cand := (pos + force).round()
			if not _inside_wall(cand, wall_outline, WALL_INSET):
				continue
			if _move_valid(draft, id, cand, nbs, min_len, max_len):
				draft.pts[id] = cand

static func _move_valid(draft: GraphDraft, id: int, cand: Vector2, nbs: PackedInt32Array,
		min_len: float, max_len: float) -> bool:
	for nb: int in nbs:
		var dist := cand.distance_to(draft.pts[nb])
		if dist < min_len or dist > max_len:
			return false
		if draft.protected.has(nb) and dist < 92.0 and max_len >= 100.0:
			return false
	for i: int in nbs.size():
		var d0 := (draft.pts[nbs[i]] - cand).normalized()
		for j: int in range(i + 1, nbs.size()):
			var d1 := (draft.pts[nbs[j]] - cand).normalized()
			if d0.angle_to(d1) != 0.0 and absf(d0.angle_to(d1)) < MIN_JUNCTION_ANGLE_RAD * 0.85:
				return false
	for other: int in draft.pts.size():
		if other == id:
			continue
		if cand.distance_squared_to(draft.pts[other]) < MIN_NODE_SEPARATION * MIN_NODE_SEPARATION:
			return false
	for nb: int in nbs:
		if not _first_crossing(draft, cand, draft.pts[nb], id, nb).is_empty():
			return false
		for key: Vector2i in draft.edges:
			if key.x == id or key.y == id or key.x == nb or key.y == nb:
				continue
			var a := draft.pts[key.x]
			var b := draft.pts[key.y]
			if Geometry2D.get_closest_point_to_segment(cand, a, b).distance_to(cand) < 30.0:
				return false
	return true

static func _assign_plazas(draft: GraphDraft, settings: TownGenSettings, rng: RandomNumberGenerator) -> void:
	var degs := draft.degrees()
	var crossing_candidates: Array[int] = []
	var fallback_candidates: Array[int] = []
	for id: int in draft.pts.size():
		if draft.plazas.has(id) or draft.protected.has(id):
			continue
		if degs[id] >= 3 and not draft.ring_nodes.has(id):
			crossing_candidates.append(id)
		elif degs[id] >= 2:
			fallback_candidates.append(id)
	_shuffle(crossing_candidates, rng)
	_shuffle(fallback_candidates, rng)

	var min_plaza_gap := settings.street_step * 1.8
	for pool: Array[int] in [crossing_candidates, fallback_candidates]:
		for id: int in pool:
			if draft.plazas.size() >= settings.plaza_count:
				break
			var far := true
			for existing: int in draft.plazas:
				if draft.pts[id].distance_to(draft.pts[existing]) < min_plaza_gap:
					far = false
					break
			if far:
				draft.plazas[id] = true
		if draft.plazas.size() >= settings.plaza_count:
			break
	# Fallback without spacing if user requested many plazas on a small map.
	if draft.plazas.size() < settings.plaza_count:
		for id: int in fallback_candidates + crossing_candidates:
			if draft.plazas.size() >= settings.plaza_count:
				break
			draft.plazas[id] = true

	for key: Vector2i in draft.edges:
		if draft.plazas.has(key.x) or draft.plazas.has(key.y):
			draft.edges[key] = maxf(draft.edges[key], settings.plaza_width)

static func _resolve_dead_ends(draft: GraphDraft, wall_outline: PackedVector2Array,
		settings: TownGenSettings, rng: RandomNumberGenerator) -> void:
	var max_seg := settings.max_edge_length * 0.90
	var active := _active_nodes(draft)
	var target_dead_ends := roundi(float(active.size()) * settings.dead_end_ratio)
	if settings.dead_end_ratio <= 0.0001:
		target_dead_ends = 0

	# First prune multi-hop dangling twigs down to single-edge cul-de-sacs or integrate them.
	var changed := true
	while changed:
		changed = false
		var degs := draft.degrees()
		var leaves: Array[int] = []
		for id: int in draft.pts.size():
			if degs[id] == 1 and not draft.pinned.has(id):
				leaves.append(id)
		if leaves.is_empty():
			break
		_shuffle(leaves, rng)
		for leaf: int in leaves:
			if draft.neighbors(leaf).size() != 1:
				continue
			var parent := draft.neighbors(leaf)[0]
			var parent_deg := draft.neighbors(parent).size()
			# Multi-hop twig (parent has degree 2) -> try to connect leaf forward, else prune leaf.
			if parent_deg <= 2:
				if _try_integrate_leaf(draft, leaf, parent, wall_outline, max_seg):
					changed = true
					continue
				draft.erase_edge(leaf, parent)
				changed = true

	# Now only 1-hop cul-de-sacs remain. Integrate or prune until <= target_dead_ends.
	var degs := draft.degrees()
	var spurs: Array[int] = []
	for id: int in draft.pts.size():
		if degs[id] == 1 and not draft.pinned.has(id):
			spurs.append(id)
	_shuffle(spurs, rng)
	var kept := 0
	for leaf: int in spurs:
		var nbs := draft.neighbors(leaf)
		if nbs.size() != 1:
			continue
		var parent := nbs[0]
		var length := draft.pts[leaf].distance_to(draft.pts[parent])
		var can_keep := kept < target_dead_ends and not draft.plazas.has(leaf) \
				and length >= 48.0 and length <= minf(125.0, max_seg) \
				and not _too_close_to_other_edges(draft, draft.pts[leaf], parent, 44.0)
		if can_keep:
			kept += 1
			continue
		if _try_integrate_leaf(draft, leaf, parent, wall_outline, max_seg):
			continue
		draft.erase_edge(leaf, parent)

	_compact_nodes(draft)

static func _try_integrate_leaf(draft: GraphDraft, leaf: int, parent: int,
		wall_outline: PackedVector2Array, max_seg: float) -> bool:
	var p := draft.pts[leaf]
	var forward := (p - draft.pts[parent]).normalized()
	var width: float = draft.edges.get(draft.edge_key(leaf, parent), 52.0)

	# Option A: extend slightly forward to hit an existing edge (T-junction).
	var probe := (p + forward * minf(max_seg * 0.95, 130.0)).round()
	if _inside_wall(probe, wall_outline, WALL_INSET - 4.0):
		var hit := _first_crossing(draft, p, probe, leaf, parent)
		if not hit.is_empty():
			if _split_and_connect(draft, leaf, hit, width, max_seg / 0.90) >= 0:
				return true

	# Option B: connect directly to a nearby node within a forward-ish cone.
	var best := -1
	var best_dist := max_seg
	for cand: int in draft.pts.size():
		if cand == leaf or cand == parent or draft.has_edge(leaf, cand):
			continue
		if draft.neighbors(cand).is_empty():
			continue
		var d := p.distance_to(draft.pts[cand])
		if d < 44.0 or d > best_dist:
			continue
		var dir := (draft.pts[cand] - p) / d
		if dir.dot(forward) < 0.25:
			continue
		if _can_connect(draft, leaf, cand, MIN_JUNCTION_ANGLE_RAD * 0.85):
			best_dist = d
			best = cand
	if best >= 0:
		draft.add_edge(leaf, best, width)
		return true
	return false

static func _repair_bridges(draft: GraphDraft, wall_outline: PackedVector2Array,
		settings: TownGenSettings, rng: RandomNumberGenerator) -> void:
	# Ensure every node has a simple cycle or is a 1-hop dead end (no bridges splitting sub-trees).
	var visited := PackedByteArray()
	visited.resize(draft.pts.size())
	var tin := PackedInt32Array()
	tin.resize(draft.pts.size())
	var low := PackedInt32Array()
	low.resize(draft.pts.size())
	var timer := [0]
	var bridges: Array[Vector2i] = []
	_find_bridges(draft, 0, -1, visited, tin, low, timer, bridges)

	var degs := draft.degrees()
	for edge: Vector2i in bridges:
		if degs[edge.x] == 1 or degs[edge.y] == 1:
			continue
		# Try connecting a node from the smaller side across to the rest of the graph.
		var side := _reachable_without(draft, edge.y, edge)
		if side.size() > draft.pts.size() / 2:
			side = _reachable_without(draft, edge.x, edge)
		var bridged := false
		_shuffle(side, rng)
		for u: int in side:
			for v: int in draft.pts.size():
				if side.has(v) or draft.has_edge(u, v):
					continue
				var dist := draft.pts[u].distance_to(draft.pts[v])
				if dist < 44.0 or dist > settings.max_edge_length * 0.92:
					continue
				if _can_connect(draft, u, v, MIN_JUNCTION_ANGLE_RAD * 0.8) \
						and _inside_wall(draft.pts[u].lerp(draft.pts[v], 0.5), wall_outline, WALL_INSET - 6.0):
					draft.add_edge(u, v, settings.alley_width)
					bridged = true
					break
			if bridged:
				break

static func _find_bridges(draft: GraphDraft, v: int, p: int, visited: PackedByteArray,
		tin: PackedInt32Array, low: PackedInt32Array, timer: Array,
		bridges: Array[Vector2i]) -> void:
	visited[v] = 1
	timer[0] += 1
	tin[v] = timer[0]
	low[v] = timer[0]
	for to: int in draft.neighbors(v):
		if to == p:
			continue
		if visited[to] == 1:
			low[v] = mini(low[v], tin[to])
		else:
			_find_bridges(draft, to, v, visited, tin, low, timer, bridges)
			low[v] = mini(low[v], low[to])
			if low[to] > tin[v]:
				bridges.append(draft.edge_key(v, to))

static func _reachable_without(draft: GraphDraft, start: int, blocked: Vector2i) -> Array[int]:
	var seen: Dictionary[int, bool] = {start: true}
	var queue: Array[int] = [start]
	var head := 0
	while head < queue.size():
		var u := queue[head]
		head += 1
		for v: int in draft.neighbors(u):
			if draft.edge_key(u, v) == blocked:
				continue
			if not seen.has(v):
				seen[v] = true
				queue.append(v)
	return queue

static func _chaikin_round_streets(draft: GraphDraft, wall_outline: PackedVector2Array,
		settings: TownGenSettings) -> void:
	# Corner-cut degree-2 interior bends (excluding protected anchor hubs & plazas) for flowing roads.
	var degs := draft.degrees()
	var bend_nodes: Array[int] = []
	for id: int in draft.pts.size():
		if degs[id] == 2 and not draft.pinned.has(id) and not draft.protected.has(id) \
				and not draft.plazas.has(id):
			bend_nodes.append(id)

	var max_seg := settings.max_edge_length * 0.90
	for id: int in bend_nodes:
		var nbs := draft.neighbors(id)
		if nbs.size() != 2:
			continue
		var a := nbs[0]
		var b := nbs[1]
		var pa := draft.pts[a]
		var pc := draft.pts[id]
		var pb := draft.pts[b]
		var la := pa.distance_to(pc)
		var lb := pc.distance_to(pb)
		if la < 70.0 or lb < 70.0:
			continue
		# Only round noticeably bent corners (not already nearly straight or tiny U-turns).
		var cos_turn := (pc - pa).normalized().dot((pb - pc).normalized())
		if cos_turn > 0.96 or cos_turn < -0.25:
			continue

		var qa := pc.lerp(pa, 0.25).round()
		var qb := pc.lerp(pb, 0.25).round()
		if draft.protected.has(a) and pa.distance_to(qa) < 92.0 and max_seg >= 100.0:
			continue
		if draft.protected.has(b) and pb.distance_to(qb) < 92.0 and max_seg >= 100.0:
			continue
		if qa.distance_to(qb) < 42.0 or pa.distance_to(qa) < 42.0 or pb.distance_to(qb) < 42.0:
			continue
		if qa.distance_to(qb) > max_seg:
			continue
		if not _inside_wall(qa, wall_outline, WALL_INSET - 2.0) \
				or not _inside_wall(qb, wall_outline, WALL_INSET - 2.0):
			continue
		if not _first_crossing(draft, pa, qa, a, id).is_empty() \
				or not _first_crossing(draft, qa, qb, id, id).is_empty() \
				or not _first_crossing(draft, qb, pb, id, b).is_empty():
			continue
		if _too_close_to_other_edges(draft, qa, id, 30.0) \
				or _too_close_to_other_edges(draft, qb, id, 30.0):
			continue

		var w0 := draft.edges[draft.edge_key(a, id)]
		var w1 := draft.edges[draft.edge_key(id, b)]
		draft.erase_edge(a, id)
		draft.erase_edge(id, b)
		draft.pts[id] = qa
		var id_b := draft.add_node(qb, false, false)
		draft.add_edge(a, id, w0)
		draft.add_edge(id, id_b, maxf(w0, w1))
		draft.add_edge(id_b, b, w1)

static func _finalize_graph(draft: GraphDraft, edge_limit: float) -> StreetGraph:
	_compact_nodes(draft)
	var positions := PackedVector2Array(draft.pts)
	var degs := draft.degrees()
	var kinds := PackedInt32Array()
	kinds.resize(positions.size())
	for id: int in positions.size():
		if draft.plazas.has(id):
			kinds[id] = StreetGraph.Kind.SQUARE
		elif degs[id] == 1:
			kinds[id] = StreetGraph.Kind.DEAD_END
		elif degs[id] == 2:
			kinds[id] = StreetGraph.Kind.BEND
		else:
			kinds[id] = StreetGraph.Kind.CROSSING

	var edges := PackedInt32Array()
	var widths := PackedFloat32Array()
	var ordered := draft.edges.keys()
	ordered.sort()
	var cap := minf(edge_limit * 0.94, edge_limit - 1.0)
	for edge: Vector2i in ordered:
		var a := positions[edge.x]
		var b := positions[edge.y]
		var dist := a.distance_to(b)
		var pieces := maxi(1, ceili(dist / cap))
		var last := edge.x
		for step: int in range(1, pieces):
			var next := positions.size()
			positions.append(a.lerp(b, float(step) / float(pieces)).round())
			kinds.append(StreetGraph.Kind.BEND)
			edges.append_array(PackedInt32Array([last, next]))
			widths.append(draft.edges[edge])
			last = next
		edges.append_array(PackedInt32Array([last, edge.y]))
		widths.append(draft.edges[edge])

	var graph := StreetGraph.new()
	graph.positions = positions
	graph.kinds = kinds
	graph.edges = edges
	graph.widths = widths
	return graph

static func _compact_nodes(draft: GraphDraft) -> void:
	# Keep only the connected component containing node 0 (central plaza).
	var reached: Dictionary[int, bool] = {0: true}
	var queue: Array[int] = [0]
	var head := 0
	while head < queue.size():
		var u := queue[head]
		head += 1
		for v: int in draft.neighbors(u):
			if not reached.has(v):
				reached[v] = true
				queue.append(v)

	var remap: Dictionary[int, int] = {}
	var new_pts: Array[Vector2] = []
	var new_pinned: Dictionary[int, bool] = {}
	var new_protected: Dictionary[int, bool] = {}
	var new_plazas: Dictionary[int, bool] = {}
	var new_ring: Dictionary[int, bool] = {}
	for old_id: int in draft.pts.size():
		if not reached.has(old_id):
			continue
		var new_id := new_pts.size()
		remap[old_id] = new_id
		new_pts.append(draft.pts[old_id])
		if draft.pinned.has(old_id):
			new_pinned[new_id] = true
		if draft.protected.has(old_id):
			new_protected[new_id] = true
		if draft.plazas.has(old_id):
			new_plazas[new_id] = true
		if draft.ring_nodes.has(old_id):
			new_ring[new_id] = true

	var new_edges: Dictionary[Vector2i, float] = {}
	for key: Vector2i in draft.edges:
		if remap.has(key.x) and remap.has(key.y):
			var a: int = remap[key.x]
			var b: int = remap[key.y]
			new_edges[Vector2i(mini(a, b), maxi(a, b))] = draft.edges[key]

	for i: int in draft.anchors.size():
		draft.anchors[i] = remap.get(draft.anchors[i], -1)
	draft.pts = new_pts
	draft.edges = new_edges
	draft.pinned = new_pinned
	draft.protected = new_protected
	draft.plazas = new_plazas
	draft.ring_nodes = new_ring

static func _active_nodes(draft: GraphDraft) -> Array[int]:
	var out: Array[int] = []
	var degs := draft.degrees()
	for id: int in draft.pts.size():
		if degs[id] > 0:
			out.append(id)
	return out

static func _inside_wall(pos: Vector2, wall_outline: PackedVector2Array, inset: float) -> bool:
	if not Geometry2D.is_point_in_polygon(pos, wall_outline):
		return false
	var min_d2 := inset * inset
	var count := wall_outline.size()
	for i: int in count:
		var a := wall_outline[i]
		var b := wall_outline[(i + 1) % count]
		if Geometry2D.get_closest_point_to_segment(pos, a, b).distance_squared_to(pos) < min_d2:
			return false
	return true

static func _nearest_edge_distance(draft: GraphDraft, pos: Vector2, ignore_node: int) -> float:
	var best := INF
	for key: Vector2i in draft.edges:
		if key.x == ignore_node or key.y == ignore_node:
			continue
		var d := Geometry2D.get_closest_point_to_segment(pos, draft.pts[key.x], draft.pts[key.y]).distance_to(pos)
		if d < best:
			best = d
	return best

static func _too_close_to_other_edges(draft: GraphDraft, pos: Vector2, ignore_node: int,
		min_dist: float) -> bool:
	var d2 := min_dist * min_dist
	for id: int in draft.pts.size():
		if id == ignore_node:
			continue
		if draft.pts[id].distance_squared_to(pos) < d2:
			return true
	for key: Vector2i in draft.edges:
		if key.x == ignore_node or key.y == ignore_node:
			continue
		if Geometry2D.get_closest_point_to_segment(pos, draft.pts[key.x], draft.pts[key.y]).distance_squared_to(pos) < d2:
			return true
	return false

static func _angle_clear(draft: GraphDraft, node: int, dir: Vector2, min_rad: float) -> bool:
	var p := draft.pts[node]
	for nb: int in draft.neighbors(node):
		var other := (draft.pts[nb] - p).normalized()
		if absf(dir.angle_to(other)) < min_rad:
			return false
	return true

static func _can_connect(draft: GraphDraft, a: int, b: int, min_rad: float) -> bool:
	if a == b or draft.has_edge(a, b):
		return false
	var pa := draft.pts[a]
	var pb := draft.pts[b]
	var dir_ab := (pb - pa).normalized()
	if not _angle_clear(draft, a, dir_ab, min_rad):
		return false
	if not _angle_clear(draft, b, -dir_ab, min_rad):
		return false
	if not _first_crossing(draft, pa, pb, a, b).is_empty():
		return false
	for node: int in draft.pts.size():
		if node == a or node == b:
			continue
		if Geometry2D.get_closest_point_to_segment(draft.pts[node], pa, pb).distance_to(draft.pts[node]) < 24.0:
			return false
	return true

static func _find_snap_node(draft: GraphDraft, pos: Vector2, from_id: int,
		snap_radius: float, max_seg: float) -> int:
	var best := -1
	var best_d2 := snap_radius * snap_radius
	var from_pos := draft.pts[from_id]
	for id: int in draft.pts.size():
		if id == from_id or draft.has_edge(from_id, id):
			continue
		if draft.neighbors(id).is_empty():
			continue
		var d2 := pos.distance_squared_to(draft.pts[id])
		if d2 < best_d2 and from_pos.distance_to(draft.pts[id]) <= max_seg:
			best_d2 = d2
			best = id
	return best

static func _first_crossing(draft: GraphDraft, from_pos: Vector2, to_pos: Vector2,
		ignore_a: int, ignore_b: int) -> Dictionary:
	var best_dist := INF
	var best: Dictionary = {}
	for key: Vector2i in draft.edges:
		if key.x == ignore_a or key.y == ignore_a or key.x == ignore_b or key.y == ignore_b:
			continue
		var c := draft.pts[key.x]
		var d := draft.pts[key.y]
		var hit: Variant = Geometry2D.segment_intersects_segment(from_pos, to_pos, c, d)
		if hit == null:
			continue
		var pt := (hit as Vector2).round()
		var dist := from_pos.distance_to(pt)
		if dist < best_dist:
			best_dist = dist
			best = {"edge": key, "point": pt}
	return best

static func _split_and_connect(draft: GraphDraft, from_id: int, hit: Dictionary,
		width: float, max_edge_length: float) -> int:
	var edge: Vector2i = hit["edge"]
	var pt: Vector2 = hit["point"]
	var pa := draft.pts[edge.x]
	var pb := draft.pts[edge.y]
	var pf := draft.pts[from_id]
	var max_seg := max_edge_length * 0.92

	# Snap directly to an endpoint if the crossing is close to it.
	if pt.distance_to(pa) < 42.0:
		if pf.distance_to(pa) >= 36.0 and pf.distance_to(pa) <= max_seg \
				and _can_connect(draft, from_id, edge.x, MIN_JUNCTION_ANGLE_RAD * 0.8):
			draft.add_edge(from_id, edge.x, width)
			return edge.x
		return -1
	if pt.distance_to(pb) < 42.0:
		if pf.distance_to(pb) >= 36.0 and pf.distance_to(pb) <= max_seg \
				and _can_connect(draft, from_id, edge.y, MIN_JUNCTION_ANGLE_RAD * 0.8):
			draft.add_edge(from_id, edge.y, width)
			return edge.y
		return -1

	if pf.distance_to(pt) < 40.0 or pf.distance_to(pt) > max_seg:
		return -1
	var dir_edge := (pb - pa).normalized()
	var dir_in := (pt - pf).normalized()
	if absf(dir_edge.dot(dir_in)) > cos(MIN_JUNCTION_ANGLE_RAD * 0.85):
		return -1
	if not _angle_clear(draft, from_id, dir_in, MIN_JUNCTION_ANGLE_RAD * 0.85):
		return -1
	for node: int in draft.pts.size():
		if node == from_id or node == edge.x or node == edge.y:
			continue
		if draft.pts[node].distance_to(pt) < 34.0:
			return -1
		if Geometry2D.get_closest_point_to_segment(draft.pts[node], pf, pt).distance_to(draft.pts[node]) < 24.0:
			return -1

	var orig_w := draft.edges[edge]
	draft.erase_edge(edge.x, edge.y)
	var mid := draft.add_node(pt, false, false)
	if draft.ring_nodes.has(edge.x) and draft.ring_nodes.has(edge.y):
		draft.ring_nodes[mid] = true
	draft.add_edge(edge.x, mid, orig_w)
	draft.add_edge(mid, edge.y, orig_w)
	draft.add_edge(from_id, mid, width)
	return mid

static func _signed_area(points: PackedVector2Array) -> float:
	var area := 0.0
	for i: int in points.size():
		area += points[i].cross(points[(i + 1) % points.size()])
	return area * 0.5

static func _shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i: int in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var item: Variant = items[i]
		items[i] = items[j]
		items[j] = item
