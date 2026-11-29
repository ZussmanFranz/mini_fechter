@tool
class_name TownBlocks
extends RefCounted

static var lot_gap := 6.0
const WALL_GAP := 6.0
const STREET_CLEARANCE_PAD := 2.0
const MIN_STREET_CLEARANCE := 26.0
const MIN_LOT_WIDTH := 22.0
const MIN_LOT_AREA := 16.0
const MAX_SPLIT_GAP := 10.0

static func build(layout: TownLayout, settings: TownGenSettings, rng: RandomNumberGenerator) -> void:
	var graph := layout.graph
	if graph == null or graph.get_node_count() == 0:
		return

	var capsules := _build_street_capsules(graph)
	var raw_faces := _extract_faces(graph)
	var interior_blocks: Array[PackedVector2Array] = []
	var outer_cycle := PackedVector2Array()
	var outer_area := 0.0

	for face: PackedVector2Array in raw_faces:
		var area := _signed_area(face)
		if area > 100.0:
			for sub: PackedVector2Array in _split_pinched_face(face):
				if _signed_area(sub) > 100.0:
					interior_blocks.append(sub)
		elif area < -100.0 and absf(area) > outer_area:
			outer_area = absf(area)
			outer_cycle = face

	var lots: Array[PackedVector2Array] = []
	for block: PackedVector2Array in interior_blocks:
		var carved := _subtract_capsules(block, capsules)
		for piece: PackedVector2Array in carved:
			_subdivide_block(lots, piece, settings.max_building_size, rng, 0)

	if layout.wall_outline.size() >= 3 and outer_cycle.size() >= 3:
		var outer_cw := outer_cycle.duplicate()
		outer_cw.reverse()
		var wall_inner := _shrink_wall(layout.wall_outline, WALL_GAP)
		var hub := graph.positions[layout.center]
		var count := wall_inner.size()
		for i: int in count:
			var a := wall_inner[i]
			var b := wall_inner[(i + 1) % count]
			var wedge := PackedVector2Array([hub, a, b])
			var bay_pieces := Geometry2D.clip_polygons(wedge, outer_cw)
			for bay: PackedVector2Array in bay_pieces:
				if _signed_area(bay) <= 200.0:
					continue
				# Inset slightly from the two radial bay cuts so adjacent wall bays keep lot_gap.
				var inset_bay := _inset_radial_edges(bay, hub, a, b, lot_gap * 0.5)
				for sub: PackedVector2Array in inset_bay:
					var carved := _subtract_capsules(sub, capsules)
					for piece: PackedVector2Array in carved:
						_subdivide_block(lots, piece, settings.max_building_size, rng, 0)

	for lot: PackedVector2Array in lots:
		layout.buildings.append(lot)

static func _build_street_capsules(graph: StreetGraph) -> Array[Dictionary]:
	var capsules: Array[Dictionary] = []
	for edge: int in graph.widths.size():
		var a := graph.positions[graph.edges[edge * 2]]
		var b := graph.positions[graph.edges[edge * 2 + 1]]
		var radius := maxf(graph.widths[edge] * 0.5 + STREET_CLEARANCE_PAD, MIN_STREET_CLEARANCE)
		var poly := _capsule_poly(a, b, radius)
		capsules.append({"poly": poly, "box": _bbox(poly)})

	# Add wider plaza aprons around SQUARE nodes.
	var node_radii := PackedFloat32Array()
	node_radii.resize(graph.get_node_count())
	for edge: int in graph.widths.size():
		var w := graph.widths[edge]
		node_radii[graph.edges[edge * 2]] = maxf(node_radii[graph.edges[edge * 2]], w)
		node_radii[graph.edges[edge * 2 + 1]] = maxf(node_radii[graph.edges[edge * 2 + 1]], w)
	for id: int in graph.get_node_count():
		if graph.kinds[id] != StreetGraph.Kind.SQUARE:
			continue
		var radius := maxf(node_radii[id] * 0.5 + 8.0, 32.0)
		var poly := _circle_poly(graph.positions[id], radius, 10)
		capsules.append({"poly": poly, "box": _bbox(poly)})
	return capsules

