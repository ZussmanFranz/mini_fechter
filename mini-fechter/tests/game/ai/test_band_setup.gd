extends GutTest
## Tests for BandSetup and BandConfig: squad size partitioning, captain
## promotion and stats, stat overrides/randomization, EscortOrder wiring, and
## automatic fallback when a squad leader dies.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const TOLERANCE := 0.001


# === Pure squad partitioning ===

func test_compute_squad_sizes_balances_groups_without_solo_stragglers() -> void:
	assert_eq(BandSetup.compute_squad_sizes(0, 3), PackedInt32Array([]))
	assert_eq(BandSetup.compute_squad_sizes(1, 3), PackedInt32Array([1]))
	assert_eq(BandSetup.compute_squad_sizes(2, 3), PackedInt32Array([2]))
	assert_eq(BandSetup.compute_squad_sizes(3, 3), PackedInt32Array([3]))
	assert_eq(BandSetup.compute_squad_sizes(4, 3), PackedInt32Array([2, 2]))
	assert_eq(BandSetup.compute_squad_sizes(5, 3), PackedInt32Array([3, 2]))
	assert_eq(BandSetup.compute_squad_sizes(6, 3), PackedInt32Array([3, 3]))
	assert_eq(BandSetup.compute_squad_sizes(7, 3), PackedInt32Array([3, 2, 2]))
	assert_eq(BandSetup.compute_squad_sizes(6, 2), PackedInt32Array([2, 2, 2]))
	assert_eq(BandSetup.compute_squad_sizes(3, 2), PackedInt32Array([3]))
	assert_eq(BandSetup.compute_squad_sizes(4, 1), PackedInt32Array([1, 1, 1, 1]))


# === Captain promotion & stat modifiers ===

func test_apply_stats_promotes_captain_and_duplicates_stats_safely() -> void:
	var a := Helpers.spawn(self, Vector2(0, 0), 1, Helpers.FighterScene)
	var b := Helpers.spawn(self, Vector2(40, 0), 1, Helpers.FighterScene)
	var c := Helpers.spawn(self, Vector2(80, 0), 1, Helpers.FighterScene)

	var cap_stats := a.stats.duplicate() as CharacterStats
	cap_stats.comms_range = 777.0
	var config := BandConfig.new()
	config.promote_leader_to_captain = true
	config.captain_stats = cap_stats
	config.stat_overrides = {&"move_speed": 185.0}

	BandSetup.apply_stats([a, b, c], config)
	assert_true(a.is_captain)
	assert_false(b.is_captain)
	assert_false(c.is_captain)
	assert_almost_eq(a.stats.comms_range, 777.0, TOLERANCE)
	assert_ne(a.stats, cap_stats, "captain stats must be duplicated, not shared")
	assert_almost_eq(a.stats.move_speed, 185.0, TOLERANCE)
	assert_almost_eq(b.stats.move_speed, 185.0, TOLERANCE)
	assert_ne(b.stats, c.stats, "modified fighters must not share one stats resource")


func test_stat_ranges_randomize_within_bounds_deterministically() -> void:
	var members: Array[Character] = []
	for i: int in 6:
		members.append(Helpers.spawn(self, Vector2(i * 40.0, 0), 1, Helpers.FighterScene))
	var config := BandConfig.new()
	config.stat_ranges = {&"move_speed": Vector2(100.0, 200.0)}

	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	BandSetup.apply_stats(members, config, rng)

	var speeds: Array[float] = []
	for m in members:
		assert_between(m.stats.move_speed, 100.0, 200.0)
		speeds.append(m.stats.move_speed)
	assert_gt(speeds.max() - speeds.min(), 1.0, "randomized speeds should vary across members")


# === Squad assignment & leader death ===

func test_assign_squads_leaves_leaders_free_and_assigns_escorts() -> void:
	var members: Array[Character] = []
	for i: int in 6:
		members.append(Helpers.spawn(self, Vector2(i * 40.0, 0), 1, Helpers.FighterScene))

	var squads := BandSetup.assign_squads(members, 3)
	assert_eq(squads.size(), 2)
	assert_eq(squads[0].size(), 3)
	assert_eq(squads[1].size(), 3)

	var leader0 := members[0]
	var leader1 := members[3]
	assert_null((leader0.get_controller() as AIController).get_order(), "squad 1 leader patrols freely")
	assert_null((leader1.get_controller() as AIController).get_order(), "squad 2 leader patrols freely")

	for idx: int in [1, 2]:
		var order := (members[idx].get_controller() as AIController).get_order() as EscortOrder
		assert_not_null(order)
		assert_eq(order.vip, leader0)
	for idx: int in [4, 5]:
		var order := (members[idx].get_controller() as AIController).get_order() as EscortOrder
		assert_not_null(order)
		assert_eq(order.vip, leader1)


func test_escorts_become_free_automatically_when_squad_leader_dies() -> void:
	var leader := Helpers.spawn(self, Vector2(0, 0), 1, Helpers.FighterScene)
	var escort := Helpers.spawn(self, Vector2(40, 0), 1, Helpers.FighterScene)
	BandSetup.assign_squads([leader, escort], 2)
	var escort_ai := escort.get_controller() as AIController
	assert_true(escort_ai.get_order() is EscortOrder)

	leader.receive_hit(HitData.new(99999.0))
	OrderSensor.new().sense(escort_ai.agent, WorldState.new())
	assert_null(escort_ai.get_order(), "dead leader invalidates and clears escort order")
