@tool
class_name LevelGeometry
extends RefCounted
## Placeholder town visuals: flat collision footprints, but buildings drawn as
## houses with a lifted pitched roof, facades, a drop shadow and a per-district
## material. Collision, navigation obstacles and footprints stay untouched.
##
## Houses and characters share one Y-sorted layer: a house is anchored at the
## south edge of its footprint, so a character standing north of that line is
## drawn behind the roof instead of on top of it.

const WALL_THICKNESS := 24.0
const WALL_CHUNK_LENGTH := WALL_THICKNESS * 2.0
const WALL_CLIP_EPSILON := 0.001
const WALL_RISE := Vector2(0.0, -14.0)
const TOWER_RISE := Vector2(0.0, -22.0)
const MIN_PARAPET_AREA := 1.0
const TOWER_CENTER_T := 0.52
const TOWER_RADIUS_RATIO := 0.72
const GROUND_COLOR := Color("484c49")
const OUTSKIRTS_COLOR := Color("2e3529")
const WALL_COLOR := Color("51454b")
const WALL_PARAPET_COLOR := Color("695d62")
const TOWER_ROOF_COLOR := Color("3b4852")
const PLASTER_COLOR := Color("8f7f68")
const EDGE_COLOR := Color(0.10, 0.08, 0.07, 0.9)
const RIDGE_COLOR := Color(1.0, 0.94, 0.86, 0.30)
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.30)
const SHADOW_SHIFT := Vector2(11.0, 15.0)
const EAVES := 1.0
const MIN_RISE := 6.0
const MAX_RISE := 26.0
## Allows for mitered eaves and the roof outline stroke past the footprint.
const HOUSE_EAVES_CLEARANCE := EAVES + 2.0
## Houses share this layer with a living character's visual, so the two Y-sort
## against each other. Corpses stay at 0, under every house.
const HOUSE_Z_INDEX := 1
const GROUND_SHADER := preload("res://game/level/cobblestone.gdshader")

# Terracotta, slate and thatch. Weights make tile the common roof.
static var ROOFS: Array[Color] = [Color("a85338"), Color("43525b"), Color("9e804e")]
static var ROOF_WEIGHTS: PackedFloat32Array = PackedFloat32Array([0.62, 0.22, 0.16])

static func build(parent: Node2D, bounds: Rect2, footprints: Array[PackedVector2Array],
		with_collision: bool = true, graph: StreetGraph = null,
		wall_outline: PackedVector2Array = PackedVector2Array()) -> void:
	# Houses and characters are Y-sorted together, so a character north of a
	# house is drawn behind its roof.
	parent.y_sort_enabled = true
	var has_organic_wall := wall_outline.size() >= 3
	if has_organic_wall:
		var outskirts := _visual(Level.rect_outline(bounds.grow(WALL_THICKNESS)), OUTSKIRTS_COLOR)
		outskirts.z_index = -4
		outskirts.material = _ground_material(Color("343b2e"), Color("272d23"), 56.0, 0.10, 0.14)
		parent.add_child(outskirts)
	var ground_poly := wall_outline if has_organic_wall else Level.rect_outline(bounds)
	var ground := _visual(ground_poly, GROUND_COLOR)
	ground.z_index = -3
	ground.material = _ground_material(Color("3f423d"), Color("2f312d"), 44.0, 0.24, 0.10)
	parent.add_child(ground)
	if graph != null:
		_add_streets(parent, graph, ground_poly)
	var shadows := Node2D.new()
	shadows.name = "Shadows"
	shadows.z_index = -1
	parent.add_child(shadows)
	for footprint: PackedVector2Array in footprints:
		_add_shadow(shadows, footprint)
	var house_boundary := wall_inner_face(wall_outline) if has_organic_wall else ground_poly
	for footprint: PackedVector2Array in footprints:
		_add_house(parent, footprint, with_collision, house_boundary)
	if has_organic_wall:
		_add_curtain_wall(parent, shadows, wall_outline, with_collision)
	else:
		var outer := bounds.grow(WALL_THICKNESS)
		for wall: Rect2 in [Rect2(outer.position, Vector2(outer.size.x, WALL_THICKNESS)),
				Rect2(Vector2(outer.position.x, bounds.end.y), Vector2(outer.size.x, WALL_THICKNESS)),
				Rect2(Vector2(outer.position.x, bounds.position.y), Vector2(WALL_THICKNESS, bounds.size.y)),
				Rect2(Vector2(bounds.end.x, bounds.position.y), Vector2(WALL_THICKNESS, bounds.size.y))]:
			_add_solid(parent, Level.rect_outline(wall), WALL_COLOR, with_collision)


