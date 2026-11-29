@tool
class_name TownStartZones
extends RefCounted

static func build(layout: TownLayout, settings: TownGenSettings) -> void:
	var graph := layout.graph
	if layout.anchor_nodes.size() != 2 or layout.anchor_nodes.has(-1):
		layout.errors.append("Both gang anchors must be connected to the town.")
		return
	var center_distances := LevelChecks.get_distances(graph, layout.center)
	var zones: Array[StartZone] = []
	for id: int in layout.anchor_nodes:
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
		var zone := _place(graph, id, toward, settings.max_gang_size)
		if zone == null:
			layout.errors.append("Gang anchor %d cannot fit %d fighters." % [id, settings.max_gang_size])
			return
		zones.append(zone)
	layout.errors.append_array(LevelChecks.check_zones(graph, zones,
			settings.max_gang_size, settings.min_start_distance))
	if layout.errors.is_empty():
		layout.start_zones = zones

static func _place(graph: StreetGraph, anchor: int, toward: int, count: int) -> StartZone:
	var zone := StartZone.new()
	var center := graph.positions[anchor]
	zone.facing = center.direction_to(graph.positions[toward])
	zone.spawn_points.append(center)
	var neighbors := graph.get_neighbors(anchor)
	var spacing := StartZone.MIN_SPAWN_SPACING + 2.0
	var ring := spacing
	while zone.spawn_points.size() < count:
		var advanced := false
		for id: int in neighbors:
			var edge := graph.positions[id] - center
			if ring > edge.length():
				continue
			advanced = true
			var point := center + edge.normalized() * ring
			var clear := true
			for existing: Vector2 in zone.spawn_points:
				if existing.distance_to(point) < StartZone.MIN_SPAWN_SPACING:
					clear = false
					break
			if clear:
				zone.spawn_points.append(point)
				if zone.spawn_points.size() == count:
					return zone
		if not advanced:
			return null
		ring += spacing
	return zone
