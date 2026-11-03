class_name PlayerController
extends CharacterController
## Turns keyboard and mouse input into intent for the owning character:
## move_* actions (WASD) to move, the mouse cursor to aim, `attack` to strike,
## `guard` held to keep the guard up.
##
## Reads input by polling in tick(), not in _unhandled_input(): movement is
## continuous state ("is the key held"), and polling keeps all player intent
## in one place, issued at the same moment of the physics frame.


func tick(_delta: float) -> void:
	var locomotion := character.locomotion
	if locomotion != null:
		# get_vector() already normalizes diagonals and applies the action deadzone.
		locomotion.set_move_direction(Input.get_vector(
				&"move_left", &"move_right", &"move_up", &"move_down"))
		locomotion.set_look_target(character.get_global_mouse_position())
	character.set_guarding(Input.is_action_pressed(&"guard"))
	if Input.is_action_just_pressed(&"attack"):
		character.try_attack()
