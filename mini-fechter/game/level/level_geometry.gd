@tool
class_name LevelGeometry
extends RefCounted

const WALL_THICKNESS := 24.0
const BUILDING_COLOR := Color("95644d")
const WALL_COLOR := Color("51454b")
const GROUND_COLOR := Color("484c49")

static func build(parent: Node2D, bounds: Rect2, footprints: Array[PackedVector2Array],
		with_collision: bool = true) -> void:
	parent.add_child(_visual(Level.rect_outline(bounds), GROUND_COLOR))
	for footprint: PackedVector2Array in footprints:
		_add_solid(parent, footprint, BUILDING_COLOR, with_collision)
	var outer := bounds.grow(WALL_THICKNESS)
	for wall: Rect2 in [Rect2(outer.position, Vector2(outer.size.x, WALL_THICKNESS)),
			Rect2(Vector2(outer.position.x, bounds.end.y), Vector2(outer.size.x, WALL_THICKNESS)),
			Rect2(Vector2(outer.position.x, bounds.position.y), Vector2(WALL_THICKNESS, bounds.size.y)),
			Rect2(Vector2(bounds.end.x, bounds.position.y), Vector2(WALL_THICKNESS, bounds.size.y))]:
		_add_solid(parent, Level.rect_outline(wall), WALL_COLOR, with_collision)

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
