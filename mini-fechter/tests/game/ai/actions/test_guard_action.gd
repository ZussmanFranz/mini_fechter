extends GutTest
## Tests for GuardAction: raises and lowers the guard, succeeds when the target
## opens, and fails when exhausted or below the minimum stamina.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const Status := GoapAction.Status


func test_invalid_below_min_stamina() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_target(me)
	me.stamina.pool.drain(me.stamina.pool.get_current()
			- agent.tuning.guard_min_stamina + 1.0)
	assert_false(GuardAction.new().is_valid(agent))


func test_raises_guard_and_lowers_on_exit() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_target(me)
	var action := GuardAction.new()
	action.enter(agent)
	await wait_physics_frames(1)
	assert_true(me.combat.is_guarding(), "guard raised after a frame")
	action.exit(agent)
	await wait_physics_frames(1)
	assert_false(me.combat.is_guarding(), "guard lowered on exit")


func test_succeeds_when_target_opens() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var target := Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_target(me)
	# Target guards and faces me: closed, so Guard has nothing to do yet.
	target.combat.start_guard()
	target.facing = (me.global_position - target.global_position).normalized()
	var action := GuardAction.new()
	action.enter(agent)
	assert_eq(action.tick(agent, 0.016), Status.RUNNING)
	# The target drops its guard: now open, so Guard succeeds at once.
	target.combat.stop_guard()
	assert_eq(action.tick(agent, 0.016), Status.SUCCEEDED)
	action.exit(agent)


func test_fails_when_exhausted() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var target := Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_target(me)
	# Keep the target closed (guarding, facing me) so the open check does not
	# succeed before the exhaustion check runs.
	target.combat.start_guard()
	target.facing = (me.global_position - target.global_position).normalized()
	var action := GuardAction.new()
	action.enter(agent)
	me.stamina.pool.drain(me.stamina.pool.get_current())
	assert_eq(action.tick(agent, 0.016), Status.FAILED)
	action.exit(agent)


# === Helpers ===

func _agent_with_target(me: Character) -> GoapAgent:
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var agent := Helpers.make_agent(me)
	TargetSensor.new().sense(agent, WorldState.new())
	CombatSensor.new().sense(agent, agent.world_state)
	return agent