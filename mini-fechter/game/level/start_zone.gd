@tool
class_name StartZone
extends Resource

const MIN_SPAWN_SPACING := 40.0
const DEFAULT_MAX_GANG_SIZE := 6

@export var spawn_points := PackedVector2Array()
@export var facing := Vector2.RIGHT
