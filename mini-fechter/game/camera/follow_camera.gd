class_name FollowCamera
extends Camera2D
## Follows `target` smoothly with cursor look-ahead and wheel zoom, and unlocks
## free panning (WASD / Arrow keys or middle-mouse drag) during tactical pause
## or while the captain is dead. Smoothly glides back when unpaused or when the
## captain revives.

const RETURN_SNAP_DISTANCE := 1.0

@export var target: Node2D = null
@export_range(1.0, 30.0, 0.5) var follow_speed: float = 10.0
@export_range(1.0, 20.0, 0.5) var return_speed: float = 6.0

@export_group("Look-Ahead & Zoom")
@export_range(0.0, 1.0, 0.05) var lookahead_factor: float = 0.2
@export_range(0.0, 400.0, 10.0, "suffix:px") var lookahead_max_distance: float = 120.0
@export_range(0.05, 0.5, 0.05) var zoom_step: float = 0.2
@export_range(0.25, 1.0, 0.05) var min_zoom: float = 0.5
@export_range(1.0, 4.0, 0.1) var max_zoom: float = 2.0

@export_group("Free Pan")
@export_range(100.0, 1500.0, 25.0, "suffix:px/s") var free_pan_speed: float = 550.0
@export var allow_middle_drag: bool = true

var _bounds: Rect2 = Rect2()
var _has_bounds: bool = false
var _tactical_pause_active: bool = false
var _was_free_panning: bool = false
var _returning_to_target: bool = false
var _last_usec: int = 0

var _mmb_dragging: bool = false
var _last_mouse_screen: Vector2 = Vector2.ZERO


func _ready() -> void:
	_last_usec = Time.get_ticks_usec()


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.pressed:
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_apply_zoom_step(1)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_apply_zoom_step(-1)
			get_viewport().set_input_as_handled()
			return

	if not allow_middle_drag:
		return
	if mb.button_index == MOUSE_BUTTON_MIDDLE:
		if mb.pressed and can_free_pan():
			_mmb_dragging = true
			_last_mouse_screen = mb.position
			get_viewport().set_input_as_handled()
		elif not mb.pressed and _mmb_dragging:
			_mmb_dragging = false
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	var real_delta := clampf(float(now_usec - _last_usec) * 0.000001, 0.0, 0.05)
	_last_usec = now_usec

	var free_pan := can_free_pan()
	if _was_free_panning and not free_pan:
		_returning_to_target = true
		_mmb_dragging = false
	_was_free_panning = free_pan

	if free_pan:
		_returning_to_target = false
		_process_free_pan(real_delta)
		return

	if not is_instance_valid(target):
		return

	var desired := target.global_position + _get_cursor_lookahead()
	var goal := _clamp_to_bounds(desired)
	if _returning_to_target:
		global_position = step_follow_position(global_position, goal, return_speed, real_delta)
		if global_position.distance_to(goal) <= RETURN_SNAP_DISTANCE:
			global_position = goal
			_returning_to_target = false
	else:
		global_position = step_follow_position(global_position, goal, follow_speed, real_delta)


# === Public API ===

func set_bounds(rect: Rect2) -> void:
	_bounds = rect.abs()
	_has_bounds = _bounds.size.x > 0.0 and _bounds.size.y > 0.0
	if _has_bounds:
		limit_left = roundi(_bounds.position.x)
		limit_top = roundi(_bounds.position.y)
		limit_right = roundi(_bounds.end.x)
		limit_bottom = roundi(_bounds.end.y)


func snap_to_target() -> void:
	_returning_to_target = false
	_mmb_dragging = false
	if is_instance_valid(target):
		global_position = _clamp_to_bounds(target.global_position)


func set_tactical_pause(paused: bool) -> void:
	if _tactical_pause_active == paused:
		return
	_tactical_pause_active = paused
	if not paused:
		_mmb_dragging = false
		if not can_free_pan():
			_returning_to_target = true


func is_tactical_pause_active() -> bool:
	return _tactical_pause_active


func is_returning() -> bool:
	return _returning_to_target


