class_name CombatComponent
extends Node
## Melee attacks: windup -> strike -> recovery.
##
## Does not check or spend stamina: Character.try_attack() does that and then
## calls start_attack(). At the strike the component finds targets in a sector
## in front of the character and passes each one a HitData.

enum State { READY, WINDUP, RECOVERY }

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
## The attack in progress. Kept separately so changing `attack` mid-swing is safe.
var _current_attack: AttackData = null


## Called by the owning Character before any tick().
func setup(character: Character) -> void:
	_character = character
	if attack == null:
		push_error("CombatComponent on '%s' has no AttackData assigned." % character.name)


# === Queries ===

func is_ready() -> bool:
	return _state == State.READY and attack != null


func get_state() -> State:
	return _state


## The attack being performed, or null when ready.
func get_current_attack() -> AttackData:
	return _current_attack


## How far the current state (windup or recovery) has progressed, 0..1.
## 0 when ready. Lets visuals animate without keeping their own timers.
func get_state_progress() -> float:
	match _state:
		State.WINDUP:
			return _get_progress(_current_attack.windup)
		State.RECOVERY:
			return _get_progress(_current_attack.recovery)
	return 0.0


# === Commands ===

## Starts the windup. Returns false if an attack is already in progress.
## Call through Character.try_attack(), which pays the stamina cost first.
func start_attack() -> bool:
	if not is_ready():
		return false
	_current_attack = attack
	_state = State.WINDUP
	_time_left = attack.windup
	attack_started.emit(attack)
	return true


## Aborts the attack without striking, e.g. when the character dies.
func cancel() -> void:
	_state = State.READY
	_time_left = 0.0
	_current_attack = null


# === Per-frame update (called by Character) ===

func tick(delta: float) -> void:
	if _state == State.READY:
		return
	_time_left -= delta
	if _time_left > 0.0:
		return
	match _state:
		State.WINDUP:
			_strike()
			_state = State.RECOVERY
			# Carry over the overshoot so timing does not drift with frame rate.
			_time_left += _current_attack.recovery
		State.RECOVERY:
			var finished := _current_attack
			cancel()
			attack_finished.emit(finished)


# === Pure math (unit-tested) ===

## True if point lies within the sector of width arc centered on facing.
## Distance is not checked here: the physics query already limits it.
static func is_in_arc(origin: Vector2, facing: Vector2, point: Vector2, arc: float) -> bool:
	var to_point := point - origin
	if to_point.length_squared() <= EPSILON:
		return true
	return absf(facing.angle_to(to_point)) <= arc * 0.5


# === Private ===

func _get_progress(duration: float) -> float:
	if duration <= 0.0:
		return 1.0
	return clampf(1.0 - _time_left / duration, 0.0, 1.0)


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
