class_name SparringController
extends AIController
## DEBUG: a training partner for testing combat by hand.
##
## Walks like AIController: debug move orders (ClickMoveOrders) reach it too.
## Turns to the nearest living enemy within engage_range and, depending on the
## settings, chases it, holds its guard and/or attacks when it is in reach.
## Toggle the settings in the inspector, even while the game runs.
## Replaced by the GOAP agent later; put it in test scenes only.

## Keep the guard up whenever not attacking.
@export var hold_guard: bool = true
## Attack when the enemy is within the attack's reach.
@export var attack_enabled: bool = false
## Walk up to the enemy until it is within reach. Overrides move orders while
## an enemy is within engage_range.
@export var chase_enabled: bool = false
## Pause between attacks, counted from the start of each one.
@export_range(0.0, 10.0, 0.1, "suffix:s") var attack_interval: float = 1.5
## Enemies further than this are ignored.
@export_range(0.0, 2000.0, 10.0, "suffix:px") var engage_range: float = 250.0
## How often the chase path is rebuilt; every frame would be wasteful.
@export_range(0.05, 2.0, 0.05, "suffix:s") var chase_repath_interval: float = 0.3

var _attack_cooldown: float = 0.0
var _repath_left: float = 0.0


func tick(delta: float) -> void:
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	_repath_left = maxf(_repath_left - delta, 0.0)

	var enemy := _find_nearest_enemy()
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
		# Keeps facing the enemy even while walking, so the guard covers it.
		locomotion.set_look_target(enemy.global_position)

	if attack_enabled and _attack_cooldown <= 0.0 and _is_in_reach(enemy):
		if character.try_attack():
			_attack_cooldown = attack_interval
	character.set_guarding(hold_guard)


# === Private ===

func _chase(enemy: Character) -> void:
	var navigation := character.navigation
	if navigation == null:
		return
	if _is_in_reach(enemy):
		navigation.stop()
	elif _repath_left <= 0.0:
		navigation.move_to(enemy.global_position)
		_repath_left = chase_repath_interval


func _is_in_reach(enemy: Character) -> bool:
	var combat := character.combat
	if combat == null or combat.attack == null:
		return false
	return character.global_position.distance_to(enemy.global_position) <= combat.attack.reach


func _find_nearest_enemy() -> Character:
	var nearest: Character = null
	var nearest_distance := engage_range
	for team_id: int in GameState.get_team_ids():
		if not GameState.are_enemies(character.team_id, team_id):
			continue
		# Variant, not Character: assigning a freed instance to a typed variable errors.
		for member: Variant in GameState.get_team(team_id):
			if not is_instance_valid(member):
				continue
			var other := member as Character
			if other == null or not other.is_alive():
				continue
			var distance := character.global_position.distance_to(other.global_position)
			if distance <= nearest_distance:
				nearest = other
				nearest_distance = distance
	return nearest
