extends GutTest
## Tests for HealthComponent: damage, death and signal order.
## The character is not added to the tree, so its _ready() (and GameState
## registration) never runs; the component is set up by hand.

const TOLERANCE := 0.001

var _health: HealthComponent


func before_each() -> void:
	var stats := CharacterStats.new()
	stats.max_health = 100.0
	var character: Character = autofree(Character.new())
	character.stats = stats
	_health = autofree(HealthComponent.new())
	_health.setup(character)


# === Damage ===

func test_setup_fills_health_from_stats() -> void:
	assert_almost_eq(_health.pool.get_current(), 100.0, TOLERANCE)
	assert_true(_health.is_alive())


func test_take_damage_reduces_health_and_reports_amount() -> void:
	watch_signals(_health)
	var taken := _health.take_damage(HitData.new(30.0))
	assert_almost_eq(taken, 30.0, TOLERANCE)
	assert_almost_eq(_health.pool.get_current(), 70.0, TOLERANCE)
	assert_signal_emitted(_health, "damaged")


func test_overkill_reports_only_remaining_health() -> void:
	_health.take_damage(HitData.new(80.0))
	var taken := _health.take_damage(HitData.new(50.0))
	assert_almost_eq(taken, 20.0, TOLERANCE)


# === Death ===

func test_lethal_hit_kills_once() -> void:
	watch_signals(_health)
	_health.take_damage(HitData.new(100.0))
	assert_false(_health.is_alive())
	assert_signal_emit_count(_health, "died", 1)


func test_hits_after_death_are_ignored() -> void:
	_health.take_damage(HitData.new(100.0))
	watch_signals(_health)
	var taken := _health.take_damage(HitData.new(10.0))
	assert_almost_eq(taken, 0.0, TOLERANCE)
	assert_signal_not_emitted(_health, "damaged")
	assert_signal_not_emitted(_health, "died")


func test_damaged_comes_before_died() -> void:
	var events: Array = []
	_health.damaged.connect(func(_hit: HitData, _amount: float) -> void: events.append("damaged"))
	_health.died.connect(func() -> void: events.append("died"))
	_health.take_damage(HitData.new(100.0))
	assert_eq(events, ["damaged", "died"])
