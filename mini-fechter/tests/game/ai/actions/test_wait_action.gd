extends GutTest
## Tests for WaitAction: spacing rule, execution and planner integration
## (Wait -> Approach -> Attack when the target is not yet attackable).

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const Status := GoapAction.Status
const TOLERANCE := 0.001


# === desired_stand_point ===

func test_stands_outside_reach_when_too_close() -> void:
	var tuning := AgentTuning.new()
	var point := WaitAction.desired_stand_point(Vector2(30, 0), Vector2.ZERO,
			Vector2.LEFT, 40.0, tuning)
	assert_true(point.is_finite())
	assert_almost_eq(point.x, 40.0 * tuning.wait_distance_factor, TOLERANCE)
	assert_almost_eq(point.y, 0.0, TOLERANCE)


func test_returns_inf_when_already_at_safe_spacing() -> void:
	var tuning := AgentTuning.new()
	var point := WaitAction.desired_stand_point(Vector2(80, 0), Vector2.ZERO,
			Vector2.LEFT, 40.0, tuning)
	assert_false(point.is_finite())


# === Execution ===

func test_succeeds_once_target_becomes_attackable() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var target := Helpers.spawn(self, Vector2(30, 0), 1)
	target.facing = Vector2.LEFT
	target.set_guarding(true)
	me.stamina.pool.drain(60.0)  # 40 vs 100: cannot press yet
	var agent := await _agent_with_sensors(me)
	var action := WaitAction.new()
	action.enter(agent)
	assert_eq(action.tick(agent, 0.016), Status.RUNNING)
	# Target drops guard: now attackable.
	target.set_guarding(false)
	target.combat.stop_guard()
	assert_eq(action.tick(agent, 0.016), Status.SUCCEEDED)
	action.exit(agent)


func test_fails_on_timeout() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var target := Helpers.spawn(self, Vector2(30, 0), 1)
	target.facing = Vector2.LEFT
	target.set_guarding(true)
	me.stamina.pool.drain(60.0)
	var agent := await _agent_with_sensors(me)
	agent.tuning.wait_timeout = 0.5
	var action := WaitAction.new()
	action.enter(agent)
	assert_eq(action.tick(agent, 0.3), Status.RUNNING)
	assert_eq(action.tick(agent, 0.3), Status.FAILED)
	action.exit(agent)


# === Planning ===

func test_planner_builds_wait_approach_attack_against_guard_when_tired() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var target := Helpers.spawn(self, Vector2(30, 0), 1)
	target.facing = Vector2.LEFT
	target.set_guarding(true)
	me.stamina.pool.drain(60.0)
	var agent := await _agent_with_sensors(me)
	var plan := GoapPlanner.new().plan(agent.world_state, KillGoal.new().get_desired_state(agent),
			[ApproachAction.new(), AttackAction.new(), WaitAction.new()], agent)
	assert_true(plan.is_found)
	var names: Array[StringName] = []
	for action in plan.actions:
		names.append(action.name)
	assert_eq(names, [&"Wait", &"Approach", &"Attack"])


# === Helpers ===

func _agent_with_sensors(me: Character) -> GoapAgent:
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var agent := Helpers.make_agent(me)
	TargetSensor.new().sense(agent, agent.world_state)
	CombatSensor.new().sense(agent, agent.world_state)
	return agent
