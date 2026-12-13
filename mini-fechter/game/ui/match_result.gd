class_name MatchResult
extends CanvasLayer
## Shows the winning team on screen when GameState reports the end of the match.

@onready var _label: RichTextLabel = $Label


func _ready() -> void:
	_label.hide()
	GameState.match_ended.connect(_on_game_state_match_ended)


func _on_game_state_match_ended(winner_team_id: int, _reason: GameState.EndReason) -> void:
	var winner: Character = GameState.get_team(winner_team_id).front()
	var palette := PlaceholderCharacterVisual.TEAM_COLORS
	var color := palette[posmod(winner.color_index, palette.size())]
	_label.text = "[color=#%s]Team %d[/color] wins" % [color.to_html(false), winner_team_id + 1]
	_label.show()
