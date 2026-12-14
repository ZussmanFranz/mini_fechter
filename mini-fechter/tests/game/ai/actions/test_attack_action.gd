extends GutTest
## Tests for AttackAction: the aiming rule and success/failure on real fighters.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const Status := GoapAction.Status


# === is_aimed ===

func test_aimed_when_within_tolerance() -> void:
	assert_true(AttackAction.is_aimed(Vector2.RIGHT, Vector2.RIGHT, deg_to_rad(20.0)))
	assert_true(AttackAction.is_aimed(Vector2.RIGHT, Vector2.RIGHT.rotated(deg_to_rad(15.0)),
			deg_to_rad(20.0)))


func test_not_aimed_when_outside_tolerance() -> void:
	assert_false(AttackAction.is_aimed(Vector2.RIGHT, Vector2.UP, deg_to_rad(20.0)))


func test_not_aimed_at_a_zero_direction() -> void:
	assert_false(AttackAction.is_aimed(Vector2.RIGHT, Vector2.ZERO, deg_to_rad(20.0)))


# === Real fighters ===

func test_fails_when_stamina_too_low_to_swing() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_target(me)
	me.facing = Vector2.RIGHT
	me.stamina.pool.drain(me.stamina.pool.get_current())
	var action := AttackAction.new()
	assert_true(action.is_valid(agent), "stays plannable so Wait -> Attack can be chosen")
	action.enter(agent)
	assert_eq(action.tick(agent, 0.016), Status.FAILED)
	action.exit(agent)

func test_attack_lands_and_succeeds() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var target := Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_target(me)
	var action := AttackAction.new()
	action.enter(agent)
	# Face the target at once so the aim step passes on the first tick.
	me.facing = Vector2.RIGHT
	assert_true(action.is_valid(agent))
	var health_before := target.health.pool.get_current()
	await _run_to_completion(action, agent, 60)
	assert_gt(target.health.pool.get_current(), 0.0, "not dead from one hit")
	assert_lt(target.health.pool.get_current(), health_before)


# === Helpers ===

func _run_to_completion(action: AttackAction, agent: GoapAgent, max_frames: int) -> void:
	var status := action.tick(agent, 0.016)
	for i in range(max_frames):
		if status != Status.RUNNING:
			break
		await wait_physics_frames(1)
		status = action.tick(agent, 0.016)
	action.exit(agent)


func _agent_with_target(me: Character) -> GoapAgent:
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var agent := Helpers.make_agent(me)
	TargetSensor.new().sense(agent, WorldState.new())
	CombatSensor.new().sense(agent, agent.world_state)
	return agent
