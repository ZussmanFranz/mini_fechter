class_name PerceptionComponent
extends Node
## Knows which living characters this character sees, and remembers for a
## while the ones it has lost sight of.
##
## A character is seen when it is inside the sight area and nothing on
## sight_blocker_mask (walls) lies on the straight line between the two.
## Other characters do not block the view.
##
## Sight is updated every scan_interval seconds, not every physics frame: AI
## decisions do not need more, and a scan casts one ray per character in range.
## Each character starts at a random offset, so they do not all scan in the
## same frame.
##
## A character that leaves sight stays known, with its last known position,
## for CharacterStats.sight_memory seconds. Memory time stands still while the
## game is paused. Dead characters are forgotten at once.
##
## It only reports what is seen. Who counts as an enemy is decided by the
## reader (GameState.are_enemies), so allies are reported too.

## Came into sight.
signal character_spotted(character: Character)
## Left sight. Still known until character_forgotten.
signal character_lost(character: Character)
## No longer known: memory ran out, or the character died.
signal character_forgotten(character: Character)

## Circle of sight. Must be a child of the Character so it follows the body.
## Its radius is taken from CharacterStats.sight_range in setup().
@export var sight_area: Area2D
## Physics layers that block line of sight.
@export_flags_2d_physics var sight_blocker_mask: int = 1
## Seconds between scans. 0 scans every physics frame.
@export_range(0.0, 1.0, 0.01, "suffix:s") var scan_interval: float = 0.15

var _character: Character = null
# Corpses stay in the scene (see Character._die), so tracked characters are never freed.
# TODO: drop freed characters here once bodies can be removed from the fight.
## Seen at the last scan.
var _visible: Array[Character] = []
## Everyone known (seen or remembered): where and when they were last seen.
var _last_known_position: Dictionary[Character, Vector2] = {}
var _last_seen_time: Dictionary[Character, float] = {}
## Own clock. Advances only in tick(), so memory does not fade during a pause.
var _clock: float = 0.0
var _scan_left: float = 0.0
## The sight area's collision shape node and its circle, found in setup().
var _sight_shape_node: CollisionShape2D = null
var _sight_circle: CircleShape2D = null


## Called by the owning Character before any tick().
func setup(character: Character) -> void:
	_character = character
	# Spread the first scans of all characters over one interval.
	_scan_left = randf() * scan_interval
	if sight_area == null:
		push_error("PerceptionComponent on '%s' has no sight Area2D assigned." % character.name)
		return
	_sight_shape_node = sight_area.get_node("CollisionShape2D") as CollisionShape2D
	if _sight_shape_node != null:
		_sight_circle = _sight_shape_node.shape as CircleShape2D
	if _sight_circle == null:
		push_error("PerceptionComponent on '%s': sight area needs a CircleShape2D." % character.name)
	elif character.stats != null:
		_sight_circle.radius = character.stats.sight_range


# === Queries ===

## Seen at the last scan and still alive.
func can_see(other: Character) -> bool:
	return _visible.has(other) and other.is_alive()


## Seen now or remembered, and still alive.
func is_known(other: Character) -> bool:
	return _last_seen_time.has(other) and other.is_alive()


## Living characters seen at the last scan. A copy: changing it does not
## affect the component.
func get_visible_characters() -> Array[Character]:
	var result: Array[Character] = []
	for other in _visible:
		if other.is_alive():
			result.append(other)
	return result


## Living characters that are seen or remembered.
func get_known_characters() -> Array[Character]:
	var result: Array[Character] = []
	for other: Character in _last_seen_time:
		if other.is_alive():
			result.append(other)
	return result


## Where other is: its real position while seen, its last known position while
## remembered. Vector2.INF if other is not known.
func get_last_known_position(other: Character) -> Vector2:
	if can_see(other):
		return other.global_position
	return _last_known_position.get(other, Vector2.INF)


## World position of the sight circle's center, as the physics engine uses it.
func get_sight_center() -> Vector2:
	if _sight_shape_node == null:
		return _character.global_position if _character != null else Vector2.ZERO
	return _sight_shape_node.global_position


## Real radius of the sight circle, as the physics engine uses it: the shape's
## radius scaled by the shape node's global scale. 0 without a valid shape.
func get_sight_radius() -> float:
	if _sight_shape_node == null or _sight_circle == null:
		return 0.0
	var scale := _sight_shape_node.global_transform.get_scale().abs()
	return _sight_circle.radius * maxf(scale.x, scale.y)


## Seconds since other was last seen: 0 while seen, INF if not known.
func get_time_since_seen(other: Character) -> float:
	if can_see(other):
		return 0.0
	if not _last_seen_time.has(other):
		return INF
	return _clock - _last_seen_time[other]


# === Per-frame update (called by Character) ===

func tick(delta: float) -> void:
	if sight_area == null:
		return
	_clock += delta
	_scan_left -= delta
	if _scan_left > 0.0:
		return
	_scan_left = scan_interval
	_scan()
	_forget_stale()


# === Private ===

func _scan() -> void:
	var seen: Array[Character] = []
	var center := get_sight_center()
	var radius := get_sight_radius()
	for body in sight_area.get_overlapping_bodies():
		var other := body as Character
		if other == null or other == _character or not other.is_alive():
			continue
		if center.distance_squared_to(other.global_position) > radius * radius:
			continue
		if _has_line_of_sight(other):
			seen.append(other)

	for other in _visible:
		if not seen.has(other):
			character_lost.emit(other)
	for other in seen:
		if not _visible.has(other):
			character_spotted.emit(other)
		_last_known_position[other] = other.global_position
		_last_seen_time[other] = _clock
	_visible = seen


## Forgets the dead and those not seen for longer than the memory lasts.
func _forget_stale() -> void:
	var memory := _character.stats.sight_memory if _character.stats != null else 0.0
	# Iterate a copy of the keys: _forget() erases from the dictionary.
	for other: Character in _last_seen_time.keys():
		if _visible.has(other):
			continue
		if not other.is_alive() or _clock - _last_seen_time[other] > memory:
			_forget(other)


func _forget(other: Character) -> void:
	_last_known_position.erase(other)
	_last_seen_time.erase(other)
	character_forgotten.emit(other)


func _has_line_of_sight(other: Character) -> bool:
	var query := PhysicsRayQueryParameters2D.create(
			_character.global_position, other.global_position, sight_blocker_mask)
	return _character.get_world_2d().direct_space_state.intersect_ray(query).is_empty()
