extends GutTest
## Tests for polymorphic Order subclasses, OrderSensor lifecycle, OrderGoal
## continuous priority curves/protection zones, loyalty scaling, and planner composition.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")


# === Order polymorphism & non-telepathy ===

func test_attack_order_does_not_leak_unseen_enemy_position() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var enemy := Helpers.spawn(self, Vector2(600, 0), 1)
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var order := AttackOrder.for_target(enemy)
	enemy.global_position = Vector2(900, 300)

	assert_eq(order.get_anchor(me.perception), Vector2(600, 0),
			"unseen enemy keeps original ordered coordinates")
	me.perception.report_character(enemy, Vector2(850, 250), 0.0, 10.0)
	assert_eq(order.get_anchor(me.perception), Vector2(850, 250),
			"known enemy uses perception's last known position")


func test_subject_orders_become_invalid_when_subject_dies() -> void:
	var vip := Helpers.spawn(self, Vector2(100, 0), 0)
	var enemy := Helpers.spawn(self, Vector2(200, 0), 1)
	var escort_order := EscortOrder.new(vip)
	var attack_order := AttackOrder.for_target(enemy)
	assert_true(escort_order.is_valid())
	assert_true(attack_order.is_valid())

	vip.receive_hit(HitData.new(99999.0))
	enemy.receive_hit(HitData.new(99999.0))
	assert_false(escort_order.is_valid())
	assert_false(attack_order.is_valid())


# === OrderSensor ===

func test_sensor_clears_already_satisfied_one_shot_orders_and_keeps_persistent() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var agent := Helpers.make_agent(me)
	var sensor := OrderSensor.new()
	var world := WorldState.new()

	agent.blackboard.set_order(AttackOrder.new(Vector2(15, 0)))
	sensor.sense(agent, world)
	assert_null(agent.blackboard.order)
	assert_true(world.get_fact(Facts.AT_ORDER_POSITION))

	agent.blackboard.set_order(HoldOrder.new(Vector2(10, 0)))
	sensor.sense(agent, world)
	assert_not_null(agent.blackboard.order)
	assert_true(world.get_fact(Facts.AT_ORDER_POSITION))
	assert_false(world.get_fact(Facts.ON_STATION))


# === Continuous priority curves, loyalty & protection zones ===

func test_hold_and_escort_priorities_ramp_smoothly_and_relax_for_nearby_threats() -> void:
	var tuning := AgentTuning.new()
	var hold_near := HoldOrderGoal.priority_for_distance(50.0, tuning)
	var hold_mid := HoldOrderGoal.priority_for_distance(140.0, tuning)
	var hold_far := HoldOrderGoal.priority_for_distance(tuning.order_hold_leash_radius + 30.0, tuning)
	assert_eq(hold_near, tuning.order_hold_priority)
	assert_gt(hold_mid, hold_near)
	assert_lt(hold_mid, hold_far)
	assert_gt(hold_far, tuning.order_hold_return_priority)

	var escort_near := EscortOrderGoal.priority_for_distance(60.0, tuning)
	var escort_mid := EscortOrderGoal.priority_for_distance(130.0, tuning)
	var escort_far := EscortOrderGoal.priority_for_distance(tuning.order_escort_leash_radius + 30.0, tuning)
	assert_eq(escort_near, tuning.order_escort_priority)
	assert_gt(escort_mid, escort_near)
	assert_lt(escort_mid, escort_far)
	assert_gt(escort_far, tuning.order_escort_catchup_priority)

	# Threat inside VIP's protection zone relaxes escort pull so bodyguard engages.
	var relaxed := EscortOrderGoal.priority_for_distance(145.0, tuning, 1.0, false, true)
	assert_lt(relaxed, escort_mid)

	# Loyalty scales all order priorities proportionally.
	var loyal_hold := HoldOrderGoal.priority_for_distance(140.0, tuning, 1.5)
	var disloyal_hold := HoldOrderGoal.priority_for_distance(140.0, tuning, 0.4)
	assert_gt(loyal_hold, hold_mid)
	assert_lt(disloyal_hold, hold_mid)


