extends GutTest
## Tests for TargetSensor: scoring and switching rules, and target choice among
## real characters seen through perception.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")

var _tuning: AgentTuning


func before_each() -> void:
	_tuning = AgentTuning.new()


# === Rules ===

func test_score_is_distance_for_seen_closed_enemy() -> void:
	assert_eq(TargetSensor.score_candidate(100.0, true, false, _tuning), 100.0)


func test_unseen_enemy_scores_worse() -> void:
	var seen := TargetSensor.score_candidate(100.0, true, false, _tuning)
	var unseen := TargetSensor.score_candidate(100.0, false, false, _tuning)
	assert_eq(unseen - seen, _tuning.unseen_target_penalty)


func test_open_enemy_scores_better() -> void:
	var closed := TargetSensor.score_candidate(100.0, true, false, _tuning)
	var open := TargetSensor.score_candidate(100.0, true, true, _tuning)
	assert_eq(closed - open, _tuning.open_target_bonus)


func test_switches_when_there_is_no_current_target() -> void:
	assert_true(TargetSensor.should_switch(INF, 500.0, 80.0))


func test_keeps_current_target_within_margin() -> void:
	assert_false(TargetSensor.should_switch(150.0, 100.0, 80.0))


func test_switches_to_clearly_better_target() -> void:
	assert_true(TargetSensor.should_switch(200.0, 100.0, 80.0))


# === Choice among real characters ===

func test_picks_nearest_enemy_and_ignores_allies() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(50, 0), 0)
	var near := Helpers.spawn(self, Vector2(100, 0), 1)
	Helpers.spawn(self, Vector2(250, 0), 1)
	var agent := Helpers.make_agent(me)
	var world := await _sense(agent)
	assert_eq(agent.blackboard.target, near)
	assert_true(agent.blackboard.target_visible)
	assert_eq(agent.blackboard.target_position, near.global_position)
	assert_true(world.get_fact(Facts.HAS_TARGET))
	assert_false(world.get_fact(Facts.TARGET_DEAD))


func test_keeps_current_target_if_new_one_is_only_a_bit_closer() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(150, 0), 1)
	var current := Helpers.spawn(self, Vector2(0, 200), 1)
	var agent := Helpers.make_agent(me)
	agent.blackboard.target = current
	await _sense(agent)
	assert_eq(agent.blackboard.target, current)


func test_drops_dead_target() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var other := Helpers.spawn(self, Vector2(200, 0), 1)
	var dying := Helpers.spawn(self, Vector2(100, 0), 1)
	var agent := Helpers.make_agent(me)
	await _sense(agent)
	assert_eq(agent.blackboard.target, dying)

	dying.receive_hit(HitData.new(99999.0))
	await _sense(agent)
	assert_eq(agent.blackboard.target, other)


func test_no_enemies_means_no_target() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(100, 0), 0)
	var agent := Helpers.make_agent(me)
	var world := await _sense(agent)
	assert_null(agent.blackboard.target)
	assert_eq(agent.blackboard.target_position, Vector2.INF)
	assert_false(world.get_fact(Facts.HAS_TARGET))


# === Private ===

func _sense(agent: GoapAgent) -> WorldState:
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var world := WorldState.new()
	TargetSensor.new().sense(agent, world)
	return world
