class_name PlaceholderCharacterVisual
extends Node2D
## Debug look of a character: a circle in team color and a "nose" showing facing.
##
## Reads the character's continuous state (facing, team) every frame and never
## changes it. Gameplay keeps working if this node is removed.
## Will be replaced by the skeletal visual; one-off events (hits, death) will
## reach visuals through signals.

## Colors indexed by team_id.
const TEAM_COLORS: Array[Color] = [
	Color("b5894a"),
	Color("8c3b2e"),
	Color("4f6b52"), 
	Color("4d5a73"),
]
const OUTLINE_COLOR := Color("2b2118")
const NOSE_LENGTH_FACTOR := 1.5

## The character this visual shows. Assign the scene root in the inspector.
@export var character: Character
## Should match the collision shape radius.
@export_range(1.0, 128.0, 0.5, "suffix:px") var radius: float = 16.0


func _ready() -> void:
	if character == null:
		push_error("PlaceholderCharacterVisual '%s' has no character assigned." % name)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if character == null:
		return
	draw_circle(Vector2.ZERO, radius, _get_team_color())
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, OUTLINE_COLOR, 2.0, true)
	# The body never rotates, so the global facing direction is also local here.
	draw_line(Vector2.ZERO, character.facing * radius * NOSE_LENGTH_FACTOR,
			OUTLINE_COLOR, 3.0, true)


# === Private ===

func _get_team_color() -> Color:
	return TEAM_COLORS[posmod(character.team_id, TEAM_COLORS.size())]