## Returns every paved contour, including components split by a concave wall.
static func street_polygons(graph: StreetGraph, ground: PackedVector2Array) -> Array[PackedVector2Array]:
	var polygons: Array[PackedVector2Array] = []
	var node_radii := PackedFloat32Array()
	node_radii.resize(graph.get_node_count())
	for edge: int in graph.widths.size():
		var ia := graph.edges[edge * 2]
		var ib := graph.edges[edge * 2 + 1]
		var a := graph.positions[ia]
		var b := graph.positions[ib]
		var half := graph.widths[edge] * 0.5
		node_radii[ia] = maxf(node_radii[ia], half)
		node_radii[ib] = maxf(node_radii[ib], half)
		var normal := (b - a).normalized().orthogonal() * half
		var quad := PackedVector2Array([a + normal, b + normal, b - normal, a - normal])
		polygons.append_array(Geometry2D.intersect_polygons(quad, ground))
	for id: int in graph.get_node_count():
		var radius := node_radii[id]
		if radius <= 0.0:
			continue
		var is_plaza := graph.kinds[id] == StreetGraph.Kind.SQUARE
		if is_plaza:
			radius += StreetGraph.PLAZA_APRON
		var cap := _circle_poly(graph.positions[id], radius, 12 if is_plaza else 10)
		polygons.append_array(Geometry2D.intersect_polygons(cap, ground))
	return polygons


static func _add_streets(parent: Node2D, graph: StreetGraph, ground: PackedVector2Array) -> void:
	var material := _ground_material(Color("5c5749"), Color("33302a"), 22.0, 0.14, 0.16)
	for polygon: PackedVector2Array in street_polygons(graph, ground):
		var pavement := Polygon2D.new()
		pavement.polygon = polygon
		pavement.material = material
		pavement.z_index = -2
		parent.add_child(pavement)


## Returns the inward wall-band vertices, indexed by the outer outline.
static func wall_outer_ring(wall_outline: PackedVector2Array) -> PackedVector2Array:
	var count := wall_outline.size()
	var orientation := 1.0 if _signed_area(wall_outline) >= 0.0 else -1.0
	var outer_ring := PackedVector2Array()
	for i: int in count:
		var prev := wall_outline[(i - 1 + count) % count]
		var curr := wall_outline[i]
		var next := wall_outline[(i + 1) % count]
		var e0 := (curr - prev).normalized()
		var e1 := (next - curr).normalized()
		# Positive signed area is clockwise in Y-down coordinates; flip the normal inward.
		var n0 := e0.orthogonal() * (-orientation)
		var n1 := e1.orthogonal() * (-orientation)
		var bisector := n0 + n1
		if bisector.length_squared() < 0.001:
			bisector = n0
		else:
			bisector = bisector.normalized()
		var denom := maxf(0.45, bisector.dot(n0))
		var miter := minf(WALL_THICKNESS / denom, WALL_THICKNESS * 1.8)
		outer_ring.append(curr + bisector * miter)
	return outer_ring


## Returns the face that borders buildable land, indexed like the wall outline.
static func wall_inner_face(wall_outline: PackedVector2Array) -> PackedVector2Array:
	return wall_outer_ring(wall_outline)


## Returns the tower envelope as center (xy) and radius (z).
static func tower_circle(wall_outline: PackedVector2Array, vertex: int, inner_face: PackedVector2Array) -> Vector3:
	var outer := wall_outline[vertex]
	var inner := inner_face[vertex]
	var center := outer.lerp(inner, TOWER_CENTER_T)
	var radius := WALL_THICKNESS * TOWER_RADIUS_RATIO
	if _distance_to_inner_face(center, inner_face) < radius:
		radius = clampf(_distance_to_inner_face(outer, inner_face), radius * 0.5, radius)
		var low := 0.0
		var high := TOWER_CENTER_T
		# Keep the closest fitting point to the original center on the miter.
		for step: int in 16:
			var t := (low + high) * 0.5
			if _distance_to_inner_face(outer.lerp(inner, t), inner_face) >= radius:
				low = t
			else:
				high = t
		center = outer.lerp(inner, low)
	return Vector3(center.x, center.y, radius)


