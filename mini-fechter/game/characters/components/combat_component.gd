class_name CombatComponent
extends Node
## Melee combat: attacks (windup -> strike -> recovery), guard, guard exit and
## stun, and the rules that decide what a hit does (resolve_hit).
##
## Does not check or spend stamina and does not apply hit outcomes:
## Character coordinates that, so the player and the AI share the same rules.

enum State {
	READY,
	WINDUP,
	RECOVERY,
	## Guard is up: can block hits from the front.
	GUARD,
	## Lowering the guard: no longer blocks, cannot raise guard again until done.
	GUARD_EXIT,
	## Guard was broken: cannot attack or guard until the stun ends.
	STUNNED,
}

## The swing started (windup begins). Visuals can telegraph the attack here.
signal attack_started(attack: AttackData)
## The strike happened. targets may be empty: the attack missed.
signal attack_struck(attack: AttackData, targets: Array[Character])
## Recovery is over, the next attack can start.
signal attack_finished(attack: AttackData)

## Upper bound on bodies returned by one physics query.
const MAX_QUERY_RESULTS := 16
const EPSILON := 0.0001

## The attack used by start_attack().
@export var attack: AttackData
## Physics layers searched for targets. Should be the characters layer.
@export_flags_2d_physics var target_mask: int = 2

var _character: Character = null
var _state: State = State.READY
var _time_left: float = 0.0
## Full length of the current timed state, for progress.
var _state_duration: float = 0.0
## The attack in progress. Kept separately so changing `attack` mid-swing is safe.
var _current_attack: AttackData = null


## Called by the owning Character before any tick().
func setup(character: Character) -> void:
	_character = character
	if attack == null:
		push_error("CombatComponent on '%s' has no AttackData assigned." % character.name)


# === Queries ===

## Idle and ready to act immediately (attack without exit delay, or raise guard).
func is_ready() -> bool:
	return _state == State.READY and attack != null


## Whether start_attack() can begin a swing right now (ready, guarding, or
## already lowering the guard).
func can_start_attack() -> bool:
	if attack == null:
		return false
	return _state == State.READY or _state == State.GUARD or _state == State.GUARD_EXIT


func is_guarding() -> bool:
	return _state == State.GUARD


func is_exiting_guard() -> bool:
	return _state == State.GUARD_EXIT


func is_stunned() -> bool:
	return _state == State.STUNNED


func get_state() -> State:
	return _state


## The attack being performed, or null when not attacking.
func get_current_attack() -> AttackData:
	return _current_attack


## How far the current timed state (windup, recovery, guard exit, stun) has
## progressed, 0..1. 0 in untimed states. Lets visuals animate without keeping
## their own timers.
func get_state_progress() -> float:
	match _state:
		State.WINDUP, State.RECOVERY, State.GUARD_EXIT, State.STUNNED:
			if _state_duration <= 0.0:
				return 1.0
			return clampf(1.0 - _time_left / _state_duration, 0.0, 1.0)
	return 0.0


# === Commands ===

## Starts the windup. From GUARD or GUARD_EXIT the remaining guard-exit time is
## added to windup, so lowering the guard and swinging takes the same time as
## exiting first, without swallowing the attack input.
## Call through Character.try_attack(), which pays the stamina cost first.
func start_attack() -> bool:
	if not can_start_attack():
		return false
	var exit_delay := 0.0
	if _state == State.GUARD:
		exit_delay = _get_guard_exit_time()
	elif _state == State.GUARD_EXIT:
		exit_delay = maxf(_time_left, 0.0)
	_current_attack = attack
	_set_state(State.WINDUP, attack.windup + exit_delay)
	attack_started.emit(attack)
	return true


## Raises the guard. Only possible when ready; returns true if the guard is up.
func start_guard() -> bool:
	if _state == State.GUARD:
		return true
	if _state != State.READY:
		return false
	_set_state(State.GUARD)
	return true


## Lowers the guard into GUARD_EXIT (or straight to READY if guard_exit_time is 0).
func stop_guard() -> void:
	if _state != State.GUARD:
		return
	var exit_time := _get_guard_exit_time()
	if exit_time > 0.0:
		_set_state(State.GUARD_EXIT, exit_time)
	else:
		_set_state(State.READY)


## Interrupts whatever the character is doing (attack, guard) for duration.
func stun(duration: float) -> void:
	_current_attack = null
	if duration > 0.0:
		_set_state(State.STUNNED, duration)
	else:
		_set_state(State.READY)


