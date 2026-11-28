@tool
class_name TownStartZones
extends RefCounted

static func build(layout: TownLayout, settings: TownGenSettings) -> void:
	var graph := layout.graph
	var distances: Array[PackedFloat32Array] = []
	var diameter := 0.0
	for id: int in graph.get_node_count():
		var row := LevelChecks.get_distances(graph, id)
		distances.append(row)
		for distance: float in row:
			diameter = maxf(diameter, distance)
	var minimum := maxf(diameter * 0.5, settings.min_start_distance)
	var center_distances := distances[layout.center]
	var candidates: Dictionary[int, StartZone] = {}
	var degrees := PackedInt32Array()
	for id: int in graph.get_node_count():
		var neighbors := graph.get_neighbors(id)
		degrees.append(neighbors.size())
		if id == layout.center or neighbors.size() < 2 or center_distances[id] < minimum * 0.4:
			continue
		var toward := -1
		var best := INF
		for next: int in neighbors:
			var route := center_distances[next] + graph.positions[id].distance_to(graph.positions[next])
			if route < best:
				best = route
				toward = next
		var zone := _place(graph, id, toward, settings.max_gang_size)
		if zone != null:
			candidates[id] = zone
	var best_score := INF
	var anchors := candidates.keys()
	for i: int in anchors.size():
		var a: int = anchors[i]
		for j: int in range(i + 1, anchors.size()):
			var b: int = anchors[j]
			var separation := distances[a][b]
			if separation < minimum:
				continue
			var score := absf(center_distances[a] - center_distances[b]) \
					+ absi(degrees[a] - degrees[b]) * 200.0 - separation * 0.05
			if score < best_score and _separated(candidates[a], candidates[b]):
				best_score = score
				layout.start_zones.assign([candidates[a], candidates[b]])
	if layout.start_zones.is_empty():
		layout.errors.append("Could not place two sufficiently separated start zones.")
	else:
		layout.errors.append_array(LevelChecks.check_zones(graph, layout.start_zones,
				settings.max_gang_size, settings.min_start_distance, diameter))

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

static func _separated(a: StartZone, b: StartZone) -> bool:
	for first: Vector2 in a.spawn_points:
		for second: Vector2 in b.spawn_points:
			if first.distance_squared_to(second) < StartZone.MIN_SPAWN_SPACING * StartZone.MIN_SPAWN_SPACING:
				return false
	return true
