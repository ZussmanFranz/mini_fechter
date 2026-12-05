class_name MemoryDebugLayer
extends DebugLayer
## Draws what every character remembers but no longer sees: a dashed line to the
## last known position and a cross there. Fades as the memory runs out.
## Red: an enemy, green: an ally.

const ENEMY_COLOR := Color(0.9, 0.2, 0.2)
const ALLY_COLOR := Color(0.2, 0.8, 0.3)
const WIDTH := 1.0
const DASH := 6.0
const CROSS_SIZE := 5.0
## Alpha when just lost; it fades towards 0 as the memory runs out.
const MAX_ALPHA := 0.8


func _init() -> void:
	display_name = "Memory"
	enabled = false


func _draw_layer() -> void:
	for character in get_characters():
		_draw_memories(character)


func _draw_memories(observer: Character) -> void:
	var perception := observer.perception
	if perception == null or not observer.is_alive() or observer.stats == null:
		return
	var memory := observer.stats.sight_memory
	for other in perception.get_known_characters():
		if perception.can_see(other):
			continue
		var left := 1.0 - perception.get_time_since_seen(other) / memory if memory > 0.0 else 0.0
		var color := ENEMY_COLOR if GameState.are_enemies(observer.team_id, other.team_id) \
				else ALLY_COLOR
		color.a = MAX_ALPHA * clampf(left, 0.0, 1.0)
		var last_seen := perception.get_last_known_position(other)
		draw_dashed_line(observer.global_position, last_seen, color, WIDTH, DASH)
		draw_line(last_seen + Vector2(-CROSS_SIZE, -CROSS_SIZE),
				last_seen + Vector2(CROSS_SIZE, CROSS_SIZE), color, WIDTH * 2.0)
		draw_line(last_seen + Vector2(-CROSS_SIZE, CROSS_SIZE),
				last_seen + Vector2(CROSS_SIZE, -CROSS_SIZE), color, WIDTH * 2.0)
