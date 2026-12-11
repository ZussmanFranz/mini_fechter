extends RefCounted
## Shared setup for sensor tests: real characters in the scene tree, scanning
## every frame, and an agent around the observer.

const CharacterScene := preload("res://game/characters/character.tscn")
## With navigation and an AIController (its agent has no goals in tests).
const FighterScene := preload("res://game/characters/fighter.tscn")
const PHYSICS_FRAMES := 3


static func spawn(test: GutTest, at: Vector2, team_id: int,
		scene: PackedScene = CharacterScene) -> Character:
	var character: Character = scene.instantiate()
	character.position = at
	character.team_id = team_id
	# Before add_child: setup() picks the first scan offset from it.
	character.perception.scan_interval = 0.0
	test.add_child_autofree(character)
	return character


static func make_agent(character: Character) -> GoapAgent:
	return GoapAgent.new(character, AgentTuning.new())


## Adds a flat square NavigationRegion2D baked through NavigationServer2D so
## NavigationAgent2D and map_get_path() have a valid walkable surface.
static func spawn_walkable_floor(test: GutTest, half_size: float = 1000.0) -> NavigationRegion2D:
	var region := NavigationRegion2D.new()
	var poly := NavigationPolygon.new()
	poly.agent_radius = 0.0
	var source := NavigationMeshSourceGeometryData2D.new()
	source.add_traversable_outline(PackedVector2Array([
		Vector2(-half_size, -half_size),
		Vector2(half_size, -half_size),
		Vector2(half_size, half_size),
		Vector2(-half_size, half_size),
	]))
	NavigationServer2D.bake_from_source_geometry_data(poly, source)
	region.navigation_polygon = poly
	test.add_child_autofree(region)
	NavigationServer2D.region_set_use_async_iterations(region.get_rid(), false)
	return region


## Waits for perception scans and NavigationServer2D map sync for `region`.
static func wait_for_navigation(test: GutTest, region: NavigationRegion2D) -> void:
	await test.wait_physics_frames(PHYSICS_FRAMES)
	var map := region.get_navigation_map()
	var rid := region.get_rid()
	for _frame: int in 60:
		if map.is_valid() and NavigationServer2D.map_get_iteration_id(map) != 0 \
				and NavigationServer2D.map_get_closest_point_owner(map, Vector2.ZERO) == rid:
			return
		await test.wait_physics_frames(1)