static func _extract_faces(graph: StreetGraph) -> Array[PackedVector2Array]:
	var count := graph.get_node_count()
	var adj: Array[Array] = []
	adj.resize(count)
	for i: int in count:
		adj[i] = []
	for edge: int in graph.widths.size():
		var a := graph.edges[edge * 2]
		var b := graph.edges[edge * 2 + 1]
		adj[a].append(b)
		adj[b].append(a)

	# Peel degree-1 spurs (iteratively) to isolate the 2-core planar cycle graph.
	var alive := PackedByteArray()
	alive.resize(count)
	alive.fill(1)
	var deg := PackedInt32Array()
	deg.resize(count)
	var queue: Array[int] = []
	for i: int in count:
		deg[i] = adj[i].size()
		if deg[i] <= 1:
			queue.append(i)
	var head := 0
	while head < queue.size():
		var u := queue[head]
		head += 1
		if alive[u] == 0:
			continue
		alive[u] = 0
		for v: int in adj[u]:
			if alive[v] == 1:
				deg[v] -= 1
				if deg[v] <= 1:
					queue.append(v)

	# Sort outgoing neighbors ascending by angle in Y-down coordinates.
	var sorted_adj: Array[Array] = []
	sorted_adj.resize(count)
	for v: int in count:
		if alive[v] == 0:
			sorted_adj[v] = []
			continue
		var items: Array[Dictionary] = []
		var pv := graph.positions[v]
		for w: int in adj[v]:
			if alive[w] == 1:
				items.append({"id": w, "angle": (graph.positions[w] - pv).angle()})
		items.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["angle"] < y["angle"])
		var ids: Array[int] = []
		for item: Dictionary in items:
			ids.append(item["id"])
		sorted_adj[v] = ids

	var visited: Dictionary[Vector2i, bool] = {}
	var faces: Array[PackedVector2Array] = []
	for u: int in count:
		if alive[u] == 0:
			continue
		for v: int in sorted_adj[u]:
			var start := Vector2i(u, v)
			if visited.has(start):
				continue
			var poly := PackedVector2Array()
			var curr_u := u
			var curr_v := v
			var guard := 0
			while guard <= count * 2:
				guard += 1
				var he := Vector2i(curr_u, curr_v)
				if visited.has(he):
					break
				visited[he] = true
				poly.append(graph.positions[curr_u])
				var ring: Array = sorted_adj[curr_v]
				var rdeg := ring.size()
				if rdeg == 0:
					break
				var idx := ring.find(curr_u)
				if idx < 0:
					break
				var next_w: int = ring[(idx - 1 + rdeg) % rdeg]
				curr_u = curr_v
				curr_v = next_w
				if curr_u == u and curr_v == v:
					break
			if poly.size() >= 3:
				faces.append(poly)
	return faces

static func _split_pinched_face(poly: PackedVector2Array) -> Array[PackedVector2Array]:
	# If a face touches a bridge vertex twice, split into simple sub-cycles.
	var first_seen: Dictionary[Vector2, int] = {}
	for i: int in poly.size():
		var pt := poly[i]
		if first_seen.has(pt):
			var j: int = first_seen[pt]
			var loop_a := PackedVector2Array()
			for k: int in range(j, i):
				loop_a.append(poly[k])
			var loop_b := PackedVector2Array()
			for k: int in range(0, j):
				loop_b.append(poly[k])
			for k: int in range(i, poly.size()):
				loop_b.append(poly[k])
			var out: Array[PackedVector2Array] = []
			if loop_a.size() >= 3:
				out.append_array(_split_pinched_face(loop_a))
			if loop_b.size() >= 3:
				out.append_array(_split_pinched_face(loop_b))
			return out
		first_seen[pt] = i
	return [poly]

static func _subtract_capsules(poly: PackedVector2Array,
		capsules: Array[Dictionary]) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = [poly]
	for cap: Dictionary in capsules:
		var cap_box: Rect2 = cap["box"]
		var cap_poly: PackedVector2Array = cap["poly"]
		var next_pieces: Array[PackedVector2Array] = []
		for piece: PackedVector2Array in pieces:
			if not _bbox(piece).intersects(cap_box):
				next_pieces.append(piece)
				continue
			var clipped := Geometry2D.clip_polygons(piece, cap_poly)
			for res: PackedVector2Array in clipped:
				if res.size() >= 3 and _signed_area(res) > MIN_LOT_AREA * 0.5:
					next_pieces.append(res)
		pieces = next_pieces
		if pieces.is_empty():
			break
	return pieces

static func _shrink_wall(wall: PackedVector2Array, inset: float) -> PackedVector2Array:
	var parts := Geometry2D.offset_polygon(wall, -inset, Geometry2D.JOIN_MITER)
	var best := PackedVector2Array()
	var best_area := 0.0
	for part: PackedVector2Array in parts:
		var area := _signed_area(part)
		if area > best_area:
			best_area = area
			best = part
	return best if best.size() >= 3 else wall

