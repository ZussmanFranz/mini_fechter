@tool
class_name TownStreets
extends RefCounted
## Grows a street skeleton, then wraps its occupied area in a curtain wall.

## Keeps the graph terminal inside the navigation bake inset at the gate.
const GATE_NAV_MARGIN := Level.AGENT_RADIUS + Level.CELL_SIZE * 0.5
## Keeps the wall beyond the graph clearance inset, with room for the curtain.
const WALL_INSET := LevelChecks.NODE_CLEARANCE + 4.0
## Bounds work per endpoint pair; the spacing, not the search budget, shapes bends.
const SECONDARY_BEND_TRIES := 4
## Ignores zero-area fragments from polygon clipping, in square pixels.
const POLYGON_AREA_EPSILON := 0.001


# === Build ===

## Fills the street and wall fields; the caller owns the seed and later passes.
static func build(layout: TownLayout, settings: TownGenSettings, rng: RandomNumberGenerator) -> void:
	var width := clampf(settings.artery_base_width * settings.street_width_scale,
			TownGenSettings.MIN_STREET_WIDTH, settings.artery_max_width)
	var secondary_width := clampf(settings.secondary_base_width * settings.street_width_scale,
			TownGenSettings.MIN_STREET_WIDTH, settings.secondary_max_width)
	var safe_bounds := layout.bounds.grow(
			-WALL_INSET - LevelGeometry.WALL_THICKNESS - width * 0.5 - settings.min_block_depth)
	if not safe_bounds.has_area():
		layout.errors.append("Town bounds cannot fit streets and their wall clearance.")
		return
	var graph := StreetGraph.new()
	var jitter := minf(layout.bounds.size.x, layout.bounds.size.y) * settings.center_jitter * settings.wall_irregularity
	var center := layout.bounds.get_center() + Vector2(rng.randf_range(-jitter, jitter), rng.randf_range(-jitter, jitter))
	layout.center = _add_node(graph, center.clamp(safe_bounds.position, safe_bounds.end))
	var arteries := _grow_arteries(graph, safe_bounds, settings, width, rng)
	var gates := PackedInt32Array()
	for artery: PackedInt32Array in arteries:
		if artery.is_empty():
			layout.errors.append("Not enough room to grow a gate artery.")
			return
		gates.append(artery[-1])

	var plaza_width := width * settings.plaza_width_ratio
	_add_secondaries(graph, arteries, safe_bounds, settings, gates, Vector2(secondary_width, plaza_width))
	_mark_plazas(graph, gates, settings.plaza_count, plaza_width)
	layout.graph = graph
	layout.wall_outline = _build_wall(layout, settings, rng)
	if not _wall_contains_graph(layout.wall_outline, graph, settings):
		layout.errors.append("Wall is invalid or lacks clearance around the streets.")
		return
	layout.wall_inner_face = LevelGeometry.wall_inner_face(layout.wall_outline)
	_extend_gates(graph, gates, layout.wall_outline)
	_finalize_graph(graph, gates, settings)
	layout.errors.append_array(graph.get_errors(settings.max_edge_length))
	if not layout.errors.is_empty():
		return
	if not _nodes_clear(graph):
		layout.errors.append("A street node crowds a non-incident street.")
		return
	layout.anchor_nodes = _pick_anchors(graph, gates, settings.min_start_distance)
	if layout.anchor_nodes.size() != 2:
		layout.errors.append("Gate anchors are too close along the streets.")
		return


# === Skeleton ===

static func _ray_reach(bounds: Rect2, from: Vector2, direction: Vector2) -> float:
	var x := bounds.end.x if direction.x > 0.0 else bounds.position.x
	var y := bounds.end.y if direction.y > 0.0 else bounds.position.y
	return minf((x - from.x) / direction.x if not is_zero_approx(direction.x) else INF,
			(y - from.y) / direction.y if not is_zero_approx(direction.y) else INF)


