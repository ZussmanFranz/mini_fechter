extends GutTest
## Tests for DangerSensor: the risk formula and threats/allies among real
## characters seen through perception.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")

var _tuning: AgentTuning


func before_each() -> void:
	_tuning = AgentTuning.new()


# === compute_risk ===

func test_no_threats_means_no_risk_even_when_wounded() -> void:
	assert_eq(DangerSensor.compute_risk(0, 0, 0, 1, 0.0, _tuning), 0.0)


func test_one_enemy_in_front_while_healthy_is_not_danger() -> void:
	var risk := DangerSensor.compute_risk(1, 0, 0, 4, 1.0, _tuning)
	assert_gt(risk, 0.0)
	assert_lt(risk, _tuning.danger_threshold)


func test_flanking_enemy_weighs_more_than_one_in_front() -> void:
	var front := DangerSensor.compute_risk(1, 0, 0, 4, 1.0, _tuning)
	var flank := DangerSensor.compute_risk(0, 1, 0, 4, 1.0, _tuning)
	assert_gt(flank, front)


func test_allies_lower_the_risk() -> void:
	var alone := DangerSensor.compute_risk(2, 0, 0, 4, 1.0, _tuning)
	var helped := DangerSensor.compute_risk(2, 0, 1, 4, 1.0, _tuning)
	assert_lt(helped, alone)


func test_allies_never_push_risk_below_wounds_and_fatigue() -> void:
	var risk := DangerSensor.compute_risk(1, 0, 10, 1, 1.0, _tuning)
	assert_almost_eq(risk, _tuning.wound_risk, 0.0001)


func test_being_one_hit_from_death_is_danger() -> void:
	var risk := DangerSensor.compute_risk(1, 0, 0, 1, 1.0, _tuning)
	assert_gte(risk, _tuning.danger_threshold)


func test_low_stamina_raises_risk() -> void:
	var fresh := DangerSensor.compute_risk(1, 0, 0, 4, 1.0, _tuning)
	var tired := DangerSensor.compute_risk(1, 0, 0, 4, 0.0, _tuning)
	assert_almost_eq(tired - fresh, _tuning.exhaustion_risk, 0.0001)


func test_risk_is_capped_at_one() -> void:
	assert_eq(DangerSensor.compute_risk(5, 5, 0, 1, 0.0, _tuning), 1.0)


func test_counts_hits_left() -> void:
	assert_eq(DangerSensor.count_hits_left(100.0, 25.0), 4)
	assert_eq(DangerSensor.count_hits_left(30.0, 25.0), 2)
	assert_eq(DangerSensor.count_hits_left(100.0, 0.0), 0, "unknown damage")


# === Real characters ===

func test_close_enemy_is_a_threat_far_one_is_not() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var close := Helpers.spawn(self, Vector2(60, 0), 1)
	Helpers.spawn(self, Vector2(250, 0), 1)
	var agent := Helpers.make_agent(me)
	await _sense(agent)
	assert_eq(agent.blackboard.threats, [close])
	assert_gt(agent.blackboard.risk, 0.0)


func test_close_ally_is_counted() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var ally := Helpers.spawn(self, Vector2(0, 60), 0)
	var agent := Helpers.make_agent(me)
	await _sense(agent)
	assert_eq(agent.blackboard.allies, [ally])
	assert_eq(agent.blackboard.risk, 0.0, "no threats")


func test_surrounded_character_is_in_danger() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	me.facing = Vector2.RIGHT
	Helpers.spawn(self, Vector2(60, 0), 1)
	Helpers.spawn(self, Vector2(-60, 0), 1)
	var agent := Helpers.make_agent(me)
	var world := await _sense(agent)
	assert_true(world.get_fact(Facts.IN_DANGER))


func test_sensing_again_does_not_pile_up_threats() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(60, 0), 1)
	var agent := Helpers.make_agent(me)
	await _sense(agent)
	await _sense(agent)
	assert_eq(agent.blackboard.threats.size(), 1)


# === Private ===

func _sense(agent: GoapAgent) -> WorldState:
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var world := WorldState.new()
	DangerSensor.new().sense(agent, world)
	return world
