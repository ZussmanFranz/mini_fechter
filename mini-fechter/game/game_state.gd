extends Node
## Match-level state: teams, match phase, pause, win and rout conditions.
## Autoload name: GameState. No class_name (it would clash with the autoload name).
##
## Characters register themselves on spawn. GameState listens to EventBus
## and decides when the match ends. It does not drive gameplay directly.

signal match_state_changed(new_state: MatchState)
signal tactical_pause_toggled(is_paused: bool)
signal match_ended(winner_team_id: int, reason: EndReason)

enum MatchState { SETUP, RUNNING, ENDED }
enum EndReason { ELIMINATED, ROUTED }

const NO_TEAM := -1
## Share of a team's fighters that must be dead or fled before the team is routed.
const ROUT_THRESHOLD := 0.6

var match_state: MatchState = MatchState.SETUP
var is_tactical_paused: bool = false
var friendly_fire: bool = false

## team_id -> Array of registered characters.
var _teams: Dictionary[int, Array] = {}
## team_id -> number of characters that are out of the fight (dead or fled).
var _out_of_fight: Dictionary[int, int] = {}


func _ready() -> void:
	# Must keep working while the tree is paused, otherwise unpausing is impossible.
	process_mode = Node.PROCESS_MODE_ALWAYS
	EventBus.character_died.connect(_on_event_bus_character_died)
	EventBus.character_fled.connect(_on_event_bus_character_fled)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"tactical_pause") and match_state == MatchState.RUNNING:
		set_tactical_pause(not is_tactical_paused)


# --- Match flow ---------------------------------------------------------------

func start_match() -> void:
	# TODO: validate that at least two teams are registered.
	_set_match_state(MatchState.RUNNING)


func reset() -> void:
	_teams.clear()
	_out_of_fight.clear()
	set_tactical_pause(false)
	_set_match_state(MatchState.SETUP)


func set_tactical_pause(paused: bool) -> void:
	if is_tactical_paused == paused:
		return
	is_tactical_paused = paused
	get_tree().paused = paused
	tactical_pause_toggled.emit(paused)


# === Teams ===

func register_character(character: Node2D, team_id: int) -> void:
	if not _teams.has(team_id):
		_teams[team_id] = []
		_out_of_fight[team_id] = 0
	_teams[team_id].append(character)


func get_team(team_id: int) -> Array:
	return _teams.get(team_id, [])


func get_team_ids() -> Array[int]:
	return _teams.keys()


func are_enemies(team_a: int, team_b: int) -> bool:
	# TODO: replace with a relations table if alliances appear.
	return team_a != team_b


## Fraction of the team still able to fight, 0.0..1.0. Useful for morale.
func get_team_strength(team_id: int) -> float:
	var total := get_team(team_id).size()
	if total == 0:
		return 0.0
	return 1.0 - (float(_out_of_fight.get(team_id, 0)) / total)


# === Private ===

func _set_match_state(new_state: MatchState) -> void:
	if match_state == new_state:
		return
	match_state = new_state
	match_state_changed.emit(new_state)


func _mark_out_of_fight(character: Node2D) -> void:
	var team_id := _find_team_of(character)
	if team_id == NO_TEAM:
		push_warning("GameState: unregistered character left the fight: %s" % character.name)
		return
	_out_of_fight[team_id] += 1
	_check_end_conditions()


func _find_team_of(character: Node2D) -> int:
	for team_id: int in _teams:
		if _teams[team_id].has(character):
			return team_id
	return NO_TEAM


func _check_end_conditions() -> void:
	if match_state != MatchState.RUNNING:
		return
	var remaining: Array[int] = []
	var routed := false
	for team_id: int in _teams:
		var strength := get_team_strength(team_id)
		if strength <= 0.0:
			continue
		if strength <= 1.0 - ROUT_THRESHOLD:
			routed = true
			# TODO: routing should come from morale (band_routed event), not only counts.
			continue
		remaining.append(team_id)
	if remaining.size() == 1:
		_end_match(remaining[0], EndReason.ROUTED if routed else EndReason.ELIMINATED)


func _end_match(winner_team_id: int, reason: EndReason) -> void:
	_set_match_state(MatchState.ENDED)
	match_ended.emit(winner_team_id, reason)


func _on_event_bus_character_died(character: Node2D) -> void:
	_mark_out_of_fight(character)


func _on_event_bus_character_fled(character: Node2D) -> void:
	_mark_out_of_fight(character)
