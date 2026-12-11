extends GutTest
## Tests for DangerSensor: risk formula, fragility curve, hysteresis, distant
## enemies, hit shock and real characters seen through perception.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")

var _tuning: AgentTuning


func before_each() -> void:
	_tuning = AgentTuning.new()


# === compute_risk ===

func test_no_enemies_seen_means_no_risk_even_when_wounded_or_shocked() -> void:
	assert_eq(DangerSensor.compute_risk(0, 0, 0, 0, 1, 0.0, 0.5, _tuning), 0.0)


func test_one_enemy_in_front_while_healthy_is_below_exit_threshold() -> void:
	var risk := DangerSensor.compute_risk(1, 0, 0, 0, 4, 1.0, 0.0, _tuning)
	assert_gt(risk, 0.0)
	assert_lt(risk, _tuning.danger_exit_threshold)


func test_flanking_enemy_weighs_more_than_one_in_front() -> void:
	var front := DangerSensor.compute_risk(1, 0, 0, 0, 4, 1.0, 0.0, _tuning)
	var flank := DangerSensor.compute_risk(0, 1, 0, 0, 4, 1.0, 0.0, _tuning)
	assert_gt(flank, front)


func test_distant_enemy_weighs_less_than_close_one() -> void:
	var close := DangerSensor.compute_risk(1, 0, 0, 0, 4, 1.0, 0.0, _tuning)
	var distant := DangerSensor.compute_risk(0, 0, 1, 0, 4, 1.0, 0.0, _tuning)
	assert_gt(distant, 0.0)
	assert_lt(distant, close)


func test_allies_lower_the_risk() -> void:
	var alone := DangerSensor.compute_risk(2, 0, 0, 0, 4, 1.0, 0.0, _tuning)
	var helped := DangerSensor.compute_risk(2, 0, 0, 1, 4, 1.0, 0.0, _tuning)
	assert_lt(helped, alone)


func test_allies_never_push_risk_below_wounds_and_fatigue() -> void:
	var risk := DangerSensor.compute_risk(1, 0, 0, 10, 1, 1.0, 0.0, _tuning)
	assert_almost_eq(risk, _tuning.wound_risk, 0.0001)


func test_being_one_hit_from_death_is_danger_even_against_distant_enemy() -> void:
	var risk := DangerSensor.compute_risk(0, 0, 1, 0, 1, 1.0, 0.0, _tuning)
	assert_gte(risk, _tuning.danger_enter_threshold)


func test_low_stamina_and_hit_shock_raise_risk() -> void:
	var fresh := DangerSensor.compute_risk(1, 0, 0, 0, 4, 1.0, 0.0, _tuning)
	var tired := DangerSensor.compute_risk(1, 0, 0, 0, 4, 0.0, 0.0, _tuning)
	var shocked := DangerSensor.compute_risk(1, 0, 0, 0, 4, 1.0, 0.35, _tuning)
	assert_almost_eq(tired - fresh, _tuning.exhaustion_risk, 0.0001)
	assert_almost_eq(shocked - fresh, 0.35, 0.0001)


func test_risk_is_capped_at_one() -> void:
	assert_eq(DangerSensor.compute_risk(5, 5, 0, 0, 1, 0.0, 0.6, _tuning), 1.0)


func test_counts_hits_left() -> void:
	assert_eq(DangerSensor.count_hits_left(100.0, 25.0), 4)
	assert_eq(DangerSensor.count_hits_left(30.0, 25.0), 2)
	assert_eq(DangerSensor.count_hits_left(100.0, 0.0), 0, "unknown damage")


# === Hysteresis ===

func test_hysteresis_enters_at_high_threshold_and_exits_below_low_threshold() -> void:
	assert_false(DangerSensor.update_in_danger(false, 0.55, _tuning))
	assert_true(DangerSensor.update_in_danger(false, 0.60, _tuning))
	assert_true(DangerSensor.update_in_danger(true, 0.50, _tuning), "stays in danger between thresholds")
	assert_true(DangerSensor.update_in_danger(true, 0.40, _tuning))
	assert_false(DangerSensor.update_in_danger(true, 0.39, _tuning))