static func _grow_arteries(graph: StreetGraph, bounds: Rect2, settings: TownGenSettings,
		width: float, rng: RandomNumberGenerator) -> Array[PackedInt32Array]:
	var center := graph.positions[0]
	var spacing := TAU / settings.gate_count
	var axis := rng.randf_range(0.0, TAU)
	var irregularity := settings.wall_irregularity
	var arteries: Array[PackedInt32Array] = []
	for gate: int in settings.gate_count:
		var angle := axis + gate * spacing
		if gate != 0:
			angle += rng.randf_range(-settings.gate_angle_jitter, settings.gate_angle_jitter) * spacing * irregularity
		var ray := Vector2.from_angle(angle)
		var radius := _ray_reach(bounds, center, ray) * (1.0 - rng.randf_range(0.0,
				settings.artery_reach_variation) * irregularity)
		var phase := rng.randf_range(0.0, TAU)
		var frequency := rng.randf_range(settings.artery_frequency_min, settings.artery_frequency_max) * TAU
		var artery := PackedInt32Array()
		var last := 0
		for _step: int in settings.max_artery_steps:
			var from := graph.positions[last]
			var distance := from.distance_to(center)
			if distance >= radius:
				break
			var t := distance / radius
			var heading := angle + (sin(t * frequency + phase) * settings.artery_heading_swing
					+ rng.randf_range(-settings.artery_heading_jitter, settings.artery_heading_jitter)) * irregularity
			var direction := Vector2.from_angle(heading)
			var length := minf(settings.artery_step * rng.randf_range(1.0 - settings.artery_step_variation,
					1.0 + settings.artery_step_variation),
					minf(_ray_reach(bounds, from, direction), radius - distance))
			if length < settings.artery_step * settings.min_gate_step:
				break
			var next := _add_node(graph, from + direction * length)
			_add_edge(graph, last, next, width)
			artery.append(next)
			last = next
		arteries.append(artery)
	return arteries


static func _add_secondaries(graph: StreetGraph, arteries: Array[PackedInt32Array], bounds: Rect2,
		settings: TownGenSettings, gates: PackedInt32Array, widths: Vector2) -> void:
	if settings.secondary_count == 0:
		return
	var pairs: Array[Vector2i] = []
	var branch_for: Dictionary[int, int] = {}
	var sectors := PackedInt32Array()
	for i: int in arteries.size():
		sectors.append(i)
		for node: int in arteries[i]:
			branch_for[node] = i
	for i: int in arteries.size():
		for j: int in range(i + 1, arteries.size()):
			for a: int in range(arteries[i].size() - 1):
				for b: int in range(arteries[j].size() - 1):
					pairs.append(Vector2i(arteries[i][a], arteries[j][b]))
	pairs.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var first := graph.positions[a.x].distance_squared_to(graph.positions[a.y])
		var second := graph.positions[b.x].distance_squared_to(graph.positions[b.y])
		return a < b if first == second else first < second)
	var nearby: Dictionary[int, PackedInt32Array] = {}
	for artery: PackedInt32Array in arteries:
		var distances := PackedFloat32Array([0.0])
		for node: int in artery:
			distances.append(distances[-1] + _edge_length(graph, node - 1))
		for i: int in range(artery.size() - 1):
			var edges := PackedInt32Array()
			for j: int in artery.size():
				var gap := maxf(distances[j] - distances[i + 1], distances[i + 1] - distances[j + 1])
				if gap < settings.min_block_depth:
					edges.append(artery[j] - 1)
			nearby[artery[i]] = edges
	var limit := settings.artery_step * settings.max_secondary_steps
	var added := 0
	var linked_pairs: Dictionary[Vector2i, bool] = {}
	for pair: Vector2i in pairs:
		var branch_pair := Vector2i(branch_for[pair.x], branch_for[pair.y])
		var sector_a := sectors[branch_pair.x]
		var sector_b := sectors[branch_pair.y]
		# Extra links can divide a block, but cannot close a circuit around the hub.
		if sector_a == sector_b and not linked_pairs.has(branch_pair):
			continue
		var a := graph.positions[pair.x]
		var b := graph.positions[pair.y]
		if a.distance_to(b) > limit:
			break
		var exempt: PackedInt32Array = nearby[pair.x] + nearby[pair.y]
		var path := PackedVector2Array([a, b])
		if not _try_secondary(graph, pair, path, settings, exempt, gates, widths):
			path.clear()
			var offset := a.direction_to(b).orthogonal() * settings.min_block_depth
			for step: int in range(1, SECONDARY_BEND_TRIES + 1):
				var depth := step * settings.secondary_bend_spacing
				for side: float in [1.0, -1.0]:
					var middle := (a + b) * 0.5 + offset * depth * side
					if not bounds.has_point(middle) or a.distance_to(middle) + middle.distance_to(b) > limit:
						continue
					var bent := PackedVector2Array([a, middle, b])
					if _try_secondary(graph, pair, bent, settings, exempt, gates, widths):
						path = bent
						break
				if not path.is_empty():
					break
			if path.is_empty():
				continue
		linked_pairs[branch_pair] = true
		for i: int in sectors.size():
			if sectors[i] == sector_b:
				sectors[i] = sector_a
		added += 1
		if added == settings.secondary_count:
			break


