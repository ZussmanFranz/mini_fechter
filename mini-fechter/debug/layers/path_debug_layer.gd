class_name PathDebugLayer
extends DebugLayer
## Draws the remaining navigation path of every moving character.

const COLOR := Color(1.0, 0.85, 0.2)
const WIDTH := 2.0


func _init() -> void:
	display_name = "Paths"
	enabled = false


func _draw_layer() -> void:
	for character in get_characters():
		_draw_path(character)


func _draw_path(character: Character) -> void:
	var navigation := character.navigation
	if navigation == null or navigation.is_finished() or navigation.agent == null:
		return
	var agent := navigation.agent
	var points := PackedVector2Array([character.global_position])
	var path := agent.get_current_navigation_path()
	for i in range(agent.get_current_navigation_path_index(), path.size()):
		points.append(path[i])
	if points.size() < 2:
		return
	draw_polyline(points, COLOR, WIDTH)
	draw_circle(points[points.size() - 1], 4.0, COLOR)
