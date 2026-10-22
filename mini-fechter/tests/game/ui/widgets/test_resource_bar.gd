extends GutTest
## Tests for ResourceBar: displayed fill, grey zone and the loss trail.
## The bar is not in the tree; _process() is called by hand.

const TOLERANCE := 0.001

var _pool: StatPool
var _bar: ResourceBar


func before_each() -> void:
	_pool = StatPool.new(100.0)
	_bar = autofree(ResourceBar.new())
	_bar.trail_delay = 0.4
	_bar.trail_speed = 1.0
	_bar.bind(_pool)


func test_bound_bar_shows_full_pool() -> void:
	assert_almost_eq(_bar.get_displayed_fill(), 1.0, TOLERANCE)
	assert_almost_eq(_bar.get_displayed_trail(), 1.0, TOLERANCE)


func test_loss_leaves_trail_at_old_value() -> void:
	_pool.drain(30.0)
	assert_almost_eq(_bar.get_displayed_fill(), 0.7, TOLERANCE)
	assert_almost_eq(_bar.get_displayed_trail(), 1.0, TOLERANCE)


func test_trail_waits_then_catches_up() -> void:
	_pool.drain(30.0)
	_bar._process(0.3)  # still within the 0.4 s delay
	assert_almost_eq(_bar.get_displayed_trail(), 1.0, TOLERANCE)
	_bar._process(0.2)  # delay ends after 0.1 s, the other 0.1 s moves the trail
	assert_almost_eq(_bar.get_displayed_trail(), 0.9, TOLERANCE)
	_bar._process(1.0)
	assert_almost_eq(_bar.get_displayed_trail(), 0.7, TOLERANCE)


func test_gain_leaves_no_trail() -> void:
	_pool.drain(50.0)
	_bar._process(0.4)
	_bar._process(1.0)  # trail caught up
	_pool.restore(20.0)
	assert_almost_eq(_bar.get_displayed_fill(), 0.7, TOLERANCE)
	assert_almost_eq(_bar.get_displayed_trail(), 0.7, TOLERANCE)


func test_shows_grey_zone() -> void:
	_pool.reduce_max(25.0)
	assert_almost_eq(_bar.get_displayed_penalty(), 0.25, TOLERANCE)


func test_follows_pool_reset_after_binding() -> void:
	var late_pool := StatPool.new(0.0)
	_bar.bind(late_pool)
	late_pool.reset(80.0)  # like a component's setup() running after the bar
	assert_almost_eq(_bar.get_displayed_fill(), 1.0, TOLERANCE)
