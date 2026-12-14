class_name BandSetup
extends RefCounted
## Configures a band of characters from a BandConfig: promotes the captain,
## duplicates and modifies CharacterStats (fixed overrides or RNG ranges), and
## splits the band into leader + escort squads via standard EscortOrders.
##
## Stateless and usable both at spawn time (WalkableLevel) and on already
## spawned bands in test scenarios (e.g. cowardly band vs. brave band).


## Applies stats/captain setup and, if enabled, splits the band into squads.
## Returns the resulting squads (each squad's index 0 is its leader).
static func configure(members: Array[Character], config: BandConfig,
		rng: RandomNumberGenerator = null) -> Array[Array]:
	if config == null:
		return []
	apply_stats(members, config, rng)
	if config.form_squads:
		return assign_squads(members, config.squad_size)
	return []


## Promotes member 0 to captain (if enabled) and applies base stats, fixed
## stat_overrides and randomized stat_ranges to every member's duplicated stats.
## Safe to call both before add_child() (recommended when changing max_health /
## sight_range) and after add_child() (for dynamic stats like speed / bravery).
static func apply_stats(members: Array[Character], config: BandConfig,
		rng: RandomNumberGenerator = null) -> void:
	if config == null or members.is_empty():
		return
	var has_modifiers := not config.stat_overrides.is_empty() or not config.stat_ranges.is_empty()
	var local_rng := rng
	if local_rng == null and not config.stat_ranges.is_empty():
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	for i: int in members.size():
		var member := members[i]
		if not is_instance_valid(member):
			continue
		member.color_index = config.color_index
		var is_leader := i == 0 and config.promote_leader_to_captain
		if is_leader:
			member.is_captain = true

		var base_stats: CharacterStats = null
		if is_leader and config.captain_stats != null:
			base_stats = config.captain_stats
		elif not is_leader and config.fighter_stats != null:
			base_stats = config.fighter_stats

		if base_stats != null:
			member.stats = base_stats.duplicate() as CharacterStats
		elif has_modifiers and member.stats != null:
			member.stats = member.stats.duplicate() as CharacterStats

		if member.stats == null or not has_modifiers:
			continue
		for prop: StringName in config.stat_overrides:
			_apply_numeric_property(member.stats, prop, config.stat_overrides[prop])
		for prop: StringName in config.stat_ranges:
			var bounds := config.stat_ranges[prop]
			var lo := minf(bounds.x, bounds.y)
			var hi := maxf(bounds.x, bounds.y)
			_apply_numeric_property(member.stats, prop, local_rng.randf_range(lo, hi))


## Splits living members into squads of roughly `target_size`. Each squad's
## leader has their order cleared (so they patrol freely); followers with an
## AIController receive EscortOrder on their squad leader.
static func assign_squads(members: Array[Character], target_size: int) -> Array[Array]:
	var active: Array[Character] = []
	for member in members:
		if not is_instance_valid(member):
			continue
		if member.is_inside_tree() and not member.is_alive():
			continue
		active.append(member)

	var sizes := compute_squad_sizes(active.size(), target_size)
	var squads: Array[Array] = []
	var cursor := 0
	for size: int in sizes:
		var squad: Array[Character] = []
		var leader := active[cursor]
		squad.append(leader)
		var leader_ai := leader.get_controller() as AIController
		if leader_ai != null:
			leader_ai.clear_order()
		for offset: int in range(1, size):
			var follower := active[cursor + offset]
			squad.append(follower)
			var follower_ai := follower.get_controller() as AIController
			if follower_ai != null:
				follower_ai.set_order(EscortOrder.new(leader))
		squads.append(squad)
		cursor += size
	return squads


# === Pure rules (unit-tested) ===

## Divides `total` fighters into balanced squads near `target_size`, avoiding
## solo stragglers whenever total >= 2 and target_size >= 2. Earlier squads
## receive any remainder (so the captain's squad is never the smallest).
static func compute_squad_sizes(total: int, target_size: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	if total <= 0:
		return result
	var target := maxi(target_size, 1)
	if target == 1:
		result.resize(total)
		result.fill(1)
		return result
	if total <= target:
		result.append(total)
		return result

	var max_pairs := maxi(1, floori(float(total) * 0.5))
	var squad_count := maxi(1, mini(max_pairs, ceili(float(total) / float(target))))
	var base_size := floori(float(total) / float(squad_count))
	var remainder := total - base_size * squad_count
	for i: int in squad_count:
		result.append(base_size + (1 if i < remainder else 0))
	return result


# === Private ===

static func _apply_numeric_property(stats: CharacterStats, prop: StringName,
		value: float) -> void:
	var current: Variant = stats.get(prop)
	if current == null:
		push_warning("BandSetup: unknown CharacterStats property '%s'." % prop)
		return
	if current is int:
		stats.set(prop, roundi(value))
	elif current is float:
		stats.set(prop, value)
	else:
		push_warning("BandSetup: CharacterStats property '%s' is not numeric." % prop)
