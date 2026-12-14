extends GutTest
## Tests for FollowCamera's pure math (look-ahead offset, zoom stepping,
## bounds clamping) and free-pan / smooth-return state transitions.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const TOLERANCE := 0.001


func test_lookahead_scales_screen_offset_by_factor_and_zoom() -> void:
	var at_1x := FollowCamera.compute_lookahead(Vector2(200.0, 0.0), 1.0, 0.2, 120.0)
	var at_half := FollowCamera.compute_lookahead(Vector2(200.0, 0.0), 0.5, 0.2, 120.0)
	assert_almost_eq(at_1x.x, 40.0, TOLERANCE)
	assert_almost_eq(at_half.x, 80.0, TOLERANCE)


func test_lookahead_is_clamped_to_max_distance() -> void:
	var offset := FollowCamera.compute_lookahead(Vector2(1000.0, 0.0), 1.0, 0.5, 120.0)
	assert_almost_eq(offset.length(), 120.0, TOLERANCE)


func test_step_zoom_in_and_out_clamps_to_limits() -> void:
	var zoomed_in := FollowCamera.step_zoom(1.0, 1, 0.2, 0.5, 2.0)
	var zoomed_out := FollowCamera.step_zoom(1.0, -1, 0.2, 0.5, 2.0)
	assert_almost_eq(zoomed_in, 1.2, TOLERANCE)
	assert_almost_eq(zoomed_out, 1.0 / 1.2, TOLERANCE)
	assert_almost_eq(FollowCamera.step_zoom(2.0, 1, 0.2, 0.5, 2.0), 2.0, TOLERANCE)
	assert_almost_eq(FollowCamera.step_zoom(0.5, -1, 0.2, 0.5, 2.0), 0.5, TOLERANCE)


func test_free_pan_activates_on_tactical_pause_or_captain_death() -> void:
	var captain := Helpers.spawn(self, Vector2(100.0, 100.0), 0, Helpers.FighterScene)
	assert_false(FollowCamera.can_free_pan_for(captain, false))
	assert_true(FollowCamera.can_free_pan_for(captain, true),
			"free pan unlocks during tactical pause")

	captain.receive_hit(HitData.new(99999.0))
	assert_false(captain.is_alive())
	assert_true(FollowCamera.can_free_pan_for(captain, false),
			"free pan unlocks when captain is dead")


func test_smooth_return_starts_when_unpaused_or_living_target_restored() -> void:
	var captain := Helpers.spawn(self, Vector2(200.0, 200.0), 0, Helpers.FighterScene)
	var cam := FollowCamera.new()
	cam.target = captain
	cam.return_speed = 8.0
	add_child_autofree(cam)
	cam.snap_to_target()
	assert_eq(cam.global_position, Vector2(200.0, 200.0))

	# Tactical pause -> pan away -> unpause triggers smooth return.
	cam.set_tactical_pause(true)
	cam._process(0.016)
	assert_true(cam.can_free_pan())
	cam.global_position = Vector2(500.0, 200.0)

	cam.set_tactical_pause(false)
	cam._process(0.016)
	assert_false(cam.can_free_pan())
	assert_true(cam.is_returning())

	var mid := FollowCamera.step_follow_position(
			cam.global_position, captain.global_position, 8.0, 0.1)
	assert_lt(mid.x, 500.0)
	assert_gt(mid.x, 200.0)

	# Captain dies -> free pan unlocks; living target restored -> smooth return triggers.
	captain.receive_hit(HitData.new(99999.0))
	cam._process(0.016)
	assert_true(cam.can_free_pan())
	cam.global_position = Vector2(450.0, 300.0)

	var revived_captain := Helpers.spawn(self, Vector2(200.0, 200.0), 0, Helpers.FighterScene)
	cam.target = revived_captain
	cam._process(0.016)
	assert_false(cam.can_free_pan())
	assert_true(cam.is_returning(), "restoring a living target triggers smooth camera return")


func test_clamp_position_to_bounds_respects_half_viewport() -> void:
	var bounds := Rect2(Vector2.ZERO, Vector2(1000.0, 800.0))
	var half_view := Vector2(200.0, 150.0)
	var clamped := FollowCamera.clamp_position_to_bounds(
			Vector2(-100.0, 900.0), bounds, half_view)
	assert_almost_eq(clamped.x, 200.0, TOLERANCE)
	assert_almost_eq(clamped.y, 650.0, TOLERANCE)
