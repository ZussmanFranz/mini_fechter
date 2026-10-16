class_name AIController
extends CharacterController
## Placeholder for the GOAP-driven controller (stage 4).
## For now it walks to points given by command_move_to(), facing where it goes.


func _on_setup() -> void:
	if character.navigation == null:
		push_error("AIController on '%s' needs a NavigationComponent." % character.name)
	if character.locomotion != null:
		# No aim point: the character faces its movement direction.
		character.locomotion.clear_look_target()


func _on_teardown() -> void:
	if character.navigation != null:
		character.navigation.stop()


func tick(_delta: float) -> void:
	var locomotion := character.locomotion
	var navigation := character.navigation
	if locomotion == null or navigation == null:
		return
	if navigation.is_finished():
		locomotion.stop()
	else:
		locomotion.set_move_direction(navigation.get_move_direction())


# === Commands ===

## TEMPORARY: direct move order. Stage 5 replaces it with orders injected into
## the GOAP agent as goals; keep callers few so the switch stays cheap.
func command_move_to(world_position: Vector2) -> void:
	if character == null or character.navigation == null:
		return
	character.navigation.move_to(world_position)
