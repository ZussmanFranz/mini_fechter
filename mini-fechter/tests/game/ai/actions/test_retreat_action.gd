extends GutTest
## Tests for RetreatAction's pure rules: the away direction, candidate
## directions and path safety. The full retreat needs a navigation mesh, so it
## is checked in the sandbox, not here.


# === away_direction ===

func test_away_direction_points_away_from_one_threat() -> void:
	var away := RetreatAction.away_direction(Vector2.ZERO, [Vector2(10, 0)])
	assert_almost_eq(away.x, -1.0, 0.001)
	assert_almost_eq(away.y, 0.0, 0.001)


func test_near_threat_weighs_more_than_far_one() -> void:
	# Near threat on the right, far threat on the left (equal pull at 10× the
	# distance): the away direction points away from the near one, to the left.
	var away := RetreatAction.away_direction(Vector2.ZERO, [Vector2(10, 0), Vector2(-100, 0)])
	assert_lt(away.x, 0.0, "away from the near threat, not the far one")
	assert_almost_eq(away.y, 0.0, 0.001)


func test_opposite_threats_cancel_to_zero() -> void:
	var away := RetreatAction.away_direction(Vector2.ZERO, [Vector2(10, 0), Vector2(-10, 0)])
	assert_almost_eq(away, Vector2.ZERO, Vector2(0.001, 0.001))


# === candidate_directions ===

func test_candidate_directions_starts_with_away() -> void:
	var away := Vector2.RIGHT
	var candidates := RetreatAction.candidate_directions(away, [deg_to_rad(90.0)])
	assert_eq(candidates[0], away)


func test_candidate_directions_tries_both_sides() -> void:
	var away := Vector2.RIGHT
	var candidates := RetreatAction.candidate_directions(away, [deg_to_rad(90.0)])
	assert_eq(candidates.size(), 3)
	assert_almost_eq(candidates[1], Vector2.DOWN, Vector2(0.001, 0.001))
	assert_almost_eq(candidates[2], Vector2.UP, Vector2(0.001, 0.001))


# === is_path_safe ===

func test_path_is_safe_when_it_stays_far_from_threats() -> void:
	var my := Vector2(60, 0)
	var threat: Array[Vector2] = [Vector2.ZERO]
	var path := PackedVector2Array([Vector2(60, 0), Vector2(100, 10), Vector2(140, 0)])
	assert_true(RetreatAction.is_path_safe(path, my, threat))


func test_path_is_unsafe_when_it_passes_a_threat() -> void:
	var my := Vector2(60, 0)
	var threat: Array[Vector2] = [Vector2.ZERO]
	var path := PackedVector2Array([Vector2(60, 0), Vector2(30, 0), Vector2(100, 0)])
	assert_false(RetreatAction.is_path_safe(path, my, threat))

func test_fallback_escape_directions_point_sideways_from_pinch() -> void:
	var dirs := RetreatAction.fallback_escape_directions(
			Vector2.ZERO, [Vector2(20, 0), Vector2(-20, 0)])
	assert_eq(dirs.size(), 2)
	assert_almost_eq(absf(dirs[0].y), 1.0, 0.001)
	assert_almost_eq(dirs[0] + dirs[1], Vector2.ZERO, Vector2(0.001, 0.001))


func test_path_safety_ignores_start_snap_and_respects_tolerance() -> void:
	var my := Vector2(60, 0)
	var threat: Array[Vector2] = [Vector2.ZERO]
	# Start vertex snapped 2 px closer; second point dips 8 px closer (within 12 px tolerance).
	var path := PackedVector2Array([Vector2(58, 0), Vector2(52, 10), Vector2(120, 0)])
	assert_true(RetreatAction.is_path_safe(path, my, threat, 12.0))
	assert_false(RetreatAction.is_path_safe(path, my, threat, 4.0))

# === cost ===

func test_cost_grows_with_path_length() -> void:
	var tuning := AgentTuning.new()
	var near := RetreatAction.cost_for_length(0.0, tuning)
	var far := RetreatAction.cost_for_length(300.0, tuning)
	assert_gt(far, near)
	assert_eq(near, 1.0)
