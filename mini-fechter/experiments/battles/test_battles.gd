extends GutTest
## Opt-in GUT integration run. Kept out of res://tests so normal CI stays fast.
## Instructions, output fields and sampling definitions: documentation/experiments/BATTLES.md.

const Protocol := preload("res://experiments/battles/protocol.gd")
const Band := preload("res://experiments/battles/band.gd")
const HALF_ARENA := Vector2(320, 240)
const WALL := 24.0
const SMOKE := [0, 1, 100, 101, 200, 250, 304]
const AVOIDANCE_THREADS := "navigation/avoidance/thread_model/avoidance_use_multiple_threads"

var _navigation_map: RID
var _previous_threading: bool


func test_simulate_battles() -> void:
	var mode := OS.get_environment("MF_BATTLE_MODE")
	var output := OS.get_environment("MF_BATTLE_OUT")
	if mode not in ["all", "bravery", "loyalty", "sensitivity", "smoke"] \
			or not output.is_absolute_path() or not output.ends_with(".csv"):
		fail_test("Set MF_BATTLE_MODE and an absolute MF_BATTLE_OUT ending in .csv.")
		return
	var starts_path := output.get_basename() + "_starts.csv"
	for path: String in [output, starts_path]:
		if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".part"):
			fail_test("Choose a new output path; previous measurements will not be overwritten.")
			return
	if Engine.physics_ticks_per_second != Protocol.HZ or Engine.time_scale != 1.0:
		fail_test("Expected normal time and 60 physics ticks/s.")
		return

	var arena := Node2D.new()
	add_child_autofree(arena)
	if not await _prepare_arena(arena):
		fail_test("Navigation map did not synchronize.")
		return
	var file := FileAccess.open(output + ".part", FileAccess.WRITE)
	if file == null:
		fail_test("Cannot create output: " + error_string(FileAccess.get_open_error()))
		return
	var starts := FileAccess.open(starts_path + ".part", FileAccess.WRITE)
	if starts == null:
		fail_test("Cannot create start log: " + error_string(FileAccess.get_open_error()))
		return
	starts.store_line("seed,slot,x_left,y_left,x_right,y_right")
	file.store_line(Protocol.HEADER)
	var completed := 0
	for index: int in Protocol.TOTAL:
		var spec := Protocol.new(index)
		if mode == "smoke" and index not in SMOKE:
			continue
		if mode not in ["all", "smoke", spec.experiment]:
			continue
		var row := await _run_battle(arena, spec, starts)
		if row.size() != Protocol.HEADER.split(",").size():
			fail_test("Incomplete measurement at seed %d." % spec.battle_seed)
			return
		file.store_csv_line(row)
		file.flush()
		starts.flush()
		if file.get_error() != OK or starts.get_error() != OK:
			fail_test("Could not save battle %d." % spec.battle_seed)
			return
		completed += 1
		if mode == "smoke" or completed % 10 == 0:
			print("Battles: %d completed, latest seed %d" % [completed, spec.battle_seed])
	file.close()
	starts.close()
	var counts := {"all": Protocol.TOTAL, "smoke": SMOKE.size(),
			"bravery": 100, "loyalty": 100, "sensitivity": 105}
	assert_eq(completed, counts[mode], "all requested battles finished")
	# The result CSV is the completion marker, so publish it last.
	if is_passing():
		assert_eq(DirAccess.rename_absolute(starts_path + ".part", starts_path), OK, "save starts")
	if is_passing():
		assert_eq(DirAccess.rename_absolute(output + ".part", output), OK, "publish CSV")


func after_each() -> void:
	GameState.reset()
	if _navigation_map.is_valid():
		NavigationServer2D.free_rid(_navigation_map)
		ProjectSettings.set_setting(AVOIDANCE_THREADS, _previous_threading)


func _prepare_arena(arena: Node2D) -> bool:
	# Leave room between the edge of the navmesh and each physical wall
	# for a standard fighter's 16 px collision circle.
	var mesh := NavigationPolygon.new()
	var h := HALF_ARENA - Vector2(18, 18)
	mesh.set_vertices(PackedVector2Array([
		-h, Vector2(h.x, -h.y), h, Vector2(-h.x, h.y),
	]))
	mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	var region := NavigationRegion2D.new()
	region.navigation_polygon = mesh
	arena.add_child(region)
	# Keep avoidance enabled, but serialize its scheduling on this dedicated
	# test map. No project configuration is saved or changed on disk.
	_previous_threading = ProjectSettings.get_setting(AVOIDANCE_THREADS)
	ProjectSettings.set_setting(AVOIDANCE_THREADS, false)
	_navigation_map = NavigationServer2D.map_create()
	NavigationServer2D.map_set_use_async_iterations(_navigation_map, false)
	region.set_navigation_map(_navigation_map)
	NavigationServer2D.map_set_active(_navigation_map, true)
	NavigationServer2D.region_set_use_async_iterations(region.get_rid(), false)
	var boundary := StaticBody2D.new()
	arena.add_child(boundary)
	for sign_value: int in [-1, 1]:
		_wall(boundary, Vector2(sign_value * (HALF_ARENA.x + WALL / 2), 0),
				Vector2(WALL, 2 * HALF_ARENA.y + 2 * WALL))
		_wall(boundary, Vector2(0, sign_value * (HALF_ARENA.y + WALL / 2)),
				Vector2(2 * HALF_ARENA.x, WALL))
	for _frame: int in 60:
		await get_tree().physics_frame
		var map := region.get_navigation_map()
		if map.is_valid() and NavigationServer2D.map_get_iteration_id(map) != 0 \
				and NavigationServer2D.map_get_closest_point_owner(map, Vector2.ZERO) == region.get_rid():
			return true
	return false


