class_name MatchResult
extends CanvasLayer
## Shows the winning team on screen when GameState reports the end of the match.

@onready var _label: Label = $Label


func _ready() -> void:
	_label.hide()
	GameState.match_ended.connect(_on_game_state_match_ended)


func _on_game_state_match_ended(winner_team_id: int, _reason: GameState.EndReason) -> void:
	_label.text = "Team %d wins" % winner_team_id
	_label.show()
