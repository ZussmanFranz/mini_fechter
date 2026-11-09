class_name DebugLayer
extends Node2D
## One switchable element of the debug overlay (a path, a sight line, ...).
##
## Subclasses override _draw_layer() and draw in world coordinates. To add a
## new option: save a subclass in res://debug/layers/ and set display_name in
## its _init(). The overlay finds it and the menu gets a checkbox on its own.

## Name shown in the debug menu.
@export var display_name: String = "Layer"
## Switched from the debug menu.
@export var enabled: bool = true:
	set(value):
		enabled = value
		queue_redraw()


func _process(_delta: float) -> void:
	if is_visible_in_tree() and enabled:
		queue_redraw()


func _draw() -> void:
	if enabled:
		_draw_layer()


## Override: draw with the usual draw_* calls.
func _draw_layer() -> void:
	pass


## Every registered character that still exists. Dead ones are included:
## check is_alive() if the layer should skip corpses.
func get_characters() -> Array[Character]:
	var result: Array[Character] = []
	for team_id: int in GameState.get_team_ids():
		# Variant, not Character: a freed instance would fail a typed assignment.
		for member: Variant in GameState.get_team(team_id):
			if is_instance_valid(member):
				result.append(member as Character)
	return result