## Trials include plaza widening, which can change blocks away from the new link.
static func _try_secondary(graph: StreetGraph, ends: Vector2i, path: PackedVector2Array,
		settings: TownGenSettings, exempt: PackedInt32Array, gates: PackedInt32Array, widths: Vector2) -> bool:
	if not _secondary_clear(graph, ends, path, settings, exempt):
		return false
	var index := graph.positions.size()
	var positions := graph.positions.duplicate()
	var kinds := graph.kinds.duplicate()
	var edges := graph.edges.duplicate()
	var edge_widths := graph.widths.duplicate()
	if path.size() == 3:
		positions.append(path[1])
		kinds.append(StreetGraph.Kind.BEND)
		edges.append_array(PackedInt32Array([ends.x, index]))
		edge_widths.append(widths.x)
		index += 1
	edges.append_array(PackedInt32Array([index - 1 if path.size() == 3 else ends.x, ends.y]))
	edge_widths.append(widths.x)
	var finished := StreetGraph.new()
	finished.positions = positions.duplicate()
	finished.kinds = kinds.duplicate()
	finished.edges = edges.duplicate()
	finished.widths = edge_widths.duplicate()
	_mark_plazas(finished, gates, settings.plaza_count, widths.y)
	_finalize_graph(finished, gates, settings)
	if not _blocks_fit(finished, settings):
		return false
	graph.positions = positions
	graph.kinds = kinds
	graph.edges = edges
	graph.widths = edge_widths
	return true


static func _secondary_clear(graph: StreetGraph, ends: Vector2i, path: PackedVector2Array,
		settings: TownGenSettings, exempt: PackedInt32Array) -> bool:
	var angle := deg_to_rad(settings.min_junction_angle_deg)
	if path.size() == 3 and absf((path[0] - path[1]).angle_to(path[2] - path[1])) < angle:
		return false
	for i: int in range(path.size() - 1):
		if path[i].distance_to(path[i + 1]) < StreetGraph.MIN_EDGE_LENGTH:
			return false
	for id: int in graph.widths.size():
		var a := graph.edges[2 * id]
		var b := graph.edges[2 * id + 1]
		var at_start := a == ends.x or b == ends.x
		var at_end := a == ends.y or b == ends.y
		if at_start and at_end:
			return false
		if at_start or at_end:
			var end := ends.x if at_start else ends.y
			var neighbor := b if a == end else a
			var existing := graph.positions[neighbor] - graph.positions[end]
			var outgoing := path[1] - path[0] if at_start else path[-2] - path[-1]
			if absf(outgoing.angle_to(existing)) < angle:
				return false
		for i: int in range(path.size() - 1):
			if (at_start and i == 0) or (at_end and i == path.size() - 2):
				continue
			var closest := Geometry2D.get_closest_points_between_segments(path[i], path[i + 1],
					graph.positions[a], graph.positions[b])
			# Nearby segments on the endpoint arteries converge at the junction.
			# They still need embedding clearance, but do not define another block.
			if closest[0].distance_to(closest[1]) < StreetGraph.MIN_EDGE_LENGTH:
				return false
			if exempt.has(id):
				continue
			var from := path[i]
			var to := path[i + 1]
			var inset := settings.min_block_depth * 0.5
			var direction := from.direction_to(to)
			var trim_start := inset if i == 0 else 0.0
			var trim_end := inset if i == path.size() - 2 else 0.0
			if from.distance_to(to) <= trim_start + trim_end:
				continue
			closest = Geometry2D.get_closest_points_between_segments(from + direction * trim_start,
					to - direction * trim_end, graph.positions[a], graph.positions[b])
			if closest[0].distance_to(closest[1]) < settings.min_block_depth:
				return false
	return true


