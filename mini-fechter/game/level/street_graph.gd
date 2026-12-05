@tool
class_name StreetGraph
extends Resource

enum Kind { CROSSING, SQUARE, DEAD_END, BEND }

## Extra radius of a plaza beyond its widest incident street, in pixels.
const PLAZA_APRON := 8.0

const MIN_EDGE_LENGTH := 20.0
## Hard graph floor derived from the agent radius. Generator settings keep every
## built street at or above the 44 px physical passage floor (TownGenSettings).
const MIN_WIDTH := 2.0 * Level.AGENT_RADIUS + 6.0

## Level-local coordinates. Treat the exported arrays as snapshots; reassign after editing.
@export var positions := PackedVector2Array()
@export var kinds := PackedInt32Array()
@export var edges := PackedInt32Array():
	set(value):
		edges = value
		_neighbors.clear()
@export var widths := PackedFloat32Array()

var _neighbors: Array[PackedInt32Array] = []

func get_node_count() -> int:
	return positions.size()

func get_position(id: int) -> Vector2:
	return positions[id]

func get_kind(id: int) -> Kind:
	return kinds[id] as Kind

func get_neighbors(id: int) -> PackedInt32Array:
	if _neighbors.size() != get_node_count():
		_cache_neighbors()
	return _neighbors[id].duplicate()

func get_edge_length(a: int, b: int) -> float:
	if not get_neighbors(a).has(b):
		return INF
	return positions[a].distance_to(positions[b])

func find_nearest_node(world_position: Vector2) -> int:
	var best := -1
	var distance := INF
	for id: int in positions.size():
		var candidate := positions[id].distance_squared_to(world_position)
		if candidate < distance:
			distance = candidate
			best = id
	return best

func is_valid() -> bool:
	return get_errors().is_empty()

func get_errors(max_edge_length: float = 200.0) -> PackedStringArray:
	var errors := PackedStringArray()
	if positions.is_empty() or positions.size() != kinds.size():
		errors.append("Graph needs a kind for every node and at least one node.")
	if edges.size() % 2 != 0 or widths.size() != edges.size() / 2.0:
		errors.append("Graph needs endpoint pairs and one width per edge.")
	if not errors.is_empty():
		return errors
	var seen_positions: Dictionary[Vector2, bool] = {}
	for id: int in positions.size():
		if not positions[id].is_finite() or kinds[id] < Kind.CROSSING or kinds[id] > Kind.BEND:
			errors.append("Invalid node %d." % id)
		if seen_positions.has(positions[id]):
			errors.append("Duplicate position at node %d." % id)
		seen_positions[positions[id]] = true
	var seen_edges: Dictionary[Vector2i, bool] = {}
	for id: int in widths.size():
		var a := edges[id * 2]
		var b := edges[id * 2 + 1]
		if not _has_node(a) or not _has_node(b) or a == b:
			errors.append("Invalid endpoints at edge %d." % id)
			continue
		var key := Vector2i(mini(a, b), maxi(a, b))
		if seen_edges.has(key):
			errors.append("Duplicate edge %d." % id)
		seen_edges[key] = true
		var length := positions[a].distance_to(positions[b])
		if length < MIN_EDGE_LENGTH or length > max_edge_length + 0.001:
			errors.append("Edge %d has invalid length %.2f." % [id, length])
		if not is_finite(widths[id]) or widths[id] < MIN_WIDTH:
			errors.append("Edge %d is narrower than %.0f px or has invalid width." % [id, MIN_WIDTH])
	if not errors.is_empty():
		return errors
	_check_embedding(errors)
	var reached: Dictionary[int, bool] = {0: true}
	var queue: Array[int] = [0]
	var head := 0
	while head < queue.size():
		for next: int in get_neighbors(queue[head]):
			if not reached.has(next):
				reached[next] = true
				queue.append(next)
		head += 1
	if reached.size() != get_node_count():
		errors.append("Graph is disconnected.")
	return errors

func _check_embedding(errors: PackedStringArray) -> void:
	for id: int in widths.size():
		var a := edges[2 * id]
		var b := edges[2 * id + 1]
		var from := positions[a]
		var to := positions[b]
		for node: int in positions.size():
			if node == a or node == b:
				continue
			if Geometry2D.get_closest_point_to_segment(positions[node], from, to).distance_squared_to(positions[node]) < 0.000001:
				errors.append("Edge %d passes through node %d without a junction." % [id, node])
		for other: int in range(id):
			var c := edges[2 * other]
			var d := edges[2 * other + 1]
			if a == c or a == d or b == c or b == d:
				continue
			if Geometry2D.segment_intersects_segment(from, to, positions[c], positions[d]) != null:
				errors.append("Edges %d and %d cross without a junction." % [id, other])

func _has_node(id: int) -> bool:
	return id >= 0 and id < positions.size()

func _cache_neighbors() -> void:
	_neighbors.clear()
	_neighbors.resize(get_node_count())
	for i: int in range(0, edges.size() - 1, 2):
		var a := edges[i]
		var b := edges[i + 1]
		if _has_node(a) and _has_node(b):
			_neighbors[a].append(b)
			_neighbors[b].append(a)