static func _inset_radial_edges(bay: PackedVector2Array, hub: Vector2, a: Vector2, b: Vector2,
		inset: float) -> Array[PackedVector2Array]:
	var n1 := (a - hub).normalized().orthogonal()
	if n1.dot(b - hub) < 0.0:
		n1 = -n1
	var n2 := (b - hub).normalized().orthogonal()
	if n2.dot(a - hub) < 0.0:
		n2 = -n2
	var result: Array[PackedVector2Array] = []
	for piece: PackedVector2Array in _clip_halfplane(bay, n1, hub.dot(n1) + inset):
		result.append_array(_clip_halfplane(piece, n2, hub.dot(n2) + inset))
	return result

static func _subdivide_block(lots: Array[PackedVector2Array], raw_poly: PackedVector2Array,
		max_building_size: float, rng: RandomNumberGenerator, depth: int) -> void:
	var poly := _simplify_safe(raw_poly, 1.8)
	if poly.size() < 3 or _signed_area(poly) < MIN_LOT_AREA:
		return

	var axis_u := _street_axis(poly)
	if depth > 0:
		axis_u = axis_u.rotated(rng.randf_range(-0.07, 0.07)).normalized()
	var axis_v := axis_u.orthogonal()
	var span := _obb_spans(poly, axis_u, axis_v)
	var span_u: float = span.x
	var span_v: float = span.y
	var reflex := _deepest_reflex_vertex(poly)
	if minf(span_u, span_v) < MIN_LOT_WIDTH:
		_emit_lot(lots, poly, reflex)
		return

	var area := _signed_area(poly)
	var size_cap := max_building_size * rng.randf_range(0.76, 1.06)
	var area_cap := size_cap * size_cap * 0.72
	var need_split := depth < 12 and (maxf(span_u, span_v) > size_cap or area > area_cap or reflex >= 0)
	if not need_split:
		_emit_lot(lots, poly, reflex)
		return

	var split_axis := axis_u if span_u >= span_v else axis_v
	var min_proj: float = span.z if span_u >= span_v else span.w
	var long_span := maxf(span_u, span_v)
	var gap := lot_gap
	if depth >= 1 and long_span > max_building_size * 1.15 and rng.randf() < 0.16:
		gap = rng.randf_range(10.0, MAX_SPLIT_GAP)

	var min_half := MIN_LOT_WIDTH + gap * 0.5 + 4.0
	if long_span < min_half * 2.0:
		_emit_lot(lots, poly, reflex)
		return

	var cut := min_proj + long_span * rng.randf_range(0.38, 0.62)
	if reflex >= 0 and rng.randf() < 0.75:
		# Prefer slicing right through the deepest concave corner along the split axis.
		var r_proj := poly[reflex].dot(split_axis)
		if r_proj >= min_proj + min_half and r_proj <= min_proj + long_span - min_half:
			cut = r_proj
	cut = clampf(cut, min_proj + min_half, min_proj + long_span - min_half)

	var tilt := rng.randf_range(-0.06, 0.06) if depth > 0 else 0.0
	var cut_normal := split_axis.rotated(tilt).normalized()
	var cut_offset := cut
	if absf(tilt) > 0.001:
		var anchor := _centroid(poly)
		cut_offset = anchor.dot(cut_normal) + (cut - anchor.dot(split_axis))

	var left := _clip_halfplane(poly, -cut_normal, -cut_offset + gap * 0.5)
	var right := _clip_halfplane(poly, cut_normal, cut_offset + gap * 0.5)
	if left.is_empty() or right.is_empty():
		_emit_lot(lots, poly, reflex)
		return

	left.append_array(right)
	for piece: PackedVector2Array in left:
		_subdivide_block(lots, piece, max_building_size, rng, depth + 1)

static func _emit_lot(lots: Array[PackedVector2Array], poly: PackedVector2Array, reflex: int) -> void:
	if reflex < 0:
		lots.append(poly)
		return
	# Keep even small convex pieces: dropping them can open a walkable pocket.
	for piece: PackedVector2Array in Geometry2D.decompose_polygon_in_convex(poly):
		if absf(_signed_area(piece)) > 1.0:
			lots.append(_ensure_cw(piece))

static func _street_axis(poly: PackedVector2Array) -> Vector2:
	var best_len := 0.0
	var best_dir := Vector2.RIGHT
	var count := poly.size()
	for i: int in count:
		var edge := poly[(i + 1) % count] - poly[i]
		var l2 := edge.length_squared()
		if l2 > best_len:
			best_len = l2
			best_dir = edge.normalized()
	return best_dir

