extends GutTest

## Counts engine "edge error" navmesh merge warnings via the custom logger API.
class EdgeErrorLogger:
	extends Logger
	var count := 0

	func _log_error(function: String, file: String, line: int, code: String,
			rationale: String, editor_notify: bool, error_type: int,
			script_backtraces: Array[ScriptBacktrace]) -> void:
		if "edge error" in code.to_lower():
			count += 1

	func _log_message(message: String, error: bool) -> void:
		pass


const TOWN := preload("res://game/level/generated_town.tscn")

const EDGE_MERGE_DIAGNOSTIC := "navigation/2d/warnings/navmesh_edge_merge_errors"
## Measured over seeds 1-20 at defaults: mean coverage 22.75%, worst 25.00%.
## The band keeps a 2-3x margin over the pre-rework baseline of 8.48%.
const COVERAGE_MEAN_MIN := 17.0
const COVERAGE_MEAN_MAX := 26.0
## Ring road share was 0.0 over seeds 1-20 even with a 12 px margin beyond the
## widest half-street; allow a small share for junction discs near gates.
const RING_ROAD_MAX_SHARE := 0.05
const RING_ROAD_MARGIN := 12.0
## Every measured seed placed at least 29 wall-backed houses.
const MIN_WALL_HOUSES := 10
const SEED_COUNT := 20

## Pure TownGenerator builds shared between geometric tests, keyed by seed.
static var _layouts: Dictionary[int, TownLayout] = {}

## Edge-error logger and diagnostic setting held during the bake test, restored
## in after_each so an aborted test cannot leak them.
var _edge_error_logger: EdgeErrorLogger
var _edge_diagnostic_enabled := false


func after_each() -> void:
	if _edge_error_logger != null:
		OS.remove_logger(_edge_error_logger)
		_edge_error_logger = null
		ProjectSettings.set_setting(EDGE_MERGE_DIAGNOSTIC, _edge_diagnostic_enabled)


static func layout_for(seed_value: int) -> TownLayout:
	if not _layouts.has(seed_value):
		var settings := TownGenSettings.new()
		settings.seed = seed_value
		_layouts[seed_value] = TownGenerator.build(settings, seed_value)
	return _layouts[seed_value]


static func polygon_area(polygon: PackedVector2Array) -> float:
	var total := 0.0
	for i: int in polygon.size():
		total += polygon[i].cross(polygon[(i + 1) % polygon.size()])
	return absf(total) * 0.5


static func footprint_area(layout: TownLayout) -> float:
	var total := 0.0
	for house: PackedVector2Array in layout.buildings:
		total += polygon_area(house)
	return total


static func coverage_percent(layout: TownLayout) -> float:
	return footprint_area(layout) / polygon_area(layout.wall_outline) * 100.0


## Shortest distance from a point to the wall outline.
static func wall_distance(wall: PackedVector2Array, point: Vector2) -> float:
	var best := INF
	for i: int in wall.size():
		var closest := Geometry2D.get_closest_point_to_segment(point, wall[i], wall[(i + 1) % wall.size()])
		best = minf(best, point.distance_to(closest))
	return best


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
	assert_eq(first.obstructions, second.obstructions)
	assert_eq(first.house_kinds, second.house_kinds)
	assert_ne(first.graph.positions, TownGenerator.build(settings, 18).graph.positions)
	assert_ne(first.wall_outline, TownGenerator.build(settings, 18).wall_outline)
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
	for seed_value: int in range(1, SEED_COUNT + 1):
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
		assert_lte(elapsed, 5000, "seed %d exceeded the 5 s budget" % seed_value)
		if level.is_level_ready:
			assert_almost_eq(town.get("off_street_footprint_loss") as float, 0.0, 0.01,
					"seed %d lost footprint area in the sliver pass" % seed_value)
			assert_eq(level.start_zones.size(), 2)
			assert_eq(level.street_graph.get_errors(), PackedStringArray(), "seed %d" % seed_value)
			assert_eq(LevelChecks.check_geometry(level.street_graph, level.bounds,
					level.building_footprints), PackedStringArray(), "seed %d" % seed_value)
			assert_max_edge_length(level.street_graph, settings.max_edge_length, "seed %d" % seed_value)
			var approaches: PackedVector2Array = town.get("building_approaches")
			assert_false(approaches.is_empty(), "seed %d must have houses" % seed_value)
			var kinds: Array[TownLayout.HouseKind] = town.get("house_kinds")
			assert_eq(LevelChecks.check_town_navigation(level, approaches, kinds), PackedStringArray())
			if not approaches.is_empty():
				var blocked := approaches.duplicate()
				var house := level.building_footprints[0]
				blocked[0] = (house[0] + house[2]) * 0.5
				var errors := LevelChecks.check_town_navigation(level, blocked, kinds)
				assert_has(errors, "House 0 has no reachable approach from the street.")
		level.queue_free()
		await wait_process_frames(1)