## Adds the largest wall miter, the largest tower reach past the inner face,
## and HOUSE_EAVES_CLEARANCE so even mitered roof paint clears the wall.
static func wall_house_clearance(wall_outline: PackedVector2Array) -> float:
	var inner_face := wall_inner_face(wall_outline)
	var miter := 0.0
	var tower_reach := 0.0
	for i: int in wall_outline.size():
		miter = maxf(miter, wall_outline[i].distance_to(inner_face[i]))
		var circle := tower_circle(wall_outline, i, inner_face)
		var center := Vector2(circle.x, circle.y)
		tower_reach = maxf(tower_reach, circle.z - _distance_to_inner_face(center, inner_face))
	return miter + tower_reach + HOUSE_EAVES_CLEARANCE


## Returns the wall-band quads used for drawing, collision and navigation.
static func wall_band_segments(wall_outline: PackedVector2Array) -> Array[PackedVector2Array]:
	var inner_face := wall_inner_face(wall_outline)
	var segments: Array[PackedVector2Array] = []
	for i: int in wall_outline.size():
		var j := (i + 1) % wall_outline.size()
		segments.append(PackedVector2Array([wall_outline[i], wall_outline[j], inner_face[j], inner_face[i]]))
	return segments


## Returns one render polygon for every tower.
static func wall_tower_polygons(wall_outline: PackedVector2Array) -> Array[PackedVector2Array]:
	var inner_face := wall_inner_face(wall_outline)
	var towers: Array[PackedVector2Array] = []
	for i: int in wall_outline.size():
		var circle := tower_circle(wall_outline, i, inner_face)
		towers.append(_circle_poly(Vector2(circle.x, circle.y), circle.z, 10))
	return towers


static func _distance_to_inner_face(point: Vector2, inner_face: PackedVector2Array) -> float:
	var distance := INF
	for i: int in inner_face.size():
		var nearest := Geometry2D.get_closest_point_to_segment(point,
				inner_face[i], inner_face[(i + 1) % inner_face.size()])
		distance = minf(distance, point.distance_squared_to(nearest))
	return sqrt(distance) * (-1.0 if Geometry2D.is_point_in_polygon(point, inner_face) else 1.0)


static func _add_curtain_wall(parent: Node2D, shadows: Node2D,
		wall_outline: PackedVector2Array, with_collision: bool) -> void:
	var towers := wall_tower_polygons(wall_outline)
	var roofs: Array[PackedVector2Array] = []
	for tower: PackedVector2Array in towers:
		roofs.append(_shifted(tower, TOWER_RISE))
	var segments := wall_band_segments(wall_outline)
	for i: int in segments.size():
		var segment := segments[i]
		_add_shadow(shadows, segment)
		if with_collision:
			var body := StaticBody2D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			var collision := CollisionPolygon2D.new()
			collision.polygon = segment
			body.add_child(collision)
			var obstacle := NavigationObstacle2D.new()
			obstacle.vertices = segment
			body.add_child(obstacle)
			parent.add_child(body)
		_add_wall_chunks(parent, segment, towers[i], towers[(i + 1) % towers.size()], roofs)
	for tower: PackedVector2Array in towers:
		_add_shadow(shadows, tower)
		var max_y := tower[0].y
		for p: Vector2 in tower:
			max_y = maxf(max_y, p.y)
		var anchor := Vector2(0.0, max_y)
		var shift := -anchor
		var host := _house_host(parent, anchor)
		var visual := Node2D.new()
		visual.z_index = HOUSE_Z_INDEX
		host.add_child(visual)
		var shifted := _shifted(tower, shift)
		_add_wall_faces(visual, shifted, TOWER_RISE, WALL_COLOR.darkened(0.16))
		var roof := Polygon2D.new()
		roof.polygon = _shifted(shifted, TOWER_RISE)
		roof.color = TOWER_ROOF_COLOR
		visual.add_child(roof)
		var rim := Line2D.new()
		rim.points = _shifted(shifted, TOWER_RISE)
		rim.closed = true
		rim.width = 1.5
		rim.default_color = EDGE_COLOR
		rim.antialiased = true
		visual.add_child(rim)


