class_name DebugLayer
extends Node2D
## One switchable element of the debug overlay (a path, a sight line, ...).
##
## Subclasses override _draw_layer() and draw in world coordinates. To add a
## new option: make a subclass and add it as a child of DebugOverlay; the menu
## picks it up on its own.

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
