extends GutTest
## Tests for Kill / Survive / Idle goals: validity and priority.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")


func test_kill_priority_is_aggression() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent(me)
	me.stats = me.stats.duplicate()
	me.stats.aggression = 1.5
	assert_eq(KillGoal.new().get_priority(agent), 1.5)


func test_kill_invalid_without_target() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var agent := Helpers.make_agent(me)
	TargetSensor.new().sense(agent, WorldState.new())
	assert_false(KillGoal.new().is_valid(agent))


func test_kill_invalid_when_in_danger_with_only_distant_enemy() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(220, 0), 1)
	me.health.pool.drain(85.0)
	var agent := await _agent(me)
	assert_true(agent.world_state.get_fact(Facts.IN_DANGER))
	assert_true(agent.blackboard.threats.is_empty())
	assert_false(KillGoal.new().is_valid(agent))


func test_kill_stays_valid_when_in_danger_with_close_threat() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(40, 0), 1)
	me.health.pool.drain(85.0)
	var agent := await _agent(me)
	assert_true(agent.world_state.get_fact(Facts.IN_DANGER))
	assert_false(agent.blackboard.threats.is_empty())
	assert_true(KillGoal.new().is_valid(agent))

func test_survive_valid_only_when_in_danger() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var agent := await _agent(me)
	DangerSensor.new().sense(agent, agent.world_state)
	var goal := SurviveGoal.new()
	assert_eq(goal.is_valid(agent), agent.world_state.get_fact(Facts.IN_DANGER))


func test_survive_priority_is_fear_times_risk_times_weight() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var agent := await _agent(me)
	me.stats = me.stats.duplicate()
	me.stats.fear = 1.5
	agent.blackboard.risk = 0.5
	assert_eq(SurviveGoal.new().get_priority(agent), 1.5 * 0.5 * 2.0)


func test_idle_is_always_valid_and_lowest_priority() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var agent := Helpers.make_agent(me)
	var goal := IdleGoal.new()
	assert_true(goal.is_valid(agent))
	assert_eq(goal.get_priority(agent), agent.tuning.idle_priority)
	assert_eq(goal.get_desired_state(agent), {})


func test_patrol_valid_only_with_gang_knowledge() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var agent := Helpers.make_agent(me)
	var goal := PatrolGoal.new()
	assert_false(goal.is_valid(agent))

	var graph := StreetGraph.new()
	graph.positions = PackedVector2Array([Vector2.ZERO, Vector2(100, 0)])
	graph.kinds = PackedInt32Array([StreetGraph.Kind.BEND, StreetGraph.Kind.BEND])
	graph.edges = PackedInt32Array([0, 1])
	graph.widths = PackedFloat32Array([64])
	agent.blackboard.gang_knowledge = GangKnowledge.new(graph)
	assert_true(goal.is_valid(agent))
	assert_eq(goal.get_priority(agent), agent.tuning.patrol_priority)


func test_patrol_invalid_when_match_ended() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var agent := Helpers.make_agent(me)
	var graph := StreetGraph.new()
	graph.positions = PackedVector2Array([Vector2.ZERO, Vector2(100, 0)])
	graph.kinds = PackedInt32Array([StreetGraph.Kind.BEND, StreetGraph.Kind.BEND])
	graph.edges = PackedInt32Array([0, 1])
	graph.widths = PackedFloat32Array([64])
	agent.blackboard.gang_knowledge = GangKnowledge.new(graph)

	GameState.match_state = GameState.MatchState.ENDED
	assert_false(PatrolGoal.new().is_valid(agent))
	GameState.reset()


func test_kill_goal_commits_to_wounded_finisher_and_hesitates_on_distant_healthy_foe() -> void:
	var tuning := AgentTuning.new()
	var base := KillGoal.priority_for(0.9, 250.0, false, null, 1.0, tuning, null, 0.0, 0.0)
	var wounded_vs_healthy_far := KillGoal.priority_for(
			0.9, tuning.threat_range + 120.0, false, null, 1.0, tuning, null, 1.0, 0.0)
	var mutual_wounded_duel := KillGoal.priority_for(
			0.9, tuning.threat_range + 120.0, false, null, 1.0, tuning, null, 1.0, 1.0)

	assert_lt(wounded_vs_healthy_far, base,
			"wounded fighter hesitates to charge a distant healthy foe")
	assert_gt(mutual_wounded_duel, base,
			"mutual-wound duel boosts KillGoal for a decisive exchange")


# === Helpers ===

func _agent(me: Character) -> GoapAgent:
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var agent := Helpers.make_agent(me)
	TargetSensor.new().sense(agent, agent.world_state)
	DangerSensor.new().sense(agent, agent.world_state)
	return agent