static func _add_wall_chunks(parent: Node2D, segment: PackedVector2Array,
		start_tower: PackedVector2Array, end_tower: PackedVector2Array,
		roofs: Array[PackedVector2Array]) -> void:
	# Split only the paint. Collision and navigation keep the original band.
	var length := maxf(segment[0].distance_to(segment[1]), segment[3].distance_to(segment[2]))
	var count := maxi(1, ceili(length / WALL_CHUNK_LENGTH))
	for i: int in count:
		var start := float(i) / count
		var end := float(i + 1) / count
		var chunk := PackedVector2Array([
			segment[0].lerp(segment[1], start), segment[0].lerp(segment[1], end),
			segment[3].lerp(segment[2], end), segment[3].lerp(segment[2], start),
		])
		for piece: PackedVector2Array in Geometry2D.clip_polygons(chunk, start_tower):
			for footprint: PackedVector2Array in Geometry2D.clip_polygons(piece, end_tower):
				_add_wall_chunk(parent, chunk, footprint, roofs)


static func _add_wall_chunk(parent: Node2D, chunk: PackedVector2Array, footprint: PackedVector2Array,
		roofs: Array[PackedVector2Array]) -> void:
	var anchor := Vector2(0.0, _footprint_bounds(footprint).end.y)
	var host := _house_host(parent, anchor)
	var visual := Node2D.new()
	visual.z_index = HOUSE_Z_INDEX
	host.add_child(visual)
	var center := _centroid(chunk) - anchor
	for i: int in footprint.size():
		var a := footprint[i]
		var b := footprint[(i + 1) % footprint.size()]
		# Only the two original sides get a facade and rim, not the cut edges.
		if _on_wall_side(a, b, chunk[0], chunk[1]) or _on_wall_side(a, b, chunk[2], chunk[3]):
			_add_wall_face(visual, a - anchor, b - anchor, center, WALL_RISE, WALL_COLOR.darkened(0.22))

	# The footprint cut alone does not clear a roof after the two different lifts.
	var tops: Array[PackedVector2Array] = [_shifted(footprint, WALL_RISE)]
	var bounds := _footprint_bounds(tops[0])
	for roof: PackedVector2Array in roofs:
		if not bounds.intersects(_footprint_bounds(roof)):
			continue
		var remaining: Array[PackedVector2Array] = []
		for top: PackedVector2Array in tops:
			remaining.append_array(Geometry2D.clip_polygons(top, roof))
		tops = remaining
	for top: PackedVector2Array in tops:
		if absf(_signed_area(_shifted(top, -top[0]))) < MIN_PARAPET_AREA:
			continue
		visual.add_child(_visual(_shifted(top, -anchor), WALL_PARAPET_COLOR))
		for i: int in top.size():
			var a := top[i] - WALL_RISE
			var b := top[(i + 1) % top.size()] - WALL_RISE
			if not (_on_wall_side(a, b, chunk[0], chunk[1]) or _on_wall_side(a, b, chunk[2], chunk[3])):
				continue
			var outline := Line2D.new()
			outline.points = PackedVector2Array([top[i] - anchor, top[(i + 1) % top.size()] - anchor])
			outline.width = 1.5
			outline.default_color = EDGE_COLOR
			outline.antialiased = true
			visual.add_child(outline)


static func _on_wall_side(a: Vector2, b: Vector2, start: Vector2, end: Vector2) -> bool:
	return a.distance_to(Geometry2D.get_closest_point_to_segment(a, start, end)) <= WALL_CLIP_EPSILON \
			and b.distance_to(Geometry2D.get_closest_point_to_segment(b, start, end)) <= WALL_CLIP_EPSILON


static func _add_wall_faces(host: Node2D, footprint: PackedVector2Array, rise: Vector2,
		base_color: Color) -> void:
	var center := _centroid(footprint)
	for i: int in footprint.size():
		_add_wall_face(host, footprint[i], footprint[(i + 1) % footprint.size()], center, rise, base_color)


