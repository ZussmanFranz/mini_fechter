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
const GROUND_COLOR := Color("484c49")
const WALL_COLOR := Color("51454b")
const PLASTER_COLOR := Color("8f7f68")
const EDGE_COLOR := Color(0.10, 0.08, 0.07, 0.9)
const RIDGE_COLOR := Color(1.0, 0.94, 0.86, 0.30)
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.30)
const SHADOW_SHIFT := Vector2(11.0, 15.0)
const EAVES := 1.0
const MIN_RISE := 6.0
const MAX_RISE := 26.0
## Houses share this layer with a living character's visual, so the two Y-sort
## against each other. Corpses stay at 0, under every house.
const HOUSE_Z_INDEX := 1
const GROUND_SHADER := preload("res://game/level/cobblestone.gdshader")

# Terracotta, slate and thatch. Weights make tile the common roof.
static var ROOFS: Array[Color] = [Color("a85338"), Color("43525b"), Color("9e804e")]
static var ROOF_WEIGHTS: PackedFloat32Array = PackedFloat32Array([0.62, 0.22, 0.16])

static func build(parent: Node2D, bounds: Rect2, footprints: Array[PackedVector2Array],
		with_collision: bool = true, graph: StreetGraph = null) -> void:
	# Houses and characters are Y-sorted together, so a character north of a
	# house is drawn behind its roof.
	parent.y_sort_enabled = true
	var ground := _visual(Level.rect_outline(bounds), GROUND_COLOR)
	ground.z_index = -3
	ground.material = _ground_material(Color("3f423d"), Color("2f312d"), 44.0, 0.24, 0.10)
	parent.add_child(ground)
	if graph != null:
		_add_streets(parent, graph)
	var shadows := Node2D.new()
	shadows.name = "Shadows"
	shadows.z_index = -1
	parent.add_child(shadows)
	for footprint: PackedVector2Array in footprints:
		_add_shadow(shadows, footprint)
	for footprint: PackedVector2Array in footprints:
		_add_house(parent, footprint, with_collision)
	var outer := bounds.grow(WALL_THICKNESS)
	for wall: Rect2 in [Rect2(outer.position, Vector2(outer.size.x, WALL_THICKNESS)),
			Rect2(Vector2(outer.position.x, bounds.end.y), Vector2(outer.size.x, WALL_THICKNESS)),
			Rect2(Vector2(outer.position.x, bounds.position.y), Vector2(WALL_THICKNESS, bounds.size.y)),
			Rect2(Vector2(bounds.end.x, bounds.position.y), Vector2(WALL_THICKNESS, bounds.size.y))]:
		_add_solid(parent, Level.rect_outline(wall), WALL_COLOR, with_collision)

static func _add_streets(parent: Node2D, graph: StreetGraph) -> void:
	var material := _ground_material(Color("5c5749"), Color("33302a"), 22.0, 0.14, 0.16)
	for edge: int in graph.widths.size():
		var a := graph.positions[graph.edges[edge * 2]]
		var b := graph.positions[graph.edges[edge * 2 + 1]]
		var half := graph.widths[edge] * 0.5
		var normal := (b - a).normalized().orthogonal() * half
		var road := Polygon2D.new()
		road.polygon = PackedVector2Array([a + normal, b + normal, b - normal, a - normal])
		road.material = material
		road.z_index = -2
		parent.add_child(road)

static func _add_shadow(parent: Node2D, footprint: PackedVector2Array) -> void:
	var shadow := Polygon2D.new()
	shadow.polygon = _shifted(footprint, SHADOW_SHIFT)
	shadow.color = SHADOW_COLOR
	parent.add_child(shadow)

static func _add_house(parent: Node2D, footprint: PackedVector2Array, with_collision: bool) -> void:
	if footprint.size() < 3:
		return
	var box := Rect2(footprint[0], Vector2.ZERO)
	for point: Vector2 in footprint:
		box = box.expand(point)
	var rise := Vector2(0.0, -clampf(minf(box.size.x, box.size.y) * 0.22, MIN_RISE, MAX_RISE))
	var roof_color := _roof_color(footprint)
	var roof := _inflated(footprint)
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
	var outline := Line2D.new()
	outline.points = _shifted(_shifted(roof, offset), rise)
	outline.closed = true
	outline.width = 1.5
	outline.default_color = EDGE_COLOR
	outline.antialiased = true
	visual.add_child(outline)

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
