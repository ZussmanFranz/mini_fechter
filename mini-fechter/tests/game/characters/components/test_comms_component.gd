extends GutTest
## Tests for CommsComponent: wall attenuation rules, delivery to allies only,
## wall blocking, relay chain with hop limit and deduplication, cooldowns, and
## hearsay propagation into PerceptionComponent.

const CharacterScene := preload("res://game/characters/character.tscn")
const TOLERANCE := 0.001
const PHYSICS_FRAMES := 3


# === Pure rules ===

func test_effective_range_attenuates_per_wall() -> void:
	assert_almost_eq(CommsComponent.effective_range(400.0, 0, 0.4), 400.0, TOLERANCE)
	assert_almost_eq(CommsComponent.effective_range(400.0, 1, 0.4), 240.0, TOLERANCE)
	assert_almost_eq(CommsComponent.effective_range(400.0, 2, 0.4), 144.0, TOLERANCE)


func test_can_hear_respects_attenuated_range() -> void:
	assert_true(CommsComponent.can_hear(230.0, 400.0, 1, 0.4))
	assert_false(CommsComponent.can_hear(250.0, 400.0, 1, 0.4))


func test_should_relay_checks_hops_and_age() -> void:
	assert_true(CommsComponent.should_relay(1.0, 2, 6.0))
	assert_false(CommsComponent.should_relay(1.0, 0, 6.0), "no hops left")
	assert_false(CommsComponent.should_relay(6.0, 2, 6.0), "too old")


# === Delivery & walls ===

func test_shout_reaches_ally_in_range_and_reports_enemy_to_memory() -> void:
	var speaker := _spawn(Vector2.ZERO, 0, 300.0)
	var ally := _spawn(Vector2(200, 0), 0, 300.0)
	var enemy := _spawn(Vector2(-250, 0), 1, 300.0)
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_false(ally.perception.is_known(enemy), "ally does not know enemy yet")

	speaker.comms.broadcast_enemy_spotted(enemy)
	assert_false(ally.perception.can_see(enemy), "still not directly visible")
	assert_true(ally.perception.is_known(enemy), "known from comms")
	assert_true(ally.perception.is_hearsay(enemy))
	assert_eq(ally.perception.get_last_known_position(enemy), enemy.global_position)


func test_enemies_do_not_hear_allied_shouts() -> void:
	var speaker := _spawn(Vector2.ZERO, 0, 300.0)
	var enemy_listener := _spawn(Vector2(100, 0), 1, 300.0)
	var other_enemy := _spawn(Vector2(-250, 0), 1, 300.0)
	await wait_physics_frames(PHYSICS_FRAMES)
	watch_signals(enemy_listener.comms)
	speaker.comms.broadcast_enemy_spotted(other_enemy)
	assert_signal_not_emitted(enemy_listener.comms, "message_received")


func test_wall_muffles_voice_at_distance() -> void:
	var speaker := _spawn(Vector2.ZERO, 0, 300.0)
	var ally := _spawn(Vector2(250, 0), 0, 300.0)  # 300 * 0.6 = 180 < 250
	var enemy := _spawn(Vector2(-100, 0), 1, 300.0)
	_spawn_wall(Vector2(125, 0))
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_false(speaker.comms.can_reach(ally))
	watch_signals(ally.comms)
	speaker.comms.broadcast_enemy_spotted(enemy)
	assert_signal_not_emitted(ally.comms, "message_received")


func test_wall_still_allows_close_shout() -> void:
	var speaker := _spawn(Vector2.ZERO, 0, 300.0)
	var ally := _spawn(Vector2(120, 0), 0, 300.0)  # 300 * 0.6 = 180 >= 120
	_spawn_wall(Vector2(60, 0))
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_true(speaker.comms.can_reach(ally))


func test_two_walls_muffle_close_shout() -> void:
	var speaker := _spawn(Vector2.ZERO, 0, 300.0)
	var ally := _spawn(Vector2(120, 0), 0, 300.0)  # 1 wall = 180 >= 120; 2 walls = 108 < 120
	_spawn_wall(Vector2(40, 0))
	_spawn_wall(Vector2(80, 0))
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_false(speaker.comms.can_reach(ally))


# === Relay chain, cooldowns & deduplication ===