## Aborts everything without striking, e.g. when the character dies.
func cancel() -> void:
	_current_attack = null
	_set_state(State.READY)


# === Per-frame update (called by Character) ===

func tick(delta: float) -> void:
	if _state == State.READY or _state == State.GUARD:
		return
	_time_left -= delta
	if _time_left > 0.0:
		return
	match _state:
		State.WINDUP:
			_strike()
			# Carry over the overshoot so timing does not drift with frame rate.
			_set_state(State.RECOVERY, _current_attack.recovery, true)
		State.RECOVERY:
			var finished := _current_attack
			cancel()
			attack_finished.emit(finished)
		State.GUARD_EXIT, State.STUNNED:
			_set_state(State.READY)


# === Hit rules (pure, unit-tested) ===

## Decides what a hit does to a defender. No side effects: Character applies
## the returned outcome. All guard, guard break and knockback rules live here.
static func resolve_hit(hit: HitData, is_guarding: bool, facing: Vector2,
		stamina_left: float, stats: CharacterStats) -> HitOutcome:
	var outcome := HitOutcome.new()
	outcome.stamina_max_damage = hit.stamina_max_damage
	var push := hit.direction * hit.knockback * stats.knockback_multiplier

	# The attacker stands opposite to the direction the hit travels in.
	var from_front := is_in_guard_arc(facing, -hit.direction, stats.guard_arc)
	if not is_guarding or not from_front:
		outcome.result = HitOutcome.Result.HIT
		outcome.health_damage = hit.damage
		outcome.knockback = push
	elif stamina_left >= hit.block_stamina_damage:
		outcome.result = HitOutcome.Result.BLOCKED
		outcome.stamina_damage = hit.block_stamina_damage
		outcome.knockback = push * stats.guard_knockback_multiplier
	else:
		outcome.result = HitOutcome.Result.GUARD_BROKEN
		outcome.stamina_damage = stamina_left
		outcome.knockback = push
		outcome.stun = hit.guard_break_stun
	return outcome


## Whether an attacker in direction to_attacker (seen from the defender) meets
## a guard of width guard_arc held towards facing. The one rule for "the guard
## covers this side", shared by hit resolution and the AI.
static func is_in_guard_arc(facing: Vector2, to_attacker: Vector2, guard_arc: float) -> bool:
	return is_in_arc(Vector2.ZERO, facing, to_attacker, guard_arc)


## True if point lies within the sector of width arc centered on facing.
## Distance is not checked here: the physics query already limits it.
static func is_in_arc(origin: Vector2, facing: Vector2, point: Vector2, arc: float) -> bool:
	var to_point := point - origin
	if to_point.length_squared() <= EPSILON:
		return true
	return absf(facing.angle_to(to_point)) <= arc * 0.5


# === Private ===

func _get_guard_exit_time() -> float:
	if _character == null or _character.stats == null:
		return 0.0
	return _character.stats.guard_exit_time


## Enters a state. duration is used by timed states (windup, recovery, guard exit, stun).
## carry_over adds the duration to the time left instead of replacing it.
func _set_state(state: State, duration: float = 0.0, carry_over: bool = false) -> void:
	_state = state
	_state_duration = duration
	_time_left = _time_left + duration if carry_over else duration


## Hits every target in the sector.
func _strike() -> void:
	var targets := _find_targets()
	var origin := _character.global_position
	for target: Character in targets:
		var direction := origin.direction_to(target.global_position)
		target.receive_hit(HitData.from_attack(_current_attack, _character, direction))
	attack_struck.emit(_current_attack, targets)


func _find_targets() -> Array[Character]:
	var targets: Array[Character] = []
	# Outside the tree (unit tests) there is no physics world to query.
	if not _character.is_inside_tree():
		return targets

	var shape := CircleShape2D.new()
	shape.radius = _current_attack.reach
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, _character.global_position)
	query.collision_mask = target_mask
	query.exclude = [_character.get_rid()]

	var space := _character.get_world_2d().direct_space_state
	for result: Dictionary in space.intersect_shape(query, MAX_QUERY_RESULTS):
		var target := result.get("collider") as Character
		if target != null and _can_hit(target):
			targets.append(target)
	return targets


func _can_hit(target: Character) -> bool:
	if not target.is_alive():
		return false
	if not GameState.friendly_fire \
			and not GameState.are_enemies(_character.team_id, target.team_id):
		return false
	return is_in_arc(_character.global_position, _character.facing,
			target.global_position, _current_attack.arc)
