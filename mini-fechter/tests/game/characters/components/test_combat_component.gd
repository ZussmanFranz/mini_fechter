extends GutTest
## Tests for CombatComponent: the attack state machine and the hit sector.
## The character is not in the tree, so strikes find no targets; targeting
## math is tested through the static is_in_arc().

const TOLERANCE := 0.001

var _combat: CombatComponent


func before_each() -> void:
	var attack := AttackData.new()
	attack.windup = 0.3
	attack.recovery = 0.4
	var character: Character = autofree(Character.new())
	_combat = autofree(CombatComponent.new())
	_combat.attack = attack
	_combat.setup(character)


# === State machine ===

func test_starts_ready() -> void:
	assert_true(_combat.is_ready())


func test_start_attack_enters_windup() -> void:
	watch_signals(_combat)
	assert_true(_combat.start_attack())
	assert_eq(_combat.get_state(), CombatComponent.State.WINDUP)
	assert_signal_emitted(_combat, "attack_started")


func test_cannot_start_while_attacking() -> void:
	_combat.start_attack()
	assert_false(_combat.start_attack())


func test_strikes_after_windup() -> void:
	_combat.start_attack()
	watch_signals(_combat)
	_combat.tick(0.29)
	assert_signal_not_emitted(_combat, "attack_struck")
	_combat.tick(0.02)  # not 0.01: float rounding could leave a tiny positive remainder
	assert_signal_emitted(_combat, "attack_struck")
	assert_eq(_combat.get_state(), CombatComponent.State.RECOVERY)


func test_ready_again_after_recovery() -> void:
	_combat.start_attack()
	_combat.tick(0.3)
	watch_signals(_combat)
	_combat.tick(0.4)
	assert_true(_combat.is_ready())
	assert_signal_emitted(_combat, "attack_finished")


func test_cancel_aborts_without_strike() -> void:
	_combat.start_attack()
	watch_signals(_combat)
	_combat.cancel()
	_combat.tick(1.0)
	assert_true(_combat.is_ready())
	assert_signal_not_emitted(_combat, "attack_struck")


func test_progress_is_zero_when_ready() -> void:
	assert_almost_eq(_combat.get_state_progress(), 0.0, TOLERANCE)


func test_progress_follows_windup() -> void:
	_combat.start_attack()
	_combat.tick(0.15)  # half of 0.3
	assert_almost_eq(_combat.get_state_progress(), 0.5, TOLERANCE)


func test_not_ready_without_attack_data() -> void:
	_combat.attack = null
	assert_false(_combat.is_ready())
	assert_false(_combat.start_attack())


# === is_in_arc ===

func test_point_straight_ahead_is_in_arc() -> void:
	assert_true(CombatComponent.is_in_arc(
			Vector2.ZERO, Vector2.RIGHT, Vector2(30.0, 0.0), deg_to_rad(90.0)))


func test_point_at_arc_edge_is_in_arc() -> void:
	var edge := Vector2.RIGHT.rotated(deg_to_rad(44.0)) * 30.0
	assert_true(CombatComponent.is_in_arc(Vector2.ZERO, Vector2.RIGHT, edge, deg_to_rad(90.0)))


func test_point_outside_arc_is_not_in_arc() -> void:
	var outside := Vector2.RIGHT.rotated(deg_to_rad(50.0)) * 30.0
	assert_false(CombatComponent.is_in_arc(
			Vector2.ZERO, Vector2.RIGHT, outside, deg_to_rad(90.0)))


func test_point_behind_is_not_in_arc() -> void:
	assert_false(CombatComponent.is_in_arc(
			Vector2.ZERO, Vector2.RIGHT, Vector2(-30.0, 0.0), deg_to_rad(90.0)))


func test_overlapping_point_counts_as_in_arc() -> void:
	assert_true(CombatComponent.is_in_arc(
			Vector2.ZERO, Vector2.RIGHT, Vector2.ZERO, deg_to_rad(10.0)))


# === Guard ===

func test_guard_rises_when_ready() -> void:
	assert_true(_combat.start_guard())
	assert_true(_combat.is_guarding())


func test_cannot_attack_while_guarding() -> void:
	_combat.start_guard()
	assert_false(_combat.is_ready())
	assert_false(_combat.start_attack())


func test_cannot_guard_during_attack() -> void:
	_combat.start_attack()
	assert_false(_combat.start_guard())
	assert_false(_combat.is_guarding())


func test_stop_guard_returns_to_ready() -> void:
	_combat.start_guard()
	_combat.stop_guard()
	assert_true(_combat.is_ready())


# === Stun ===

func test_stun_interrupts_attack_without_strike() -> void:
	_combat.start_attack()
	watch_signals(_combat)
	_combat.stun(0.8)
	_combat.tick(0.5)
	assert_true(_combat.is_stunned())
	assert_signal_not_emitted(_combat, "attack_struck")


func test_stun_drops_guard() -> void:
	_combat.start_guard()
	_combat.stun(0.8)
	assert_false(_combat.is_guarding())
	assert_false(_combat.start_guard())


func test_stun_ends_after_duration() -> void:
	_combat.stun(0.8)
	_combat.tick(0.4)
	assert_almost_eq(_combat.get_state_progress(), 0.5, TOLERANCE)
	_combat.tick(0.5)
	assert_true(_combat.is_ready())
