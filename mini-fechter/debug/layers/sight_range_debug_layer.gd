class_name SightRangeDebugLayer
extends DebugLayer
## Draws the sight circle of every living character with perception, at the
## size the physics engine really uses (shape radius times global scale).
## Read every frame, so changes to sight_range or scale show up at once.
## Off by default: with many characters the circles cover the screen.

## Brighter versions of the band palette.
const TEAM_COLORS: Array[Color] = [
	Color(0.95, 0.75, 0.3),
	Color(0.9, 0.3, 0.25),
	Color(0.35, 0.8, 0.45),
	Color(0.4, 0.6, 0.95),
]
const FILL_ALPHA := 0.05
const OUTLINE_ALPHA := 0.6
const OUTLINE_WIDTH := 1.5
const SEGMENTS := 64


func _init() -> void:
	display_name = "Sight range"
	enabled = false

func _draw_layer() -> void:
	for character in get_characters():
		_draw_sight_circle(character)


func _draw_sight_circle(character: Character) -> void:
	var perception := character.perception
	if perception == null or not character.is_alive():
		return
	var radius := perception.get_sight_radius()
	if radius <= 0.0:
		return
	var center := perception.get_sight_center()
	var color := TEAM_COLORS[posmod(character.color_index, TEAM_COLORS.size())]
	var fill := color
	fill.a = FILL_ALPHA
	var outline := color
	outline.a = OUTLINE_ALPHA
	draw_circle(center, radius, fill)
	draw_arc(center, radius, 0.0, TAU, SEGMENTS, outline, OUTLINE_WIDTH, true)
