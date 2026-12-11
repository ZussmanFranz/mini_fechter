class_name TacticalPauseController
extends Node
## Manages tactical pause (Space): smoothly slows Engine.time_scale to 0 over
## settings.transition_duration, locks player captain control, desaturates
## everything outside captain.stats.comms_range via shader, renders shader
## selection/cursor markers + active orders, and turns clicks into contextual
## GOAP orders (AttackOrder, EscortOrder, HoldOrder).

enum CursorIntent {
	NONE,
	SELECT_ALLY,
	DESELECT_ALLY,
	ORDER_HOLD,
	ORDER_ESCORT,
	ORDER_ATTACK,
}

const DESATURATE_SHADER := preload("res://game/ui/shaders/tactical_desaturate.gdshader")
const MARKER_SHADER := preload("res://game/ui/shaders/tactical_marker.gdshader")
const DEFAULT_COMMS_RANGE := 400.0

const ACTION_TACTICAL_PAUSE := &"tactical_pause"
const ACTION_CLEAR_ORDERS := &"clear_orders"
const ACTION_SELECT_MODIFIER := &"tactical_select"
const ACTION_DESELECT_MODIFIER := &"tactical_deselect"

@export var settings: TacticalPauseSettings

var _captain: Character = null
var _is_paused: bool = false
var _pause_weight: float = 0.0
var _captain_was_enabled: bool = true
var _last_usec: int = 0
var _unscaled_time: float = 0.0

var _selected: Array[Character] = []
var _cursor_world: Vector2 = Vector2.INF
var _hovered_character: Character = null
var _cursor_intent: CursorIntent = CursorIntent.NONE
var _select_mod_held: bool = false
var _deselect_mod_held: bool = false

var _dragging: bool = false
var _drag_start_world: Vector2 = Vector2.ZERO
var _drag_current_world: Vector2 = Vector2.ZERO

var _screen_layer: CanvasLayer = null
var _desaturate_rect: ColorRect = null
var _desaturate_material: ShaderMaterial = null
var _world_overlay: Node2D = null
var _marker_pool: Array[ColorRect] = []


func _ready() -> void:
	if settings == null:
		settings = TacticalPauseSettings.new()
	_last_usec = Time.get_ticks_usec()
	_build_visuals()


func _exit_tree() -> void:
	if _is_paused or not is_equal_approx(Engine.time_scale, 1.0):
		Engine.time_scale = 1.0
	_restore_captain_controller()


## Binds the player captain whose comms_range and team govern tactical pause.
func setup(player_captain: Character) -> void:
	_captain = player_captain
	_selected.clear()
	_dragging = false


func is_paused() -> bool:
	return _is_paused


func get_pause_weight() -> float:
	return _pause_weight


func get_selected() -> Array[Character]:
	return _selected.duplicate()


# === Input ===

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION_TACTICAL_PAUSE):
		if _can_toggle_pause():
			set_paused(not _is_paused)
			get_viewport().set_input_as_handled()
		return

	if not _is_paused:
		return

	if event.is_action_pressed(ACTION_CLEAR_ORDERS):
		if not _selected.is_empty():
			clear_selected_orders()
			get_viewport().set_input_as_handled()
		return

	if event.is_action(ACTION_SELECT_MODIFIER) or event.is_action(ACTION_DESELECT_MODIFIER):
		_sync_modifier_actions()
		_refresh_hover_and_intent()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		_sync_modifier_actions()
		_update_cursor_world()
		if _dragging:
			_drag_current_world = _cursor_world
		_refresh_hover_and_intent()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_sync_modifier_actions()
			_update_cursor_world()
			if mb.pressed:
				_on_left_press()
			else:
				_on_left_release()
			get_viewport().set_input_as_handled()


# === Per-frame update ===