static func _add_wall_face(host: Node2D, a: Vector2, b: Vector2, center: Vector2,
		rise: Vector2, base_color: Color) -> void:
	var outward := (b - a).normalized().orthogonal()
	if outward.dot(a - center) < 0.0:
		outward = -outward
	if outward.y < 0.05:
		return
	var wall := Polygon2D.new()
	wall.polygon = PackedVector2Array([a, b, b + rise, a + rise])
	wall.color = base_color.darkened(0.24 * outward.y)
	host.add_child(wall)

static func _circle_poly(center: Vector2, radius: float, segments: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in segments:
		var angle := TAU * float(i) / float(segments)
		points.append(center + Vector2.from_angle(angle) * radius)
	return points

static func _add_shadow(parent: Node2D, footprint: PackedVector2Array) -> void:
	var shadow := Polygon2D.new()
	shadow.polygon = _shifted(footprint, SHADOW_SHIFT)
	shadow.color = SHADOW_COLOR
	parent.add_child(shadow)

## Returns the convex envelope of the footprint and the rendered roof outline.
static func house_paint_polygon(footprint: PackedVector2Array, boundary: PackedVector2Array) -> PackedVector2Array:
	var points := footprint.duplicate()
	points.append_array(house_roof_outline(footprint, boundary))
	var hull := Geometry2D.convex_hull(points)
	hull.resize(hull.size() - 1) # Geometry2D repeats the first vertex.
	return hull


## Returns the roof outline at its final painted position.
static func house_roof_outline(footprint: PackedVector2Array, boundary: PackedVector2Array) -> PackedVector2Array:
	var roof := _inflated(footprint)
	var height := _roof_height(roof, boundary, _footprint_bounds(footprint).size)
	return footprint if height < 0.0 else _shifted(roof, Vector2(0.0, -height))


static func _roof_height(roof: PackedVector2Array, boundary: PackedVector2Array, size: Vector2) -> float:
	var height := clampf(minf(size.x, size.y) * 0.22, MIN_RISE, MAX_RISE)
	# Preserve full lift away from walls. Clip against the inner wall face so
	# northward lift cannot paint over the band. Check the sweep as a concave
	# boundary can cut across a facade even when both ends fit.
	var rim := Geometry2D.offset_polygon(roof, 1.0, Geometry2D.JOIN_MITER)
	if not rim.is_empty():
		while height > 0.0 and not _roof_fits(boundary, rim[0], height):
			height = maxf(0.0, height - 1.0)
		if height == 0.0 and not _roof_fits(boundary, rim[0], height):
			return -1.0
	return height


static func _footprint_bounds(footprint: PackedVector2Array) -> Rect2:
	var box := Rect2(footprint[0], Vector2.ZERO)
	for point: Vector2 in footprint:
		box = box.expand(point)
	return box


static func _add_house(parent: Node2D, footprint: PackedVector2Array, with_collision: bool,
		boundary: PackedVector2Array) -> void:
	if footprint.size() < 3:
		return
	var box := _footprint_bounds(footprint)
	var roof_color := _roof_color(footprint)
	var roof := _inflated(footprint)
	var height := _roof_height(roof, boundary, box.size)
	if height < 0.0:
		roof = footprint
	var rise := Vector2(0.0, -maxf(0.0, height))
	# Anchor the house on the south edge of its footprint: the Y-sort key is the
	# node origin, and that edge is where a character passes in front of it.
	var anchor := Vector2(0.0, box.end.y)
	var offset := -anchor
	var host := _house_host(parent, anchor)
	if with_collision:
		_add_house_collision(host, footprint, offset)
	var visual := Node2D.new()
	visual.z_index = HOUSE_Z_INDEX
	host.add_child(visual)
	_add_walls(visual, _shifted(footprint, offset), rise, roof_color)
	_add_slopes(visual, _shifted(roof, offset), rise, roof_color)
	if height == 0.0 and roof == footprint:
		return
	var outline := Line2D.new()
	outline.points = _shifted(_shifted(roof, offset), rise)
	outline.closed = true
	outline.width = 1.5
	outline.default_color = EDGE_COLOR
	outline.antialiased = true
	visual.add_child(outline)


static func _roof_fits(ground: PackedVector2Array, rim: PackedVector2Array, height: float) -> bool:
	var sweep := rim.duplicate()
	sweep.append_array(_shifted(rim, Vector2(0.0, -height)))
	var hull := Geometry2D.convex_hull(sweep)
	hull.resize(hull.size() - 1) # Geometry2D repeats the first vertex.
	return Geometry2D.clip_polygons(hull, ground).is_empty()


static func _house_host(parent: Node2D, anchor: Vector2) -> Node2D:
	var host := Node2D.new()
	host.position = anchor
	host.y_sort_enabled = true
	parent.add_child(host)
	return host

static func _add_house_collision(host: Node2D, footprint: PackedVector2Array,
		offset: Vector2) -> void:
	var body := StaticBody2D.new()
	body.position = offset
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionPolygon2D.new()
	collision.polygon = footprint
	body.add_child(collision)
	var obstacle := NavigationObstacle2D.new()
	obstacle.vertices = footprint
	body.add_child(obstacle)
	host.add_child(body)

static func _add_walls(host: Node2D, footprint: PackedVector2Array, rise: Vector2,
		_roof_color: Color) -> void:
	var center := Vector2.ZERO
	for point: Vector2 in footprint:
		center += point
	center /= float(footprint.size())
	# Eaves cast a thin dark line on the plaster right under the roof.
	for i: int in footprint.size():
		var a := footprint[i]
		var b := footprint[(i + 1) % footprint.size()]
		var outward := (b - a).normalized().orthogonal()
		if outward.dot(a - center) < 0.0:
			outward = -outward
		# Only faces turned toward the bottom of the screen are visible.
		if outward.y < 0.05:
			continue
		var wall := Polygon2D.new()
		wall.polygon = PackedVector2Array([a, b, b + rise, a + rise])
		wall.color = PLASTER_COLOR.darkened(0.28 * outward.y)
		host.add_child(wall)

static func _add_slopes(host: Node2D, roof: PackedVector2Array, rise: Vector2,
		roof_color: Color) -> void:
	var center := Vector2.ZERO
	for point: Vector2 in roof:
		center += point
	center /= float(roof.size())
	var ridge := _longest_edge(roof)
	var normal := ridge.orthogonal()
	var near := _half(roof, normal, center.dot(normal), true)
	var far := _half(roof, normal, center.dot(normal), false)
	if near.size() < 3 or far.size() < 3:
		_add_polygon(host, roof, rise, roof_color)
		return
	# The half higher on screen catches the light; gentle 6-8% contrast.
	var lit := _centroid(near).y < _centroid(far).y
	var lit_color := roof_color.lightened(0.06)
	var shade_color := roof_color.darkened(0.08)
	_add_polygon(host, near, rise, lit_color if lit else shade_color)
	_add_polygon(host, far, rise, shade_color if lit else lit_color)
	_add_ridge(host, roof, normal, center.dot(normal), rise)

static func _add_ridge(host: Node2D, roof: PackedVector2Array, normal: Vector2,
		minimum: float, rise: Vector2) -> void:
	var hits := PackedVector2Array()
	for i: int in roof.size():
		var a := roof[i]
		var b := roof[(i + 1) % roof.size()]
		var da := a.dot(normal) - minimum
		var db := b.dot(normal) - minimum
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			hits.append(a.lerp(b, da / (da - db)))
	if hits.size() < 2:
		return
	var first := hits[0]
	var second := hits[0]
	for point: Vector2 in hits:
		if point.distance_squared_to(hits[1]) > point.distance_squared_to(first):
			first = point
		if point.distance_squared_to(hits[0]) > point.distance_squared_to(second):
			second = point
	if first.distance_squared_to(second) < 1.0:
		return
	var line := Line2D.new()
	line.points = PackedVector2Array([first + rise, second + rise])
	line.width = 2.0
	line.default_color = RIDGE_COLOR
	line.antialiased = true
	host.add_child(line)

static func _add_polygon(host: Node2D, points: PackedVector2Array, rise: Vector2,
		color: Color) -> void:
	var slope := Polygon2D.new()
	slope.polygon = _shifted(points, rise)
	slope.color = color
	host.add_child(slope)

static func _roof_color(footprint: PackedVector2Array) -> Color:
	# Key the material off a coarse bucket so neighbours in one block share it:
	# per-building rolls turn a street into confetti.
	var anchor := _centroid(footprint)
	var bucket := Vector2i(floori(anchor.x / 320.0), floori(anchor.y / 320.0))
	var roll := _hash_cell(bucket, 1)
	var total := 0.0
	var pick := 0
	for i: int in ROOF_WEIGHTS.size():
		total += ROOF_WEIGHTS[i]
		if roll <= total:
			pick = i
			break
	var color := ROOFS[pick]
	var jitter := _hash01(footprint, 2) - 0.5
	return color.lightened(jitter * 0.08)

static func _inflated(footprint: PackedVector2Array) -> PackedVector2Array:
	var parts := Geometry2D.offset_polygon(footprint, EAVES, Geometry2D.JOIN_MITER)
	var best := PackedVector2Array()
	var best_area := 0.0
	for part: PackedVector2Array in parts:
		var area := absf(_signed_area(part))
		if area > best_area:
			best_area = area
			best = part
	return best if best.size() >= 3 else footprint

static func _longest_edge(polygon: PackedVector2Array) -> Vector2:
	var longest := 0.0
	var direction := Vector2.RIGHT
	for i: int in polygon.size():
		var edge := polygon[(i + 1) % polygon.size()] - polygon[i]
		if edge.length_squared() > longest:
			longest = edge.length_squared()
			direction = edge.normalized()
	return direction

static func _half(points: PackedVector2Array, normal: Vector2, minimum: float,
		keep_above: bool) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i: int in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var da := a.dot(normal) - minimum
		var db := b.dot(normal) - minimum
		if (da >= 0.0) == keep_above:
			_append_distinct(result, a)
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			_append_distinct(result, a.lerp(b, da / (da - db)))
	if result.size() > 1 and result[0].distance_squared_to(result[-1]) < 0.000001:
		result.resize(result.size() - 1)
	return result

static func _centroid(points: PackedVector2Array) -> Vector2:
	var center := Vector2.ZERO
	for point: Vector2 in points:
		center += point
	return center / float(points.size())

static func _signed_area(points: PackedVector2Array) -> float:
	var area := 0.0
	for i: int in points.size():
		area += points[i].cross(points[(i + 1) % points.size()])
	return area * 0.5

static func _shifted(points: PackedVector2Array, offset: Vector2) -> PackedVector2Array:
	var result := points.duplicate()
	for i: int in result.size():
		result[i] += offset
	return result

static func _hash01(footprint: PackedVector2Array, salt: int) -> float:
	var anchor := _centroid(footprint)
	return _hash_cell(Vector2i(floori(anchor.x), floori(anchor.y)), salt)

static func _hash_cell(cell: Vector2i, salt: int) -> float:
	var value := 2166136261
	value = (value ^ (cell.x * 73856093)) & 0x7fffffff
	value = (value ^ (cell.y * 19349663)) & 0x7fffffff
	value = (value ^ salt) & 0x7fffffff
	value = (value * 1103515245 + 12345) & 0x7fffffff
	return float(value % 10007) / 10007.0

static func _ground_material(stone: Color = Color("4d4f4a"), grout: Color = Color("383a36"),
		cell: float = 34.0, grout_width: float = 0.22,
		variation: float = 0.10) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GROUND_SHADER
	material.set_shader_parameter("stone_tint", stone)
	material.set_shader_parameter("grout_tint", grout)
	material.set_shader_parameter("cell_size", cell)
	material.set_shader_parameter("grout_width", grout_width)
	material.set_shader_parameter("tint_variation", variation)
	return material

static func _visual(outline: PackedVector2Array, color: Color) -> Polygon2D:
	var visual := Polygon2D.new()
	visual.polygon = outline
	visual.color = color
	return visual

static func _add_solid(parent: Node2D, outline: PackedVector2Array, color: Color,
		with_collision: bool) -> void:
	var visual := _visual(outline, color)
	if not with_collision:
		parent.add_child(visual)
		return
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionPolygon2D.new()
	collision.polygon = outline
	body.add_child(collision)
	body.add_child(visual)
	var obstacle := NavigationObstacle2D.new()
	obstacle.vertices = outline
	body.add_child(obstacle)
	parent.add_child(body)

static func _append_distinct(points: PackedVector2Array, point: Vector2) -> void:
	if points.is_empty() or points[-1].distance_squared_to(point) > 0.000001:
		points.append(point)
