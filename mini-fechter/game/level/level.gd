@tool
class_name Level
extends Node2D

signal level_ready
signal level_failed(reason: String)

const AGENT_RADIUS := 17.0
const CELL_SIZE := 10.0
## Physical padding around houses merged into bake obstructions. TownBlocks
## inflates house outlines by this margin, so the bake path adds only the
## agent radius on top (17 + 0.75 = 17.75 px total frontage clearance).
const OBSTRUCTION_MARGIN := 0.75
## Rasterizer bucket size for the live map edge merge. Generated contours
## carry agent clearance and subpixel detail, so they use the finest buckets;
## authored sandbox levels keep the default coarse scale.
const GENERATED_MERGE_CELL_SCALE := 0.0001
const AUTHORED_MERGE_CELL_SCALE := 0.25
## Minimum vertex spacing kept in generated contours; exceeds the live map's
## rasterizer bucket size (GENERATED_MERGE_CELL_SCALE), so no two contour
## vertices share a bucket.
const MERGE_EPSILON := 0.01
## Walkable contours smaller than this (in px²) are clipping slivers that only
## produce degenerate navmesh triangles.
const MIN_CONTOUR_AREA := 1.0

@export var street_graph: StreetGraph
@export var start_zones: Array[StartZone] = []
@export var bounds: Rect2
@export var wall_outline := PackedVector2Array()
@export var navigation_region: NavigationRegion2D
@export var building_footprints: Array[PackedVector2Array] = []
## Merged obstruction outlines for navmesh baking. Falls back to building_footprints when empty.
@export var obstruction_outlines: Array[PackedVector2Array] = []

var is_level_ready := false
var _baking := false
var _map: RID

# === Lifecycle ===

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


# === Navigation ===

## Bakes the navigation mesh from the wall outline and obstructions. Authored
## levels pass building footprints straight to the engine; generated towns
## precompute clearance, so the engine receives only final walkable contours.
func bake_level() -> void:
	if _baking or is_level_ready:
		return
	if navigation_region == null or not bounds.has_area():
		level_failed.emit("Level needs a navigation region and positive bounds.")
		return
	_baking = true
	var polygon := NavigationPolygon.new()
	# Generated contours already include agent clearance. Offsetting them again
	# in the baker can create tiny edges where obstacle and wall boundaries meet.
	polygon.agent_radius = AGENT_RADIUS if obstruction_outlines.is_empty() else 0.0
	polygon.cell_size = CELL_SIZE
	var source := NavigationMeshSourceGeometryData2D.new()
	var perimeter := _in_region(_get_walkable_perimeter())
	if obstruction_outlines.is_empty():
		source.add_traversable_outline(perimeter)
		# Keep individual footprints as the fallback for authored levels.
		for footprint: PackedVector2Array in building_footprints:
			source.add_obstruction_outline(_in_region(footprint))
	else:
		for contour: PackedVector2Array in _walkable_contours(perimeter):
			source.add_traversable_outline(contour)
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


## Returns a connected union's outer contour, treating its enclosed holes as solid.
static func single_outer_contour(contours: Array[PackedVector2Array]) -> PackedVector2Array:
	var outer := PackedVector2Array()
	for contour: PackedVector2Array in contours:
		if Geometry2D.is_polygon_clockwise(contour):
			continue
		if not outer.is_empty():
			return PackedVector2Array()
		outer = contour
	return outer


## The engine rasterizes edges into fixed-size buckets, so polygon-clipper
## vertices closer than one bucket would collapse into a degenerate edge.
## Only vertices that round to the same bucket are merged.
static func _remove_near_duplicates(polygon: PackedVector2Array) -> PackedVector2Array:
	var cleaned := PackedVector2Array()
	for point: Vector2 in polygon:
		if cleaned.is_empty() or point.distance_to(cleaned[-1]) > MERGE_EPSILON:
			cleaned.append(point)
	if cleaned.size() > 2 and cleaned[0].distance_to(cleaned[-1]) <= MERGE_EPSILON:
		cleaned.resize(cleaned.size() - 1)
	return cleaned


## Drops zero-width retraced spikes left by polygon clipping.
static func _remove_clipping_spikes(polygon: PackedVector2Array) -> PackedVector2Array:
	var result := polygon.duplicate()
	var i := 0
	while i < result.size() and result.size() >= 4:
		var tip := (i + 1) % result.size()
		var next := (i + 2) % result.size()
		if result[i].distance_to(result[next]) <= MERGE_EPSILON:
			result.remove_at(maxi(tip, next))
			result.remove_at(mini(tip, next))
			i = 0
		else:
			i += 1
	return result


