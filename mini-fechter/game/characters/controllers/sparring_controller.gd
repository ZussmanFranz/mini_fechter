class_name SparringController
extends AIController
## DEBUG: a training partner for testing combat by hand.
##
## Walks like AIController (debug move orders reach it too), but has no GOAP
## agent: its behaviour is scripted below.
## Knows about enemies ONLY through its PerceptionComponent, like the GOAP agent
## will: an enemy it sees, or one it still remembers at its last known position.
## Depending on the settings it chases that enemy, holds its guard and attacks
## the enemy when it sees it within reach. Toggle the settings in the inspector,
## even while the game runs. Replaced by the GOAP agent later; test scenes only.

## Keep the guard up while it knows about an enemy and is not attacking.
@export var hold_guard: bool = true
## Attack a seen enemy within the attack's reach.
@export var attack_enabled: bool = false
## Walk up to the enemy: to its real position while seen, to its last known
## position while only remembered. Overrides move orders while an enemy is known.
@export var chase_enabled: bool = false
## Pause between attacks, counted from the start of each one.
@export_range(0.0, 10.0, 0.1, "suffix:s") var attack_interval: float = 1.5
## How often the chase path is rebuilt; every frame would be wasteful.
@export_range(0.05, 2.0, 0.05, "suffix:s") var chase_repath_interval: float = 0.3

var _attack_cooldown: float = 0.0
var _repath_left: float = 0.0


func _on_setup() -> void:
	super._on_setup()
	if character.perception == null:
		push_error("SparringController on '%s' needs a PerceptionComponent." % character.name)


## Scripted behaviour instead of GOAP.
func _create_agent() -> GoapAgent:
	return null


func tick(delta: float) -> void:
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	_repath_left = maxf(_repath_left - delta, 0.0)

	var enemy := _find_nearest_known_enemy()
	if chase_enabled and enemy != null:
		_chase(enemy)
	# Walking along the current path (move order or chase) is AIController's job.
	super.tick(delta)

	var locomotion := character.locomotion
	if enemy == null:
		character.set_guarding(false)
		if locomotion != null:
			# Nobody to watch: face the way it walks.
			locomotion.clear_look_target()
		return
	if locomotion != null:
		# Faces the enemy (or where it was last seen) even while walking,
		# so the guard covers it.
		locomotion.set_look_target(_where_is(enemy))

	var sees_enemy := character.perception.can_see(enemy)
	if attack_enabled and sees_enemy and _attack_cooldown <= 0.0 and _is_in_reach(enemy):
		if character.try_attack():
			_attack_cooldown = attack_interval
	character.set_guarding(hold_guard)


# === Private ===

func _chase(enemy: Character) -> void:
	var navigation := character.navigation
	if navigation == null:
		return
	# Only a seen enemy can be "in reach"; a remembered one is chased to the spot.
	if character.perception.can_see(enemy) and _is_in_reach(enemy):
		navigation.stop()
	elif _repath_left <= 0.0:
		navigation.move_to(_where_is(enemy))
		_repath_left = chase_repath_interval


func _is_in_reach(enemy: Character) -> bool:
	var combat := character.combat
	if combat == null or combat.attack == null:
		return false
	return character.global_position.distance_to(enemy.global_position) <= combat.attack.reach


## Real position while seen, last known position while remembered.
func _where_is(enemy: Character) -> Vector2:
	return character.perception.get_last_known_position(enemy)


## Nearest enemy the character sees or remembers, judged by where it believes
## the enemy is. Never looks past perception.
func _find_nearest_known_enemy() -> Character:
	var perception := character.perception
	if perception == null:
		return null
	var nearest: Character = null
	var nearest_distance := INF
	for other in perception.get_known_characters():
		if not GameState.are_enemies(character.team_id, other.team_id):
			continue
		var distance := character.global_position.distance_to(_where_is(other))
		if distance < nearest_distance:
			nearest = other
			nearest_distance = distance
	return nearest