static func _extend_gates(graph: StreetGraph, gates: PackedInt32Array, wall: PackedVector2Array) -> void:
	var walkable := Geometry2D.offset_polygon(LevelGeometry.wall_inner_face(wall),
			-GATE_NAV_MARGIN, Geometry2D.JOIN_MITER)
	var reach := _largest_polygon(walkable)
	var span := _wall_span(wall)
	for gate: int in gates:
		var from := graph.positions[gate]
		var previous := graph.positions[graph.get_neighbors(gate)[0]]
		var direction := previous.direction_to(from)
		var distance := INF
		var end := from + direction * span
		for i: int in reach.size():
			var hit: Variant = Geometry2D.segment_intersects_segment(from, end, reach[i], reach[(i + 1) % reach.size()])
			if hit is Vector2:
				distance = minf(distance, from.distance_to(hit))
		if is_finite(distance):
			graph.positions[gate] = from + direction * distance


static func _wall_span(wall: PackedVector2Array) -> float:
	var bounds := Rect2(wall[0], Vector2.ZERO)
	for point: Vector2 in wall:
		bounds = bounds.expand(point)
	return bounds.size.length()


static func _mark_plazas(graph: StreetGraph, gates: PackedInt32Array, count: int, width: float) -> void:
	graph.kinds[0] = StreetGraph.Kind.SQUARE
	var candidates: Array[int] = []
	for id: int in graph.widths.size():
		var a := graph.edges[2 * id]
		var b := graph.edges[2 * id + 1]
		if a == 0 or b == 0:
			graph.widths[id] = width
		elif not gates.has(a) and not gates.has(b) and graph.get_neighbors(a).size() == 2 \
				and graph.get_neighbors(b).size() == 2 and _edge_length(graph, id) >= 2.0 * StreetGraph.MIN_EDGE_LENGTH:
			candidates.append(id)
	candidates.sort_custom(func(a: int, b: int) -> bool:
		var first := _edge_length(graph, a)
		var second := _edge_length(graph, b)
		return a < b if first == second else first > second)
	for i: int in mini(count - 1, candidates.size()):
		var id := candidates[i]
		var a := graph.edges[2 * id]
		var b := graph.edges[2 * id + 1]
		var plaza := _add_node(graph, graph.positions[a].lerp(graph.positions[b], 0.5), StreetGraph.Kind.SQUARE)
		graph.edges[2 * id + 1] = plaza
		graph.widths[id] = width
		_add_edge(graph, plaza, b, width)


# === Graph Contract ===

static func _add_node(graph: StreetGraph, point: Vector2, kind: StreetGraph.Kind = StreetGraph.Kind.BEND) -> int:
	var id := graph.positions.size()
	graph.positions.append(point)
	graph.kinds.append(kind)
	return id


static func _add_edge(graph: StreetGraph, a: int, b: int, width: float) -> void:
	graph.edges.append_array(PackedInt32Array([a, b]))
	graph.widths.append(width)


static func _edge_length(graph: StreetGraph, id: int) -> float:
	return graph.positions[graph.edges[2 * id]].distance_to(graph.positions[graph.edges[2 * id + 1]])


static func _finalize_graph(graph: StreetGraph, gates: PackedInt32Array, settings: TownGenSettings) -> void:
	var edges := graph.edges
	var widths := graph.widths
	graph.edges = PackedInt32Array()
	graph.widths = PackedFloat32Array()
	for id: int in widths.size():
		var a := edges[2 * id]
		var b := edges[2 * id + 1]
		var from := graph.positions[a]
		var to := graph.positions[b]
		var pieces := ceili(from.distance_to(to) / (settings.max_edge_length * settings.edge_subdivision_factor))
		var last := a
		for piece: int in range(1, pieces):
			var next := _add_node(graph, from.lerp(to, float(piece) / pieces))
			_add_edge(graph, last, next, widths[id])
			last = next
		_add_edge(graph, last, b, widths[id])
	for id: int in graph.positions.size():
		if graph.kinds[id] == StreetGraph.Kind.SQUARE:
			continue
		var degree := graph.get_neighbors(id).size()
		if degree >= 3 or gates.has(id):
			graph.kinds[id] = StreetGraph.Kind.CROSSING
		elif degree == 1:
			graph.kinds[id] = StreetGraph.Kind.DEAD_END


