@tool
class_name Level
extends Node2D

signal level_ready
signal level_failed(reason: String)

const AGENT_RADIUS := 17.0
const CELL_SIZE := 10.0

@export var street_graph: StreetGraph
@export var start_zones: Array[StartZone] = []
@export var bounds: Rect2
@export var wall_outline := PackedVector2Array()
@export var navigation_region: NavigationRegion2D
@export var building_footprints: Array[PackedVector2Array] = []

var is_level_ready := false
var _baking := false
var _map: RID

func _exit_tree() -> void:
	_free_map()

func _free_map() -> void:
	if _map.is_valid():
		NavigationServer2D.free_rid(_map)
		_map = RID()

func _ready() -> void:
	if not Engine.is_editor_hint():
		bake_level()

func get_navigation_map() -> RID:
	return navigation_region.get_navigation_map()

func bake_level() -> void:
	if _baking or is_level_ready:
		return
	if navigation_region == null or not bounds.has_area():
		level_failed.emit("Level needs a navigation region and positive bounds.")
		return
	_baking = true
	var polygon := NavigationPolygon.new()
	polygon.agent_radius = AGENT_RADIUS
	polygon.cell_size = CELL_SIZE
	var source := NavigationMeshSourceGeometryData2D.new()
	var perimeter := wall_outline if wall_outline.size() >= 3 else rect_outline(bounds)
	source.add_traversable_outline(_in_region(perimeter))
	for footprint: PackedVector2Array in building_footprints:
		source.add_obstruction_outline(_in_region(footprint))
	NavigationServer2D.bake_from_source_geometry_data_async(polygon, source,
			_on_bake_finished.bind(polygon))

static func rect_outline(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)])

func _in_region(outline: PackedVector2Array) -> PackedVector2Array:
	var transform_to_region := navigation_region.global_transform.affine_inverse() * global_transform
	return transform_to_region * outline

func _on_bake_finished(polygon: NavigationPolygon) -> void:
	_publish_navigation.call_deferred(polygon)

func _publish_navigation(polygon: NavigationPolygon) -> void:
	if not is_inside_tree():
		return
	if polygon.get_polygon_count() == 0:
		_baking = false
		level_failed.emit("Navigation bake produced no walkable polygons.")
		return
	_free_map()
	_map = NavigationServer2D.map_create()
	var map := _map
	var region := navigation_region.get_rid()
	NavigationServer2D.map_set_use_async_iterations(map, false)
	NavigationServer2D.region_set_use_async_iterations(region, false)
	NavigationServer2D.map_set_merge_rasterizer_cell_scale(map, 0.25)
	navigation_region.set_navigation_map(map)
	NavigationServer2D.map_set_active(map, true)
	var probe := Vector2.ZERO
	var vertices := polygon.get_vertices()
	var first_polygon := polygon.get_polygon(0)
	for index: int in first_polygon:
		probe += vertices[index]
	probe = navigation_region.to_global(probe / first_polygon.size())
	navigation_region.navigation_polygon = polygon
	for frame: int in 60:
		await get_tree().physics_frame
		if not is_inside_tree():
			return
		if NavigationServer2D.map_get_iteration_id(map) != 0 \
				and NavigationServer2D.map_get_closest_point_owner(map, probe) == region \
				and NavigationServer2D.map_get_closest_point(map, probe).distance_to(probe) < 0.1:
			_baking = false
			var errors := _validate_navigation()
			if not errors.is_empty():
				_discard_navigation()
				_reject_navigation("\n".join(errors))
				return
			is_level_ready = true
			level_ready.emit()
			return
	_baking = false
	_discard_navigation()
	_reject_navigation("Navigation map did not synchronize.")

func _discard_navigation() -> void:
	navigation_region.set_navigation_map(RID())
	_free_map()
	navigation_region.navigation_polygon = null

func _validate_navigation() -> PackedStringArray:
	return PackedStringArray()

func _reject_navigation(reason: String) -> void:
	level_failed.emit(reason)