static func _obb_spans(poly: PackedVector2Array, u: Vector2, v: Vector2) -> Vector4:
	var min_u := INF
	var max_u := -INF
	var min_v := INF
	var max_v := -INF
	for p: Vector2 in poly:
		var pu := p.dot(u)
		var pv := p.dot(v)
		min_u = minf(min_u, pu)
		max_u = maxf(max_u, pu)
		min_v = minf(min_v, pv)
		max_v = maxf(max_v, pv)
	return Vector4(max_u - min_u, max_v - min_v, min_u, min_v)

static func _deepest_reflex_vertex(poly: PackedVector2Array) -> int:
	# For CW polygon in Y-down (signed_area > 0), a reflex corner has cross < 0.
	var count := poly.size()
	var best := -1
	var worst_depth := -0.01
	for i: int in count:
		var prev := poly[(i - 1 + count) % count]
		var curr := poly[i]
		var next := poly[(i + 1) % count]
		var chord := next - prev
		var chord_len := chord.length()
		if chord_len < 1.0:
			continue
		var signed_h := (curr - prev).cross(chord) / chord_len
		if signed_h < worst_depth:
			worst_depth = signed_h
			best = i
	return best

static func _simplify_safe(poly: PackedVector2Array, tolerance: float) -> PackedVector2Array:
	if poly.size() <= 4:
		return poly
	var pts := poly.duplicate()
	var changed := true
	while changed and pts.size() > 4:
		changed = false
		var count := pts.size()
		for i: int in count:
			var prev := pts[(i - 1 + count) % count]
			var curr := pts[i]
			var next := pts[(i + 1) % count]
			var chord := next - prev
			var len := chord.length()
			if len < 0.001:
				pts.remove_at(i)
				changed = true
				break
			# Drop only outward bulges, so the simplified lot stays inside the original.
			var dist := (curr - prev).cross(chord) / len
			if dist >= 0.0 and dist <= tolerance:
				pts.remove_at(i)
				changed = true
				break
	return pts

static func _clip_halfplane(points: PackedVector2Array, normal: Vector2,
		minimum: float) -> Array[PackedVector2Array]:
	# A half-plane can cut a concave lot into multiple separate polygons.
	var tangent := normal.orthogonal()
	var span := _obb_spans(points, normal, tangent)
	var far := span.z + span.x + 1.0
	if far <= minimum:
		return []
	var lo := span.w - 1.0
	var hi := span.w + span.y + 1.0
	var cutter := PackedVector2Array([normal * minimum + tangent * lo,
			normal * far + tangent * lo, normal * far + tangent * hi,
			normal * minimum + tangent * hi])
	return Geometry2D.intersect_polygons(points, cutter)

static func _capsule_poly(a: Vector2, b: Vector2, radius: float) -> PackedVector2Array:
	var delta := b - a
	if delta.length_squared() < 0.001:
		return _circle_poly(a, radius, 10)
	var base_angle := delta.angle()
	var arc_steps := 5
	var poly := PackedVector2Array()
	for i: int in range(arc_steps + 1):
		var ang := base_angle - PI * 0.5 + PI * float(i) / float(arc_steps)
		poly.append(b + Vector2.from_angle(ang) * radius)
	for i: int in range(arc_steps + 1):
		var ang := base_angle + PI * 0.5 + PI * float(i) / float(arc_steps)
		poly.append(a + Vector2.from_angle(ang) * radius)
	return poly

static func _circle_poly(center: Vector2, radius: float, segments: int) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for i: int in segments:
		poly.append(center + Vector2.from_angle(TAU * float(i) / float(segments)) * radius)
	return poly

static func _bbox(points: PackedVector2Array) -> Rect2:
	var box := Rect2(points[0], Vector2.ZERO)
	for p: Vector2 in points:
		box = box.expand(p)
	return box

static func _centroid(points: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p: Vector2 in points:
		sum += p
	return sum / float(points.size())

static func _signed_area(points: PackedVector2Array) -> float:
	var area := 0.0
	var count := points.size()
	for i: int in count:
		area += points[i].cross(points[(i + 1) % count])
	return area * 0.5

static func _ensure_cw(points: PackedVector2Array) -> PackedVector2Array:
	if _signed_area(points) < 0.0:
		var rev := points.duplicate()
		rev.reverse()
		return rev
	return points