static func _nodes_clear(graph: StreetGraph) -> bool:
	for id: int in graph.widths.size():
		var a := graph.edges[2 * id]
		var b := graph.edges[2 * id + 1]
		for node: int in graph.positions.size():
			if node == a or node == b:
				continue
			var point := graph.positions[node]
			var closest := Geometry2D.get_closest_point_to_segment(point, graph.positions[a], graph.positions[b])
			if point.distance_to(closest) < StreetGraph.MIN_EDGE_LENGTH:
				return false
	return true


static func _pick_anchors(graph: StreetGraph, gates: PackedInt32Array, minimum: float) -> PackedInt32Array:
	var best := -INF
	var anchors := PackedInt32Array()
	for i: int in gates.size():
		var distances := LevelChecks.get_distances(graph, gates[i])
		for j: int in range(i + 1, gates.size()):
			if distances[gates[j]] > best:
				best = distances[gates[j]]
				anchors = PackedInt32Array([gates[i], gates[j]])
	return anchors if best >= maxf(minimum, LevelChecks.get_diameter(graph) * 0.5) else PackedInt32Array()


# === Street Footprints ===

static func _street_footprints(graph: StreetGraph, settings: TownGenSettings) -> Array[PackedVector2Array]:
	var radii := PackedFloat32Array()
	radii.resize(graph.positions.size())
	var pieces: Array[PackedVector2Array] = []
	for id: int in graph.widths.size():
		var a := graph.edges[2 * id]
		var b := graph.edges[2 * id + 1]
		var radius := graph.widths[id] * 0.5
		radii[a] = maxf(radii[a], radius)
		radii[b] = maxf(radii[b], radius)
		var from := graph.positions[a]
		var to := graph.positions[b]
		var normal := from.direction_to(to).orthogonal() * radius
		pieces.append(PackedVector2Array([from + normal, to + normal, to - normal, from - normal]))
	for id: int in radii.size():
		var disc := PackedVector2Array()
		for i: int in settings.junction_sides:
			disc.append(graph.positions[id] + Vector2.from_angle(TAU * i / settings.junction_sides) * radii[id])
		pieces.append(disc)
	return pieces


## A valid wall surrounds all face boundaries, so clipping enclosed faces to it
## is a no-op. Clip street footprints before measuring area and usable depth.
static func _blocks_fit(graph: StreetGraph, settings: TownGenSettings) -> bool:
	var streets := _street_footprints(graph, settings)
	for face: PackedVector2Array in _bounded_faces(graph):
		var pieces: Array[PackedVector2Array] = [face]
		for street: PackedVector2Array in streets:
			var remainder: Array[PackedVector2Array] = []
			for piece: PackedVector2Array in pieces:
				for part: PackedVector2Array in Geometry2D.clip_polygons(piece, street):
					var area := _signed_area(part)
					if area < -POLYGON_AREA_EPSILON:
						return false # Interior street island: do not count its area as land.
					if area > POLYGON_AREA_EPSILON:
						remainder.append(part)
			pieces = remainder
		if pieces.is_empty():
			return false
		for piece: PackedVector2Array in pieces:
			if _signed_area(piece) < settings.min_block_area or Geometry2D.offset_polygon(
					piece, -settings.house_depth_min, Geometry2D.JOIN_ROUND).is_empty():
				return false
	return true


## Walk each directed edge once, keeping the land on the same side of the walk.
static func _bounded_faces(graph: StreetGraph) -> Array[PackedVector2Array]:
	var order: Array[Array] = []
	for node: int in graph.positions.size():
		var neighbors: Array[int] = []
		neighbors.assign(graph.get_neighbors(node))
		var origin := graph.positions[node]
		neighbors.sort_custom(func(a: int, b: int) -> bool:
			return (graph.positions[a] - origin).angle() < (graph.positions[b] - origin).angle())
		order.append(neighbors)
	var visited: Dictionary[Vector2i, bool] = {}
	var faces: Array[PackedVector2Array] = []
	for a: int in order.size():
		for b: int in order[a]:
			var start := Vector2i(a, b)
			var edge := start
			var face := PackedVector2Array()
			while not visited.has(edge):
				visited[edge] = true
				face.append(graph.positions[edge.x])
				var choices: Array[int] = order[edge.y]
				edge = Vector2i(edge.y, choices[choices.find(edge.x) - 1])
			if edge == start and _signed_area(face) > POLYGON_AREA_EPSILON:
				faces.append(face)
	return faces