func can_free_pan() -> bool:
	return can_free_pan_for(target, _tactical_pause_active)


# === Pure / testable math ===

static func compute_lookahead(screen_offset: Vector2, current_zoom: float,
		factor: float, max_distance: float) -> Vector2:
	if current_zoom <= 0.0 or factor <= 0.0 or max_distance <= 0.0:
		return Vector2.ZERO
	return ((screen_offset / current_zoom) * factor).limit_length(max_distance)


static func step_zoom(current_zoom: float, direction: int, step: float,
		min_val: float, max_val: float) -> float:
	if direction == 0:
		return clampf(current_zoom, min_val, max_val)
	var scale := 1.0 + maxf(step, 0.0)
	var next := current_zoom * scale if direction > 0 else current_zoom / scale
	return clampf(next, min_val, max_val)


static func can_free_pan_for(follow_target: Node2D, tactical_paused: bool) -> bool:
	if tactical_paused:
		return true
	if not is_instance_valid(follow_target):
		return true
	var character := follow_target as Character
	if character != null:
		return not character.is_alive()
	return false


static func step_follow_position(current: Vector2, goal: Vector2,
		speed: float, delta: float) -> Vector2:
	if delta <= 0.0 or speed <= 0.0:
		return current
	var weight := 1.0 - exp(-speed * delta)
	return current.lerp(goal, weight)


static func clamp_position_to_bounds(pos: Vector2, bounds: Rect2,
		half_view_world: Vector2) -> Vector2:
	var norm := bounds.abs()
	if norm.size.x <= 0.0 or norm.size.y <= 0.0:
		return pos
	var min_x := norm.position.x + half_view_world.x
	var max_x := norm.end.x - half_view_world.x
	var min_y := norm.position.y + half_view_world.y
	var max_y := norm.end.y - half_view_world.y
	var clamped_x := norm.get_center().x if min_x > max_x else clampf(pos.x, min_x, max_x)
	var clamped_y := norm.get_center().y if min_y > max_y else clampf(pos.y, min_y, max_y)
	return Vector2(clamped_x, clamped_y)


# === Private ===

func _apply_zoom_step(direction: int) -> void:
	var next := step_zoom(zoom.x, direction, zoom_step, min_zoom, max_zoom)
	zoom = Vector2(next, next)
	if _has_bounds:
		global_position = _clamp_to_bounds(global_position)


func _get_cursor_lookahead() -> Vector2:
	var viewport := get_viewport()
	if viewport == null:
		return Vector2.ZERO
	var vp_size := viewport.get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return Vector2.ZERO
	var screen_offset := viewport.get_mouse_position() - (vp_size * 0.5)
	return compute_lookahead(screen_offset, zoom.x, lookahead_factor, lookahead_max_distance)


func _process_free_pan(real_delta: float) -> void:
	var move := Vector2.ZERO
	var key_dir := _read_keyboard_pan_direction()
	if key_dir != Vector2.ZERO:
		move += key_dir * free_pan_speed * real_delta

	if _mmb_dragging:
		var viewport := get_viewport()
		if viewport != null:
			var mouse_now := viewport.get_mouse_position()
			var screen_delta := mouse_now - _last_mouse_screen
			_last_mouse_screen = mouse_now
			var safe_zoom := Vector2(maxf(zoom.x, 0.01), maxf(zoom.y, 0.01))
			move -= screen_delta / safe_zoom

	if move != Vector2.ZERO:
		global_position = _clamp_to_bounds(global_position + move)


func _read_keyboard_pan_direction() -> Vector2:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	return dir.normalized() if dir.length_squared() > 1.0 else dir


func _clamp_to_bounds(pos: Vector2) -> Vector2:
	if not _has_bounds:
		return pos
	var half_view := Vector2.ZERO
	var viewport := get_viewport()
	if viewport != null:
		var vp_size := viewport.get_visible_rect().size
		var safe_zoom := Vector2(maxf(zoom.x, 0.01), maxf(zoom.y, 0.01))
		half_view = (vp_size * 0.5) / safe_zoom
	return clamp_position_to_bounds(pos, _bounds, half_view)
