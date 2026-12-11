class_name FollowCamera
extends Camera2D
## Level-owned camera that smoothly follows a target with mouse look-ahead and
## scroll-wheel zoom. Survives the target's death and stays responsive during
## the tactical pause (zoom now, free pan in stage 5B).

## Node to follow (usually the captain). Null keeps the camera where it is.
@export var target: Node2D = null
## Share of the cursor offset from the screen center added to the camera target.
@export_range(0.0, 1.0, 0.05) var mouse_lookahead: float = 0.15
## Cap on the mouse look-ahead distance in world pixels.
@export_range(0.0, 400.0, 5.0, "suffix:px") var max_lookahead: float = 120.0
## Exponential smoothing rate for following the target.
@export_range(1.0, 30.0, 0.5) var follow_speed: float = 10.0

@export_group("Zoom")
@export_range(0.2, 3.0, 0.05) var min_zoom: float = 0.5
@export_range(0.2, 3.0, 0.05) var max_zoom: float = 2.0
## Multiplicative step per mouse wheel notch.
@export_range(0.05, 0.5, 0.05) var zoom_step: float = 0.15
## Exponential smoothing rate for zoom changes.
@export_range(1.0, 30.0, 0.5) var zoom_speed: float = 12.0

var _target_zoom: float = 1.0


func _ready() -> void:
	# Keeps zoom working during the tactical pause.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_target_zoom = clampf(zoom.x, min_zoom, max_zoom)
	zoom = Vector2.ONE * _target_zoom
	snap_to_target()


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	if button.button_index == MOUSE_BUTTON_WHEEL_UP:
		set_zoom_level(step_zoom(_target_zoom, 1, zoom_step, min_zoom, max_zoom))
		get_viewport().set_input_as_handled()
	elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		set_zoom_level(step_zoom(_target_zoom, -1, zoom_step, min_zoom, max_zoom))
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var zoom_weight := 1.0 - exp(-zoom_speed * delta)
	zoom = zoom.lerp(Vector2.ONE * _target_zoom, zoom_weight)
	# Stand still while paused so clicking UI or fighters does not drift the view.
	if get_tree().paused or not is_instance_valid(target):
		return
	var desired := _get_desired_position()
	var follow_weight := 1.0 - exp(-follow_speed * delta)
	global_position = global_position.lerp(desired, follow_weight)


# === Commands ===

## Constrains camera scrolling to the level bounds plus an outer margin.
func set_bounds(world_bounds: Rect2, margin: float = 64.0) -> void:
	var padded := world_bounds.grow(margin)
	limit_left = floori(padded.position.x)
	limit_top = floori(padded.position.y)
	limit_right = ceili(padded.end.x)
	limit_bottom = ceili(padded.end.y)


## Jumps straight to the target without smoothing (use right after spawning).
func snap_to_target() -> void:
	if is_instance_valid(target):
		global_position = target.global_position


## Sets the desired zoom level, clamped to [min_zoom, max_zoom].
func set_zoom_level(value: float, instant: bool = false) -> void:
	_target_zoom = clampf(value, min_zoom, max_zoom)
	if instant:
		zoom = Vector2.ONE * _target_zoom


# === Pure math (unit-tested) ===

## Look-ahead offset in world coordinates, computed from the screen-space mouse
## offset to avoid feedback loops with camera movement.
static func compute_lookahead(mouse_screen_offset: Vector2, current_zoom: float,
		factor: float, max_distance: float) -> Vector2:
	if current_zoom <= 0.0 or factor <= 0.0 or max_distance <= 0.0:
		return Vector2.ZERO
	var world_offset := (mouse_screen_offset / current_zoom) * factor
	return world_offset.limit_length(max_distance)


## Steps zoom in (direction > 0) or out (direction < 0), clamped to limits.
static func step_zoom(current: float, direction: int, step: float,
		low: float, high: float) -> float:
	if direction > 0:
		return clampf(current * (1.0 + step), low, high)
	if direction < 0:
		return clampf(current / (1.0 + step), low, high)
	return clampf(current, low, high)


# === Private ===

func _get_desired_position() -> Vector2:
	var screen_offset := get_viewport().get_mouse_position() - get_viewport_rect().size * 0.5
	var offset := compute_lookahead(screen_offset, zoom.x, mouse_lookahead, max_lookahead)
	return target.global_position + offset