func _process(_delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	var real_delta := clampf(float(now_usec - _last_usec) * 0.000001, 0.0, 0.05)
	_last_usec = now_usec
	_unscaled_time += real_delta

	if _is_paused and not _can_stay_paused():
		set_paused(false)

	var target_weight := 1.0 if _is_paused else 0.0
	_pause_weight = compute_transition_weight(_pause_weight, target_weight,
			real_delta, settings.transition_duration)

	if _is_paused or _pause_weight > 0.0:
		Engine.time_scale = lerpf(1.0, settings.paused_time_scale, _pause_weight)

	if _is_paused:
		_sync_modifier_actions()
		_prune_selection()
		_update_cursor_world()
		_refresh_hover_and_intent()

	_update_visuals()


# === Pause state ===

func set_paused(paused: bool) -> void:
	if _is_paused == paused:
		return
	if paused and not _can_toggle_pause():
		return
	_is_paused = paused
	_dragging = false
	_notify_camera_pause(_is_paused)
	if _is_paused:
		_lock_captain_controller()
		_sync_modifier_actions()
		_prune_selection()
		_update_cursor_world()
		_refresh_hover_and_intent()
	else:
		_selected.clear()
		_hovered_character = null
		_cursor_intent = CursorIntent.NONE
		_select_mod_held = false
		_deselect_mod_held = false
		_restore_captain_controller()
		if settings.transition_duration <= 0.0:
			_pause_weight = 0.0
			Engine.time_scale = 1.0


func clear_selected_orders() -> void:
	clear_orders_for(_selected)


# === Pure / testable tactical rules ===

## Safe InputMap check that returns false if the action is not registered.
static func is_action_held(action: StringName) -> bool:
	return InputMap.has_action(action) and Input.is_action_pressed(action)


## Clears active orders for every valid fighter in `fighters`.
static func clear_orders_for(fighters: Array[Character]) -> void:
	for fighter in fighters:
		if is_instance_valid(fighter):
			var ai := fighter.get_controller() as AIController
			if ai != null:
				ai.clear_order()


## Advances transition weight linearly at real-time speed toward target (0 or 1).
static func compute_transition_weight(current: float, target: float,
		real_delta: float, duration: float) -> float:
	if duration <= 0.0:
		return target
	return move_toward(current, target, real_delta / duration)


## Returns captain.stats.comms_range, falling back when stats are unset.
static func get_comms_range(captain: Character) -> float:
	if captain != null and captain.stats != null and captain.stats.comms_range > 0.0:
		return captain.stats.comms_range
	return DEFAULT_COMMS_RANGE


## True when `character` is a living AI-controlled ally of `captain` within
## `captain`'s comms_range.
static func is_commandable_ally(character: Character, captain: Character) -> bool:
	if not is_instance_valid(character) or not is_instance_valid(captain):
		return false
	if character == captain or not character.is_alive() or not captain.is_alive():
		return false
	if character.team_id != captain.team_id:
		return false
	if not (character.get_controller() is AIController):
		return false
	var comms := get_comms_range(captain)
	return character.global_position.distance_to(captain.global_position) <= comms


## Collects all commandable allies inside `rect` (world space).
static func find_allies_in_rect(characters: Array[Character], rect: Rect2,
		captain: Character) -> Array[Character]:
	var norm := rect.abs()
	var result: Array[Character] = []
	for c in characters:
		if is_commandable_ally(c, captain) and norm.has_point(c.global_position):
			result.append(c)
	return result


## Picks the closest living character within `pick_radius` of `world_pos`.
## When `commandable_only` is true, filters to allies commandable by `captain`.
static func pick_character_at(characters: Array[Character], world_pos: Vector2,
		pick_radius: float, captain: Character, commandable_only: bool) -> Character:
	var best: Character = null
	var best_dist := pick_radius
	for c in characters:
		if not is_instance_valid(c) or not c.is_alive():
			continue
		if commandable_only and not is_commandable_ally(c, captain):
			continue
		var dist := c.global_position.distance_to(world_pos)
		if dist <= best_dist:
			best_dist = dist
			best = c
	return best


## Applies a click or box-selection result to `current_selection` like an editor:
## - `subtractive` (tactical_deselect / Alt): removes picked fighters from selection.
## - `additive` (tactical_select / Shift): adds boxed fighters or toggles clicked fighter.
## - default: replaces selection (or clears on empty click).
static func apply_selection_result(current_selection: Array[Character],
		picked: Array[Character], is_box: bool, additive: bool,
		subtractive: bool) -> Array[Character]:
	var next: Array[Character] = current_selection.duplicate()
	if subtractive:
		for ally in picked:
			next.erase(ally)
		return next

	if is_box:
		if additive:
			for ally in picked:
				if not next.has(ally):
					next.append(ally)
		else:
			next = picked.duplicate()
		return next

	var clicked: Character = picked[0] if not picked.is_empty() else null
	if clicked != null:
		if additive:
			if next.has(clicked):
				next.erase(clicked)
			else:
				next.append(clicked)
		else:
			next = [clicked]
	elif not additive:
		next.clear()
	return next


## Returns the fighters that will be selected when the current drag completes.
static func compute_preview_selection(selected: Array[Character],
		all_characters: Array[Character], dragging: bool, drag_start: Vector2,
		drag_end: Vector2, drag_threshold: float, additive: bool,
		subtractive: bool, captain: Character) -> Array[Character]:
	var alive_selected: Array[Character] = []
	for ally in selected:
		if is_instance_valid(ally) and ally.is_alive():
			alive_selected.append(ally)
	if not dragging or drag_start.distance_to(drag_end) <= drag_threshold:
		return alive_selected

	var box := Rect2(drag_start, drag_end - drag_start)
	var picked := find_allies_in_rect(all_characters, box, captain)
	if subtractive:
		var remaining: Array[Character] = []
		for ally in alive_selected:
			if not picked.has(ally):
				remaining.append(ally)
		return remaining
	if additive:
		var merged := alive_selected.duplicate()
		for ally in picked:
			if not merged.has(ally):
				merged.append(ally)
		return merged
	return picked


## Issues a contextual order to `selected` fighters based on what was clicked:
## enemy -> AttackOrder, ally/captain -> EscortOrder, ground -> HoldOrder.
static func issue_contextual_order(selected: Array[Character], world_pos: Vector2,
		target_character: Character, captain: Character) -> void:
	if selected.is_empty() or not is_instance_valid(captain):
		return
	for fighter in selected:
		if not is_instance_valid(fighter) or not fighter.is_alive():
			continue
		var ai := fighter.get_controller() as AIController
		if ai == null:
			continue
		if is_instance_valid(target_character) and target_character.is_alive():
			if GameState.are_enemies(captain.team_id, target_character.team_id):
				ai.set_order(AttackOrder.for_target(target_character, captain))
			elif target_character.team_id == captain.team_id and target_character != fighter:
				ai.set_order(EscortOrder.new(target_character, 0.0, captain))
		elif world_pos.is_finite():
			ai.set_order(HoldOrder.new(world_pos, 0.0, captain))


# === Private: selection & command interaction ===

func _is_selection_mode() -> bool:
	return _selected.is_empty() or _select_mod_held or _deselect_mod_held


func _sync_modifier_actions() -> void:
	_select_mod_held = is_action_held(ACTION_SELECT_MODIFIER)
	_deselect_mod_held = is_action_held(ACTION_DESELECT_MODIFIER)


func _on_left_press() -> void:
	if _is_selection_mode():
		_dragging = true
		_drag_start_world = _cursor_world
		_drag_current_world = _cursor_world


func _on_left_release() -> void:
	var all := _get_all_characters()
	if _dragging:
		_dragging = false
		var drag_dist := _drag_start_world.distance_to(_drag_current_world)
		if drag_dist > settings.drag_threshold:
			var box := Rect2(_drag_start_world, _drag_current_world - _drag_start_world)
			var picked := find_allies_in_rect(all, box, _captain)
			_selected = apply_selection_result(
					_selected, picked, true, _select_mod_held, _deselect_mod_held)
		else:
			var clicked := pick_character_at(all, _cursor_world,
					settings.pick_radius, _captain, true)
			var picked_single: Array[Character] = []
			if clicked != null:
				picked_single.append(clicked)
			_selected = apply_selection_result(
					_selected, picked_single, false, _select_mod_held, _deselect_mod_held)
		_refresh_hover_and_intent()
		return

	# Command mode (fighters selected, neither select nor deselect modifier held).
	if _is_selection_mode():
		return
	var target := pick_character_at(all, _cursor_world, settings.pick_radius, _captain, false)
	issue_contextual_order(_selected, _cursor_world, target, _captain)


func _refresh_hover_and_intent() -> void:
	if not _is_paused or not _cursor_world.is_finite():
		_hovered_character = null
		_cursor_intent = CursorIntent.NONE
		return
	var all := _get_all_characters()
	if _is_selection_mode():
		_hovered_character = pick_character_at(all, _cursor_world,
				settings.pick_radius, _captain, true)
		if _hovered_character != null:
			if _deselect_mod_held:
				_cursor_intent = CursorIntent.DESELECT_ALLY \
						if _selected.has(_hovered_character) else CursorIntent.NONE
			else:
				_cursor_intent = CursorIntent.SELECT_ALLY
		else:
			_cursor_intent = CursorIntent.NONE
	else:
		_hovered_character = pick_character_at(all, _cursor_world,
				settings.pick_radius, _captain, false)
		if _hovered_character != null:
			if GameState.are_enemies(_captain.team_id, _hovered_character.team_id):
				_cursor_intent = CursorIntent.ORDER_ATTACK
			elif _hovered_character.team_id == _captain.team_id:
				_cursor_intent = CursorIntent.ORDER_ESCORT
			else:
				_cursor_intent = CursorIntent.ORDER_HOLD
		else:
			_cursor_intent = CursorIntent.ORDER_HOLD


func _prune_selection() -> void:
	for i: int in range(_selected.size() - 1, -1, -1):
		if not is_commandable_ally(_selected[i], _captain):
			_selected.remove_at(i)


func _get_all_characters() -> Array[Character]:
	var result: Array[Character] = []
	var parent := get_parent()
	if parent == null:
		return result
	for child in parent.get_children():
		if child is Character:
			result.append(child as Character)
	return result


func _update_cursor_world() -> void:
	if _world_overlay != null and _world_overlay.is_inside_tree():
		_cursor_world = _world_overlay.get_global_mouse_position()


func _can_toggle_pause() -> bool:
	return is_instance_valid(_captain) and _captain.is_alive()


func _can_stay_paused() -> bool:
	return _can_toggle_pause()


func _notify_camera_pause(paused: bool) -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	var cam := viewport.get_camera_2d() as FollowCamera
	if cam != null:
		cam.set_tactical_pause(paused)


func _lock_captain_controller() -> void:
	if not is_instance_valid(_captain):
		return
	var controller := _captain.get_controller()
	if controller != null:
		_captain_was_enabled = controller.enabled
		controller.enabled = false


func _restore_captain_controller() -> void:
	if not is_instance_valid(_captain):
		return
	var controller := _captain.get_controller()
	if controller != null and _captain_was_enabled:
		controller.enabled = true


# === Private: shader & overlay visuals ===

func _build_visuals() -> void:
	_screen_layer = CanvasLayer.new()
	_screen_layer.name = "TacticalPauseScreenLayer"
	_screen_layer.layer = 5
	add_child(_screen_layer)

	_desaturate_rect = ColorRect.new()
	_desaturate_rect.name = "CommsDesaturateRect"
	_desaturate_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_desaturate_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desaturate_rect.visible = false
	_desaturate_material = ShaderMaterial.new()
	_desaturate_material.shader = DESATURATE_SHADER
	_desaturate_rect.material = _desaturate_material
	_screen_layer.add_child(_desaturate_rect)

	_world_overlay = Node2D.new()
	_world_overlay.name = "TacticalPauseWorldOverlay"
	_world_overlay.z_index = -1
	_world_overlay.draw.connect(_on_world_overlay_draw)
	add_child(_world_overlay)


func _update_visuals() -> void:
	var active := _pause_weight > 0.001
	_desaturate_rect.visible = active
	_world_overlay.visible = active
	if not active:
		_hide_all_markers()
		return

	_update_desaturate_shader()
	_update_shader_markers()
	_world_overlay.queue_redraw()


func _update_desaturate_shader() -> void:
	var viewport := get_viewport()
	if viewport == null or not is_instance_valid(_captain):
		return
	var vp_size := viewport.get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return
	var canvas_xform := viewport.get_canvas_transform()
	var screen_pos := canvas_xform * _captain.global_position
	var zoom_scale := canvas_xform.get_scale().x
	var comms_px := get_comms_range(_captain) * zoom_scale

	_desaturate_material.set_shader_parameter("intensity", _pause_weight)
	_desaturate_material.set_shader_parameter("captain_screen_uv", screen_pos / vp_size)
	_desaturate_material.set_shader_parameter("viewport_size", vp_size)
	_desaturate_material.set_shader_parameter("comms_radius_px", comms_px)
	_desaturate_material.set_shader_parameter("feather_px", settings.comms_feather_px)
	_desaturate_material.set_shader_parameter("desaturation", settings.desaturation)
	_desaturate_material.set_shader_parameter("outside_brightness", settings.outside_brightness)
	_desaturate_material.set_shader_parameter("ring_color", settings.comms_ring_color)
	_desaturate_material.set_shader_parameter("ring_width", settings.comms_ring_width)


func _update_shader_markers() -> void:
	var all := _get_all_characters()
	var highlighted := compute_preview_selection(_selected, all, _dragging,
			_drag_start_world, _drag_current_world, settings.drag_threshold,
			_select_mod_held, _deselect_mod_held, _captain)
	var used := 0
	for ally in highlighted:
		_place_marker(used, ally.global_position, settings.selected_color,
				4.0, 0.22, 0.65, 2.2)
		used += 1

	# During a subtractive drag box, show deselect highlight on selected allies being removed.
	if _dragging and _deselect_mod_held \
			and _drag_start_world.distance_to(_drag_current_world) > settings.drag_threshold:
		var box := Rect2(_drag_start_world, _drag_current_world - _drag_start_world)
		for ally in find_allies_in_rect(all, box, _captain):
			if _selected.has(ally):
				_place_marker(used, ally.global_position, settings.deselect_color,
						6.0, 0.28, -1.4, 3.0)
				used += 1

	if _is_paused and not _dragging:
		match _cursor_intent:
			CursorIntent.SELECT_ALLY:
				if is_instance_valid(_hovered_character) \
						and not highlighted.has(_hovered_character):
					_place_marker(used, _hovered_character.global_position,
							settings.hover_ally_color, 6.0, 0.28, -1.4, 3.0)
					used += 1
			CursorIntent.DESELECT_ALLY:
				if is_instance_valid(_hovered_character):
					_place_marker(used, _hovered_character.global_position,
							settings.deselect_color, 6.0, 0.28, -1.4, 3.0)
					used += 1
			CursorIntent.ORDER_ESCORT:
				if is_instance_valid(_hovered_character) \
						and not highlighted.has(_hovered_character):
					_place_marker(used, _hovered_character.global_position,
							settings.hover_ally_color, 6.0, 0.28, -1.4, 3.0)
					used += 1
			CursorIntent.ORDER_ATTACK:
				if is_instance_valid(_hovered_character):
					_place_marker(used, _hovered_character.global_position,
							settings.hover_enemy_color, 6.0, 0.32, -1.8, 3.5)
					used += 1
			CursorIntent.ORDER_HOLD:
				if _cursor_world.is_finite():
					_place_marker(used, _cursor_world,
							settings.cursor_hold_color, 0.0, 0.0, 0.0, 3.5)
					used += 1

	for i: int in range(used, _marker_pool.size()):
		_marker_pool[i].visible = false


func _place_marker(index: int, world_pos: Vector2, color: Color, segments: float,
		gap_ratio: float, spin_speed: float, pulse_speed: float) -> void:
	var rect := _acquire_marker(index)
	var size := settings.marker_size_px
	rect.size = Vector2(size, size)
	rect.position = world_pos - Vector2(size * 0.5, size * 0.5)
	rect.visible = true
	var mat := rect.material as ShaderMaterial
	mat.set_shader_parameter("marker_color", color)
	mat.set_shader_parameter("opacity", _pause_weight)
	mat.set_shader_parameter("segments", segments)
	mat.set_shader_parameter("gap_ratio", gap_ratio)
	mat.set_shader_parameter("spin_speed", spin_speed)
	mat.set_shader_parameter("pulse_speed", pulse_speed)
	mat.set_shader_parameter("unscaled_time", _unscaled_time)


func _acquire_marker(index: int) -> ColorRect:
	while _marker_pool.size() <= index:
		var rect := ColorRect.new()
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = MARKER_SHADER
		rect.material = mat
		_world_overlay.add_child(rect)
		_marker_pool.append(rect)
	return _marker_pool[index]


func _hide_all_markers() -> void:
	for rect in _marker_pool:
		rect.visible = false


func _on_world_overlay_draw() -> void:
	if _pause_weight <= 0.001 or not is_instance_valid(_captain):
		return

	# Draw active orders of friendly AI fighters using the shared OrderVisuals helper.
	for c in _get_all_characters():
		if not is_instance_valid(c) or not c.is_alive() or c.team_id != _captain.team_id:
			continue
		var ai := c.get_controller() as AIController
		if ai != null and ai.agent != null and ai.agent.blackboard.order != null:
			OrderVisuals.draw_order(_world_overlay, c,
					ai.agent.blackboard.order, ai.agent.tuning, _pause_weight)

	# Draw minimalist drag-selection rectangle.
	if _dragging:
		var box := Rect2(_drag_start_world, _drag_current_world - _drag_start_world).abs()
		if box.size.length_squared() > 4.0:
			var border := settings.deselect_color if _deselect_mod_held \
					else settings.box_border_color
			var fill := Color(border.r, border.g, border.b, settings.box_fill_color.a) \
					if _deselect_mod_held else settings.box_fill_color
			_world_overlay.draw_rect(box, fill, true)
			_world_overlay.draw_rect(box, border, false, 1.5)
