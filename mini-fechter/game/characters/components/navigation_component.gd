class_name NavigationComponent
extends Node
## Finds the way to a target point and turns it into a movement direction.
##
## Path finding and avoidance are done by NavigationAgent2D. This component only
## glues the agent's output to our movement model:
## - converts the next path point into a direction;
## - with avoidance on, sends the desired velocity to the agent and keeps the
##   safe velocity it reports back through velocity_computed;
## - keeps the agent's max_speed in sync with the character's stats;
## - tracks physical stall time while moving so actions can react to jams.
##
## It does not move the body. A controller (or a GOAP action) reads
## get_move_direction() and passes it to LocomotionComponent.

signal target_reached

## Distance the character must move from its stall anchor to prove progress.
const STALL_MOVE_STEP := 16.0
## Target shift larger than this counts as a new destination and resets stall
## tracking; smaller shifts (periodic repaths) preserve the accumulated timer.
const TARGET_SHIFT_RESET := 24.0

## Does path finding and avoidance. Must be a direct child of the Character:
## the agent takes its position from its parent Node2D.
@export var agent: NavigationAgent2D

var _character: Character = null
var _move_direction: Vector2 = Vector2.ZERO
var _is_moving: bool = false
var _target_position: Vector2 = Vector2.INF
var _stall_anchor: Vector2 = Vector2.INF
var _stall_time: float = 0.0


## Called by the owning Character before any tick().
func setup(character: Character) -> void:
	_character = character
	reset_stall()
	if agent == null:
		push_error("NavigationComponent on '%s' has no NavigationAgent2D assigned."
				% character.name)
		return
	agent.velocity_computed.connect(_on_agent_velocity_computed)


# === Commands ===

## Start walking to a world position. Replaces the previous target.
## Periodic repaths within TARGET_SHIFT_RESET preserve stall tracking.
func move_to(world_position: Vector2) -> void:
	if agent == null:
		return
	var shifted := not _is_moving or not _target_position.is_finite() \
			or _target_position.distance_to(world_position) > TARGET_SHIFT_RESET
	_target_position = world_position
	agent.target_position = world_position
	_is_moving = true
	if shifted:
		reset_stall()


## Drop the current target. The character slows down and stays.
func stop() -> void:
	if not _is_moving:
		return
	_is_moving = false
	_target_position = Vector2.INF
	_move_direction = Vector2.ZERO
	reset_stall()
	if agent != null and agent.avoidance_enabled:
		# Tell the other agents we are no longer moving.
		agent.velocity = Vector2.ZERO


## Resets stall tracking to the character's current position.
func reset_stall() -> void:
	_stall_anchor = _character.global_position if _character != null else Vector2.INF
	_stall_time = 0.0


## Stops for good: drops the target and leaves avoidance, so other agents no
## longer steer around this character (e.g. a corpse they can walk over).
func deactivate() -> void:
	stop()
	if agent != null:
		agent.avoidance_enabled = false


# === Queries ===

## True when there is no target or it has been reached.
func is_finished() -> bool:
	return not _is_moving


## Direction to move in this frame, length 0..1. Shorter than 1 when avoidance
## asks to slow down. ZERO when there is nowhere to go.
func get_move_direction() -> Vector2:
	return _move_direction


## Seconds spent moving without leaving a STALL_MOVE_STEP radius around the
## stall anchor. Always 0 when not moving.
func get_stall_time() -> float:
	return _stall_time if _is_moving else 0.0


## True when moving and physically stalled for at least `timeout` seconds.
func is_stalled(timeout: float) -> bool:
	return _is_moving and _stall_time >= timeout


## The point of the navigation mesh closest to world_position: where a
## character can actually stand. Returns world_position unchanged while the
## navigation map is not ready or has no walkable polygons.
func get_closest_point(world_position: Vector2) -> Vector2:
	if agent == null:
		return world_position
	var map := agent.get_navigation_map()
	if not map.is_valid() or NavigationServer2D.map_get_iteration_id(map) == 0:
		return world_position
	if not NavigationServer2D.map_get_closest_point_owner(map, world_position).is_valid():
		return world_position
	return NavigationServer2D.map_get_closest_point(map, world_position)


# === Per-frame update (called by Character) ===

func tick(delta: float) -> void:
	if agent == null or not _is_moving:
		return
	if agent.is_navigation_finished():
		stop()
		target_reached.emit()
		return

	_update_stall(delta)

	# Read every frame, not cached: stats may be replaced at runtime.
	# TODO: include temporary speed effects (wounds, morale) once they exist.
	if _character.stats != null:
		agent.max_speed = _character.stats.move_speed

	var desired := _character.global_position.direction_to(agent.get_next_path_position())
	if agent.avoidance_enabled:
		# The safe velocity comes back through velocity_computed.
		agent.velocity = desired * agent.max_speed
	else:
		_move_direction = desired


# === Private ===

func _update_stall(delta: float) -> void:
	if _character == null:
		return
	var pos := _character.global_position
	if not _stall_anchor.is_finite() or pos.distance_to(_stall_anchor) >= STALL_MOVE_STEP:
		_stall_anchor = pos
		_stall_time = 0.0
	else:
		_stall_time += delta


# === Signal handlers ===

func _on_agent_velocity_computed(safe_velocity: Vector2) -> void:
	if not _is_moving or agent.max_speed <= 0.0:
		_move_direction = Vector2.ZERO
		return
	_move_direction = (safe_velocity / agent.max_speed).limit_length(1.0)
