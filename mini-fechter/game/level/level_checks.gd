@tool
class_name LevelChecks
extends RefCounted

const FIGHTER_RADIUS := 16.0
const NODE_CLEARANCE := Level.AGENT_RADIUS + 3.0
const NAV_TOLERANCE := 2.0
const PATH_TOLERANCE := 4.0

static func check_geometry(graph: StreetGraph, bounds: Rect2,
		buildings: Array[PackedVector2Array], max_edge_length: float = 200.0) -> PackedStringArray:
	if graph == null:
		return PackedStringArray(["Missing street graph."])
	var errors := graph.get_errors(max_edge_length)
	if not errors.is_empty():
		return errors
	var clear_bounds := bounds.grow(-NODE_CLEARANCE)
	var boxes: Array[Rect2] = []
	for polygon: PackedVector2Array in buildings:
		if polygon.size() < 3:
			errors.append("Building footprint needs at least three points.")
			return errors
		var box := Rect2(polygon[0], Vector2.ZERO)
		for point: Vector2 in polygon:
			box = box.expand(point)
		boxes.append(box)
	for id: int in graph.get_node_count():
		var point := graph.positions[id]
		if not clear_bounds.has_point(point) or _obstructed(point, point, NODE_CLEARANCE, buildings, boxes):
			errors.append("Street node %d is too close to a wall or building." % id)
	for id: int in graph.widths.size():
		var a := graph.positions[graph.edges[id * 2]]
		var b := graph.positions[graph.edges[id * 2 + 1]]
		if _obstructed(a, b, FIGHTER_RADIUS, buildings, boxes):
			errors.append("Street edge %d lacks a clear line of sight." % id)
	return errors

static func check_zones(graph: StreetGraph, zones: Array[StartZone], max_gang_size: int,
		minimum_distance: float = 0.0, diameter: float = -1.0,
		gang_sizes: PackedInt32Array = PackedInt32Array()) -> PackedStringArray:
	var errors := PackedStringArray()
	if zones.size() != 2:
		return PackedStringArray(["Expected exactly two start zones."])
	var starts: Array[Vector2] = []
	var ids := PackedInt32Array()
	for id: int in zones.size():
		var zone := zones[id]
		var required := gang_sizes[id] if id < gang_sizes.size() else max_gang_size
		if zone == null or zone.spawn_points.is_empty() or zone.spawn_points.size() < required:
			errors.append("Start zone %d has too few points." % id)
			continue
		if not zone.facing.is_normalized():
			errors.append("Start zone %d must have a unit facing direction." % id)
		var anchor := graph.find_nearest_node(zone.spawn_points[0])
		ids.append(anchor)
		for point: Vector2 in zone.spawn_points:
			if not point.is_finite():
				errors.append("Start zone %d has a non-finite point." % id)
			for other: Vector2 in starts:
				if point.distance_squared_to(other) < pow(StartZone.MIN_SPAWN_SPACING - 0.001, 2):
					errors.append("Start points are closer than 40 px.")
					break
			starts.append(point)
		var aligned := false
		for neighbor: int in graph.get_neighbors(anchor):
			if graph.positions[anchor].direction_to(graph.positions[neighbor]).dot(zone.facing) > 0.99:
				aligned = true
		if not aligned:
			errors.append("Start zone %d does not face along an outgoing street." % id)
	if ids.size() == 2:
		if diameter < 0.0:
			diameter = get_diameter(graph)
		if get_distances(graph, ids[0])[ids[1]] < maxf(diameter * 0.5, minimum_distance):
			errors.append("Start zones are too close along the streets.")
	return errors

static func check_navigation(level: Level) -> PackedStringArray:
	var errors := _check_street_paths(level)
	if _has_hidden_passage(level):
		errors.append("Navigation mesh extends beyond the street graph corridors.")
	return errors

static func check_town_navigation(level: Level, approaches: PackedVector2Array,
		house_kinds: Array[TownLayout.HouseKind]) -> PackedStringArray:
	var errors := _check_street_paths(level)
	if not errors.is_empty():
		return errors
	if house_kinds.size() != level.building_footprints.size() \
			or approaches.size() != house_kinds.count(TownLayout.HouseKind.FRONT):
		return PackedStringArray(["Expected one approach per street-front house."])
	var map := level.get_navigation_map()
	var region := level.navigation_region.get_rid()
	var start := level.to_global(level.start_zones[0].spawn_points[0])
	for id: int in approaches.size():
		var point := level.to_global(approaches[id])
		if not _on_mesh(map, region, point) or not _has_complete_path(map, start, point):
			errors.append("House %d has no reachable approach from the street." % id)

	# In generated towns the spaces between rows are public lanes and yards.
	# Unlike the sandbox, these may lie outside the street graph, but must be connected.
	var mesh := level.navigation_region.navigation_polygon
	var vertices := mesh.get_vertices()
	for id: int in mesh.get_polygon_count():
		var polygon := mesh.get_polygon(id)
		var center := Vector2.ZERO
		var area_twice := 0.0
		var perimeter := 0.0
		var origin := vertices[polygon[0]]
		for i: int in polygon.size():
			var a := vertices[polygon[i]]
			var b := vertices[polygon[(i + 1) % polygon.size()]]
			center += a
			area_twice += (a - origin).cross(b - origin)
			perimeter += a.distance_to(b)
		# Ignore bake slivers narrower than a pixel, not isolated playable yards.
		if absf(area_twice) < perimeter * 0.5:
			continue
		var point := level.navigation_region.to_global(center / polygon.size())
		if not _has_complete_path(map, start, point):
			errors.append("Town has an open space disconnected from the street.")
			break
	return errors

