extends "res://game/level/walkable_level.gd"
## Test-only level adapter. The game still chooses the spawn order, captain,
## squads, escort targets and patrol logic. Only the street geometry is fixed.


func _ready() -> void:
	# The runner already owns a synchronized navigation region and boundary.
	# Do not auto-spawn a player, camera or tactical-pause UI.
	pass


func prepare_street(battle_seed: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = battle_seed ^ 0x5EED1234
	var d := rng.randf_range(262, 282)
	var y := rng.randf_range(-40, 40)
	var layout := TownLayout.new()
	layout.center = 2
	layout.anchor_nodes = PackedInt32Array([0, 4])
	var graph := layout.graph
	graph.positions = PackedVector2Array([
		Vector2(-d, y), Vector2(-d / 2, y), Vector2(0, y),
		Vector2(d / 2, y), Vector2(d, y),
	])
	graph.kinds = PackedInt32Array([
		StreetGraph.Kind.DEAD_END, StreetGraph.Kind.BEND, StreetGraph.Kind.SQUARE,
		StreetGraph.Kind.BEND, StreetGraph.Kind.DEAD_END,
	])
	graph.edges = PackedInt32Array([0, 1, 1, 2, 2, 3, 3, 4])
	graph.widths = PackedFloat32Array([94, 94, 94, 94])
	if not graph.is_valid():
		return false
	TownStartZones.build(layout, TownGenSettings.new())
	if not layout.errors.is_empty() or layout.start_zones.size() != 2:
		return false
	start_zones = layout.start_zones
	street_graph = graph
	return true


func spawn_enemy(team_id: int, profile: Vector3) -> void:
	# Same code path as the enemy side of WalkableLevel._spawn_match().
	# Independent knowledge, kept current by the inherited physics callback.
	_gang_knowledge[team_id] = GangKnowledge.new(street_graph, global_transform)
	var config := _resolve_enemy_band()
	config.stat_overrides = {
		&"aggression": profile.x, &"fear": profile.y, &"loyalty": profile.z,
	}
	_spawn_team(team_id, start_zones[team_id], enemy_team_size, false, config)
