class_name PerceptionComponent
extends Node
## Knows which living characters this character can see right now.
##
## A character is seen when it is inside the sight area and nothing on
## sight_blocker_mask (walls) lies on the straight line between the two.
## Other characters do not block the view.
##
## It only reports what is seen. Who counts as an enemy is decided by the
## reader (GameState.are_enemies), so allies are reported too.

signal character_spotted(character: Character)
signal character_lost(character: Character)

## Circle of sight. Must be a child of the Character so it follows the body.
## Its radius is taken from CharacterStats.sight_range in setup().
@export var sight_area: Area2D
## Physics layers that block line of sight.
@export_flags_2d_physics var sight_blocker_mask: int = 1

var _character: Character = null
# Corpses stay in the scene (see Character._die), so tracked characters are never freed.
# TODO: drop freed characters here once bodies can be removed from the fight.
var _visible: Array[Character] = []


## Called by the owning Character before any tick().
func setup(character: Character) -> void:
	_character = character
	if sight_area == null:
		push_error("PerceptionComponent on '%s' has no sight Area2D assigned." % character.name)
		return
	var shape := sight_area.get_node("CollisionShape2D") as CollisionShape2D
	var circle := shape.shape as CircleShape2D if shape != null else null
	if circle == null:
		push_error("PerceptionComponent on '%s': sight area needs a CircleShape2D." % character.name)
	elif character.stats != null:
		circle.radius = character.stats.sight_range


# === Queries ===

func can_see(other: Character) -> bool:
	return _visible.has(other)


## Characters seen this frame. A copy: changing it does not affect the component.
func get_visible_characters() -> Array[Character]:
	return _visible.duplicate()


# === Per-frame update (called by Character) ===

func tick(_delta: float) -> void:
	if sight_area == null:
		return
	var seen: Array[Character] = []
	for body in sight_area.get_overlapping_bodies():
		var other := body as Character
		if other == null or other == _character or not other.is_alive():
			continue
		if _has_line_of_sight(other):
			seen.append(other)

	for other in _visible:
		if not seen.has(other):
			character_lost.emit(other)
	for other in seen:
		if not _visible.has(other):
			character_spotted.emit(other)
	_visible = seen


# === Private ===

func _has_line_of_sight(other: Character) -> bool:
	var query := PhysicsRayQueryParameters2D.create(
			_character.global_position, other.global_position, sight_blocker_mask)
	return _character.get_world_2d().direct_space_state.intersect_ray(query).is_empty()
