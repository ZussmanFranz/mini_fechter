extends Node2D
## Test arena root. Starts the match once the characters inside have registered.


func _ready() -> void:
	# Children are ready before their parent, so every character is registered by now.
	GameState.start_match()
