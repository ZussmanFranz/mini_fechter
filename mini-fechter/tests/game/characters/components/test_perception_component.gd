extends GutTest
## Tests for PerceptionComponent: sight range, walls blocking the view,
## spotted/lost/forgotten signals, memory. Area overlaps and ray casts need a
## physics space, so real characters are added to the tree and a few physics
## frames are awaited. Characters scan every frame here (scan_interval = 0),
## so results do not depend on the random scan offset.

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


func test_emits_forgotten_on_death() -> void:
	await wait_physics_frames(PHYSICS_FRAMES)
	watch_signals(_observer.perception)
	_other.receive_hit(HitData.new(99999.0))
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_signal_emitted_with_parameters(_observer.perception, "character_forgotten", [_other])
	assert_false(_observer.perception.is_known(_other))


# === Memory ===

func test_remembers_character_that_left_sight() -> void:
	await wait_physics_frames(PHYSICS_FRAMES)
	_other.global_position = FAR
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_false(_observer.perception.can_see(_other))
	assert_true(_observer.perception.is_known(_other))
	assert_true(_observer.perception.get_known_characters().has(_other))


func test_remembers_last_known_position_not_current_one() -> void:
	await wait_physics_frames(PHYSICS_FRAMES)
	_other.global_position = FAR
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_eq(_observer.perception.get_last_known_position(_other), NEAR)


func test_forgets_after_memory_runs_out() -> void:
	_use_short_memory(0.1)
	await wait_physics_frames(PHYSICS_FRAMES)
	watch_signals(_observer.perception)
	_other.global_position = FAR
	await wait_seconds(0.3)
	assert_false(_observer.perception.is_known(_other))
	assert_signal_emitted_with_parameters(_observer.perception, "character_forgotten", [_other])


func test_unknown_character_has_no_position() -> void:
	_other.global_position = FAR
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_eq(_observer.perception.get_last_known_position(_other), Vector2.INF)
	assert_eq(_observer.perception.get_time_since_seen(_other), INF)


# === Reported / hearsay memory ===

func test_report_adds_hearsay_memory_without_marking_visible() -> void:
	_other.global_position = FAR
	await wait_physics_frames(PHYSICS_FRAMES)
	watch_signals(_observer.perception)
	var accepted := _observer.perception.report_character(_other, Vector2(500, 100), 1.0, 10.0)
	assert_true(accepted)
	assert_false(_observer.perception.can_see(_other))
	assert_true(_observer.perception.is_known(_other))
	assert_true(_observer.perception.is_hearsay(_other))
	assert_eq(_observer.perception.get_last_known_position(_other), Vector2(500, 100))
	assert_signal_emitted(_observer.perception, "character_reported")


func test_hearsay_does_not_overwrite_direct_sight_or_fresher_report() -> void:
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_false(_observer.perception.report_character(_other, Vector2(900, 0), 0.0, 10.0))

	_other.global_position = FAR
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_false(_observer.perception.report_character(_other, Vector2(900, 0), 2.0, 10.0))
	assert_eq(_observer.perception.get_last_known_position(_other), NEAR)


func test_stale_report_is_rejected() -> void:
	_other.global_position = FAR
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_false(_observer.perception.report_character(_other, FAR, 12.0, 10.0))
	assert_false(_observer.perception.is_known(_other))


func test_deactivate_clears_memory_and_stops_monitoring() -> void:
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_true(_observer.perception.can_see(_other))
	_observer.perception.deactivate()
	await wait_physics_frames(2)
	assert_false(_observer.perception.can_see(_other))
	assert_false(_observer.perception.is_known(_other))
	assert_false(_observer.perception.sight_area.monitoring)


func test_forget_drops_remembered_character_but_keeps_visible_one() -> void:
	await wait_physics_frames(PHYSICS_FRAMES)
	_observer.perception.forget(_other)
	assert_true(_observer.perception.can_see(_other), "visible character is not forgotten")

	_other.global_position = FAR
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_true(_observer.perception.is_known(_other))
	watch_signals(_observer.perception)
	_observer.perception.forget(_other)
	assert_false(_observer.perception.is_known(_other))
	assert_signal_emitted_with_parameters(_observer.perception, "character_forgotten", [_other])


func test_can_see_point_checks_range_and_walls() -> void:
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_true(_observer.perception.can_see_point(NEAR))
	assert_false(_observer.perception.can_see_point(FAR))
	_spawn_wall(NEAR / 2)
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_false(_observer.perception.can_see_point(NEAR))


# === Helpers ===

func _spawn(at: Vector2) -> Character:
	var character: Character = CharacterScene.instantiate()
	character.position = at
	# Before add_child: setup() picks the first scan offset from it.
	character.perception.scan_interval = 0.0
	add_child_autofree(character)
	return character


## Gives the observer its own stats copy, so the shared .tres stays untouched.
func _use_short_memory(seconds: float) -> void:
	_observer.stats = _observer.stats.duplicate()
	_observer.stats.sight_memory = seconds


func _spawn_wall(at: Vector2) -> void:
	var wall := StaticBody2D.new()
	wall.position = at
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(20, 200)
	shape.shape = rect
	wall.add_child(shape)
	add_child_autofree(wall)
