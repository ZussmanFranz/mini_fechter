extends GutTest
## Tests for HitData: building a hit from an attack.

const TOLERANCE := 0.001


func test_from_attack_copies_target_side_values() -> void:
	var attack := AttackData.new()
	attack.damage = 40.0
	attack.stamina_max_damage = 3.0
	attack.block_stamina_damage = 30.0
	attack.guard_break_stun = 1.2
	var hit := HitData.from_attack(attack, null, Vector2.RIGHT)
	assert_almost_eq(hit.damage, 40.0, TOLERANCE)
	assert_almost_eq(hit.stamina_max_damage, 3.0, TOLERANCE)
	assert_almost_eq(hit.block_stamina_damage, 30.0, TOLERANCE)
	assert_almost_eq(hit.guard_break_stun, 1.2, TOLERANCE)
	assert_eq(hit.direction, Vector2.RIGHT)
