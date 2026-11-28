extends Level

const CAPTAIN := preload("res://game/characters/captain.tscn")

@export var spawn_captain := true

func _ready() -> void:
	if spawn_captain:
		level_ready.connect(_spawn_captain, CONNECT_ONE_SHOT)
	LevelGeometry.build(self, bounds, building_footprints)
	super._ready()

func _spawn_captain() -> void:
	var captain := CAPTAIN.instantiate() as Character
	captain.position = start_zones[0].spawn_points[0]
	captain.facing = start_zones[0].facing
	var camera := Camera2D.new()
	var world_bounds := global_transform * bounds
	camera.limit_left = floori(world_bounds.position.x)
	camera.limit_top = floori(world_bounds.position.y)
	camera.limit_right = ceili(world_bounds.end.x)
	camera.limit_bottom = ceili(world_bounds.end.y)
	captain.add_child(camera)
	add_child(captain)
	captain.navigation.agent.set_navigation_map(get_navigation_map())
