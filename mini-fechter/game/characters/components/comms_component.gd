class_name CommsComponent
extends Node
## Voice communication between allies: shouts "enemy spotted" and "help needed",
## attenuates voice range through walls, and relays heard messages down a chain
## with delay, staleness limit and hop cap.
##
## Uses physics queries (circle on character_mask + wall raycasts on
## wall_blocker_mask) instead of searching GameState, so voice respects geometry
## and works identically for allies and enemies.
## Never modifies PerceptionComponent directly: Character connects to
## `message_received` and updates perception.

## A shout or relay was sent from `sender` to `recipients` (may be empty).
signal message_sent(sender: Character, message: CommsMessage, recipients: Array[Character])
## A new, fresh message from an ally was heard by this character.
signal message_received(message: CommsMessage)

## Upper bound on bodies returned by one voice-range physics query.
const MAX_QUERY_RESULTS := 64
## Upper bound on wall intersections counted along one ray.
const MAX_WALL_STEPS := 8

## Physics layers for potential listeners (characters layer).
@export_flags_2d_physics var character_mask: int = 2
## Physics layers that muffle voice (world / buildings layer).
@export_flags_2d_physics var wall_blocker_mask: int = 1
## Fraction of remaining voice range lost per wall between speaker and listener.
## 0.4 keeps 60% after 1 wall, 36% after 2 walls, 21.6% after 3 walls.
@export_range(0.0, 1.0, 0.05) var wall_attenuation: float = 0.4
## Maximum number of times a message may be relayed after the initial shout.
@export_range(0, 6, 1) var max_hops: int = 2
## Seconds a listener waits before relaying a heard message.
@export_range(0.0, 5.0, 0.05, "suffix:s") var relay_delay: float = 0.4
## Messages older than this are neither accepted nor relayed.
@export_range(0.5, 30.0, 0.5, "suffix:s") var max_message_age: float = 6.0
## Minimum seconds between repeated shouts about the same enemy (or help calls).
@export_range(0.0, 20.0, 0.1, "suffix:s") var shout_cooldown: float = 2.0
## Minimum seconds between any two ENEMY_SPOTTED shouts from this character,
## preventing burst spikes when several enemies enter sight in the same frame.
## Does not throttle HELP_NEEDED shouts.
@export_range(0.0, 5.0, 0.05, "suffix:s") var spotted_global_cooldown: float = 0.35


class PendingRelay:
	var message: CommsMessage
	var time_left: float
	var elapsed: float = 0.0


var _character: Character = null
## Own clock, advanced only in tick(): stands still during the tactical pause.
var _clock: float = 0.0
## Message IDs already sent or received -> clock time recorded (deduplication).
var _seen_messages: Dictionary[int, float] = {}
## Enemy -> clock time when another ENEMY_SPOTTED shout about it is allowed.
var _enemy_cooldowns: Dictionary[Character, float] = {}
var _spotted_cooldown_until: float = 0.0
var _help_cooldown_until: float = 0.0
var _relay_queue: Array[PendingRelay] = []
## Reused across voice queries to avoid per-shout allocations.
var _query_shape: CircleShape2D = CircleShape2D.new()
var _query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()


## Called by the owning Character before any tick().
func setup(character: Character) -> void:
	_character = character
	_query.shape = _query_shape
	_query.exclude = [character.get_rid()]
	clear()


## Drops pending relays and resets cooldowns (e.g. on death or setup).
func clear() -> void:
	_relay_queue.clear()
	_seen_messages.clear()
	_enemy_cooldowns.clear()
	_spotted_cooldown_until = 0.0
	_help_cooldown_until = 0.0


# === Queries ===

## Base voice range in open space, read from CharacterStats.
func get_range() -> float:
	if _character == null or _character.stats == null:
		return 0.0
	return _character.stats.comms_range


## True if this character has already sent or heard the given message ID.
func has_seen_message(message_id: int) -> bool:
	return _seen_messages.has(message_id)


## True if `other` is a living ally currently within attenuated voice range.
## Used both for shout delivery and (in Block 5) for captain order availability.
func can_reach(other: Character) -> bool:
	if _character == null or not _character.is_alive():
		return false
	if other == null or other == _character or not other.is_alive():
		return false
	if GameState.are_enemies(_character.team_id, other.team_id):
		return false
	var base_range := get_range()
	if base_range <= 0.0:
		return false
	var from := _character.global_position
	var to := other.global_position
	return _can_hear_through_walls(from, to, from.distance_to(to), base_range)


## All living allies currently within attenuated voice range.
func get_reachable_allies() -> Array[Character]:
	return _find_reachable_allies()


# === Broadcasting & receiving ===

## Shouts that `enemy` was spotted at its current position. Returns the message
## sent, or null if invalid or still on cooldown.
func broadcast_enemy_spotted(enemy: Character) -> CommsMessage:
	if _character == null or not _character.is_alive():
		return null
	if enemy == null or not enemy.is_alive():
		return null
	if not GameState.are_enemies(_character.team_id, enemy.team_id):
		return null
	if _clock < _spotted_cooldown_until or _clock < _enemy_cooldowns.get(enemy, -INF):
		return null
	_spotted_cooldown_until = _clock + spotted_global_cooldown
	_enemy_cooldowns[enemy] = _clock + shout_cooldown
	var message := CommsMessage.new(CommsMessage.Kind.ENEMY_SPOTTED, _character.team_id,
			_character, enemy, enemy.global_position, max_hops)
	_deliver(message)
	return message