func test_bakes_report_zero_navmesh_edge_merge_errors() -> void:
	var logger := EdgeErrorLogger.new()
	OS.add_logger(logger)
	var enabled: bool = ProjectSettings.get_setting(EDGE_MERGE_DIAGNOSTIC)
	ProjectSettings.set_setting(EDGE_MERGE_DIAGNOSTIC, true)
	_edge_error_logger = logger
	_edge_diagnostic_enabled = enabled
	var town_files := PackedStringArray()
	for seed_value: int in range(1, SEED_COUNT + 1):
		var town := TOWN.instantiate()
		var settings := TownGenSettings.new()
		settings.seed = seed_value
		town.set("settings", settings)
		town.set("spawn_captain", false)
		var level := town as Level
		logger.count = 0
		add_child(level)
		await wait_for_signal(level.level_ready, 5.0)
		assert_true(level.is_level_ready, "seed %d must bake before edge errors mean anything" % seed_value)
		assert_eq(logger.count, 0, "seed %d produced navmesh edge merge errors" % seed_value)
		town_files.append("seed %d: %d edge error(s)" % [seed_value, logger.count])
		level.queue_free()
		await wait_process_frames(1)
	gut.p("\n".join(town_files))


func test_coverage_at_default_density_stays_in_band() -> void:
	var total := 0.0
	var per_seed: Array[float] = []
	for seed_value: int in range(1, SEED_COUNT + 1):
		var layout := layout_for(seed_value)
		assert_eq(layout.errors, PackedStringArray(), "seed %d" % seed_value)
		var coverage := coverage_percent(layout)
		per_seed.append(coverage)
		total += coverage
	gut.p("Coverage per seed: %s" % [per_seed])
	var mean := total / SEED_COUNT
	assert_gte(mean, COVERAGE_MEAN_MIN, "mean coverage %.2f%% fell below band" % mean)
	assert_lte(mean, COVERAGE_MEAN_MAX, "mean coverage %.2f%% rose above band" % mean)


func test_coverage_is_monotonic_across_density_scales() -> void:
	for seed_value: int in range(1, SEED_COUNT + 1):
		var streets := PackedByteArray()
		var coverages: Array[float] = []
		for density: float in [TownGenSettings.MIN_DENSITY_SCALE, 1.0, 2.0]:
			var settings := TownGenSettings.new()
			settings.seed = seed_value
			settings.density_scale = density
			var layout := TownGenerator.build(settings, seed_value)
			assert_eq(layout.errors, PackedStringArray(), "seed %d at density %f" % [seed_value, density])
			var graph := layout.graph
			var fingerprint := var_to_bytes([graph.positions, graph.edges, graph.widths, layout.wall_outline])
			if streets.is_empty():
				streets = fingerprint
			else:
				assert_eq(fingerprint, streets,
						"seed %d: density %f changed streets or wall" % [seed_value, density])
			coverages.append(coverage_percent(layout))
		assert_true(coverages[0] < coverages[1],
				"seed %d: sparse density covers more than default" % seed_value)
		assert_true(coverages[1] < coverages[2],
				"seed %d: default density covers more than dense" % seed_value)


