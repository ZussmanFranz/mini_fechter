class_name NavigationComponent
extends Node
## Finds the way to a target point and turns it into a movement direction.
##
## Path finding and avoidance are done by NavigationAgent2D. This component only
## glues the agent's output to our movement model:
## - converts the next path point into a direction;
## - with avoidance on, sends the desired velocity to the agent and keeps the
##   safe velocity it reports back through velocity_computed;
## - keeps the agent's max_speed in sync with the character's stats.
##
## It does not move the body. A controller (or later a GOAP action) reads
## get_move_direction() and passes it to LocomotionComponent.

signal target_reached

## Does path finding and avoidance. Must be a direct child of the Character:
## the agent takes its position from its parent Node2D.
@export var agent: NavigationAgent2D

var _character: Character = null
var _move_direction: Vector2 = Vector2.ZERO
var _is_moving: bool = false


## Called by the owning Character before any tick().
func setup(character: Character) -> void:
	_character = character
	if agent == null:
		push_error("NavigationComponent on '%s' has no NavigationAgent2D assigned."
				% character.name)
		return
	agent.velocity_computed.connect(_on_agent_velocity_computed)


# === Commands ===

## Start walking to a world position. Replaces the previous target.
## TODO: a target given on the very first physics frame (e.g. right after spawn)
## may get an empty path, because the navigation map is not synced yet.
func move_to(world_position: Vector2) -> void:
	if agent == null:
		return
	agent.target_position = world_position
	_is_moving = true


## Drop the current target. The character slows down and stays.
func stop() -> void:
	if not _is_moving:
		return
	_is_moving = false
	_move_direction = Vector2.ZERO
	if agent != null and agent.avoidance_enabled:
		# Tell the other agents we are no longer moving.
		agent.velocity = Vector2.ZERO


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

func tick(_delta: float) -> void:
	if agent == null or not _is_moving:
		return
	if agent.is_navigation_finished():
		stop()
		target_reached.emit()
		return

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


# === Signal handlers ===

func _on_agent_velocity_computed(safe_velocity: Vector2) -> void:
	if not _is_moving or agent.max_speed <= 0.0:
		_move_direction = Vector2.ZERO
		return
	_move_direction = (safe_velocity / agent.max_speed).limit_length(1.0)
