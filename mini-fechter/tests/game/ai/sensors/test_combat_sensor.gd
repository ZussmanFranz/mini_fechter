extends GutTest
## Tests for CombatSensor: TARGET_OPEN / TARGET_ATTACKABLE rules,
## Character.can_block_from() and the facts written for a real target.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const State := CombatComponent.State
const BLOCK_DAMAGE := 25.0
const ATTACK_COST := 20.0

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


# === is_target_attackable (pure rule) ===

func test_not_attackable_when_cannot_afford_swing() -> void:
	assert_false(CombatSensor.is_target_attackable(true, ATTACK_COST - 1.0, ATTACK_COST,
			0.0, 2.0, 1.0))


func test_open_target_is_attackable_regardless_of_courage() -> void:
	assert_true(CombatSensor.is_target_attackable(true, ATTACK_COST, ATTACK_COST,
			100.0, 0.2, 1.0))


func test_average_courage_presses_guard_at_equal_stamina() -> void:
	assert_true(CombatSensor.is_target_attackable(false, 60.0, ATTACK_COST, 60.0, 1.0, 1.0))
	assert_false(CombatSensor.is_target_attackable(false, 59.0, ATTACK_COST, 60.0, 1.0, 1.0))


func test_brave_fighter_presses_guard_with_less_stamina() -> void:
	# Courage 2.0 needs only half the defender's stamina.
	assert_true(CombatSensor.is_target_attackable(false, 45.0, ATTACK_COST, 80.0, 2.0, 1.0))
	assert_false(CombatSensor.is_target_attackable(false, 35.0, ATTACK_COST, 80.0, 2.0, 1.0))


func test_timid_fighter_waits_for_clear_stamina_advantage() -> void:
	# Courage 0.5 needs double the defender's stamina.
	assert_false(CombatSensor.is_target_attackable(false, 80.0, ATTACK_COST, 60.0, 0.5, 1.0))
	assert_true(CombatSensor.is_target_attackable(false, 80.0, ATTACK_COST, 40.0, 0.5, 1.0))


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

func test_close_unguarded_enemy_is_in_reach_and_attackable() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var enemy := Helpers.spawn(self, Vector2(30, 0), 1)
	var world := await _sense(me)
	assert_eq(_agent.blackboard.target, enemy)
	assert_true(world.get_fact(Facts.TARGET_IN_REACH))
	assert_true(world.get_fact(Facts.TARGET_ATTACKABLE))
	assert_false(world.get_fact(Facts.GUARDING))


func test_guarding_enemy_is_not_attackable_when_tired() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var enemy := Helpers.spawn(self, Vector2(30, 0), 1)
	enemy.facing = Vector2.LEFT
	enemy.set_guarding(true)
	me.stamina.pool.drain(60.0)  # 40 vs 100 at courage 1.0
	var world := await _sense(me)
	assert_false(world.get_fact(Facts.TARGET_ATTACKABLE))


func test_guarding_enemy_is_attackable_when_fresh_enough() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var enemy := Helpers.spawn(self, Vector2(30, 0), 1)
	enemy.facing = Vector2.LEFT
	enemy.set_guarding(true)
	var world := await _sense(me)
	assert_true(world.get_fact(Facts.TARGET_ATTACKABLE))


func test_enemy_guarding_away_from_me_is_attackable_even_when_tired() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var enemy := Helpers.spawn(self, Vector2(30, 0), 1)
	enemy.facing = Vector2.RIGHT
	enemy.set_guarding(true)
	me.stamina.pool.drain(60.0)  # 40 stamina: enough to swing, target is open
	var world := await _sense(me)
	assert_true(world.get_fact(Facts.TARGET_ATTACKABLE))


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


func test_reported_unseen_enemy_plans_approach_then_attack() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var enemy := Helpers.spawn(self, Vector2(500, 0), 1)  # out of 300 px sight range
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	assert_true(me.perception.report_character(enemy, enemy.global_position, 0.0, 10.0))

	_agent = Helpers.make_agent(me)
	var world := WorldState.new()
	TargetSensor.new().sense(_agent, world)
	CombatSensor.new().sense(_agent, world)
	assert_false(_agent.blackboard.target_visible)
	assert_false(world.get_fact(Facts.TARGET_IN_REACH))
	assert_true(world.get_fact(Facts.TARGET_ATTACKABLE))

	var plan := GoapPlanner.new().plan(world, KillGoal.new().get_desired_state(_agent),
			[ApproachAction.new(), AttackAction.new(), WaitAction.new()], _agent)
	assert_true(plan.is_found)
	var names: Array[StringName] = []
	for action in plan.actions:
		names.append(action.name)
	assert_eq(names, [&"Approach", &"Attack"])


# === Private ===

## Waits for perception to scan, then runs the sensors in the agent's order.
func _sense(me: Character) -> WorldState:
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	_agent = Helpers.make_agent(me)
	var world := WorldState.new()
	TargetSensor.new().sense(_agent, world)
	CombatSensor.new().sense(_agent, world)
	return world
