class_name VisibilityDebugLayer
extends DebugLayer
## Draws a line from every character to each character it sees.
## Red: an enemy, green: an ally.

const ENEMY_COLOR := Color(0.9, 0.2, 0.2)
const ALLY_COLOR := Color(0.2, 0.8, 0.3)
const WIDTH := 1.5


func _draw_layer() -> void:
	for team_id: int in GameState.get_team_ids():
		for member: Variant in GameState.get_team(team_id):
			if is_instance_valid(member):
				_draw_sight_lines(member as Character)


func _draw_sight_lines(observer: Character) -> void:
	if observer.perception == null or not observer.is_alive():
		return
	for other in observer.perception.get_visible_characters():
		var color := ENEMY_COLOR if GameState.are_enemies(observer.team_id, other.team_id) \
				else ALLY_COLOR
		draw_line(observer.global_position, other.global_position, color, WIDTH)
