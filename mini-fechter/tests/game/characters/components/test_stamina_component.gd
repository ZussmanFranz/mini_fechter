extends GutTest
## Tests for StaminaComponent: spending, regeneration delay, exhaustion.
## The character is not added to the tree; tick() is called by hand.

const TOLERANCE := 0.001

var _stamina: StaminaComponent


func before_each() -> void:
	var stats := CharacterStats.new()
	stats.max_stamina = 100.0
	stats.stamina_regen = 10.0
	stats.stamina_regen_delay = 1.0
	stats.exhaustion_recovery = 0.25
	var character: Character = autofree(Character.new())
	character.stats = stats
	_stamina = autofree(StaminaComponent.new())
	_stamina.setup(character)


# === Spending ===

func test_try_spend_reduces_stamina() -> void:
	assert_true(_stamina.try_spend(30.0))
	assert_almost_eq(_stamina.pool.get_current(), 70.0, TOLERANCE)


func test_cannot_spend_more_than_available() -> void:
	_stamina.try_spend(90.0)
	assert_false(_stamina.can_afford(20.0))
	assert_false(_stamina.try_spend(20.0))
	assert_almost_eq(_stamina.pool.get_current(), 10.0, TOLERANCE)


# === Regeneration ===

func test_no_regeneration_during_delay() -> void:
	_stamina.try_spend(50.0)
	_stamina.tick(0.9)
	assert_almost_eq(_stamina.pool.get_current(), 50.0, TOLERANCE)


func test_regenerates_after_delay() -> void:
	_stamina.try_spend(50.0)
	_stamina.tick(1.0)  # delay is over
	_stamina.tick(2.0)  # 2 s * 10/s
	assert_almost_eq(_stamina.pool.get_current(), 70.0, TOLERANCE)


func test_spending_restarts_delay() -> void:
	_stamina.try_spend(50.0)
	_stamina.tick(1.0)
	_stamina.try_spend(10.0)
	_stamina.tick(0.5)
	assert_almost_eq(_stamina.pool.get_current(), 40.0, TOLERANCE)


func test_regeneration_cannot_fill_lost_max() -> void:
	_stamina.reduce_max(30.0)
	_stamina.try_spend(50.0)
	_stamina.tick(1.0)
	_stamina.tick(100.0)
	assert_almost_eq(_stamina.pool.get_current(), 70.0, TOLERANCE)

func test_regen_multiplier_slows_regeneration() -> void:
	_stamina.regen_multiplier = 0.3
	_stamina.try_spend(50.0)
	_stamina.tick(1.0)  # delay is over
	_stamina.tick(2.0)  # 2 s * 10/s * 0.3 = 6
	assert_almost_eq(_stamina.pool.get_current(), 56.0, TOLERANCE)


func test_zero_regen_multiplier_pauses_regeneration() -> void:
	_stamina.regen_multiplier = 0.0
	_stamina.try_spend(50.0)
	_stamina.tick(1.0)
	_stamina.tick(5.0)
	assert_almost_eq(_stamina.pool.get_current(), 50.0, TOLERANCE)

# === Exhaustion ===

func test_exhausted_when_emptied() -> void:
	watch_signals(_stamina)
	_stamina.try_spend(100.0)
	assert_true(_stamina.is_exhausted())
	assert_signal_emit_count(_stamina, "exhausted", 1)


func test_recovers_only_past_threshold() -> void:
	_stamina.try_spend(100.0)
	_stamina.tick(1.0)
	_stamina.tick(2.0)  # 20 of 100: below 25 %
	assert_true(_stamina.is_exhausted())
	_stamina.tick(1.0)  # 30 of 100: past 25 %
	assert_false(_stamina.is_exhausted())


# === Drain ===

func test_drain_takes_only_what_is_left() -> void:
	_stamina.try_spend(90.0)
	var taken := _stamina.drain(25.0)
	assert_almost_eq(taken, 10.0, TOLERANCE)
	assert_true(_stamina.pool.is_empty())


func test_drain_pauses_regeneration() -> void:
	_stamina.try_spend(50.0)
	_stamina.tick(1.0)  # delay over
	_stamina.drain(10.0)
	_stamina.tick(0.5)  # delay restarted
	assert_almost_eq(_stamina.pool.get_current(), 40.0, TOLERANCE)


func test_zero_drain_still_pauses_regeneration() -> void:
	_stamina.try_spend(50.0)
	_stamina.tick(1.0)
	_stamina.drain(0.0)
	_stamina.tick(0.5)
	assert_almost_eq(_stamina.pool.get_current(), 50.0, TOLERANCE)


func test_drain_to_zero_exhausts() -> void:
	watch_signals(_stamina)
	_stamina.drain(150.0)
	assert_true(_stamina.is_exhausted())
	assert_signal_emit_count(_stamina, "exhausted", 1)
