extends GutTest
## Tests for PatrolAction and PatrolSensor: target selection, arrival/fresh-visit
## completion, stall handling, and planner integration with Kill and Idle.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const Status := GoapAction.Status

var _graph: StreetGraph
var _knowledge: GangKnowledge


func before_each() -> void:
	_graph = StreetGraph.new()
	_graph.positions = PackedVector2Array([
		Vector2(0, 0),
		Vector2(150, 0),
		Vector2(0, 150),
	])
	_graph.kinds = PackedInt32Array([
		StreetGraph.Kind.CROSSING,
		StreetGraph.Kind.SQUARE,
		StreetGraph.Kind.BEND,
	])
	_graph.edges = PackedInt32Array([0, 1, 0, 2])
	_graph.widths = PackedFloat32Array([64, 64])
	_knowledge = GangKnowledge.new(_graph)


func test_invalid_without_gang_knowledge() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var agent := Helpers.make_agent(me)
	assert_false(PatrolAction.new().is_valid(agent))


func test_enter_picks_target_and_exit_clears_it() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var agent := Helpers.make_agent(me)
	agent.blackboard.gang_knowledge = _knowledge
	var action := PatrolAction.new()
	assert_true(action.is_valid(agent))

	action.enter(agent)
	assert_gte(action.get_target_node(), 1)
	assert_true(action.get_destination().is_finite())

	action.exit(agent)
	assert_eq(action.get_target_node(), -1)
	assert_false(action.get_destination().is_finite())


func test_succeeds_when_target_node_is_visited_after_start() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var agent := Helpers.make_agent(me)
	agent.blackboard.gang_knowledge = _knowledge
	var action := PatrolAction.new()
	action.enter(agent)
	var node_id := action.get_target_node()
	assert_eq(action.tick(agent, 0.016), Status.RUNNING)

	# Simulate an ally (or self via PatrolSensor) visiting the node later.
	_knowledge.tick(0.5)
	_knowledge.mark_visited(node_id)
	assert_eq(action.tick(agent, 0.016), Status.SUCCEEDED)
	action.exit(agent)


func test_fails_when_stalled_without_moving_and_switches_node() -> void:
	Helpers.spawn_walkable_floor(self)
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	me.get_controller().enabled = false
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var agent := Helpers.make_agent(me)
	agent.blackboard.gang_knowledge = _knowledge
	agent.tuning.patrol_stall_timeout = 0.4
	var action := PatrolAction.new()
	action.enter(agent)
	var stalled_node := action.get_target_node()
	me.navigation.tick(0.2)
	assert_eq(action.tick(agent, 0.2), Status.RUNNING)
	me.navigation.tick(0.25)
	assert_eq(action.tick(agent, 0.25), Status.FAILED)
	action.exit(agent)

	action.enter(agent)
	assert_ne(action.get_target_node(), stalled_node, "tries a different node after stalling")
	action.exit(agent)


func test_planner_chooses_patrol_over_idle_and_kill_over_patrol() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var agent := Helpers.make_agent(me)
	agent.blackboard.gang_knowledge = _knowledge
	var world := WorldState.new()
	TargetSensor.new().sense(agent, world)
	CombatSensor.new().sense(agent, world)
	DangerSensor.new().sense(agent, world)
	PatrolSensor.new().sense(agent, world)

	var goals: Array[GoapGoal] = [KillGoal.new(), SurviveGoal.new(), PatrolGoal.new(), IdleGoal.new()]
	var actions: Array[GoapAction] = [ApproachAction.new(), AttackAction.new(), PatrolAction.new()]
	var patrol_plan := GoapPlanner.new().plan_best(world, goals, actions, agent)
	assert_true(patrol_plan.is_found)
	assert_eq(patrol_plan.goal.name, &"Patrol")
	assert_eq(patrol_plan.actions[0].name, &"Patrol")

	# Once an enemy is known, Kill outweighs Patrol.
	Helpers.spawn(self, Vector2(100, 0), 1)
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	world = WorldState.new()
	TargetSensor.new().sense(agent, world)
	CombatSensor.new().sense(agent, world)
	DangerSensor.new().sense(agent, world)
	PatrolSensor.new().sense(agent, world)
	var kill_plan := GoapPlanner.new().plan_best(world, goals, actions, agent)
	assert_eq(kill_plan.goal.name, &"Kill")