func test_relay_passes_message_along_chain_and_stops_at_hop_limit() -> void:
	# Chain spaced by 200 px with range 250 px: A -> B -> C (1 hop), D is 2nd hop.
	var a := _spawn(Vector2(0, 0), 0, 250.0)
	var b := _spawn(Vector2(200, 0), 0, 250.0)
	var c := _spawn(Vector2(400, 0), 0, 250.0)
	var d := _spawn(Vector2(600, 0), 0, 250.0)
	var enemy := _spawn(Vector2(-100, 0), 1, 250.0)
	for unit: Character in [a, b, c, d]:
		unit.comms.relay_delay = 0.05
		unit.comms.max_hops = 1
	await wait_physics_frames(PHYSICS_FRAMES)

	watch_signals(a.comms)
	watch_signals(b.comms)
	watch_signals(c.comms)
	watch_signals(d.comms)
	a.comms.broadcast_enemy_spotted(enemy)
	assert_signal_emit_count(b.comms, "message_received", 1)
	assert_signal_not_emitted(c.comms, "message_received")

	await wait_seconds(0.2)
	assert_signal_emit_count(c.comms, "message_received", 1, "B relayed to C (1 hop)")
	assert_signal_not_emitted(d.comms, "message_received", "hop limit reached at C")
	assert_signal_not_emitted(a.comms, "message_received", "A ignores its own echoed message")
	assert_true(c.perception.is_hearsay(enemy))


func test_shout_cooldown_prevents_spam() -> void:
	var speaker := _spawn(Vector2.ZERO, 0, 300.0)
	var enemy := _spawn(Vector2(100, 0), 1, 300.0)
	speaker.comms.shout_cooldown = 2.0
	await wait_physics_frames(PHYSICS_FRAMES)
	assert_not_null(speaker.comms.broadcast_enemy_spotted(enemy))
	assert_null(speaker.comms.broadcast_enemy_spotted(enemy), "blocked by cooldown")


func test_global_spotted_cooldown_throttles_burst_without_blocking_help() -> void:
	var speaker := _spawn(Vector2.ZERO, 0, 300.0)
	var enemy_a := _spawn(Vector2(100, 0), 1, 300.0)
	var enemy_b := _spawn(Vector2(100, 40), 1, 300.0)
	speaker.comms.spotted_global_cooldown = 0.5
	await wait_physics_frames(PHYSICS_FRAMES)

	assert_not_null(speaker.comms.broadcast_enemy_spotted(enemy_a))
	assert_null(speaker.comms.broadcast_enemy_spotted(enemy_b),
			"second enemy in same frame is throttled by global cooldown")
	assert_not_null(speaker.comms.broadcast_help_needed(enemy_a),
			"help call is not blocked by enemy-spotted burst cooldown")

	speaker.comms.tick(0.55)
	assert_not_null(speaker.comms.broadcast_enemy_spotted(enemy_b),
			"allowed again once global cooldown elapses")


func test_has_seen_message_tracks_sent_and_received_ids() -> void:
	var speaker := _spawn(Vector2.ZERO, 0, 300.0)
	var ally := _spawn(Vector2(150, 0), 0, 300.0)
	var enemy := _spawn(Vector2(-100, 0), 1, 300.0)
	await wait_physics_frames(PHYSICS_FRAMES)

	var msg := speaker.comms.broadcast_enemy_spotted(enemy)
	assert_not_null(msg)
	assert_true(speaker.comms.has_seen_message(msg.id))
	assert_true(ally.comms.has_seen_message(msg.id))
	assert_false(ally.comms.has_seen_message(msg.id + 999))


# === Helpers ===

func _spawn(at: Vector2, team_id: int, voice_range: float) -> Character:
	var character: Character = CharacterScene.instantiate()
	character.position = at
	character.team_id = team_id
	character.stats = character.stats.duplicate()
	character.stats.comms_range = voice_range
	# Tiny sight_range keeps automatic spotted-shouts from firing before tests call broadcast_*().
	character.stats.sight_range = 1.0
	character.perception.scan_interval = 0.0
	add_child_autofree(character)
	return character


func _spawn_wall(at: Vector2) -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	wall.position = at
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(20, 400)
	shape.shape = rect
	wall.add_child(shape)
	add_child_autofree(wall)
