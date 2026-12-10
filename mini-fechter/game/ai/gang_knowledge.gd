class_name GangKnowledge
extends RefCounted
## Shared street-patrol memory of one band: when each StreetGraph node was last
## visited by an ally.
##
## One instance per team, owned by the level and injected into each AI agent's
## blackboard. Not an autoload; pure enough to unit-test without a scene.

## Marker for nodes that no ally has visited yet.
const NEVER_VISITED := -1.0

var street_graph: StreetGraph = null

var _transform: Transform2D = Transform2D.IDENTITY
## Own clock advanced by the level in _physics_process: freezes on pause.
var _clock: float = 0.0
## Clock time each node was last visited, or NEVER_VISITED.
var _last_visited: PackedFloat32Array = PackedFloat32Array()


func _init(graph: StreetGraph = null,
		level_transform: Transform2D = Transform2D.IDENTITY) -> void:
	street_graph = graph
	_transform = level_transform
	if graph != null:
		_last_visited.resize(graph.get_node_count())
		_last_visited.fill(NEVER_VISITED)


func tick(delta: float) -> void:
	_clock += maxf(delta, 0.0)


# === Queries ===

func get_clock() -> float:
	return _clock


func get_node_count() -> int:
	return street_graph.get_node_count() if street_graph != null else 0


## World position of a StreetGraph node.
func get_node_position(node_id: int) -> Vector2:
	if street_graph == null or node_id < 0 or node_id >= street_graph.get_node_count():
		return Vector2.INF
	return _transform * street_graph.get_position(node_id)


## Clock time the node was last visited, or NEVER_VISITED.
func get_last_visited(node_id: int) -> float:
	if node_id < 0 or node_id >= _last_visited.size():
		return NEVER_VISITED
	return _last_visited[node_id]


## Seconds since the node was last visited, capped at max_staleness.
## Unvisited nodes return max_staleness.
func get_staleness(node_id: int, max_staleness: float) -> float:
	if node_id < 0 or node_id >= _last_visited.size():
		return 0.0
	if _last_visited[node_id] < 0.0:
		return max_staleness
	return clampf(_clock - _last_visited[node_id], 0.0, max_staleness)


## True if at least one graph node lies outside arrival radius from `from`.
func has_patrol_target(from: Vector2, tuning: AgentTuning) -> bool:
	if street_graph == null:
		return false
	var r2 := tuning.patrol_arrival_radius * tuning.patrol_arrival_radius
	for id: int in street_graph.get_node_count():
		if from.distance_squared_to(get_node_position(id)) > r2:
			return true
	return false


# === Updates ===

func mark_visited(node_id: int) -> void:
	if node_id < 0 or node_id >= _last_visited.size():
		return
	_last_visited[node_id] = _clock


## Marks every graph node within radius of world_position as freshly visited.
func mark_nearby_visited(world_position: Vector2, radius: float) -> void:
	if street_graph == null or radius <= 0.0 or not world_position.is_finite():
		return
	var r2 := radius * radius
	for id: int in street_graph.get_node_count():
		if get_node_position(id).distance_squared_to(world_position) <= r2:
			_last_visited[id] = _clock


# === Patrol node selection ===

## Picks a node to patrol next: prefers stale, nearby nodes outside arrival
## radius, with a bonus for plazas/crossings and a small random jitter so
## fighters split naturally at forks without explicit reservations.
## Returns -1 if no node lies outside arrival radius.
func pick_patrol_node(from: Vector2, tuning: AgentTuning) -> int:
	if street_graph == null or street_graph.get_node_count() == 0:
		return -1
	var best_id := -1
	var best_score := -INF
	var jitter := maxf(tuning.patrol_score_jitter, 0.0)

	for id: int in street_graph.get_node_count():
		var pos := get_node_position(id)
		var distance := from.distance_to(pos)
		if distance <= tuning.patrol_arrival_radius:
			continue
		var staleness := get_staleness(id, tuning.patrol_max_staleness)
		var score := score_node(staleness, distance, street_graph.get_kind(id), tuning)
		if jitter > 0.0:
			score += randf_range(0.0, jitter)
		if score > best_score:
			best_score = score
			best_id = id

	return best_id


# === Pure rules (unit-tested) ===

## Deterministic base score of a candidate node. Higher = better patrol target.
static func score_node(staleness: float, distance: float, kind: StreetGraph.Kind,
		tuning: AgentTuning) -> float:
	var score := staleness * tuning.patrol_staleness_weight \
			- distance * tuning.patrol_distance_penalty
	match kind:
		StreetGraph.Kind.SQUARE:
			score += tuning.patrol_square_bonus
		StreetGraph.Kind.CROSSING:
			score += tuning.patrol_crossing_bonus
	return score