static func _signed_area(polygon: PackedVector2Array) -> float:
	var area := 0.0
	for i: int in polygon.size():
		area += (polygon[i] - polygon[0]).cross(polygon[(i + 1) % polygon.size()] - polygon[0])
	return area * 0.5


# === Wall Envelope ===

static func _build_wall(layout: TownLayout, settings: TownGenSettings,
		rng: RandomNumberGenerator) -> PackedVector2Array:
	var graph := layout.graph
	var pieces: Array[PackedVector2Array] = []
	for footprint: PackedVector2Array in _street_footprints(graph, settings):
		_union_into(pieces, footprint)
	if pieces.size() != 1:
		layout.errors.append("Street footprint union is disconnected.")
		return PackedVector2Array()

	var wall_pad := LevelGeometry.WALL_THICKNESS
	var depth := settings.min_block_depth + wall_pad
	var envelope := _largest_polygon(Geometry2D.offset_polygon(pieces[0], depth, Geometry2D.JOIN_ROUND))
	var cap := _largest_polygon(Geometry2D.offset_polygon(pieces[0],
			settings.max_block_depth + wall_pad, Geometry2D.JOIN_ROUND))
	var box := layout.bounds.grow(-WALL_INSET)
	var center := graph.positions[layout.center]
	var half_size := box.size * 0.5
	var body_center := box.get_center()
	var phase_a := rng.randf_range(0.0, TAU)
	var phase_b := rng.randf_range(0.0, TAU)
	var amplitude := settings.wall_lobe_amplitude * settings.wall_irregularity
	var fill := settings.wall_body_fill
	var spacing := settings.wall_vertex_spacing * settings.wall_spacing_scale
	var count := clampi(ceili(PI * (half_size.x + half_size.y) / spacing),
			settings.min_wall_vertices, settings.max_wall_vertices)
	var wall := PackedVector2Array()
	# Blend radii, not vertex indices: both shapes share the same ordered rays.
	# The clearance envelope is the floor even at the deepest seeded waist.
	for i: int in count:
		var theta := TAU * i / count + phase_a
		var ray := Vector2.from_angle(theta)
		var reach := _ray_reach(box, center, ray)
		# Cast beyond the box: clipping the ray first would miss an envelope exit past the inset.
		var end := center + ray * (box.size.length() + depth)
		var street_radius := 0.0
		for j: int in envelope.size():
			var hit: Variant = Geometry2D.segment_intersects_segment(center, end, envelope[j],
					envelope[(j + 1) % envelope.size()])
			if hit is Vector2:
				street_radius = maxf(street_radius, center.distance_to(hit))
		var ellipse_ray := ray / half_size
		var ellipse_center := (center - body_center) / half_size
		var projection := ellipse_ray.dot(ellipse_center)
		var scale := ellipse_ray.length_squared()
		var ellipse_radius := (sqrt(projection * projection + scale * (1.0 - ellipse_center.length_squared()))
				- projection) / scale
		var lobe := sin(settings.wall_lobe_harmonic * theta + phase_a) \
				+ sin(settings.wall_secondary_harmonic * theta + phase_b)
		var body_radius := ellipse_radius * (settings.wall_body_radius + amplitude * lobe)
		var radius := lerpf(street_radius, maxf(street_radius, body_radius), fill)
		wall.append(center + ray * minf(radius, reach))
	# Restore clearance where coarse radial chords cut across the inner envelope.
	wall = _largest_polygon(Geometry2D.merge_polygons(wall, envelope))
	wall = _largest_polygon(Geometry2D.intersect_polygons(wall, cap))
	wall = _largest_polygon(Geometry2D.intersect_polygons(wall, Level.rect_outline(box)))
	# Clipping can leave a zero-length edge at a shared vertex.
	wall = _dedupe_wall(wall)
	_simplify_wall(wall, graph, settings)
	return wall


