extends GutTest
## Tests for StatPool: spending, draining, restoring and the max penalty (grey zone).

const TOLERANCE := 0.001

var _pool: StatPool


func before_each() -> void:
	_pool = StatPool.new(100.0)


# === Initial state ===

func test_starts_full_without_penalty() -> void:
	assert_almost_eq(_pool.get_current(), 100.0, TOLERANCE)
	assert_almost_eq(_pool.get_effective_max(), 100.0, TOLERANCE)
	assert_almost_eq(_pool.get_max_penalty(), 0.0, TOLERANCE)
	assert_true(_pool.is_full())


func test_reset_refills_and_clears_penalty() -> void:
	_pool.reduce_max(30.0)
	_pool.drain(50.0)
	_pool.reset(80.0)
	assert_almost_eq(_pool.get_current(), 80.0, TOLERANCE)
	assert_almost_eq(_pool.get_base_max(), 80.0, TOLERANCE)
	assert_almost_eq(_pool.get_max_penalty(), 0.0, TOLERANCE)


# === try_spend ===

func test_try_spend_reduces_current() -> void:
	assert_true(_pool.try_spend(30.0))
	assert_almost_eq(_pool.get_current(), 70.0, TOLERANCE)


func test_try_spend_fails_and_keeps_value_when_not_enough() -> void:
	_pool.drain(80.0)
	assert_false(_pool.try_spend(30.0))
	assert_almost_eq(_pool.get_current(), 20.0, TOLERANCE)


func test_try_spend_can_empty_the_pool_exactly() -> void:
	assert_true(_pool.try_spend(100.0))
	assert_true(_pool.is_empty())


# === drain ===

func test_drain_takes_only_what_is_left() -> void:
	_pool.drain(70.0)
	var taken := _pool.drain(50.0)
	assert_almost_eq(taken, 30.0, TOLERANCE)
	assert_true(_pool.is_empty())


# === restore ===

func test_restore_stops_at_effective_max() -> void:
	_pool.drain(20.0)
	var added := _pool.restore(50.0)
	assert_almost_eq(added, 20.0, TOLERANCE)
	assert_true(_pool.is_full())


func test_restore_cannot_fill_grey_zone() -> void:
	_pool.reduce_max(30.0)
	_pool.drain(50.0)
	_pool.restore(1000.0)
	assert_almost_eq(_pool.get_current(), 70.0, TOLERANCE)


# === reduce_max ===

func test_reduce_max_lowers_effective_max() -> void:
	var lowered := _pool.reduce_max(25.0)
	assert_almost_eq(lowered, 25.0, TOLERANCE)
	assert_almost_eq(_pool.get_effective_max(), 75.0, TOLERANCE)
	assert_almost_eq(_pool.get_base_max(), 100.0, TOLERANCE)


func test_reduce_max_cuts_current_that_no_longer_fits() -> void:
	_pool.reduce_max(40.0)
	assert_almost_eq(_pool.get_current(), 60.0, TOLERANCE)


func test_reduce_max_keeps_current_that_still_fits() -> void:
	_pool.drain(70.0)
	_pool.reduce_max(40.0)
	assert_almost_eq(_pool.get_current(), 30.0, TOLERANCE)


func test_penalty_never_exceeds_base_max() -> void:
	var lowered := _pool.reduce_max(150.0)
	assert_almost_eq(lowered, 100.0, TOLERANCE)
	assert_almost_eq(_pool.get_effective_max(), 0.0, TOLERANCE)
	assert_true(_pool.is_empty())


# === Ratios ===

func test_ratios_are_relative_to_base_max() -> void:
	_pool.reduce_max(20.0)
	_pool.drain(30.0)
	assert_almost_eq(_pool.get_fill_ratio(), 0.5, TOLERANCE)
	assert_almost_eq(_pool.get_penalty_ratio(), 0.2, TOLERANCE)


func test_ratios_are_zero_for_zero_base_max() -> void:
	var empty_pool := StatPool.new(0.0)
	assert_almost_eq(empty_pool.get_fill_ratio(), 0.0, TOLERANCE)
	assert_almost_eq(empty_pool.get_penalty_ratio(), 0.0, TOLERANCE)


# === Signals ===

func test_changed_emitted_once_per_change() -> void:
	watch_signals(_pool)
	_pool.drain(10.0)
	assert_signal_emit_count(_pool, "changed", 1)


func test_changed_not_emitted_when_nothing_changes() -> void:
	watch_signals(_pool)
	_pool.restore(10.0)  # already full
	assert_false(_pool.try_spend(1000.0))
	assert_signal_not_emitted(_pool, "changed")


func test_depleted_emitted_once_when_reaching_zero() -> void:
	watch_signals(_pool)
	_pool.drain(100.0)
	_pool.drain(10.0)  # already empty
	assert_signal_emit_count(_pool, "depleted", 1)


func test_depleted_emitted_again_after_refill() -> void:
	watch_signals(_pool)
	_pool.drain(100.0)
	_pool.restore(50.0)
	_pool.drain(50.0)
	assert_signal_emit_count(_pool, "depleted", 2)


# === Float precision ===

func test_many_small_drains_really_empty_the_pool() -> void:
	watch_signals(_pool)
	# Like a guard burning 5/s at 60 fps: 1200 tiny steps leave float dust.
	for i: int in range(1300):
		_pool.drain(5.0 / 60.0)
	assert_true(_pool.is_empty())
	assert_almost_eq(_pool.get_current(), 0.0, 0.0)
	assert_signal_emit_count(_pool, "depleted", 1)