static func _has_complete_path(map: RID, from: Vector2, to: Vector2) -> bool:
	var path := NavigationServer2D.map_get_path(map, from, to, true)
	return not path.is_empty() and path[0].distance_to(from) <= PATH_TOLERANCE \
			and path[-1].distance_to(to) <= PATH_TOLERANCE

static func _check_street_paths(level: Level) -> PackedStringArray:
	var errors := PackedStringArray()
	var graph := level.street_graph
	var map := level.get_navigation_map()
	var region := level.navigation_region.get_rid()
	for id: int in graph.get_node_count():
		var point := level.to_global(graph.positions[id])
		if not _on_mesh(map, region, point):
			errors.append("Street node %d is outside the navigation mesh." % id)
	for id: int in level.start_zones.size():
		var zone := level.start_zones[id]
		for spawn: Vector2 in zone.spawn_points:
			if not _on_mesh(map, region, level.to_global(spawn)):
				errors.append("Start zone %d has a point outside the navigation mesh." % id)
		var from := level.to_global(zone.spawn_points[0])
		for node: int in graph.get_node_count():
			var to := level.to_global(graph.positions[node])
			if not _has_complete_path(map, from, to):
				errors.append("No complete path from zone %d to node %d." % [id, node])
				break
	return errors

static func get_diameter(graph: StreetGraph) -> float:
	var diameter := 0.0
	for node: int in graph.get_node_count():
		for distance: float in get_distances(graph, node):
			diameter = maxf(diameter, distance)
	return diameter

static func get_distances(graph: StreetGraph, start: int) -> PackedFloat32Array:
	var distances := PackedFloat32Array()
	distances.resize(graph.get_node_count())
	distances.fill(INF)
	distances[start] = 0.0
	var queue: Array[int] = [start]
	var in_queue: Dictionary[int, bool] = {start: true}
	while not queue.is_empty():
		var index := 0
		for candidate: int in range(1, queue.size()):
			if distances[queue[candidate]] < distances[queue[index]]:
				index = candidate
		var node := queue[index]
		queue[index] = queue[-1]
		queue.pop_back()
		in_queue.erase(node)
		for next: int in graph.get_neighbors(node):
			var distance := distances[node] + graph.positions[node].distance_to(graph.positions[next])
			if distance < distances[next] - 0.00025:
				distances[next] = distance
				if not in_queue.has(next):
					queue.append(next)
					in_queue[next] = true
	return distances

static func _on_mesh(map: RID, region: RID, point: Vector2) -> bool:
	return NavigationServer2D.map_get_closest_point_owner(map, point) == region \
			and NavigationServer2D.map_get_closest_point(map, point).distance_to(point) <= NAV_TOLERANCE

static func _obstructed(a: Vector2, b: Vector2, radius: float,
		buildings: Array[PackedVector2Array], boxes: Array[Rect2]) -> bool:
	var box := Rect2(a, Vector2.ZERO).expand(b).grow(radius)
	for id: int in buildings.size():
		if not box.intersects(boxes[id]):
			continue
		var poly := buildings[id]
		if Geometry2D.is_point_in_polygon(a, poly) or Geometry2D.is_point_in_polygon(b, poly):
			return true
		for i: int in poly.size():
			var points := Geometry2D.get_closest_points_between_segments(a, b, poly[i], poly[(i + 1) % poly.size()])
			if points[0].distance_squared_to(points[1]) < radius * radius:
				return true
	return false

static func _has_hidden_passage(level: Level) -> bool:
	var graph := level.street_graph
	var nav := level.navigation_region.navigation_polygon
	var to_local := level.global_transform.affine_inverse() * level.navigation_region.global_transform
	var vertices := to_local * nav.get_vertices()
	var rng := RandomNumberGenerator.new()
	rng.seed = 0
	var buckets: Dictionary[Vector2i, PackedInt32Array] = {}
	for id: int in graph.widths.size():
		var a := graph.positions[graph.edges[id * 2]]
		var b := graph.positions[graph.edges[id * 2 + 1]]
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(graph.widths[id] * 0.5 + FIGHTER_RADIUS)
		var low := _bucket(box.position)
		var high := _bucket(box.end)
		for y: int in range(low.y, high.y + 1):
			for x: int in range(low.x, high.x + 1):
				var key := Vector2i(x, y)
				if not buckets.has(key):
					buckets[key] = PackedInt32Array()
				buckets[key].append(id)
	for vertex: Vector2 in vertices:
		if not _near_street(graph, buckets, vertex):
			return true
	for id: int in nav.get_polygon_count():
		var poly := nav.get_polygon(id)
		var a := vertices[poly[0]]
		for index: int in range(1, poly.size() - 1):
			var b := vertices[poly[index]]
			var c := vertices[poly[index + 1]]
			if not _near_street(graph, buckets, (a + b + c) / 3.0):
				return true
			var samples := clampi(ceili(absf((b - a).cross(c - a)) / 3200.0), 1, 64)
			for sample: int in samples:
				var u := rng.randf()
				var v := rng.randf()
				if u + v > 1.0:
					u = 1.0 - u
					v = 1.0 - v
				if not _near_street(graph, buckets, a + u * (b - a) + v * (c - a)):
					return true
	return false

static func _bucket(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / 128.0), floori(point.y / 128.0))

static func _near_street(graph: StreetGraph, buckets: Dictionary[Vector2i, PackedInt32Array], point: Vector2) -> bool:
	for id: int in buckets.get(_bucket(point), PackedInt32Array()):
		var a := graph.positions[graph.edges[id * 2]]
		var b := graph.positions[graph.edges[id * 2 + 1]]
		var radius := graph.widths[id] * 0.5 + FIGHTER_RADIUS + 0.001
		if Geometry2D.get_closest_point_to_segment(point, a, b).distance_squared_to(point) <= radius * radius:
			return true
	return false
