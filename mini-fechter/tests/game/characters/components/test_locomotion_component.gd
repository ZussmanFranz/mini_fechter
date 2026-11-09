extends GutTest
## Tests for the pure movement math of LocomotionComponent.

const TOLERANCE := 0.001


# === approach_velocity ===

func test_accelerates_towards_target_by_acceleration_rate() -> void:
	var v := LocomotionComponent.approach_velocity(
			Vector2.ZERO, Vector2(100.0, 0.0), 500.0, 1000.0, 0.1)
	assert_almost_eq(v.x, 50.0, TOLERANCE)
	assert_almost_eq(v.y, 0.0, TOLERANCE)


func test_does_not_overshoot_target() -> void:
	var v := LocomotionComponent.approach_velocity(
			Vector2(90.0, 0.0), Vector2(100.0, 0.0), 500.0, 1000.0, 0.1)
	assert_almost_eq(v.x, 100.0, TOLERANCE)


func test_uses_friction_when_stopping() -> void:
	var v := LocomotionComponent.approach_velocity(
			Vector2(100.0, 0.0), Vector2.ZERO, 500.0, 1000.0, 0.05)
	assert_almost_eq(v.x, 50.0, TOLERANCE)


func test_comes_to_full_stop() -> void:
	var v := LocomotionComponent.approach_velocity(
			Vector2(10.0, 0.0), Vector2.ZERO, 500.0, 1000.0, 0.1)
	assert_eq(v, Vector2.ZERO)


# === rotate_toward_direction ===

func test_turn_is_limited_by_max_angle() -> void:
	var result := LocomotionComponent.rotate_toward_direction(
			Vector2.RIGHT, Vector2.DOWN, deg_to_rad(30.0))
	assert_almost_eq(Vector2.RIGHT.angle_to(result), deg_to_rad(30.0), TOLERANCE)


func test_reaches_target_when_within_max_angle() -> void:
	var result := LocomotionComponent.rotate_toward_direction(
			Vector2.RIGHT, Vector2.DOWN, deg_to_rad(120.0))
	assert_almost_eq(result.x, Vector2.DOWN.x, TOLERANCE)
	assert_almost_eq(result.y, Vector2.DOWN.y, TOLERANCE)


func test_turns_the_shortest_way() -> void:
	# UP is -90 degrees from RIGHT: the turn must go counter-clockwise (negative).
	var result := LocomotionComponent.rotate_toward_direction(
			Vector2.RIGHT, Vector2.UP, deg_to_rad(30.0))
	assert_almost_eq(Vector2.RIGHT.angle_to(result), deg_to_rad(-30.0), TOLERANCE)


func test_result_stays_normalized() -> void:
	var result := LocomotionComponent.rotate_toward_direction(
			Vector2.RIGHT, Vector2(-1.0, 0.2).normalized(), deg_to_rad(45.0))
	assert_almost_eq(result.length(), 1.0, TOLERANCE)
