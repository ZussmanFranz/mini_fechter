extends Node2D
## DEBUG: the debug_move_order action (right click) sends every AI-controlled
## character to the clicked point.
## Temporary stand-in for the order system (stage 5). Put it in test scenes only.


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"debug_move_order"):
		return
	var target := get_global_mouse_position()
	for team_id: int in GameState.get_team_ids():
		# Variant, not Node2D: assigning a freed instance to a typed variable errors.
		for member: Variant in GameState.get_team(team_id):
			_order_move(member, target)
	get_viewport().set_input_as_handled()


# === Private ===

func _order_move(member: Variant, target: Vector2) -> void:
	# Dead characters may still be listed in GameState after being freed.
	if not is_instance_valid(member):
		return
	var character := member as Character
	if character == null:
		return
	var ai := character.get_controller() as AIController
	if ai != null:
		ai.command_move_to(target)
