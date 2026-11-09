extends GutTest
## Tests for CombatComponent.resolve_hit(): clean hits, blocks, guard breaks,
## the guard sector and knockback.
## The defender faces RIGHT. A hit from the front travels LEFT (the attacker
## stands to the right); a hit from behind travels RIGHT.

const TOLERANCE := 0.001
const FACING := Vector2.RIGHT
const FROM_FRONT := Vector2.LEFT
const FROM_BEHIND := Vector2.RIGHT

var _stats: CharacterStats


func before_each() -> void:
	_stats = CharacterStats.new()
	_stats.guard_arc = deg_to_rad(120.0)
	_stats.knockback_multiplier = 1.0
	_stats.guard_knockback_multiplier = 0.4


func _make_hit(direction: Vector2) -> HitData:
	var hit := HitData.new(40.0, null, direction)
	hit.stamina_max_damage = 3.0
	hit.block_stamina_damage = 25.0
	hit.guard_break_stun = 0.8
	hit.knockback = 250.0
	return hit


func _resolve(direction: Vector2, guarding: bool, stamina_left: float) -> HitOutcome:
	return CombatComponent.resolve_hit(_make_hit(direction), guarding, FACING, stamina_left, _stats)


# === Clean hits ===

func test_unguarded_hit_deals_full_damage_and_knockback() -> void:
	var outcome := _resolve(FROM_FRONT, false, 100.0)
	assert_eq(outcome.result, HitOutcome.Result.HIT)
	assert_almost_eq(outcome.health_damage, 40.0, TOLERANCE)
	assert_almost_eq(outcome.stamina_damage, 0.0, TOLERANCE)
	assert_almost_eq(outcome.knockback.x, -250.0, TOLERANCE)


func test_guard_does_not_cover_the_back() -> void:
	var outcome := _resolve(FROM_BEHIND, true, 100.0)
	assert_eq(outcome.result, HitOutcome.Result.HIT)
	assert_almost_eq(outcome.health_damage, 40.0, TOLERANCE)


func test_hit_just_outside_guard_arc_is_not_blocked() -> void:
	# Attacker 70 degrees off the facing; the guard covers 60 to each side.
	var attacker_side := Vector2.RIGHT.rotated(deg_to_rad(70.0))
	var outcome := _resolve(-attacker_side, true, 100.0)
	assert_eq(outcome.result, HitOutcome.Result.HIT)


# === Blocks ===

func test_guard_blocks_hit_from_the_front() -> void:
	var outcome := _resolve(FROM_FRONT, true, 100.0)
	assert_eq(outcome.result, HitOutcome.Result.BLOCKED)
	assert_almost_eq(outcome.health_damage, 0.0, TOLERANCE)
	assert_almost_eq(outcome.stamina_damage, 25.0, TOLERANCE)
	assert_almost_eq(outcome.stun, 0.0, TOLERANCE)


func test_guard_blocks_inside_arc_edge() -> void:
	var attacker_side := Vector2.RIGHT.rotated(deg_to_rad(50.0))
	var outcome := _resolve(-attacker_side, true, 100.0)
	assert_eq(outcome.result, HitOutcome.Result.BLOCKED)


func test_exact_stamina_is_enough_to_block() -> void:
	var outcome := _resolve(FROM_FRONT, true, 25.0)
	assert_eq(outcome.result, HitOutcome.Result.BLOCKED)


func test_blocked_hit_pushes_less() -> void:
	var outcome := _resolve(FROM_FRONT, true, 100.0)
	assert_almost_eq(outcome.knockback.x, -100.0, TOLERANCE)  # 250 * 0.4


# === Guard breaks ===

func test_guard_breaks_without_enough_stamina() -> void:
	var outcome := _resolve(FROM_FRONT, true, 10.0)
	assert_eq(outcome.result, HitOutcome.Result.GUARD_BROKEN)
	assert_almost_eq(outcome.health_damage, 0.0, TOLERANCE)
	assert_almost_eq(outcome.stamina_damage, 10.0, TOLERANCE)
	assert_almost_eq(outcome.stun, 0.8, TOLERANCE)
	assert_almost_eq(outcome.knockback.x, -250.0, TOLERANCE)


# === Applies to every outcome ===

func test_max_stamina_damage_on_clean_hit() -> void:
	assert_almost_eq(_resolve(FROM_FRONT, false, 100.0).stamina_max_damage, 3.0, TOLERANCE)


func test_max_stamina_damage_on_blocked_hit() -> void:
	assert_almost_eq(_resolve(FROM_FRONT, true, 100.0).stamina_max_damage, 3.0, TOLERANCE)


func test_heavy_character_is_pushed_less() -> void:
	_stats.knockback_multiplier = 0.5
	var outcome := _resolve(FROM_FRONT, false, 100.0)
	assert_almost_eq(outcome.knockback.x, -125.0, TOLERANCE)