## Shouts for help, optionally naming the threat that caused the alarm.
## Returns the message sent, or null if dead or on cooldown.
func broadcast_help_needed(threat: Character = null) -> CommsMessage:
	if _character == null or not _character.is_alive():
		return null
	if _clock < _help_cooldown_until:
		return null
	_help_cooldown_until = _clock + shout_cooldown
	var subject: Character = threat if threat != null and threat.is_alive() \
			and GameState.are_enemies(_character.team_id, threat.team_id) else null
	var where: Vector2 = subject.global_position if subject != null else _character.global_position
	var message := CommsMessage.new(CommsMessage.Kind.HELP_NEEDED, _character.team_id,
			_character, subject, where, max_hops)
	_deliver(message)
	return message


## Entry point for a message heard from an ally. Ignores dead listeners, enemy
## messages, duplicates and stale news. Queues a relay if hops remain.
## Returns true if the message was accepted.
func receive_message(message: CommsMessage) -> bool:
	if _character == null or not _character.is_alive() or message == null:
		return false
	if GameState.are_enemies(_character.team_id, message.team_id):
		return false
	if message.age >= max_message_age:
		return false
	if _seen_messages.has(message.id):
		return false

	_seen_messages[message.id] = _clock
	message_received.emit(message)
	if should_relay(message.age + relay_delay, message.hops_left, max_message_age):
		var pending := PendingRelay.new()
		pending.message = message
		pending.time_left = relay_delay
		_relay_queue.append(pending)
	return true


# === Per-frame update (called by Character) ===

func tick(delta: float) -> void:
	_clock += delta
	_tick_relays(delta)
	_prune_caches()


# === Pure rules (unit-tested) ===

## Voice range remaining after passing through `walls` obstacles.
static func effective_range(base_range: float, walls: int, attenuation: float) -> float:
	if base_range <= 0.0:
		return 0.0
	var factor := clampf(1.0 - attenuation, 0.0, 1.0)
	return base_range * pow(factor, float(maxi(walls, 0)))


## True when `distance` is within the wall-attenuated voice range.
static func can_hear(distance: float, base_range: float, walls: int,
		attenuation: float) -> bool:
	return distance <= effective_range(base_range, walls, attenuation)


## True when a message still has hops left and will not be stale when sent.
static func should_relay(age: float, hops_left: int, max_age: float) -> bool:
	return hops_left > 0 and age < max_age


# === Private ===

func _deliver(message: CommsMessage) -> void:
	_seen_messages[message.id] = _clock
	var recipients: Array[Character] = []
	for ally in _find_reachable_allies(message.id):
		if ally.receive_comms(message):
			recipients.append(ally)
	message_sent.emit(_character, message, recipients)


## Finds living allies within attenuated voice range. When `skip_message_id` is
## given, allies without CommsComponent or who already heard that message are
## skipped before any wall raycasts run.
func _find_reachable_allies(skip_message_id: int = -1) -> Array[Character]:
	var result: Array[Character] = []
	if _character == null or not _character.is_alive() or not _character.is_inside_tree():
		return result
	var base_range := get_range()
	if base_range <= 0.0:
		return result

	var from := _character.global_position
	_query_shape.radius = base_range
	_query.transform = Transform2D(0.0, from)
	_query.collision_mask = character_mask

	var space := _character.get_world_2d().direct_space_state
	for hit: Dictionary in space.intersect_shape(_query, MAX_QUERY_RESULTS):
		var other := hit.get("collider") as Character
		if other == null or other == _character or not other.is_alive():
			continue
		if GameState.are_enemies(_character.team_id, other.team_id):
			continue
		if skip_message_id >= 0 and (other.comms == null \
				or other.comms.has_seen_message(skip_message_id)):
			continue
		var to := other.global_position
		if _can_hear_through_walls(from, to, from.distance_to(to), base_range):
			result.append(other)
	return result


## Checks whether voice reaches `to` through any intervening walls, stopping as
## soon as attenuation drops the remaining range below `distance`.
func _can_hear_through_walls(from: Vector2, to: Vector2,
		distance: float, base_range: float) -> bool:
	if distance > base_range:
		return false
	if _character == null or not _character.is_inside_tree() or wall_attenuation <= 0.0:
		return true
	var space := _character.get_world_2d().direct_space_state
	var exclude: Array[RID] = []
	var walls := 0
	for _step: int in MAX_WALL_STEPS:
		var query := PhysicsRayQueryParameters2D.create(from, to, wall_blocker_mask, exclude)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return true
		walls += 1
		if not can_hear(distance, base_range, walls, wall_attenuation):
			return false
		var rid: Variant = hit.get("rid")
		if rid is RID and (rid as RID).is_valid():
			exclude.append(rid as RID)
		else:
			break
	return true


func _tick_relays(delta: float) -> void:
	var i := 0
	while i < _relay_queue.size():
		var entry := _relay_queue[i]
		entry.time_left -= delta
		entry.elapsed += delta
		if entry.time_left > 0.0:
			i += 1
			continue
		_relay_queue.remove_at(i)
		var relayed := entry.message.for_relay(entry.elapsed)
		if relayed.age < max_message_age:
			_deliver(relayed)


func _prune_caches() -> void:
	var cutoff := _clock - max_message_age * 2.0
	if cutoff > 0.0:
		for msg_id: int in _seen_messages.keys():
			if _seen_messages[msg_id] < cutoff:
				_seen_messages.erase(msg_id)
	for enemy: Character in _enemy_cooldowns.keys():
		if not is_instance_valid(enemy) or not enemy.is_alive() \
				or _enemy_cooldowns[enemy] <= _clock:
			_enemy_cooldowns.erase(enemy)
