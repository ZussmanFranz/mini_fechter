extends GutTest

const Protocol := preload("res://experiments/battles/protocol.gd")
const TownScene := preload("res://game/level/generated_town.tscn")
const Town := preload("res://game/level/generation/generated_town.gd")
const MatchLevel := preload("res://experiments/battles/match_level.gd")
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
			left += int(spec.a_on_left)
		assert_eq(left, 3 if step % 2 == 0 else 2)


func test_profiles_use_the_specified_symmetric_contrasts() -> void:
	for index: int in 100:
		var first := Protocol.new(index)
		assert_eq(first.profile_a, Vector3(1.5, 0.5, 1.0))
		assert_eq(first.profile_b, Vector3(0.5, 1.5, 1.0))
		var second := Protocol.new(index + 100)
		assert_eq(second.profile_a, Vector3(1.0, 1.0, 1.5))
		assert_eq(second.profile_b, Vector3(1.0, 1.0, 0.5))


## Verify the reference in the real main scene, without the test level adapter.
func test_actual_default_scene_enemy_roles() -> void:
	var town := TownScene.instantiate() as Town
	town.randomize_seed = false
	town.settings = town.settings.duplicate() as TownGenSettings
	town.settings.seed = 4
	assert_null(town.enemy_band)
	add_child_autofree(town)
	await wait_for_signal(town.level_ready, 8.0)
	assert_true(town.is_level_ready)
	var enemy := GameState.get_team(1)
	assert_eq(enemy.size(), 6)
	var facts := PackedInt32Array()
	for i: int in enemy.size():
		var body: Character = enemy[i]
		var ai := body.get_controller() as AIController
		assert_not_null(ai)
		if ai == null:
			continue
		var order := ai.get_order() as EscortOrder
		var vip := i + 1 if order == null else enemy.find(order.vip) + 1
		facts.append(vip)
		assert_eq(body.is_captain, i == 0)
		assert_eq(body.stats.comms_range, 700.0 if i == 0 else 380.0)
		assert_eq(body.stats.max_health, 100.0)
		assert_eq(ai.agent.blackboard.gang_knowledge, town.get_gang_knowledge(1))
	assert_eq(facts, PackedInt32Array([1, 1, 1, 4, 4, 4]))
	town.process_mode = Node.PROCESS_MODE_DISABLED
	for team_id: int in GameState.get_team_ids():
		for body: Character in GameState.get_team(team_id):
			var ai := body.get_controller() as AIController
			if ai != null:
				ai.agent.stop()


func test_enemy_spawn_assigns_two_squads_and_the_captain_on_both_sides() -> void:
	for index: int in [0, 100, 200, 304]:
		var spec := Protocol.new(index)
		var stage := _level(spec.battle_seed)
		stage.spawn_enemy(0, spec.profile_a)
		stage.spawn_enemy(1, spec.profile_b)
		var left := Band.new()
		var right := Band.new()
		left.observe(0)
		right.observe(1)
		assert_true(left.matches_setup(spec.profile_a, stage.get_gang_knowledge(0)))
		assert_true(right.matches_setup(spec.profile_b, stage.get_gang_knowledge(1)))
		assert_ne(stage.get_gang_knowledge(0), stage.get_gang_knowledge(1))
		for i: int in Band.SIZE:
			var l := left.fighters[i]
			var r := right.fighters[i]
			assert_eq(l.is_captain, i == 0)
			assert_eq(r.is_captain, i == 0)
			assert_eq(left.leader_slots[i], 1 if i < 3 else 4)
			assert_eq(right.leader_slots[i], 1 if i < 3 else 4)
			assert_eq(l.facing, Vector2.RIGHT)
			assert_eq(r.facing, Vector2.LEFT)
			assert_almost_eq(l.position.x, -r.position.x, 0.0001)
			assert_almost_eq(l.position.y, r.position.y, 0.0001)
			assert_eq(l.stats.max_health, r.stats.max_health)
			assert_eq(l.stats.max_stamina, r.stats.max_stamina)
			assert_eq(l.stats.move_speed, r.stats.move_speed)
			assert_eq(l.combat.attack.damage, r.combat.attack.damage)
			if i > 0:
				assert_almost_eq(r.position.x - right.fighters[i - 1].position.x, 42.0, 0.0001)
		GameState.reset()


func test_timeout_requires_two_living_bands_even_at_the_deadline() -> void:
	assert_eq(Protocol.outcome(3, 5, false), "")
	assert_eq(Protocol.outcome(3, 5, true), "timeout")
	assert_eq(Protocol.outcome(0, 0, true), "draw")
	assert_eq(Protocol.outcome(0, 4, true), "b")
	assert_eq(Protocol.outcome(2, 0, true), "a")


func test_observer_counts_live_pairs_and_preserves_the_initial_hp_denominator() -> void:
	var band := _spawn_loyal_band()
	var knowledge := band.agents[0].blackboard.gang_knowledge
	assert_true(band.matches_setup(Protocol.LOYAL, knowledge))
	assert_false(band.matches_setup(Protocol.DISOBEDIENT, knowledge))
	assert_false(band.matches_setup(Protocol.LOYAL, null))
	band.sample()
	assert_eq(band.leaders_alive(), 2)
	assert_eq(band.escort_samples, 4)
	assert_almost_eq(band.escort_distance_sum, 252.0, 0.001)
	assert_eq(band.alive_ticks, 6)
	assert_eq(band.hp_percent(), 100.0)
	band.fighters[0].receive_hit(HitData.new(1000.0))
	band.fighters[4].receive_hit(HitData.new(1000.0))
	band.sample()
	assert_eq(band.alive, 4)
	assert_eq(band.alive_ticks, 10)
	assert_eq(band.leaders_alive(), 1)
	assert_eq(band.escort_samples, 5)
	assert_almost_eq(band.escort_distance_sum, 336.0, 0.001)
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


func _level(battle_seed: int) -> MatchLevel:
	var stage := MatchLevel.new()
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	stage.navigation_region = NavigationRegion2D.new()
	stage.add_child(stage.navigation_region)
	add_child_autofree(stage)
	assert_true(stage.prepare_street(battle_seed))
	return stage


func _spawn_loyal_band() -> Band:
	var stage := _level(Protocol.SEED_BASE)
	stage.spawn_enemy(0, Protocol.LOYAL)
	var band := Band.new()
	band.observe(0)
	return band
