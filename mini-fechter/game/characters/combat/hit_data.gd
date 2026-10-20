class_name HitData
extends RefCounted
## One hit landing on a character.
##
## Passed as an object, so new properties (stamina damage, stagger, knockback)
## can be added later without changing every function that handles hits.

var damage: float = 0.0
## Who dealt the hit. Null for hits without an attacker (environment, debug).
var source: Character = null
## Normalized direction the hit travels in, from attacker to target.
var direction: Vector2 = Vector2.ZERO


func _init(hit_damage: float = 0.0, hit_source: Character = null,
		hit_direction: Vector2 = Vector2.ZERO) -> void:
	damage = hit_damage
	source = hit_source
	direction = hit_direction
