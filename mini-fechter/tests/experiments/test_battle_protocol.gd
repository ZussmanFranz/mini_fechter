extends GutTest

const Protocol := preload("res://experiments/battles/protocol.gd")
const Band := preload("res://experiments/battles/band.gd")


func after_each() -> void:
	GameState.reset()


func test_schedule_has_unique_trials_seeds_and_balanced_sides() -> void:
	var seeds: Dictionary[int, bool] = {}
	var trials: Dictionary[String, bool] = {}
	var counts := {}
	var on_left := {}
	for index: int in Protocol.TOTAL:
		var spec := Protocol.new(index)
		seeds[spec.battle_seed] = true
		trials["%s/%d/%d" % [spec.experiment, spec.step, spec.trial]] = true
		counts[spec.experiment] = counts.get(spec.experiment, 0) + 1
		if spec.a_on_left:
			on_left[spec.experiment] = on_left.get(spec.experiment, 0) + 1
	assert_eq(seeds.size(), 305)
	assert_eq(trials.size(), 305)
	assert_eq(counts, {"bravery": 100, "loyalty": 100, "sensitivity": 105})
	assert_eq(on_left, {"bravery": 50, "loyalty": 50, "sensitivity": 53})


func test_sweep_changes_only_fear_and_aggression_and_alternates_the_extra_side() -> void:
	for step: int in 21:
		var left := 0
		for repetition: int in 5:
			var spec := Protocol.new(200 + step * 5 + repetition)
			assert_eq(spec.trial, repetition + 1)
			assert_eq(spec.step, step)
			assert_eq(spec.profile_b, Vector3.ONE)
			assert_almost_eq(spec.profile_a.x, 1.0 + 0.04 * step, 0.00001)
			assert_almost_eq(spec.profile_a.y, 1.0 - 0.04 * step, 0.00001)
			assert_eq(spec.profile_a.z, 1.0)
			assert_false(spec.config(true).form_squads)
			left += int(spec.a_on_left)
		assert_eq(left, 3 if step % 2 == 0 else 2)


func test_profiles_modify_only_decision_parameters() -> void:
	var first := Protocol.new(0)
	assert_gt(first.profile_a.x, first.profile_b.x)
	assert_lt(first.profile_a.y, first.profile_b.y)
	assert_eq(first.profile_a.z, first.profile_b.z)
	assert_false(first.config(false).form_squads)
	var second := Protocol.new(100)
	assert_gt(second.profile_a.z, second.profile_b.z)
	assert_eq(second.profile_a.x, second.profile_b.x)
	assert_eq(second.profile_a.y, second.profile_b.y)
	for for_a: bool in [true, false]:
		var config := second.config(for_a)
		assert_eq(config.squad_size, 3)
		assert_true(config.form_squads)
		assert_false(config.promote_leader_to_captain)
		assert_eq(config.stat_overrides.keys(), [&"aggression", &"fear", &"loyalty"])


func test_timeout_requires_two_living_bands_even_at_the_deadline() -> void:
	assert_eq(Protocol.outcome(3, 5, false), "")
	assert_eq(Protocol.outcome(3, 5, true), "timeout")
	assert_eq(Protocol.outcome(0, 0, true), "draw")
	assert_eq(Protocol.outcome(0, 4, true), "b")
	assert_eq(Protocol.outcome(2, 0, true), "a")


func test_observer_counts_live_pairs_and_preserves_the_initial_hp_denominator() -> void:
	var band := _spawn_loyal_band()
	assert_true(band.matches_setup(Protocol.LOYAL, true))
	assert_false(band.matches_setup(Protocol.DISOBEDIENT, true))
	assert_false(band.matches_setup(Protocol.LOYAL, false))
	band.sample()
	assert_eq(band.leaders_alive(), 2)
	assert_eq(band.escort_samples, 4)
	assert_eq(band.escort_distance_sum, 200.0)
	assert_eq(band.alive_ticks, 6)
	assert_eq(band.hp_percent(), 100.0)
	band.fighters[0].receive_hit(HitData.new(1000.0))
	band.fighters[4].receive_hit(HitData.new(1000.0))
	band.sample()
	assert_eq(band.alive, 4)
	assert_eq(band.alive_ticks, 10)
	assert_eq(band.leaders_alive(), 1)
	assert_eq(band.escort_samples, 5)
	assert_eq(band.escort_distance_sum, 250.0)
	assert_almost_eq(band.hp_percent(), 100.0 * 4 / 6, 0.00001)


func test_observer_counts_found_courses_not_failed_searches_or_ticks() -> void:
	var band := _spawn_loyal_band()
	var agent := band.agents[0]
	var plan := GoapPlan.new()
	agent.plan_changed.emit(plan, GoapAgent.REASON_NO_PLAN)
	assert_eq(band.plans, 0)
	plan.is_found = true
	plan.goal = SurviveGoal.new()
	agent.plan_changed.emit(plan, GoapAgent.REASON_HIT_RECEIVED)
	plan.goal = IdleGoal.new()
	agent.plan_changed.emit(plan, GoapAgent.REASON_PLAN_FINISHED)
	assert_eq(band.plans, 2)
	assert_eq(band.survive_plans, 1)
	assert_eq(band.survive_ticks, 0)


func _spawn_loyal_band() -> Band:
	var stage := Node2D.new()
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	add_child_autofree(stage)
	var band := Band.new()
	band.spawn(stage, true, Protocol.new(100).config(true), PackedVector2Array([
		Vector2(100, 0), Vector2(100, 50), Vector2(100, -50),
		Vector2(250, 0), Vector2(250, 50), Vector2(250, -50),
	]))
	return band
