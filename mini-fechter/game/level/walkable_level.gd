extends Level

const CAPTAIN := preload("res://game/characters/captain.tscn")

@export var spawn_captain := true
## Below 1 pulls the camera back, above 1 pushes it in.
@export_range(0.2, 3.0, 0.05) var camera_zoom := 1.0

func _ready() -> void:
	if spawn_captain:
		level_ready.connect(_spawn_captain, CONNECT_ONE_SHOT)
	LevelGeometry.build(self, bounds, building_footprints, true, street_graph, wall_outline)
	super._ready()

func _spawn_captain() -> void:
	var captain := CAPTAIN.instantiate() as Character
	captain.position = start_zones[0].spawn_points[0]
	captain.facing = start_zones[0].facing
	var camera := Camera2D.new()
	camera.zoom = Vector2.ONE * camera_zoom
	var world_bounds := global_transform * bounds
	camera.limit_left = floori(world_bounds.position.x)
	camera.limit_top = floori(world_bounds.position.y)
	camera.limit_right = ceili(world_bounds.end.x)
	camera.limit_bottom = ceili(world_bounds.end.y)
	captain.add_child(camera)
	add_child(captain)
	if captain.navigation != null and captain.navigation.agent != null:
		captain.navigation.agent.set_navigation_map(get_navigation_map())
