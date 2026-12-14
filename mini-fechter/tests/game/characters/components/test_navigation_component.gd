extends GutTest
## Tests for NavigationComponent's shared stall detection: accumulation when
## stuck, reset on movement / stop / large target shift, and preservation across
## periodic repaths to the same destination.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const TOLERANCE := 0.001

var _fighter: Character


func before_each() -> void:
	Helpers.spawn_walkable_floor(self)
	_fighter = Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	_fighter.get_controller().enabled = false
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)


func test_stall_time_accumulates_when_standing_still() -> void:
	_fighter.navigation.move_to(Vector2(200, 0))
	assert_false(_fighter.navigation.is_stalled(0.4))

	_fighter.navigation.tick(0.2)
	assert_almost_eq(_fighter.navigation.get_stall_time(), 0.2, TOLERANCE)
	assert_false(_fighter.navigation.is_stalled(0.4))

	_fighter.navigation.tick(0.25)
	assert_almost_eq(_fighter.navigation.get_stall_time(), 0.45, TOLERANCE)
	assert_true(_fighter.navigation.is_stalled(0.4))


func test_moving_past_step_resets_stall_time() -> void:
	_fighter.navigation.move_to(Vector2(200, 0))
	_fighter.navigation.tick(0.3)
	assert_almost_eq(_fighter.navigation.get_stall_time(), 0.3, TOLERANCE)

	_fighter.global_position = Vector2(NavigationComponent.STALL_MOVE_STEP + 2.0, 0.0)
	_fighter.navigation.tick(0.1)
	assert_almost_eq(_fighter.navigation.get_stall_time(), 0.0, TOLERANCE)


func test_small_repath_preserves_stall_while_large_shift_resets_it() -> void:
	_fighter.navigation.move_to(Vector2(200, 0))
	_fighter.navigation.tick(0.3)

	# Small repath jitter (within TARGET_SHIFT_RESET) must not wipe stall progress.
	_fighter.navigation.move_to(Vector2(210, 0))
	assert_almost_eq(_fighter.navigation.get_stall_time(), 0.3, TOLERANCE)

	# New destination far away resets stall tracking.
	_fighter.navigation.move_to(Vector2(300, 0))
	assert_almost_eq(_fighter.navigation.get_stall_time(), 0.0, TOLERANCE)


func test_stop_clears_stall_state() -> void:
	_fighter.navigation.move_to(Vector2(200, 0))
	_fighter.navigation.tick(0.5)
	assert_true(_fighter.navigation.is_stalled(0.4))

	_fighter.navigation.stop()
	assert_almost_eq(_fighter.navigation.get_stall_time(), 0.0, TOLERANCE)
	assert_false(_fighter.navigation.is_stalled(0.0))