func test_no_ring_road_runs_along_the_wall() -> void:
	var worst_share := 0.0
	for seed_value: int in range(1, SEED_COUNT + 1):
		var layout := layout_for(seed_value)
		var wall := layout.wall_outline
		var graph := layout.graph
		var max_half := 0.0
		for width: float in graph.widths:
			max_half = maxf(max_half, width * 0.5)
		var total_length := 0.0
		var near_length := 0.0
		for id: int in graph.widths.size():
			var a := graph.edges[2 * id]
			var b := graph.edges[2 * id + 1]
			# Gate terminals leave through the wall; they are not ring-road length.
			if graph.get_neighbors(a).size() == 1 or graph.get_neighbors(b).size() == 1:
				continue
			var from := graph.positions[a]
			var to := graph.positions[b]
			var samples := 8
			for i: int in range(samples + 1):
				var point := from.lerp(to, float(i) / samples)
				var piece := from.distance_to(to) / samples
				total_length += piece
				if wall_distance(wall, point) < max_half + RING_ROAD_MARGIN:
					near_length += piece
		var share := near_length / total_length
		worst_share = maxf(worst_share, share)
		assert_lt(share, RING_ROAD_MAX_SHARE,
				"seed %d: %.1f%% of street length hugs the wall" % [seed_value, share * 100.0])
		var wall_houses := layout.house_kinds.count(TownLayout.HouseKind.WALL)
		assert_gte(wall_houses, MIN_WALL_HOUSES,
				"seed %d has only %d wall-backed houses" % [seed_value, wall_houses])
	gut.p("Worst ring-road share: %.3f" % worst_share)


func test_extreme_presets_generate_valid_layouts() -> void:
	for width_scale: float in [0.4, 1.0, 2.0]:
		for density: float in [TownGenSettings.MIN_DENSITY_SCALE, 1.0, 2.0]:
			for seed_value: int in [1, 7, 13]:
				var settings := TownGenSettings.new()
				settings.seed = seed_value
				settings.street_width_scale = width_scale
				settings.density_scale = density
				var layout := TownGenerator.build(settings, seed_value)
				assert_eq(layout.errors, PackedStringArray(),
						"width %f density %f seed %d" % [width_scale, density, seed_value])
				assert_eq(LevelChecks.check_geometry(layout.graph, layout.bounds,
						layout.buildings), PackedStringArray(),
						"width %f density %f seed %d" % [width_scale, density, seed_value])
				assert_eq(layout.start_zones.size(), 2,
						"width %f density %f seed %d" % [width_scale, density, seed_value])


func test_narrow_preset_keeps_start_zones_on_centerlines() -> void:
	for seed_value: int in [1, 7, 13]:
		var settings := TownGenSettings.new()
		settings.seed = seed_value
		settings.street_width_scale = 0.4
		settings.front_setback = 0.0
		var layout := TownGenerator.build(settings, seed_value)
		assert_eq(layout.errors, PackedStringArray(), "seed %d" % seed_value)
		# check_geometry enforces NODE_CLEARANCE from street nodes to buildings.
		assert_eq(LevelChecks.check_geometry(layout.graph, layout.bounds,
				layout.buildings), PackedStringArray(), "seed %d" % seed_value)
		for zone: StartZone in layout.start_zones:
			for point: Vector2 in zone.spawn_points:
				var distance := INF
				for id: int in layout.graph.widths.size():
					var a := layout.graph.positions[layout.graph.edges[2 * id]]
					var b := layout.graph.positions[layout.graph.edges[2 * id + 1]]
					distance = minf(distance,
							point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)))
				assert_lt(distance, 0.5,
						"seed %d: spawn is %.2f px off a street centerline" % [seed_value, distance])


func test_street_width_scaling_works_in_both_directions() -> void:
	for scale: float in [0.4, 1.0, 2.0]:
		var settings := TownGenSettings.new()
		settings.seed = 1
		settings.street_width_scale = scale
		if is_equal_approx(scale, 0.4):
			settings.front_setback = 0.0
		var layout := TownGenerator.build(settings, 1)
		assert_eq(layout.errors, PackedStringArray(), "scale %f" % scale)
		# Plaza widening scales off the artery, so identify arteries by the same
		# clamp the generator applies, not by node kinds: subdivided plaza edges
		# end at plain crossing nodes.
		var artery := clampf(settings.artery_base_width * scale,
				TownGenSettings.MIN_STREET_WIDTH, settings.artery_max_width)
		var min_width := INF
		var artery_present := false
		for width: float in layout.graph.widths:
			min_width = minf(min_width, width)
			if absf(width - artery) <= 0.5:
				artery_present = true
		gut.p("Scale %f: artery %f, widths from %f" % [scale, artery, min_width])
		assert_gte(min_width, TownGenSettings.MIN_STREET_WIDTH,
				"scale %f fell below the %f px floor" % [scale, TownGenSettings.MIN_STREET_WIDTH])
		assert_true(artery_present, "scale %f lost its %.1f px arteries" % [scale, artery])
		if is_equal_approx(scale, 2.0):
			assert_lte(artery, settings.artery_max_width, "scale 2.0 must respect the artery cap")


