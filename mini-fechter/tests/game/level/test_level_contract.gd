extends GutTest

const SANDBOX := preload("res://game/level/street_sandbox.tscn")
const GRAPH := preload("res://game/level/sandbox_streets.tres")

func test_graph_queries_and_cache_replacement() -> void:
	var graph := GRAPH.duplicate() as StreetGraph
	assert_true(graph.is_valid())
	assert_eq(graph.get_node_count(), 12)
	assert_eq(graph.get_neighbors(0), PackedInt32Array([1, 4]))
	assert_eq(graph.get_edge_length(0, 1), 144.0)
	assert_eq(graph.get_edge_length(0, 11), INF)
	assert_eq(graph.find_nearest_node(Vector2(40, 40)), 0)
	assert_eq(graph.get_kind(5), StreetGraph.Kind.SQUARE)
	graph.edges = PackedInt32Array([0, 4])
	assert_eq(graph.get_neighbors(0), PackedInt32Array([4]))

func test_graph_rejects_crossings_and_disconnection() -> void:
	var graph := StreetGraph.new()
	graph.positions = PackedVector2Array([Vector2.ZERO, Vector2(80, 80), Vector2(0, 80), Vector2(80, 0)])
	graph.kinds = PackedInt32Array([0, 0, 0, 0])
	graph.edges = PackedInt32Array([0, 1, 2, 3])
	graph.widths = PackedFloat32Array([48, 48])
	var errors := " ".join(graph.get_errors())
	assert_string_contains(errors, "cross without a junction")
	assert_string_contains(errors, "disconnected")
	graph.edges = PackedInt32Array([0, 1, 1, 0, 2, 2, 0, 9])
	graph.widths = PackedFloat32Array([39.0, 48, 48, 48])
	errors = " ".join(graph.get_errors())
	assert_string_contains(errors, "Duplicate edge")
	assert_string_contains(errors, "Invalid endpoints")
	assert_string_contains(errors, "narrower")
	assert_string_contains(" ".join(graph.get_errors(100)), "invalid length")

func test_geometry_and_zone_checks_reject_bad_data() -> void:
	var level := SANDBOX.instantiate() as Level
	autofree(level)
	var obstacle := Level.rect_outline(Rect2(96, 20, 20, 32))
	var errors := " ".join(LevelChecks.check_geometry(level.street_graph, level.bounds, [obstacle]))
	assert_string_contains(errors, "clear line of sight")
	obstacle = Level.rect_outline(Rect2(24, 24, 24, 24))
	errors = " ".join(LevelChecks.check_geometry(level.street_graph, level.bounds, [obstacle]))
	assert_string_contains(errors, "too close to a wall or building")
	var zone := level.start_zones[0].duplicate() as StartZone
	zone.spawn_points = PackedVector2Array([Vector2(36, 36), Vector2(40, 36)])
	zone.facing = Vector2.LEFT
	errors = " ".join(LevelChecks.check_zones(level.street_graph, [zone, zone], 2))
	assert_string_contains(errors, "closer than 40 px")
	assert_string_contains(errors, "outgoing street")
	assert_string_contains(errors, "too close along the streets")
	assert_string_contains(" ".join(LevelChecks.check_zones(level.street_graph, [zone, zone], 6)), "too few")

func test_sandbox_ready_means_navigation_is_queryable() -> void:
	var level := SANDBOX.instantiate() as Level
	level.set("spawn_captain", false)
	watch_signals(level)
	add_child_autofree(level)
	assert_false(level.is_level_ready)
	await wait_for_signal(level.level_ready, 2.0)
	assert_signal_emitted(level, "level_ready")
	assert_eq(LevelChecks.check_geometry(level.street_graph, level.bounds, level.building_footprints), PackedStringArray())
	assert_eq(LevelChecks.check_zones(level.street_graph, level.start_zones, 6), PackedStringArray())
	assert_eq(LevelChecks.check_navigation(level), PackedStringArray())