func test_defensive_orders_score_targets_closer_to_vip_or_post_higher() -> void:
	var tuning := AgentTuning.new()
	var vip := Helpers.spawn(self, Vector2.ZERO, 0)
	var escort := EscortOrder.new(vip)
	var near_vip := escort.score_target(Vector2(60, 0), Vector2(50, 50), null, tuning)
	var far_vip := escort.score_target(Vector2(300, 0), Vector2(50, 50), null, tuning)
	assert_gt(near_vip, 0.0)
	assert_eq(far_vip, 0.0)


func test_attack_order_scales_with_distance_and_focuses_ordered_target() -> void:
	var tuning := AgentTuning.new()
	var near_attack := AttackOrderGoal.priority_for_distance(40.0, tuning, 1.0)
	var far_attack := AttackOrderGoal.priority_for_distance(400.0, tuning, 1.0)
	assert_gt(far_attack, near_attack)

	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var closer_bystander := Helpers.spawn(self, Vector2(90, 0), 1)
	var ordered_enemy := Helpers.spawn(self, Vector2(220, 0), 1)
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)

	var agent := Helpers.make_agent(me)
	agent.blackboard.set_order(AttackOrder.for_target(ordered_enemy))
	TargetSensor.new().sense(agent, WorldState.new())
	assert_eq(agent.blackboard.target, ordered_enemy,
			"AttackOrder locks onto its designated enemy over closer bystanders")
	assert_ne(agent.blackboard.target, closer_bystander)

	var boosted_kill := KillGoal.priority_for(0.8, 220.0, false,
			agent.blackboard.order, 1.0, tuning, ordered_enemy)
	assert_gt(boosted_kill, 0.8, "ordered target boosts KillGoal priority")


# === Planner composition from shared actions ===

func test_hold_and_escort_compose_move_then_station_when_far_and_station_only_when_near() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var vip := Helpers.spawn(self, Vector2(300, 0), 0)
	var agent := _make_ordered_agent(me)

	agent.blackboard.set_order(HoldOrder.new(Vector2(300, 0)))
	var hold_far := _plan(agent)
	assert_eq(hold_far.goal.name, &"Hold")
	assert_eq(hold_far.actions.size(), 2)
	assert_eq(hold_far.actions[0].name, &"MoveToOrder")
	assert_eq(hold_far.actions[1].name, &"HoldStation")

	agent.blackboard.set_order(HoldOrder.new(Vector2(10, 0)))
	var hold_near := _plan(agent)
	assert_eq(hold_near.goal.name, &"Hold")
	assert_eq(hold_near.actions.size(), 1)
	assert_eq(hold_near.actions[0].name, &"HoldStation")

	agent.blackboard.set_order(EscortOrder.new(vip))
	var escort_far := _plan(agent)
	assert_eq(escort_far.goal.name, &"Escort")
	assert_eq(escort_far.actions.size(), 2)
	assert_eq(escort_far.actions[0].name, &"MoveToOrder")
	assert_eq(escort_far.actions[1].name, &"HoldStation")

	# Place VIP so `me` stands right on its forward flank slot.
	vip.global_position = Vector2(-35, -50)
	var escort_near := _plan(agent)
	assert_eq(escort_near.goal.name, &"Escort")
	assert_eq(escort_near.actions.size(), 1)
	assert_eq(escort_near.actions[0].name, &"HoldStation")


func test_attack_order_beats_patrol_and_yields_to_kill() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var agent := _make_ordered_agent(me)
	agent.blackboard.gang_knowledge = _make_knowledge()
	agent.blackboard.set_order(AttackOrder.new(Vector2(300, 0)))

	var march_plan := _plan(agent)
	assert_eq(march_plan.goal.name, &"AttackOrder")
	assert_eq(march_plan.actions.size(), 1)
	assert_eq(march_plan.actions[0].name, &"MoveToOrder")

	Helpers.spawn(self, Vector2(100, 0), 1)
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var fight_plan := _plan(agent)
	assert_eq(fight_plan.goal.name, &"Kill")