func test_merged_footprints_enclose_a_clockwise_yard_hole() -> void:
	# A ring of touching rectangles around a yard, like merged house rows.
	var origin := Vector2(300, 300)
	var cells := [Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(1, 2), Vector2i(0, 2)]
	var merged := _yard_rectangle(origin, 100, 100)
	for cell: Vector2i in cells:
		var piece := _yard_rectangle(origin + Vector2(cell * 100), 100, 100)
		var result := Geometry2D.merge_polygons(merged, piece)
		assert_eq(result.size(), 1, "yard tiles must keep merging into one contour")
		merged = result[0]
	var contours := Geometry2D.merge_polygons(merged, _yard_rectangle(origin + Vector2(0, 100), 100, 100))
	assert_eq(contours.size(), 2, "closing the ring must enclose one yard hole")
	var holes := 0
	var outer := PackedVector2Array()
	for contour: PackedVector2Array in contours:
		if Geometry2D.is_polygon_clockwise(contour):
			holes += 1
		else:
			outer = contour
	assert_eq(holes, 1, "the enclosed yard must be a clockwise hole contour")
	# The generator consumes merges through single_outer_contour: it keeps the
	# outer contour and treats the hole as solid, sealing the yard.
	var kept := Level.single_outer_contour(contours)
	assert_eq(kept, outer)
	assert_false(Geometry2D.is_polygon_clockwise(kept), "kept contour must wind counter-clockwise")
	# Generated obstructions may wind either way (wall-backed houses are wound
	# clockwise for their visual faces), but no two may share area: the bake
	# inflates each outline by the agent radius, so overlapping inputs would
	# double-inflate. Contours may still nest in concave pockets without touching.
	var layout := layout_for(1)
	for i: int in layout.obstructions.size():
		for j: int in range(i):
			var pieces := Geometry2D.intersect_polygons(layout.obstructions[i], layout.obstructions[j])
			for piece: PackedVector2Array in pieces:
				assert_lt(polygon_area(piece), 0.1,
						"obstructions %d and %d overlap by %.2f px²" % [j, i, polygon_area(piece)])


func test_baked_town_keeps_every_open_space_connected() -> void:
	# The open-polygon connectivity check for towns: every navmesh polygon
	# (street corridor, lane or yard) must connect to a start zone, so the
	# bake never opens a passage isolated from the street graph.
	var town := TOWN.instantiate()
	var settings := TownGenSettings.new()
	settings.seed = 1
	town.set("settings", settings)
	town.set("spawn_captain", false)
	var level := town as Level
	add_child(level)
	await wait_for_signal(level.level_ready, 5.0)
	assert_true(level.is_level_ready, "seed 1 must bake for the connectivity check")
	if level.is_level_ready:
		var approaches: PackedVector2Array = town.get("building_approaches")
		var kinds: Array[TownLayout.HouseKind] = town.get("house_kinds")
		assert_eq(LevelChecks.check_town_navigation(level, approaches, kinds), PackedStringArray(),
				"town must have no open space disconnected from the street")
	level.queue_free()
	await wait_process_frames(1)


func assert_max_edge_length(graph: StreetGraph, limit: float, context: String) -> void:
	for id: int in graph.widths.size():
		var a := graph.positions[graph.edges[2 * id]]
		var b := graph.positions[graph.edges[2 * id + 1]]
		assert_lte(a.distance_to(b), limit, "%s: edge %d is %.1f px" % [context, id, a.distance_to(b)])


func _yard_rectangle(origin: Vector2, width: float, depth: float) -> PackedVector2Array:
	return PackedVector2Array([origin, origin + Vector2(width, 0),
			origin + Vector2(width, depth), origin + Vector2(0, depth)])
