extends GutTest
## Tests for the GameState win condition: the last team with living fighters wins.
## Uses a fresh GameState instance, not the autoload. Characters are plain
## Node2D stand-ins: GameState only needs their identity and team.

const GameStateScript := preload("res://game/game_state.gd")

var _state: GameStateScript
var _red_a: Node2D
var _red_b: Node2D
var _blue: Node2D


func before_each() -> void:
	_state = add_child_autofree(GameStateScript.new())
	_red_a = autofree(Node2D.new())
	_red_b = autofree(Node2D.new())
	_blue = autofree(Node2D.new())
	_state.register_character(_red_a, 0)
	_state.register_character(_red_b, 0)
	_state.register_character(_blue, 1)
	watch_signals(_state)


func test_match_goes_on_while_both_teams_have_fighters() -> void:
	_state.start_match()
	EventBus.character_died.emit(_red_a)
	assert_signal_not_emitted(_state, "match_ended")


func test_team_wins_when_every_enemy_is_dead() -> void:
	_state.start_match()
	EventBus.character_died.emit(_blue)
	assert_signal_emitted_with_parameters(_state, "match_ended",
			[0, GameStateScript.EndReason.ELIMINATED])


func test_team_does_not_win_while_one_enemy_is_alive() -> void:
	_state.start_match()
	EventBus.character_died.emit(_red_a)
	assert_signal_not_emitted(_state, "match_ended")
	EventBus.character_died.emit(_red_b)
	assert_signal_emitted_with_parameters(_state, "match_ended",
			[1, GameStateScript.EndReason.ELIMINATED])


func test_deaths_before_match_start_do_not_end_it() -> void:
	EventBus.character_died.emit(_blue)
	assert_signal_not_emitted(_state, "match_ended")