func test_escort_catches_up_beyond_leash_even_with_distant_enemy() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var vip := Helpers.spawn(self, Vector2(-400, 0), 0)
	Helpers.spawn(self, Vector2(100, 0), 1)
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var agent := _make_ordered_agent(me)
	agent.blackboard.set_order(EscortOrder.new(vip))

	var plan := _plan(agent)
	assert_eq(plan.goal.name, &"Escort")
	assert_eq(plan.actions[0].name, &"MoveToOrder")


func test_target_sensor_prioritizes_enemy_threatening_vip_over_closer_bystander() -> void:
	var me := Helpers.spawn(self, Vector2(0, 100), 0)
	var vip := Helpers.spawn(self, Vector2(0, 0), 0)
	var bystander := Helpers.spawn(self, Vector2(110, 100), 1)
	var vip_attacker := Helpers.spawn(self, Vector2(30, -30), 1)
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)

	var agent := Helpers.make_agent(me)
	agent.blackboard.set_order(EscortOrder.new(vip))
	TargetSensor.new().sense(agent, WorldState.new())

	assert_eq(agent.blackboard.target, vip_attacker,
			"bodyguard prioritizes enemy close to VIP over slightly closer bystander")
	assert_ne(agent.blackboard.target, bystander)


func test_close_quarters_self_defense_outweighs_escort_leash_pull() -> void:
	var tuning := AgentTuning.new()
	var vip := Helpers.spawn(self, Vector2.ZERO, 0)
	var order := EscortOrder.new(vip)
	var escort_pull := EscortOrderGoal.priority_for_distance(
			tuning.order_escort_leash_radius + 40.0, tuning, 1.0, true, false)
	var far_kill := KillGoal.priority_for(0.75, 250.0, false, order, 1.0, tuning)
	var melee_kill := KillGoal.priority_for(0.85, 20.0, true, order, 1.0, tuning)

	assert_gt(escort_pull, far_kill, "returns to VIP instead of chasing distant enemy")
	assert_gt(melee_kill, escort_pull, "defends self when enemy closes into melee reach")


# === Helpers ===

func _make_ordered_agent(me: Character) -> GoapAgent:
	var agent := Helpers.make_agent(me)
	agent.sensors.append_array([
		TargetSensor.new(),
		CombatSensor.new(),
		DangerSensor.new(),
		PatrolSensor.new(),
		OrderSensor.new(),
	])
	agent.actions.append_array([
		ApproachAction.new(),
		AttackAction.new(),
		WaitAction.new(),
		GuardAction.new(),
		RetreatAction.new(),
		PatrolAction.new(),
		MoveToOrderAction.new(),
		HoldStationAction.new(),
	])
	agent.goals.append_array([
		KillGoal.new(),
		SurviveGoal.new(),
		HoldOrderGoal.new(),
		AttackOrderGoal.new(),
		EscortOrderGoal.new(),
		PatrolGoal.new(),
		IdleGoal.new(),
	])
	return agent


func _plan(agent: GoapAgent) -> GoapPlan:
	var world := WorldState.new()
	for sensor in agent.sensors:
		sensor.sense(agent, world)
	return GoapPlanner.new().plan_best(world, agent.goals, agent.actions, agent)


func _make_knowledge() -> GangKnowledge:
	var graph := StreetGraph.new()
	graph.positions = PackedVector2Array([Vector2.ZERO, Vector2(200, 0)])
	graph.kinds = PackedInt32Array([StreetGraph.Kind.BEND, StreetGraph.Kind.BEND])
	graph.edges = PackedInt32Array([0, 1])
	graph.widths = PackedFloat32Array([64])
	return GangKnowledge.new(graph)
