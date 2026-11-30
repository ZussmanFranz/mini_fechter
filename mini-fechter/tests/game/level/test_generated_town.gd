extends GutTest

const TOWN := preload("res://game/level/generated_town.tscn")

func test_same_seed_produces_identical_layout() -> void:
	var settings := TownGenSettings.new()
	var first := TownGenerator.build(settings, 17)
	var second := TownGenerator.build(settings, 17)
	assert_eq(first.errors, PackedStringArray())
	assert_eq(second.errors, PackedStringArray())
	assert_eq(first.graph.positions, second.graph.positions)
	assert_eq(first.graph.edges, second.graph.edges)
	assert_eq(first.graph.kinds, second.graph.kinds)
	assert_eq(first.graph.widths, second.graph.widths)
	assert_eq(first.buildings, second.buildings)
	assert_eq(first.building_approaches, second.building_approaches)
	assert_eq(first.wall_outline, second.wall_outline)
	assert_eq(first.anchor_nodes, second.anchor_nodes)
	assert_ne(first.graph.positions, TownGenerator.build(settings, 18).graph.positions)
	assert_eq(first.start_zones.size(), second.start_zones.size())
	for i: int in mini(first.start_zones.size(), second.start_zones.size()):
		assert_eq(first.start_zones[i].spawn_points, second.start_zones[i].spawn_points)
		assert_eq(first.start_zones[i].facing, second.start_zones[i].facing)

func test_town_places_gangs_at_growth_anchors_inside_the_wall() -> void:
	var settings := TownGenSettings.new()
	var layout := TownGenerator.build(settings, 17)
	assert_eq(layout.errors, PackedStringArray())
	assert_eq(layout.anchor_nodes.size(), 2)
	assert_eq(layout.start_zones.size(), 2)
	assert_true(layout.wall_outline.size() >= 3)
	assert_false(layout.buildings.is_empty())
	if layout.anchor_nodes.size() != 2 or layout.start_zones.size() != 2:
		return
	for i: int in layout.anchor_nodes.size():
		assert_eq(layout.start_zones[i].spawn_points[0], layout.graph.positions[layout.anchor_nodes[i]])
	for point: Vector2 in layout.graph.positions:
		assert_true(Geometry2D.is_point_in_polygon(point, layout.wall_outline))

func test_twenty_seeds_generate_walkable_towns() -> void:
	for seed_value: int in range(1, 21):
		var town := TOWN.instantiate()
		var settings := TownGenSettings.new()
		settings.seed = seed_value
		town.set("settings", settings)
		town.set("spawn_captain", false)
		var level := town as Level
		var started := Time.get_ticks_msec()
		add_child(level)
		await wait_for_signal(level.level_ready, 5.0)
		var elapsed := Time.get_ticks_msec() - started
		gut.p("Seed %d: %d ms, %d attempt(s)" % [seed_value, elapsed, town.get("attempts")])
		assert_true(level.is_level_ready, "seed %d must produce a queryable level" % seed_value)
		assert_between(town.get("attempts") as int, 1, TownGenerator.MAX_ATTEMPTS, "seed %d" % seed_value)
		if level.is_level_ready:
			assert_eq(level.start_zones.size(), 2)
			var approaches: PackedVector2Array = town.get("building_approaches")
			assert_false(approaches.is_empty(), "seed %d must have houses" % seed_value)
			assert_eq(LevelChecks.check_town_navigation(level, approaches), PackedStringArray())
			if not approaches.is_empty():
				var blocked := approaches.duplicate()
				var house := level.building_footprints[0]
				blocked[0] = (house[0] + house[2]) * 0.5
				var errors := LevelChecks.check_town_navigation(level, blocked)
				assert_has(errors, "House 0 has no reachable approach from the street.")
		level.queue_free()
		await wait_physics_frames(1)