# === Real characters ===

func test_separates_close_threats_and_distant_enemies() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var close := Helpers.spawn(self, Vector2(60, 0), 1)
	var far := Helpers.spawn(self, Vector2(220, 0), 1)
	var agent := Helpers.make_agent(me)
	await _sense(agent)
	assert_eq(agent.blackboard.threats, [close])
	assert_eq(agent.blackboard.distant_enemies, [far])
	assert_gt(agent.blackboard.risk, 0.0)


func test_wounded_fighter_is_in_danger_against_distant_enemy() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(220, 0), 1)
	me.health.pool.drain(85.0)  # 15 HP left: one hit from death
	var agent := Helpers.make_agent(me)
	var world := await _sense(agent)
	assert_true(world.get_fact(Facts.IN_DANGER))


func test_close_ally_is_counted() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var ally := Helpers.spawn(self, Vector2(0, 60), 0)
	var agent := Helpers.make_agent(me)
	await _sense(agent)
	assert_eq(agent.blackboard.allies, [ally])
	assert_eq(agent.blackboard.risk, 0.0, "no enemies")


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


# === Hit shock ===

func test_clean_hit_and_guard_break_add_shock_while_block_adds_none() -> void:
	var after_hit := DangerSensor.apply_hit_shock(0.0, HitOutcome.Result.HIT, _tuning)
	assert_almost_eq(after_hit, _tuning.hit_shock_amount, 0.001)
	var after_break := DangerSensor.apply_hit_shock(0.0, HitOutcome.Result.GUARD_BROKEN, _tuning)
	assert_almost_eq(after_break, _tuning.guard_break_shock, 0.001)
	var after_block := DangerSensor.apply_hit_shock(0.1, HitOutcome.Result.BLOCKED, _tuning)
	assert_almost_eq(after_block, 0.1, 0.001)


func test_sensor_tracks_hit_shock_and_decays_with_courage() -> void:
	var body := Helpers.spawn(self, Vector2.ZERO, 0)
	body.stats = body.stats.duplicate()
	body.stats.aggression = 2.0
	body.stats.fear = 1.0  # courage = 2.0
	var sensor := DangerSensor.new()
	var agent := Helpers.make_agent(body)
	agent.sensors.append(sensor)
	agent.start(10.0)

	var hit_outcome := HitOutcome.new()
	hit_outcome.result = HitOutcome.Result.HIT
	body.hit_received.emit(HitData.new(30.0), hit_outcome)
	assert_almost_eq(agent.blackboard.hit_shock, agent.tuning.hit_shock_amount, 0.001)

	# Decay = hit_shock_decay (0.20) * courage (2.0) * 0.5 s = 0.20
	agent.tick(0.5)
	agent.think()
	assert_almost_eq(agent.blackboard.hit_shock,
			agent.tuning.hit_shock_amount - 0.20, 0.001)
	agent.stop()


func test_mutual_wounds_relieve_risk_compared_to_healthy_opponent() -> void:
	var tuning := AgentTuning.new()
	var vs_healthy := DangerSensor.compute_risk(1, 0, 0, 0, 1, 1.0, 0.0, tuning, 4)
	var vs_mutual_wound := DangerSensor.compute_risk(1, 0, 0, 0, 1, 1.0, 0.0, tuning, 1)
	var vs_two_wounded := DangerSensor.compute_risk(2, 0, 0, 0, 1, 1.0, 0.0, tuning, 2)

	assert_lt(vs_mutual_wound, vs_healthy,
			"1v1 mutual-wound duel is far less panic-inducing than facing a healthy foe")
	assert_lt(vs_mutual_wound, tuning.danger_enter_threshold,
			"1v1 mutual-wound standoff does not trigger IN_DANGER on its own")
	assert_gt(vs_two_wounded, vs_mutual_wound,
			"outnumbered 1v2 stays more dangerous than 1v1 even when enemies are wounded")


# === Private ===

func _sense(agent: GoapAgent) -> WorldState:
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var world := WorldState.new()
	DangerSensor.new().sense(agent, world)
	return world