## Drops vertices lying within MERGE_EPSILON of the chord between neighbors so
## triangulation cannot emit flat triangles whose edges collide on merge.
static func _remove_collinear(polygon: PackedVector2Array) -> PackedVector2Array:
	var result := polygon.duplicate()
	var i := result.size() - 1
	while i >= 0 and result.size() >= 3:
		var prev := result[(i - 1 + result.size()) % result.size()]
		var next := result[(i + 1) % result.size()]
		var closest := Geometry2D.get_closest_point_to_segment(result[i], prev, next)
		if result[i].distance_to(closest) <= MERGE_EPSILON:
			result.remove_at(i)
		i -= 1
	return result


static func _clean_contour(polygon: PackedVector2Array) -> PackedVector2Array:
	var cleaned := polygon
	while cleaned.size() >= 3:
		var before := cleaned.size()
		cleaned = _remove_near_duplicates(cleaned)
		cleaned = _remove_clipping_spikes(cleaned)
		cleaned = _remove_collinear(cleaned)
		if cleaned.size() == before:
			break
	return cleaned


static func _signed_area(polygon: PackedVector2Array) -> float:
	if polygon.size() < 3:
		return 0.0
	var area := 0.0
	for i: int in polygon.size():
		area += (polygon[i] - polygon[0]).cross(polygon[(i + 1) % polygon.size()] - polygon[0])
	return area * 0.5


## Clips the union of inflated obstructions from the wall. Each resulting
## contour becomes a traversable outline, so the engine sees no coincident
## input edges.
func _walkable_contours(perimeter: PackedVector2Array) -> Array[PackedVector2Array]:
	var blobs: Array[PackedVector2Array] = []
	for outline: PackedVector2Array in obstruction_outlines:
		var solid := _in_region(outline)
		# Every input is solid, even when the clipper emits it wound as a hole.
		if Geometry2D.is_polygon_clockwise(solid):
			solid.reverse()
		for grown: PackedVector2Array in Geometry2D.offset_polygon(solid,
				AGENT_RADIUS, Geometry2D.JOIN_ROUND):
			if Geometry2D.is_polygon_clockwise(grown):
				continue
			var blob := _clean_contour(grown)
			if absf(_signed_area(blob)) < MIN_CONTOUR_AREA:
				continue
			var i := 0
			while i < blobs.size():
				var merged := single_outer_contour(Geometry2D.merge_polygons(blob, blobs[i]))
				if merged.is_empty():
					i += 1
				else:
					blob = _clean_contour(merged)
					blobs.remove_at(i)
					i = 0
			blobs.append(blob)
	var walkable: Array[PackedVector2Array] = []
	for contour: PackedVector2Array in Geometry2D.offset_polygon(
			perimeter, -AGENT_RADIUS, Geometry2D.JOIN_ROUND):
		var poly := _clean_contour(contour)
		if poly.size() >= 3 and absf(_signed_area(poly)) >= MIN_CONTOUR_AREA:
			walkable.append(poly)
	for blob: PackedVector2Array in blobs:
		var remaining: Array[PackedVector2Array] = []
		for contour: PackedVector2Array in walkable:
			# Preserve interior obstruction boundaries from previous disjoint blobs.
			if Geometry2D.is_polygon_clockwise(contour):
				remaining.append(contour)
			else:
				remaining.append_array(Geometry2D.clip_polygons(contour, blob))
		walkable = remaining
	var cleaned: Array[PackedVector2Array] = []
	for contour: PackedVector2Array in walkable:
		var poly := _clean_contour(contour)
		if poly.size() >= 3 and absf(_signed_area(poly)) >= MIN_CONTOUR_AREA:
			cleaned.append(poly)
	return cleaned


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
	NavigationServer2D.map_set_merge_rasterizer_cell_scale(map, GENERATED_MERGE_CELL_SCALE \
			if not obstruction_outlines.is_empty() else AUTHORED_MERGE_CELL_SCALE)
	_sanitize_navigation_polygon(polygon, map)
	if polygon.get_polygon_count() == 0:
		_baking = false
		_discard_navigation()
		_reject_navigation("Navigation bake produced no valid polygons.")
		return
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


