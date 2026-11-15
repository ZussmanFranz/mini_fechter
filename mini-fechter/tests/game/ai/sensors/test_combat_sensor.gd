extends GutTest
## Tests for CombatSensor: the TARGET_OPEN rule, Character.can_block_from()
## and the facts written for a real target.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const State := CombatComponent.State
const BLOCK_DAMAGE := 25.0

## The agent of the last _sense() call.
var _agent: GoapAgent


# === is_target_open (pure rule) ===

func test_guard_that_covers_me_with_enough_stamina_is_closed() -> void:
	assert_false(CombatSensor.is_target_open(State.GUARD, true, 50.0, BLOCK_DAMAGE))


func test_guard_holds_with_exactly_enough_stamina() -> void:
	assert_false(CombatSensor.is_target_open(State.GUARD, true, BLOCK_DAMAGE, BLOCK_DAMAGE))


func test_guard_without_stamina_for_my_hit_is_open() -> void:
	assert_true(CombatSensor.is_target_open(State.GUARD, true, BLOCK_DAMAGE - 1.0, BLOCK_DAMAGE))


func test_guard_that_does_not_cover_me_is_open() -> void:
	assert_true(CombatSensor.is_target_open(State.GUARD, false, 100.0, BLOCK_DAMAGE))


func test_target_not_guarding_is_open() -> void:
	assert_true(CombatSensor.is_target_open(State.READY, false, 100.0, BLOCK_DAMAGE))


func test_recovering_or_stunned_target_is_open() -> void:
	assert_true(CombatSensor.is_target_open(State.RECOVERY, true, 100.0, BLOCK_DAMAGE))
	assert_true(CombatSensor.is_target_open(State.STUNNED, true, 100.0, BLOCK_DAMAGE))


# === Character.can_block_from ===

func test_guard_covers_the_front() -> void:
	var defender := Helpers.spawn(self, Vector2.ZERO, 0)
	defender.facing = Vector2.RIGHT
	defender.combat.start_guard()
	assert_true(defender.can_block_from(Vector2(50, 0)))
	assert_true(defender.can_block_from(Vector2(50, 20)), "slightly to the side")


func test_guard_does_not_cover_the_back_and_far_sides() -> void:
	var defender := Helpers.spawn(self, Vector2.ZERO, 0)
	defender.facing = Vector2.RIGHT
	defender.combat.start_guard()
	assert_false(defender.can_block_from(Vector2(-50, 0)), "behind")
	assert_false(defender.can_block_from(Vector2(0, 50)), "90 degrees, guard arc is 120")


func test_lowered_guard_blocks_nothing() -> void:
	var defender := Helpers.spawn(self, Vector2.ZERO, 0)
	defender.facing = Vector2.RIGHT
	assert_false(defender.can_block_from(Vector2(50, 0)))


# === Facts for a real target ===

func test_close_unguarded_enemy_is_in_reach_and_open() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var enemy := Helpers.spawn(self, Vector2(30, 0), 1)
	var world := await _sense(me)
	assert_eq(_agent.blackboard.target, enemy)
	assert_true(world.get_fact(Facts.TARGET_IN_REACH))
	assert_true(world.get_fact(Facts.TARGET_OPEN))
	assert_false(world.get_fact(Facts.GUARDING))


func test_enemy_guarding_towards_me_is_closed() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var enemy := Helpers.spawn(self, Vector2(30, 0), 1)
	enemy.facing = Vector2.LEFT
	enemy.set_guarding(true)
	var world := await _sense(me)
	assert_false(world.get_fact(Facts.TARGET_OPEN))


func test_enemy_guarding_away_from_me_is_open() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var enemy := Helpers.spawn(self, Vector2(30, 0), 1)
	enemy.facing = Vector2.RIGHT
	enemy.set_guarding(true)
	var world := await _sense(me)
	assert_true(world.get_fact(Facts.TARGET_OPEN))


func test_far_enemy_is_not_in_reach() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(150, 0), 1)
	var world := await _sense(me)
	assert_true(world.get_fact(Facts.HAS_TARGET))
	assert_false(world.get_fact(Facts.TARGET_IN_REACH))


func test_reports_own_guard() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	me.set_guarding(true)
	var world := await _sense(me)
	assert_true(world.get_fact(Facts.GUARDING))
	assert_false(world.get_fact(Facts.TARGET_IN_REACH), "no target: written as false")


# === Private ===

## Waits for perception to scan, then runs the sensors in the agent's order.
func _sense(me: Character) -> WorldState:
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	_agent = Helpers.make_agent(me)
	var world := WorldState.new()
	TargetSensor.new().sense(_agent, world)
	CombatSensor.new().sense(_agent, world)
	return world
