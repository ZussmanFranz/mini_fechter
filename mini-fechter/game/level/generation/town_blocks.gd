@tool
class_name TownBlocks
extends RefCounted

const MIN_FRONTAGE := 34.0
const MIN_DEPTH := 30.0
const PASSAGE_WIDTH := 48.0
const FRONT_SETBACK := 4.0
const APPROACH_DISTANCE := Level.AGENT_RADIUS + 5.0

static func build(layout: TownLayout, settings: TownGenSettings, rng: RandomNumberGenerator) -> void:
	var graph := layout.graph
	var streets := _street_clearances(graph)
	var groups: Array[PackedVector2Array] = []
	var group_boxes: Array[Rect2] = []
	var edge_ids: Array[int] = []
	for id: int in graph.widths.size():
		edge_ids.append(id)
	# Place in a seeded order so earlier graph growth does not dominate the available frontage.
	for i: int in range(edge_ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var edge := edge_ids[i]
		edge_ids[i] = edge_ids[j]
		edge_ids[j] = edge

	for id: int in edge_ids:
		var a := graph.positions[graph.edges[id * 2]]
		var b := graph.positions[graph.edges[id * 2 + 1]]
		var length := a.distance_to(b)
		if length < MIN_FRONTAGE:
			continue
		var along := a.direction_to(b)
		var frontage_cap := minf(settings.max_building_size, 84.0)
		var setback := graph.widths[id] * 0.5 + FRONT_SETBACK
		for side: float in [-1.0, 1.0]:
			var inward := along.orthogonal() * side
			var depth := minf(settings.max_building_size, rng.randf_range(48.0, 84.0))
			var frontage := minf(length, rng.randf_range(frontage_cap * 0.76, frontage_cap))
			var row_width := frontage
			if length >= frontage * 2.0:
				row_width += frontage
			var offset := (length - row_width) * rng.randf_range(0.25, 0.75)
			var origin := a + along * offset + inward * setback
			# Houses in a row share a wall; leave fighter-sized gaps between rows.
			if _try_row(layout, streets, groups, group_boxes, origin, along, inward,
					row_width, frontage, depth):
				continue
			# A shallower single house can fit beside a bend, junction or curtain wall.
			origin = a + along * ((length - frontage) * 0.5) + inward * setback
			_try_row(layout, streets, groups, group_boxes, origin, along, inward,
					frontage, frontage, MIN_DEPTH)

static func _try_row(layout: TownLayout, streets: Array[Vector4],
		groups: Array[PackedVector2Array], group_boxes: Array[Rect2], origin: Vector2,
		along: Vector2, inward: Vector2, width: float, frontage: float, depth: float) -> bool:
	var row := _footprint(origin, along, inward, width, depth)
	var box := _bbox(row)
	for p: Vector2 in row:
		if not Geometry2D.is_point_in_polygon(p, layout.wall_outline):
			return false
	if not _separated(row, layout.wall_outline, PASSAGE_WIDTH):
		return false
	for id: int in groups.size():
		if box.grow(PASSAGE_WIDTH).intersects(group_boxes[id]) \
				and (Geometry2D.is_point_in_polygon(row[0], groups[id]) \
				or Geometry2D.is_point_in_polygon(groups[id][0], row) \
				or not _separated(row, groups[id], PASSAGE_WIDTH)):
			return false
	for id: int in streets.size():
		var line := streets[id]
		var a := Vector2(line.x, line.y)
		var b := Vector2(line.z, line.w)
		var radius := maxf(layout.graph.widths[id] * 0.5 + 2.0, LevelChecks.NODE_CLEARANCE)
		if not box.intersects(Rect2(a, Vector2.ZERO).expand(b).grow(radius)):
			continue
		if Geometry2D.is_point_in_polygon(a, row) or Geometry2D.is_point_in_polygon(b, row):
			return false
		for edge: int in row.size():
			var closest := Geometry2D.get_closest_points_between_segments(a, b, row[edge], row[(edge + 1) % row.size()])
			if closest[0].distance_squared_to(closest[1]) < radius * radius:
				return false
	for id: int in layout.graph.get_node_count():
		if layout.graph.kinds[id] != StreetGraph.Kind.SQUARE:
			continue
		var plaza := layout.graph.positions[id]
		# The plaza apron extends past its widest rendered street by eight pixels.
		var radius := 0.0
		for edge: int in layout.graph.widths.size():
			if layout.graph.edges[edge * 2] == id or layout.graph.edges[edge * 2 + 1] == id:
				radius = maxf(radius, layout.graph.widths[edge] * 0.5 + 8.0)
		if not box.grow(radius).has_point(plaza):
			continue
		for edge: int in row.size():
			var closest := Geometry2D.get_closest_point_to_segment(plaza, row[edge], row[(edge + 1) % row.size()])
			if closest.distance_squared_to(plaza) < radius * radius:
				return false

	groups.append(row)
	group_boxes.append(box)
	_add_house(layout, origin, along, inward, frontage, depth)
	if width > frontage:
		_add_house(layout, origin + along * frontage, along, inward, frontage, depth)
	return true

static func _add_house(layout: TownLayout, origin: Vector2, along: Vector2, inward: Vector2,
		frontage: float, depth: float) -> void:
	layout.buildings.append(_footprint(origin, along, inward, frontage, depth))
	layout.building_approaches.append(origin + along * (frontage * 0.5) - inward * APPROACH_DISTANCE)

static func _footprint(origin: Vector2, along: Vector2, inward: Vector2,
		width: float, depth: float) -> PackedVector2Array:
	var front_end := origin + along * width
	var back := inward * depth
	var poly := PackedVector2Array([origin, front_end, front_end + back, origin + back])
	if along.cross(inward) < 0.0:
		poly.reverse()
	return poly

static func _street_clearances(graph: StreetGraph) -> Array[Vector4]:
	var streets: Array[Vector4] = []
	for id: int in graph.widths.size():
		var a := graph.positions[graph.edges[id * 2]]
		var b := graph.positions[graph.edges[id * 2 + 1]]
		streets.append(Vector4(a.x, a.y, b.x, b.y))
	return streets

static func _separated(a: PackedVector2Array, b: PackedVector2Array, distance: float) -> bool:
	for i: int in a.size():
		for j: int in b.size():
			var closest := Geometry2D.get_closest_points_between_segments(a[i], a[(i + 1) % a.size()],
					b[j], b[(j + 1) % b.size()])
			if closest[0].distance_squared_to(closest[1]) < distance * distance:
				return false
	return true

static func _bbox(poly: PackedVector2Array) -> Rect2:
	var box := Rect2(poly[0], Vector2.ZERO)
	for p: Vector2 in poly:
		box = box.expand(p)
	return box
