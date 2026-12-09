@tool
class_name TownStartZones
extends RefCounted

## Allows for the straight-line spacing loss when two fighters straddle a bend.
const BEND_SPACING_MARGIN := 2.0


# === Build ===

static func build(layout: TownLayout, settings: TownGenSettings) -> void:
	var graph := layout.graph
	if layout.anchor_nodes.size() != 2 or layout.anchor_nodes.has(-1):
		layout.errors.append("Both gang anchors must be connected to the town.")
		return
	var center_distances := LevelChecks.get_distances(graph, layout.center)
	var gang_sizes := settings.get_gang_sizes()
	var zones: Array[StartZone] = []
	for index: int in layout.anchor_nodes.size():
		var id := layout.anchor_nodes[index]
		var required := gang_sizes[index]
		var toward := -1
		var best := INF
		for next: int in graph.get_neighbors(id):
			var route := center_distances[next] + graph.positions[id].distance_to(graph.positions[next])
			if route < best:
				best = route
				toward = next
		if toward < 0:
			layout.errors.append("Gang anchor %d has no outgoing street." % id)
			return
		var zone := _place(graph, id, toward, required)
		if zone == null:
			layout.errors.append("Gang anchor %d cannot fit %d fighters." % [id, required])
			return
		zones.append(zone)
	layout.errors.append_array(LevelChecks.check_zones(graph, zones,
			settings.max_gang_size, settings.min_start_distance, -1.0, gang_sizes))
	if layout.errors.is_empty():
		layout.start_zones = zones


# === Spawn Points ===

static func _place(graph: StreetGraph, anchor: int, toward: int, count: int) -> StartZone:
	var zone := StartZone.new()
	zone.facing = graph.positions[anchor].direction_to(graph.positions[toward])
	zone.spawn_points.append(graph.positions[anchor])
	var spacing := StartZone.MIN_SPAWN_SPACING + BEND_SPACING_MARGIN
	var previous := anchor
	var current := toward
	var visited: Dictionary[int, bool] = {anchor: true}
	var remaining := spacing
	while zone.spawn_points.size() < count:
		if visited.has(current):
			return null
		visited[current] = true
		var from := graph.positions[previous]
		var to := graph.positions[current]
		var length := from.distance_to(to)
		while remaining <= length:
			zone.spawn_points.append(from.lerp(to, remaining / length))
			if zone.spawn_points.size() == count:
				return zone
			remaining += spacing
		remaining -= length
		var next := _continue(graph, previous, current)
		if next < 0:
			return null
		previous = current
		current = next
	return zone


## Picks the outgoing edge that straightest continues the artery, so spawns stay
## on one street rather than fanning into cross streets.
static func _continue(graph: StreetGraph, previous: int, current: int) -> int:
	var incoming := graph.positions[previous].direction_to(graph.positions[current])
	var best := -1
	var best_dot := -INF
	for next: int in graph.get_neighbors(current):
		if next == previous:
			continue
		var dot := incoming.dot(graph.positions[current].direction_to(graph.positions[next]))
		if dot > best_dot:
			best_dot = dot
			best = next
	return best
