class_name TestBot
extends CharacterBody2D
## Debug bot: walks to the left-click point through NavigationAgent2D with avoidance.

@onready var _agent: NavigationAgent2D = $NavigationAgent


func _ready() -> void:
	_agent.velocity_computed.connect(_on_navigation_agent_velocity_computed)
	# Target defaults to (0, 0), so without this the bot walks to the corner on start.
	_agent.target_position = global_position


func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_agent.target_position = get_global_mouse_position()


func _physics_process(_delta: float) -> void:
	if _agent.is_navigation_finished():
		_agent.velocity = Vector2.ZERO
		return

	var direction := global_position.direction_to(_agent.get_next_path_position())
	_agent.velocity = direction * _agent.max_speed


func _on_navigation_agent_velocity_computed(safe_velocity: Vector2) -> void:
	velocity = safe_velocity
	move_and_slide()