## Strips degenerate sliver polygons and 3-way rasterized edge collisions from
## a baked NavigationPolygon before publishing it to the map.
func _sanitize_navigation_polygon(polygon: NavigationPolygon, map: RID) -> void:
	var vertices := polygon.get_vertices()
	var count := polygon.get_polygon_count()
	if count == 0 or vertices.is_empty():
		return
	var cell := NavigationServer2D.map_get_cell_size(map) \
			* NavigationServer2D.map_get_merge_rasterizer_cell_scale(map)
	if cell <= 0.0:
		return

	var world_verts := PackedVector2Array()
	world_verts.resize(vertices.size())
	var keys: Array[Vector2i] = []
	keys.resize(vertices.size())
	for i: int in vertices.size():
		var w := navigation_region.to_global(vertices[i])
		world_verts[i] = w
		keys[i] = Vector2i(floori(w.x / cell), floori(w.y / cell))

	var cleaned_polys: Array[PackedInt32Array] = []
	var areas := PackedFloat32Array()
	var changed := false
	for p_idx: int in count:
		var raw := polygon.get_polygon(p_idx)
		var poly := _clean_polygon_indices(raw, keys)
		if poly.size() != raw.size():
			changed = true
		if poly.size() < 3:
			changed = true
			continue
		var area := absf(_indexed_signed_area(poly, world_verts))
		if area < 0.01:
			changed = true
			continue
		cleaned_polys.append(poly)
		areas.append(area)

	var alive: Array[bool] = []
	alive.resize(cleaned_polys.size())
	alive.fill(true)
	while true:
		var edge_owners: Dictionary[Vector4i, Array] = {}
		for p_idx: int in cleaned_polys.size():
			if not alive[p_idx]:
				continue
			var poly := cleaned_polys[p_idx]
			for e: int in poly.size():
				var ek := _edge_key(keys[poly[e]], keys[poly[(e + 1) % poly.size()]])
				if not edge_owners.has(ek):
					edge_owners[ek] = []
				edge_owners[ek].append(p_idx)
		var worst_poly := -1
		var worst_area := INF
		for ek: Vector4i in edge_owners:
			var owners: Array = edge_owners[ek]
			if owners.size() <= 2:
				continue
			for idx: int in owners:
				if areas[idx] < worst_area:
					worst_area = areas[idx]
					worst_poly = idx
		if worst_poly < 0:
			break
		alive[worst_poly] = false
		changed = true

	if not changed:
		return
	polygon.clear_polygons()
	for p_idx: int in cleaned_polys.size():
		if alive[p_idx]:
			polygon.add_polygon(cleaned_polys[p_idx])


static func _clean_polygon_indices(raw: PackedInt32Array,
		keys: Array[Vector2i]) -> PackedInt32Array:
	var poly := raw.duplicate()
	var dirty := true
	while dirty and poly.size() >= 3:
		dirty = false
		var i := 0
		while i < poly.size() and poly.size() >= 3:
			var next := (i + 1) % poly.size()
			if keys[poly[i]] == keys[poly[next]]:
				poly.remove_at(next)
				dirty = true
				break
			var next2 := (i + 2) % poly.size()
			if keys[poly[i]] == keys[poly[next2]]:
				poly.remove_at(maxi(next, next2))
				poly.remove_at(mini(next, next2))
				dirty = true
				break
			i += 1
	return poly


static func _indexed_signed_area(poly: PackedInt32Array,
		world_verts: PackedVector2Array) -> float:
	if poly.size() < 3:
		return 0.0
	var origin := world_verts[poly[0]]
	var area := 0.0
	for i: int in range(1, poly.size() - 1):
		area += (world_verts[poly[i]] - origin).cross(world_verts[poly[i + 1]] - origin)
	return area * 0.5


static func _edge_key(a: Vector2i, b: Vector2i) -> Vector4i:
	if a.x < b.x or (a.x == b.x and a.y <= b.y):
		return Vector4i(a.x, a.y, b.x, b.y)
	return Vector4i(b.x, b.y, a.x, a.y)


func _discard_navigation() -> void:
	navigation_region.set_navigation_map(RID())
	_free_map()
	navigation_region.navigation_polygon = null


func _validate_navigation() -> PackedStringArray:
	return PackedStringArray()


func _get_walkable_perimeter() -> PackedVector2Array:
	return wall_outline if wall_outline.size() >= 3 else rect_outline(bounds)


func _reject_navigation(reason: String) -> void:
	level_failed.emit(reason)