func _wall(boundary: StaticBody2D, at: Vector2, dimensions: Vector2) -> void:
	var rect := RectangleShape2D.new()
	rect.size = dimensions
	var collider := CollisionShape2D.new()
	collider.shape = rect
	collider.position = at
	boundary.add_child(collider)


func _slots(battle_seed: int) -> PackedVector2Array:
	# Symmetric two-triangle formation. Independent RNG to avoid changing
	# the game's seeded perception and thought offsets when drawing slots.
	var rng := RandomNumberGenerator.new()
	rng.seed = battle_seed ^ 0x5EED1234
	var slots := PackedVector2Array()
	for center: float in [-72.0, 72.0]:
		for offset: Vector2 in [Vector2(80, 0), Vector2(120, -44), Vector2(120, 44)]:
			var jitter := Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
			slots.append(Vector2(0, center) + offset + jitter)
	return slots


func _run_battle(arena: Node2D, spec: Protocol, starts: FileAccess) -> PackedStringArray:
	GameState.reset()
	var participants := Node2D.new()
	arena.add_child(participants)
	var slots := _slots(spec.battle_seed)
	seed(spec.battle_seed)
	# Keep physical processing order fixed; vary which profile is on the left.
	var left := Band.new()
	var right := Band.new()
	left.spawn(participants, true, spec.config(spec.a_on_left), slots, _navigation_map)
	right.spawn(participants, false, spec.config(not spec.a_on_left), slots, _navigation_map)
	for i: int in Band.SIZE:
		var l := left.fighters[i].global_position
		var r := right.fighters[i].global_position
		starts.store_csv_line(PackedStringArray([
			str(spec.battle_seed), str(i + 1), "%.9f" % l.x, "%.9f" % l.y,
			"%.9f" % r.x, "%.9f" % r.y,
		]))
	var a := left if spec.a_on_left else right
	var b := right if spec.a_on_left else left
	var with_squads := spec.experiment == "loyalty"
	if not a.matches_setup(spec.profile_a, with_squads) \
			or not b.matches_setup(spec.profile_b, with_squads):
		participants.queue_free()
		return PackedStringArray()
	GameState.start_match()
	var limit := Protocol.TIMEOUT_SECONDS * Protocol.HZ
	var result := PackedStringArray()
	for tick: int in range(1, limit + 1):
		# physics_frame is emitted before the next _physics_process chain:
		# all fighters have finished the previous tick when sampled here.
		await get_tree().physics_frame
		a.sample()
		b.sample()
		var outcome := Protocol.outcome(a.alive, b.alive, tick == limit)
		if not outcome.is_empty():
			if a.plans > 0 and b.plans > 0 and a.initial_hp > 0 and a.initial_hp == b.initial_hp:
				result = _row(spec, a, b, outcome, tick)
			break
	# Stop all controllers before disposal. Survivors otherwise retain their
	# DangerSensor -> GoapAgent reference after the character node is freed.
	participants.process_mode = Node.PROCESS_MODE_DISABLED
	for agent in a.agents + b.agents:
		agent.stop()
	GameState.reset()
	participants.queue_free()
	await get_tree().physics_frame
	return result


func _row(spec: Protocol, a: Band, b: Band, winner: String, ticks: int) -> PackedStringArray:
	var row := spec.fields()
	row.append_array(PackedStringArray([
		winner, "%.6f" % (float(ticks) / Protocol.HZ), str(a.alive), str(b.alive),
		"%.6f" % a.hp_percent(), "%.6f" % b.hp_percent(), str(a.plans), str(b.plans),
		str(a.survive_plans), str(b.survive_plans), str(a.alive_ticks), str(b.alive_ticks),
		str(a.survive_ticks), str(b.survive_ticks), str(a.squads.size()), str(b.squads.size()),
		str(a.leaders_alive()), str(b.leaders_alive()),
		"%.6f" % a.escort_distance_sum, "%.6f" % b.escort_distance_sum,
		str(a.escort_samples), str(b.escort_samples),
	]))
	return row
