extends GutTest
## Tests for TacticalPauseController: smooth 0.5s time transition, captain
## control lock/unlock, post-match availability, comms_range filtering, box
## selection & live preview, additive/subtractive selection modifiers,
## contextual order issuance (Attack/Escort/Hold), and InputMap actions.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const TOLERANCE := 0.001


func after_each() -> void:
	Engine.time_scale = 1.0


func test_smooth_transition_ramps_over_duration_and_locks_captain_control() -> void:
	var captain := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var ally := Helpers.spawn(self, Vector2(60.0, 0.0), 0, Helpers.FighterScene)
	var pause := TacticalPauseController.new()
	add_child_autofree(pause)
	pause.setup(captain)

	assert_true(captain.get_controller().enabled)
	pause.set_paused(true)
	assert_true(pause.is_paused())
	assert_false(captain.get_controller().enabled, "captain input locked during tactical pause")
	pause._selected = [ally]

	var w := TacticalPauseController.compute_transition_weight(0.0, 1.0, 0.25, 0.5)
	assert_almost_eq(w, 0.5, TOLERANCE)
	w = TacticalPauseController.compute_transition_weight(w, 1.0, 0.25, 0.5)
	assert_almost_eq(w, 1.0, TOLERANCE)

	pause.set_paused(false)
	assert_false(pause.is_paused())
	assert_true(captain.get_controller().enabled, "captain input restored on unpause")
	assert_true(pause.get_selected().is_empty(), "selection clears on unpause")
	w = TacticalPauseController.compute_transition_weight(1.0, 0.0, 0.5, 0.5)
	assert_almost_eq(w, 0.0, TOLERANCE)

	GameState.match_state = GameState.MatchState.ENDED
	pause.set_paused(true)
	assert_true(pause.is_paused(), "tactical pause still works after match ends")
	pause.set_paused(false)
	GameState.reset()


func test_comms_range_filters_commandable_allies_and_box_selection() -> void:
	var captain := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	captain.stats = captain.stats.duplicate()
	captain.stats.comms_range = 200.0
	var near_ally := Helpers.spawn(self, Vector2(120, 40), 0, Helpers.FighterScene)
	var far_ally := Helpers.spawn(self, Vector2(260, 40), 0, Helpers.FighterScene)
	var enemy := Helpers.spawn(self, Vector2(100, 40), 1, Helpers.FighterScene)

	assert_true(TacticalPauseController.is_commandable_ally(near_ally, captain))
	assert_false(TacticalPauseController.is_commandable_ally(far_ally, captain),
			"ally outside comms_range cannot be commanded")
	assert_false(TacticalPauseController.is_commandable_ally(captain, captain),
			"captain is controlled directly, not selected as AI subordinate")
	assert_false(TacticalPauseController.is_commandable_ally(enemy, captain))

	var all: Array[Character] = [captain, near_ally, far_ally, enemy]
	var picked := TacticalPauseController.find_allies_in_rect(
			all, Rect2(Vector2(-50, -50), Vector2(400, 200)), captain)
	assert_eq(picked, [near_ally])


func test_contextual_orders_assign_attack_escort_and_hold() -> void:
	var captain := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var ally1 := Helpers.spawn(self, Vector2(50, 0), 0, Helpers.FighterScene)
	var ally2 := Helpers.spawn(self, Vector2(80, 0), 0, Helpers.FighterScene)
	var enemy := Helpers.spawn(self, Vector2(300, 0), 1, Helpers.FighterScene)
	var selected: Array[Character] = [ally1, ally2]

	# Click on enemy -> AttackOrder.
	TacticalPauseController.issue_contextual_order(selected, enemy.global_position, enemy, captain)
	assert_true((ally1.get_controller() as AIController).get_order() is AttackOrder)
	assert_eq(((ally1.get_controller() as AIController).get_order() as AttackOrder).target, enemy)

	# Click on captain -> EscortOrder on captain.
	TacticalPauseController.issue_contextual_order(selected, captain.global_position, captain, captain)
	assert_true((ally1.get_controller() as AIController).get_order() is EscortOrder)
	assert_eq(((ally1.get_controller() as AIController).get_order() as EscortOrder).vip, captain)

	# Click on ally1 -> ally2 escorts ally1, ally1 does not escort itself.
	TacticalPauseController.issue_contextual_order(selected, ally1.global_position, ally1, captain)
	assert_eq(((ally2.get_controller() as AIController).get_order() as EscortOrder).vip, ally1)

	# Click on open ground -> HoldOrder.
	TacticalPauseController.issue_contextual_order(selected, Vector2(180, 90), null, captain)
	assert_true((ally1.get_controller() as AIController).get_order() is HoldOrder)
	assert_eq(((ally1.get_controller() as AIController).get_order() as HoldOrder).position,
			Vector2(180, 90))


