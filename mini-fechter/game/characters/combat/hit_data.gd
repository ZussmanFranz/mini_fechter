class_name HitData
extends RefCounted
## One hit landing on a character.
##
## Passed as an object, so new properties can be added later without changing
## every function that handles hits. Carries plain values, not the AttackData,
## so hits without a weapon (environment, debug) work the same way.

## Target's health taken by a clean hit.
var damage: float = 0.0
## Target's max stamina lost on every hit, blocked or not.
var stamina_max_damage: float = 0.0
## Target's current stamina taken if the hit lands in their guard.
var block_stamina_damage: float = 0.0
## Target's stun if the hit breaks their guard.
var guard_break_stun: float = 0.0
## Speed the hit pushes the target with, before the target's multipliers.
var knockback: float = 0.0
## Who dealt the hit. Null for hits without an attacker (environment, debug).
var source: Character = null
## Normalized direction the hit travels in, from attacker to target.
var direction: Vector2 = Vector2.ZERO


func _init(hit_damage: float = 0.0, hit_source: Character = null,
		hit_direction: Vector2 = Vector2.ZERO) -> void:
	damage = hit_damage
	source = hit_source
	direction = hit_direction


## A hit carrying all target-side values of an attack.
static func from_attack(attack: AttackData, hit_source: Character,
		hit_direction: Vector2) -> HitData:
	var hit := HitData.new(attack.damage, hit_source, hit_direction)
	hit.stamina_max_damage = attack.stamina_max_damage
	hit.block_stamina_damage = attack.block_stamina_damage
	hit.guard_break_stun = attack.guard_break_stun
	hit.knockback = attack.knockback
	return hit
