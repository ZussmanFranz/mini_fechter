@tool
class_name TownStreets
extends RefCounted

const PERIMETER_WIDTH := 72.0
const MAX_NODES := 200

static func build(layout: TownLayout, settings: TownGenSettings, rng: RandomNumberGenerator) -> void:
	var inset := PERIMETER_WIDTH * 0.5
	var span := layout.bounds.size - Vector2.ONE * (2.0 * inset)
	var dimensions := Vector2i(maxi(3, roundi(span.x / settings.street_step) + 1),
			maxi(3, roundi(span.y / settings.street_step) + 1))
	if dimensions.x * dimensions.y > MAX_NODES:
		layout.errors.append("Street lattice exceeds %d nodes; increase street spacing." % MAX_NODES)
		return
	layout.dimensions = dimensions
	var step := span / Vector2(dimensions - Vector2i.ONE)
	var jitter := minf(10.0, minf(step.x, step.y) * 0.06)
	var positions := PackedVector2Array()
	var candidates := PackedInt32Array()
	var plazas: Dictionary[int, bool] = {}
	var roads: Dictionary[Vector2i, float] = {}
	for y: int in dimensions.y:
		for x: int in dimensions.x:
			var index := positions.size()
			var position := layout.bounds.position + Vector2.ONE * inset + Vector2(x, y) * step
			if x > 0 and x < dimensions.x - 1:
				position.x += rng.randf_range(-jitter, jitter)
			if y > 0 and y < dimensions.y - 1:
				position.y += rng.randf_range(-jitter, jitter)
			positions.append(position.round())
			if x > 0 and x < dimensions.x - 1 and y > 0 and y < dimensions.y - 1:
				candidates.append(index)
			if x > 0:
				roads[Vector2i(index - 1, index)] = _width(settings, rng, y == 0 or y == dimensions.y - 1)
			if y > 0:
				roads[Vector2i(index - dimensions.x, index)] = _width(settings, rng, x == 0 or x == dimensions.x - 1)
	layout.center = floori(dimensions.y / 2.0) * dimensions.x + floori(dimensions.x / 2.0)
	plazas[layout.center] = true
	var order := Array(candidates)
	_shuffle(order, rng)
	for index: int in order:
		if plazas.size() >= settings.plaza_count:
			break
		plazas[index] = true
	if plazas.size() < settings.plaza_count:
		layout.errors.append("Not enough interior lattice nodes for the requested plazas.")
		return
	for edge: Vector2i in roads:
		if plazas.has(edge.x) or plazas.has(edge.y):
			roads[edge] = maxf(roads[edge], settings.plaza_width)
	var ends := 0
	var target_ends := roundi(positions.size() * settings.dead_end_ratio)
	for id: int in order:
		if ends >= target_ends:
			break
		if plazas.has(id):
			continue
		var incident: Array[Vector2i] = []
		for adjacent: int in [id - dimensions.x, id - 1, id + 1, id + dimensions.x]:
			var key := Vector2i(mini(id, adjacent), maxi(id, adjacent))
			if roads.has(key):
				incident.append(key)
		if incident.size() < 3:
			continue
		var ordered := Array(incident)
		_shuffle(ordered, rng)
		var removed: Dictionary[Vector2i, float] = {}
		for index: int in range(1, ordered.size()):
			var edge: Vector2i = ordered[index]
			if plazas.has(edge.x) or plazas.has(edge.y):
				continue
			removed[edge] = roads[edge]
			roads.erase(edge)
		if removed.size() == incident.size() - 1 and _connected(positions.size(), roads):
			ends += 1
		else:
			roads.merge(removed)
	var removable := roads.keys()
	_shuffle(removable, rng)
	var remove_budget := floori(roads.size() * 0.08)
	var degrees := _degrees(positions.size(), roads)
	for edge: Vector2i in removable:
		if remove_budget == 0:
			break
		if plazas.has(edge.x) or plazas.has(edge.y) or degrees[edge.x] < 3 or degrees[edge.y] < 3:
			continue
		if _on_perimeter(edge, dimensions):
			continue
		var width := roads[edge]
		roads.erase(edge)
		if _connected(positions.size(), roads):
			degrees[edge.x] -= 1
			degrees[edge.y] -= 1
			remove_budget -= 1
		else:
			roads[edge] = width
	layout.graph = _make_graph(positions, roads, plazas, settings.max_edge_length)
	if layout.graph.get_node_count() > MAX_NODES:
		layout.errors.append("Splitting long streets exceeds %d nodes." % MAX_NODES)

static func _make_graph(positions: PackedVector2Array, roads: Dictionary[Vector2i, float],
		plazas: Dictionary[int, bool], edge_limit: float) -> StreetGraph:
	var graph := StreetGraph.new()
	var kinds := _degrees(positions.size(), roads)
	for id: int in kinds.size():
		if plazas.has(id):
			kinds[id] = StreetGraph.Kind.SQUARE
		elif kinds[id] == 1:
			kinds[id] = StreetGraph.Kind.DEAD_END
		elif kinds[id] == 2:
			kinds[id] = StreetGraph.Kind.BEND
		else:
			kinds[id] = StreetGraph.Kind.CROSSING
	var edges := PackedInt32Array()
	var widths := PackedFloat32Array()
	var ordered := roads.keys()
	ordered.sort()
	for edge: Vector2i in ordered:
		var a := positions[edge.x]
		var b := positions[edge.y]
		var pieces := ceili(a.distance_to(b) / edge_limit)
		var last := edge.x
		for step: int in range(1, pieces):
			var next := positions.size()
			positions.append(a.lerp(b, float(step) / pieces))
			kinds.append(StreetGraph.Kind.BEND)
			edges.append_array(PackedInt32Array([last, next]))
			widths.append(roads[edge])
			last = next
		edges.append_array(PackedInt32Array([last, edge.y]))
		widths.append(roads[edge])
	graph.positions = positions
	graph.kinds = kinds
	graph.edges = edges
	graph.widths = widths
	return graph

static func _on_perimeter(edge: Vector2i, dimensions: Vector2i) -> bool:
	var x := edge.x % dimensions.x
	var y := floori(float(edge.x) / dimensions.x)
	if edge.y - edge.x == 1:
		return y == 0 or y == dimensions.y - 1
	return x == 0 or x == dimensions.x - 1

static func _width(settings: TownGenSettings, rng: RandomNumberGenerator, perimeter: bool) -> float:
	if perimeter:
		return maxf(PERIMETER_WIDTH, settings.street_width)
	return settings.alley_width if rng.randf() < 0.3 else settings.street_width

static func _connected(node_count: int, roads: Dictionary[Vector2i, float]) -> bool:
	var neighbors: Array[PackedInt32Array] = []
	neighbors.resize(node_count)
	for edge: Vector2i in roads:
		neighbors[edge.x].append(edge.y)
		neighbors[edge.y].append(edge.x)
	var reached := PackedByteArray()
	reached.resize(node_count)
	reached[0] = 1
	var queue := PackedInt32Array([0])
	var index := 0
	while index < queue.size():
		for next: int in neighbors[queue[index]]:
			if reached[next] == 0:
				reached[next] = 1
				queue.append(next)
		index += 1
	return queue.size() == node_count

static func _degrees(node_count: int, roads: Dictionary[Vector2i, float]) -> PackedInt32Array:
	var degrees := PackedInt32Array()
	degrees.resize(node_count)
	for edge: Vector2i in roads:
		degrees[edge.x] += 1
		degrees[edge.y] += 1
	return degrees

static func _shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i: int in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var item: Variant = items[i]
		items[i] = items[j]
		items[j] = item
