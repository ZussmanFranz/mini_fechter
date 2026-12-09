extends GutTest
## Tests for FollowCamera's pure math: look-ahead offset and zoom stepping.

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
