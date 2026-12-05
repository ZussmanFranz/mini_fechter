extends GutTest
## Tests for GuardAction as a Survive action: situation-based cost, validity,
## execution, timeout cooldown (anti-stalemate) and planner integration.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const Status := GoapAction.Status
const TOLERANCE := 0.001


# === cost_for_situation ===

func test_cost_equals_base_when_fresh_healthy_and_single_front_threat() -> void:
	var tuning := AgentTuning.new()
	assert_almost_eq(GuardAction.cost_for_situation(1.0, 1, 0, 4, tuning),
			tuning.guard_cost, TOLERANCE)


func test_cost_grows_with_fatigue_flank_numbers_and_critical_wound() -> void:
	var tuning := AgentTuning.new()
	var base := GuardAction.cost_for_situation(1.0, 1, 0, 4, tuning)
	assert_gt(GuardAction.cost_for_situation(0.5, 1, 0, 4, tuning), base, "fatigue")
	assert_gt(GuardAction.cost_for_situation(1.0, 0, 1, 4, tuning), base, "flanked")
	assert_gt(GuardAction.cost_for_situation(1.0, 2, 0, 4, tuning), base, "outnumbered")
	assert_gt(GuardAction.cost_for_situation(1.0, 1, 0, 1, tuning), base, "1 hit left")


func test_wounded_or_outnumbered_guard_is_dearer_than_normal_retreat() -> void:
	var tuning := AgentTuning.new()
	var retreat := RetreatAction.cost_for_length(tuning.retreat_distance, tuning)
	assert_gt(GuardAction.cost_for_situation(1.0, 1, 0, 1, tuning), retreat)
	assert_gt(GuardAction.cost_for_situation(1.0, 2, 0, 4, tuning), retreat)
	assert_gt(GuardAction.cost_for_situation(1.0, 0, 1, 4, tuning), retreat)


# === Validity ===

func test_invalid_without_threats() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var agent := await _agent_with_sensors(me)
	assert_false(GuardAction.new().is_valid(agent))


func test_invalid_below_min_stamina() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_sensors(me)
	me.stamina.pool.drain(me.stamina.pool.get_current()
			- agent.tuning.guard_min_stamina + 1.0)
	assert_false(GuardAction.new().is_valid(agent))


func test_invalid_when_stunned() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_sensors(me)
	me.combat.stun(0.8)
	assert_false(GuardAction.new().is_valid(agent))


func test_valid_with_threat_and_enough_stamina() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_sensors(me)
	assert_true(GuardAction.new().is_valid(agent))


# === Execution ===

func test_raises_guard_and_lowers_on_exit() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_sensors(me)
	var action := GuardAction.new()
	action.enter(agent)
	await wait_physics_frames(1)
	assert_true(me.combat.is_guarding(), "guard raised after a frame")
	action.exit(agent)
	await wait_physics_frames(1)
	assert_false(me.combat.is_guarding(), "guard lowered on exit")


func test_succeeds_when_all_threats_die() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var threat := Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_sensors(me)
	var action := GuardAction.new()
	action.enter(agent)
	assert_eq(action.tick(agent, 0.016), Status.RUNNING)
	threat.receive_hit(HitData.new(99999.0))
	assert_eq(action.tick(agent, 0.016), Status.SUCCEEDED)
	action.exit(agent)


func test_fails_when_exhausted() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_sensors(me)
	var action := GuardAction.new()
	action.enter(agent)
	me.stamina.pool.drain(me.stamina.pool.get_current())
	assert_eq(action.tick(agent, 0.016), Status.FAILED)
	action.exit(agent)


func test_timeout_puts_guard_on_cooldown() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_sensors(me)
	agent.tuning.guard_timeout = 0.5
	agent.tuning.guard_timeout_cooldown = 1.0
	var action := GuardAction.new()
	action.enter(agent)
	assert_eq(action.tick(agent, 0.3), Status.RUNNING)
	assert_eq(action.tick(agent, 0.3), Status.FAILED)
	action.exit(agent)
	assert_false(action.is_valid(agent), "on cooldown right after timeout")
	agent.start(10.0)
	agent.tick(1.1)
	agent.stop()
	assert_true(action.is_valid(agent), "valid again once cooldown expires")


# === Planning (Survive vs Kill) ===

func test_kill_never_uses_guard() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var enemy := Helpers.spawn(self, Vector2(30, 0), 1)
	enemy.facing = Vector2.LEFT
	enemy.set_guarding(true)
	me.stamina.pool.drain(60.0)  # cannot press guard right now
	var agent := await _agent_with_sensors(me)
	assert_false(agent.world_state.get_fact(Facts.TARGET_ATTACKABLE))
	var plan := GoapPlanner.new().plan(agent.world_state, KillGoal.new().get_desired_state(agent),
			[ApproachAction.new(), AttackAction.new(), GuardAction.new()], agent)
	assert_false(plan.is_found, "Guard does not make a target attackable for Kill")


func test_survive_plans_guard_when_retreat_is_unavailable() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_sensors(me)
	agent.blackboard.risk = 0.8
	agent.world_state.set_fact(Facts.IN_DANGER, true)
	var plan := GoapPlanner.new().plan_best(agent.world_state,
			[KillGoal.new(), SurviveGoal.new(), IdleGoal.new()],
			[AttackAction.new(), GuardAction.new(), RetreatAction.new()], agent)
	assert_true(plan.is_found)
	assert_eq(plan.goal.name, &"Survive")
	assert_eq(plan.actions[0].name, &"Guard")


func test_cornered_and_low_stamina_falls_back_to_kill() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_sensors(me)
	# Enough stamina to swing (20), but not enough to raise a guard (25).
	me.stamina.pool.drain(me.stamina.pool.get_current() - 22.0)
	agent.blackboard.risk = 0.8
	agent.world_state.set_fact(Facts.IN_DANGER, true)
	var plan := GoapPlanner.new().plan_best(agent.world_state,
			[KillGoal.new(), SurviveGoal.new(), IdleGoal.new()],
			[AttackAction.new(), GuardAction.new(), RetreatAction.new()], agent)
	assert_true(plan.is_found)
	assert_eq(plan.goal.name, &"Kill")
	assert_eq(plan.actions[0].name, &"Attack")


# === Helpers ===

func _agent_with_sensors(me: Character) -> GoapAgent:
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var agent := Helpers.make_agent(me)
	TargetSensor.new().sense(agent, agent.world_state)
	CombatSensor.new().sense(agent, agent.world_state)
	DangerSensor.new().sense(agent, agent.world_state)
	return agent
