@tool
class_name Building
extends StaticBody2D
## Placeholder building: one size drives collision, visual and avoidance obstacle.

@export var size := Vector2(128, 128):
	set(value):
		size = value
		if is_node_ready():
			_apply_size()

@onready var _collision: CollisionShape2D = $CollisionShape
@onready var _visual: Polygon2D = $Visual
@onready var _obstacle: NavigationObstacle2D = $AvoidanceObstacle


func _ready() -> void:
	_apply_size()


func _apply_size() -> void:
	var h := size / 2
	var rect := PackedVector2Array([-h, Vector2(h.x, -h.y), h, Vector2(-h.x, h.y)])
	(_collision.shape as RectangleShape2D).size = size
	_visual.polygon = rect
	_obstacle.vertices = rect
