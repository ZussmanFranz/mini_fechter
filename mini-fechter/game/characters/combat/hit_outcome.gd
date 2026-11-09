class_name HitOutcome
extends RefCounted
## What a hit does to a particular character: decided by
## CombatComponent.resolve_hit(), applied by Character.receive_hit().
##
## Keeping the decision and its application apart means all hit rules (guard,
## guard break, knockback) live in one function that is easy to test, while
## Character only hands the numbers to its components.

enum Result {
	## Clean hit: health damage, full knockback.
	HIT,
	## Stopped by the guard: no health damage, costs stamina.
	BLOCKED,
	## Landed in the guard without enough stamina to hold it: no health damage,
	## the guard drops and the defender is stunned.
	GUARD_BROKEN,
}

var result: Result = Result.HIT
var health_damage: float = 0.0
## Current stamina to take.
var stamina_damage: float = 0.0
## Max stamina to take for the rest of the fight.
var stamina_max_damage: float = 0.0
## Velocity added to the defender.
var knockback: Vector2 = Vector2.ZERO
## Stun duration; 0 for no stun.
var stun: float = 0.0