func test_box_drag_previews_highlighted_allies_in_real_time() -> void:
	var captain := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var ally1 := Helpers.spawn(self, Vector2(80, 40), 0, Helpers.FighterScene)
	var ally2 := Helpers.spawn(self, Vector2(220, 40), 0, Helpers.FighterScene)
	var all: Array[Character] = [captain, ally1, ally2]

	# Mid-drag box covering only ally1 highlights ally1 immediately before release.
	var preview := TacticalPauseController.compute_preview_selection(
			[], all, true, Vector2(40, 0), Vector2(120, 80), 10.0, false, false, captain)
	assert_eq(preview, [ally1])

	# With tactical_select held, keeps existing selection and adds box preview.
	var shift_preview := TacticalPauseController.compute_preview_selection(
			[ally2], all, true, Vector2(40, 0), Vector2(120, 80), 10.0, true, false, captain)
	assert_eq(shift_preview, [ally2, ally1])

	# With tactical_deselect held, previews remaining selection without boxed allies.
	var alt_preview := TacticalPauseController.compute_preview_selection(
			[ally1, ally2], all, true, Vector2(40, 0), Vector2(120, 80), 10.0, false, true, captain)
	assert_eq(alt_preview, [ally2])


func test_deselect_modifier_subtracts_fighters_without_clearing_their_orders() -> void:
	var ally1 := Helpers.spawn(self, Vector2(50.0, 0.0), 0, Helpers.FighterScene)
	var ally2 := Helpers.spawn(self, Vector2(90.0, 0.0), 0, Helpers.FighterScene)
	var ally3 := Helpers.spawn(self, Vector2(130.0, 0.0), 0, Helpers.FighterScene)
	var order1 := HoldOrder.new(Vector2(200.0, 0.0))
	var order2 := HoldOrder.new(Vector2(220.0, 0.0))
	(ally1.get_controller() as AIController).set_order(order1)
	(ally2.get_controller() as AIController).set_order(order2)

	# Box-deselecting [ally1, ally2] removes them from selection while preserving orders.
	var selected: Array[Character] = [ally1, ally2, ally3]
	selected = TacticalPauseController.apply_selection_result(
			selected, [ally1, ally2], true, false, true)
	assert_eq(selected, [ally3])
	assert_eq((ally1.get_controller() as AIController).get_order(), order1)
	assert_eq((ally2.get_controller() as AIController).get_order(), order2)

	# Single-clicking ally3 with deselect modifier removes ally3; empty click keeps selection.
	selected = TacticalPauseController.apply_selection_result(
			[ally2, ally3], [], false, false, true)
	assert_eq(selected, [ally2, ally3], "clicking empty space with deselect keeps selection")
	selected = TacticalPauseController.apply_selection_result(
			selected, [ally3], false, false, true)
	assert_eq(selected, [ally2])


func test_input_map_actions_toggle_pause_and_clear_orders() -> void:
	for action_name: StringName in [
		TacticalPauseController.ACTION_TACTICAL_PAUSE,
		TacticalPauseController.ACTION_CLEAR_ORDERS,
		TacticalPauseController.ACTION_SELECT_MODIFIER,
		TacticalPauseController.ACTION_DESELECT_MODIFIER,
	]:
		assert_true(InputMap.has_action(action_name),
				"%s action is registered in InputMap" % action_name)

	var captain := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var ally := Helpers.spawn(self, Vector2(60.0, 0.0), 0, Helpers.FighterScene)
	var pause := TacticalPauseController.new()
	add_child_autofree(pause)
	pause.setup(captain)

	var pause_event := InputEventAction.new()
	pause_event.action = TacticalPauseController.ACTION_TACTICAL_PAUSE
	pause_event.pressed = true
	pause._unhandled_input(pause_event)
	assert_true(pause.is_paused())

	pause._selected = [ally]
	(ally.get_controller() as AIController).set_order(HoldOrder.new(Vector2(150.0, 0.0)))
	assert_not_null((ally.get_controller() as AIController).get_order())

	var clear_event := InputEventAction.new()
	clear_event.action = TacticalPauseController.ACTION_CLEAR_ORDERS
	clear_event.pressed = true
	pause._unhandled_input(clear_event)
	assert_null((ally.get_controller() as AIController).get_order(),
			"clear_orders InputMap action clears selected fighters' orders")

	pause._unhandled_input(pause_event)
	assert_false(pause.is_paused())