static func _dedupe_wall(wall: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point: Vector2 in wall:
		if out.is_empty() or not point.is_equal_approx(out[-1]):
			out.append(point)
	if out.size() > 1 and out[0].is_equal_approx(out[-1]):
		out.remove_at(out.size() - 1)
	return out


static func _union_into(pieces: Array[PackedVector2Array], polygon: PackedVector2Array) -> void:
	var i := 0
	while i < pieces.size():
		var merged := Geometry2D.merge_polygons(pieces[i], polygon)
		var outlines: Array[PackedVector2Array] = []
		for part: PackedVector2Array in merged:
			# Holes enclosed by streets are inside the town, not separate wall pieces.
			if not Geometry2D.is_polygon_clockwise(part):
				outlines.append(part)
		if outlines.size() == 1:
			polygon = outlines[0]
			pieces.remove_at(i)
			i = 0
		else:
			i += 1
	pieces.append(polygon)


static func _largest_polygon(polygons: Array[PackedVector2Array]) -> PackedVector2Array:
	var largest := PackedVector2Array()
	var best := 0.0
	for polygon: PackedVector2Array in polygons:
		var area := 0.0
		for i: int in polygon.size():
			area += polygon[i].cross(polygon[(i + 1) % polygon.size()])
		if absf(area) > best:
			largest = polygon
			best = absf(area)
	return largest


static func _simplify_wall(wall: PackedVector2Array, graph: StreetGraph, settings: TownGenSettings) -> void:
	var minimum := settings.min_wall_edge_length()
	while wall.size() > settings.min_wall_vertices:
		var drop := -1
		var best := INF
		for i: int in wall.size():
			var before := wall[i - 1]
			var point := wall[i]
			var after := wall[(i + 1) % wall.size()]
			var is_short := minf(before.distance_to(point), point.distance_to(after)) < minimum
			if not is_short and wall.size() <= settings.max_wall_vertices:
				continue
			var deviation := point.distance_to(Geometry2D.get_closest_point_to_segment(point, before, after))
			if deviation >= best or not _wall_edge_clears_graph(before, after, graph, settings):
				continue
			# Bridge short dents after clipping; the chord stays inside the rectangular bounds.
			if not is_short and (point - before).cross(after - point) < 0.0:
				continue
			best = deviation
			drop = i
		if drop < 0:
			break
		wall.remove_at(drop)


static func _is_simple(wall: PackedVector2Array) -> bool:
	for i: int in wall.size():
		var a := wall[i]
		var b := wall[(i + 1) % wall.size()]
		if a == b:
			return false
		for j: int in range(i + 2, wall.size() - int(i == 0)):
			if Geometry2D.segment_intersects_segment(a, b, wall[j], wall[(j + 1) % wall.size()]) != null:
				return false
	return true


static func _wall_contains_graph(wall: PackedVector2Array, graph: StreetGraph, settings: TownGenSettings) -> bool:
	if wall.size() < settings.min_wall_vertices or Geometry2D.is_polygon_clockwise(wall) or not _is_simple(wall):
		return false
	for point: Vector2 in graph.positions:
		if not Geometry2D.is_point_in_polygon(point, wall):
			return false
	var minimum := settings.min_wall_edge_length()
	for i: int in wall.size():
		var next := wall[(i + 1) % wall.size()]
		if wall[i].distance_to(next) < minimum or not _wall_edge_clears_graph(wall[i], next, graph, settings):
			return false
	var inner := LevelGeometry.wall_inner_face(wall)
	var towers: Array[Vector3] = []
	for i: int in wall.size():
		var tower := LevelGeometry.tower_circle(wall, i, inner)
		for other: Vector3 in towers:
			var distance := Vector2(tower.x, tower.y).distance_to(Vector2(other.x, other.y))
			if distance <= (tower.z + other.z) * TownGenSettings.TOWER_CLEARANCE_FACTOR:
				return false
		towers.append(tower)
	return true


static func _wall_edge_clears_graph(from: Vector2, to: Vector2, graph: StreetGraph, settings: TownGenSettings) -> bool:
	for id: int in graph.widths.size():
		var a := graph.positions[graph.edges[2 * id]]
		var b := graph.positions[graph.edges[2 * id + 1]]
		var required := graph.widths[id] * 0.5 \
				+ settings.min_block_depth * settings.wall_clearance_fraction \
				+ LevelGeometry.WALL_THICKNESS
		var closest := Geometry2D.get_closest_points_between_segments(a, b, from, to)
		if closest[0].distance_squared_to(closest[1]) < required * required:
			return false
	return true
