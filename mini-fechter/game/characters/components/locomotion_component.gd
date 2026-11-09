class_name LocomotionComponent
extends Node
## Moves the owning Character's body and turns its facing.
##
## The only place that writes Character.velocity, calls move_and_slide()
## and changes Character.facing. Controllers (player or AI) only set intent:
## where to move and where to look. Character calls tick() every physics frame,
## right after the controller.
##
## The movement math lives in static functions so it can be unit-tested
## without a scene.

## Length below which a vector counts as zero.
const EPSILON := 0.0001

## Multiplier for move_speed from temporary effects (wounds, morale, terrain).
## Base stats stay untouched. 1.0 = normal speed.
var speed_multiplier: float = 1.0

var _character: Character = null
var _move_direction: Vector2 = Vector2.ZERO
var _look_target: Vector2 = Vector2.ZERO
var _has_look_target: bool = false


## Called by the owning Character before any tick().
func setup(character: Character) -> void:
	_character = character


# === Intent (called by controllers) ===

## Direction to move in. Length 1 = full speed; shorter vectors (analog sticks,
## careful steps) move slower. Longer vectors are clamped to length 1.
func set_move_direction(direction: Vector2) -> void:
	_move_direction = direction.limit_length(1.0)


## World position to turn towards, e.g. the mouse cursor or an enemy.
func set_look_target(world_position: Vector2) -> void:
	_look_target = world_position
	_has_look_target = true


## Stop aiming at a point: the character will face its movement direction.
func clear_look_target() -> void:
	_has_look_target = false


## Drop all movement intent. The character slows down using friction.
func stop() -> void:
	_move_direction = Vector2.ZERO


func get_move_direction() -> Vector2:
	return _move_direction


# === Per-frame update (called by Character) ===

func tick(delta: float) -> void:
	var stats := _character.stats
	if stats == null:
		return

	var target_velocity := _move_direction * stats.move_speed * speed_multiplier
	_character.velocity = approach_velocity(
			_character.velocity, target_velocity, stats.acceleration, stats.friction, delta)
	_character.move_and_slide()

	var desired_facing := _get_desired_facing()
	if desired_facing != Vector2.ZERO:
		_character.facing = rotate_toward_direction(
				_character.facing, desired_facing, stats.turn_speed * delta)


# === Pure math (unit-tested) ===

## Moves current velocity towards target velocity by at most rate * delta.
## Uses acceleration while there is a target, friction while stopping.
static func approach_velocity(current: Vector2, target: Vector2,
		acceleration: float, friction: float, delta: float) -> Vector2:
	var rate := acceleration if target.length_squared() > EPSILON else friction
	return current.move_toward(target, rate * delta)


## Turns a normalized direction towards another normalized direction by at most
## max_angle radians, along the shortest way. Result is normalized.
static func rotate_toward_direction(current: Vector2, target: Vector2,
		max_angle: float) -> Vector2:
	var angle := current.angle_to(target)
	return current.rotated(clampf(angle, -max_angle, max_angle)).normalized()


# === Private ===

## Where the character wants to look: the look target if set, otherwise
## the movement direction. ZERO means "keep the current facing".
func _get_desired_facing() -> Vector2:
	var direction := Vector2.ZERO
	if _has_look_target:
		direction = _look_target - _character.global_position
	elif _character.velocity.length_squared() > EPSILON:
		direction = _character.velocity
	if direction.length_squared() <= EPSILON:
		return Vector2.ZERO
	return direction.normalized()
