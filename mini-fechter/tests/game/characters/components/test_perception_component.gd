extends GutTest
## Tests for PerceptionComponent: sight range, walls blocking the view,
## spotted/lost signals. Area overlaps and ray casts need a physics space, so
## real characters are added to the tree and a few physics frames are awaited.

const CharacterScene := preload("res://game/characters/character.tscn")
## Default CharacterStats.sight_range is 300 px.
const NEAR := Vector2(200, 0)
const FAR := Vector2(400, 0)
const PHYSICS_FRAMES := 3

var _observer: Character
var _other: Character


func before_each() -> void:
	_observer = _spawn(Vector2.ZERO)
	_other = _spawn(NEAR)


func test_sees_character_in_range() -> void:
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_true(_observer.perception.can_see(_other))


func test_does_not_see_character_out_of_range() -> void:
	_other.global_position = FAR
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_false(_observer.perception.can_see(_other))


func test_does_not_see_itself() -> void:
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_false(_observer.perception.get_visible_characters().has(_observer))


func test_wall_blocks_line_of_sight() -> void:
	_spawn_wall(NEAR / 2)
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_false(_observer.perception.can_see(_other))


func test_emits_spotted_once_and_lost_on_death() -> void:
	watch_signals(_observer.perception)
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_signal_emit_count(_observer.perception, "character_spotted", 1)

	_other.receive_hit(HitData.new(99999.0))
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_signal_emitted_with_parameters(_observer.perception, "character_lost", [_other])
	assert_false(_observer.perception.can_see(_other))


# === Helpers ===

func _spawn(at: Vector2) -> Character:
	var character: Character = CharacterScene.instantiate()
	character.position = at
	add_child_autofree(character)
	return character


func _spawn_wall(at: Vector2) -> void:
	var wall := StaticBody2D.new()
	wall.position = at
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(20, 200)
	shape.shape = rect
	wall.add_child(shape)
	add_child_autofree(wall)
