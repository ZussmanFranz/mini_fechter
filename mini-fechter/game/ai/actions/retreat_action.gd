class_name RetreatAction
extends GoapAction
## Steps back from the threats, facing them, until safe or no step exists.
##
## A retreat point is a candidate position on the navigation mesh that is
## farther from the nearest threat than the fighter is now, reachable without a
## long detour and without passing closer to any threat. is_valid() and
## get_cost() are asked by the planner in the same tick, so the chosen point is
## cached per physics frame and computed once.
##
## Once running, the fighter keeps walking toward its chosen point as long as
## that point still gains distance and stays safe, instead of demanding a brand
## new retreat_min_gain from scratch every think near a wall.
##
## No point (cornered, back to a wall, enemies on several sides) means the
## action is invalid, and the planner falls back to Guard or Kill.

## No retreat point was found.
const NO_POINT := Vector2.INF
## Length below which the away direction counts as zero (threats on opposite
## sides cancel out).
const EPSILON := 0.0001
## Minimum remaining gain to keep walking toward the current retreat point.
const KEEP_POINT_MIN_GAIN := 8.0

var _active: bool = false
var _time_left: float = 0.0
var _repath_left: float = 0.0
var _frame: int = -1
var _point: Vector2 = NO_POINT
var _path_length: float = 0.0


# === GoapAction ===

func _init() -> void:
	name = &"Retreat"
	effects[Facts.IN_DANGER] = false
	base_cost = 1.0


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	var body := me.character
	if body == null or body.navigation == null or body.navigation.agent == null:
		return false
	if _living_threat_positions(me.blackboard).is_empty():
		return false
	# While already walking to a chosen retreat point, keep it valid until
	# arrival or _repath() finds that the route was cut off.
	if _active:
		return _point != NO_POINT
	return _compute_point(me) != NO_POINT


func get_cost(agent: Object) -> float:
	var me := agent as GoapAgent
	if _active and _point != NO_POINT:
		return cost_for_length(_path_length, me.tuning)
	if _compute_point(me) == NO_POINT:
		return base_cost
	return cost_for_length(_path_length, me.tuning)


func enter(agent: Object) -> void:
	var me := agent as GoapAgent
	_active = true
	_time_left = me.tuning.retreat_timeout
	_repath_left = 0.0
	_frame = -1
	me.character.set_guarding(false)
	me.character.call_for_help(_nearest_threat(me.character.global_position, me.blackboard))
	_repath(me)
	

func tick(agent: Object, delta: float) -> Status:
	var me := agent as GoapAgent
	var body := me.character
	if body == null or body.navigation == null:
		return Status.FAILED
	if _point == NO_POINT:
		return Status.FAILED

	_time_left -= delta
	if _time_left <= 0.0:
		return Status.FAILED
	if body.navigation.is_finished():
		return Status.SUCCEEDED
	if body.navigation.is_stalled(me.tuning.retreat_stall_timeout):
		return Status.FAILED

	_repath_left -= delta
	if _repath_left <= 0.0:
		_repath(me)
		if _point == NO_POINT:
			return Status.FAILED
	_update_look(me)
	return Status.RUNNING


func exit(agent: Object) -> void:
	_active = false
	_point = NO_POINT
	var body := (agent as GoapAgent).character
	if body == null:
		return
	if body.navigation != null:
		body.navigation.stop()
	if body.locomotion != null:
		body.locomotion.clear_look_target()


# === Rules (pure, unit-tested) ===

## Sum of the unit vectors "from each threat to me", each weighted by
## 1 / distance, so near threats count more. Normalized; ZERO when the threats
## cancel out (enemies on opposite sides).
static func away_direction(my_position: Vector2, threat_positions: Array[Vector2]) -> Vector2:
	var away := Vector2.ZERO
	for threat in threat_positions:
		var to_me := my_position - threat
		var distance := to_me.length()
		if distance <= EPSILON:
			continue
		away += to_me / (distance * distance)
	return away.normalized()


## The away direction itself first, then each angle to both sides. angles are
## in radians. The base (0°) deviation is always the away direction itself.
static func candidate_directions(away: Vector2, angles: Array[float]) -> Array[Vector2]:
	var directions: Array[Vector2] = [away]
	for angle: float in angles:
		directions.append(away.rotated(angle))
		directions.append(away.rotated(-angle))
	return directions


## Escape directions tried when opposite threats cancel away_direction to zero:
## both perpendiculars to the nearest threat, to slip sideways out of a pinch.
static func fallback_escape_directions(my_position: Vector2,
		threat_positions: Array[Vector2]) -> Array[Vector2]:
	var nearest := Vector2.INF
	var best := INF
	for threat in threat_positions:
		var d2 := my_position.distance_squared_to(threat)
		if d2 > EPSILON * EPSILON and d2 < best:
			best = d2
			nearest = threat
	if nearest == Vector2.INF:
		return []
	var to_threat := (nearest - my_position).normalized()
	return [to_threat.orthogonal(), -to_threat.orthogonal()]


## True when no path step brings the fighter closer to any threat than it
## stands now (beyond tolerance). Skips path[0] because navmesh start snapping
## can sit a fraction of a pixel closer to a threat.
static func is_path_safe(path: PackedVector2Array, my_position: Vector2,
		threat_positions: Array[Vector2], tolerance: float = 0.0) -> bool:
	for threat in threat_positions:
		var limit := my_position.distance_to(threat) - tolerance
		for i in range(1, path.size()):
			if path[i].distance_to(threat) < limit:
				return false
	return true


static func cost_for_length(length: float, tuning: AgentTuning) -> float:
	return 1.0 + length * tuning.retreat_cost_per_px


# === Private ===

func _repath(me: GoapAgent) -> void:
	_repath_left = me.tuning.repath_interval
	if _point != NO_POINT and _is_point_still_good(me, _point):
		me.character.navigation.move_to(_point)
		return
	_frame = -1
	_point = _compute_point(me)
	if _point != NO_POINT:
		me.character.navigation.move_to(_point)


## Checks whether the current destination is still farther from threats and has
## a safe path, so the fighter finishes its step instead of aborting near a wall.
func _is_point_still_good(me: GoapAgent, point: Vector2) -> bool:
	var body := me.character
	var threat_positions := _living_threat_positions(me.blackboard)
	if body == null or threat_positions.is_empty():
		return false
	var my_position := body.global_position
	if not _gains_distance(my_position, point, threat_positions, KEEP_POINT_MIN_GAIN):
		return false
	var map := body.navigation.agent.get_navigation_map()
	if not map.is_valid() or NavigationServer2D.map_get_iteration_id(map) == 0:
		return false
	var path := NavigationServer2D.map_get_path(map, my_position, point, true)
	if path.is_empty():
		return false
	if not is_path_safe(path, my_position, threat_positions, me.tuning.retreat_path_tolerance):
		return false
	_path_length = _path_length_of(path)
	return true


## The retreat point, computed once per physics frame and cached so is_valid()
## and get_cost() agree within one planner tick.
func _compute_point(me: GoapAgent) -> Vector2:
	var frame := Engine.get_physics_frames()
	if frame == _frame:
		return _point
	_frame = frame
	_point = NO_POINT
	_path_length = 0.0

	var body := me.character
	var threat_positions := _living_threat_positions(me.blackboard)
	if body == null or threat_positions.is_empty():
		return NO_POINT
	var my_position := body.global_position

	var tuning := me.tuning
	var away := away_direction(my_position, threat_positions)
	var directions: Array[Vector2] = candidate_directions(away, tuning.retreat_angles) \
			if away != Vector2.ZERO \
			else fallback_escape_directions(my_position, threat_positions)
	if directions.is_empty():
		return NO_POINT

	var navigation := body.navigation
	var map := navigation.agent.get_navigation_map()
	if not map.is_valid() or NavigationServer2D.map_get_iteration_id(map) == 0:
		return NO_POINT

	var max_detour := tuning.retreat_distance * tuning.retreat_max_detour
	for direction in directions:
		var point := navigation.get_closest_point(
				my_position + direction * tuning.retreat_distance)
		if not _gains_distance(my_position, point, threat_positions, tuning.retreat_min_gain):
			continue
		var path := NavigationServer2D.map_get_path(map, my_position, point, true)
		if path.is_empty():
			continue
		var length := _path_length_of(path)
		if length > max_detour:
			continue
		if not is_path_safe(path, my_position, threat_positions, tuning.retreat_path_tolerance):
			continue
		_point = point
		_path_length = length
		return point
	return NO_POINT


func _living_threat_positions(blackboard: AgentBlackboard) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	for threat in blackboard.threats:
		if is_instance_valid(threat) and threat.is_alive():
			positions.append(threat.global_position)
	for enemy in blackboard.distant_enemies:
		if is_instance_valid(enemy) and enemy.is_alive():
			positions.append(enemy.global_position)
	return positions


## Whether point is at least min_gain farther from the nearest threat than now.
func _gains_distance(my_position: Vector2, point: Vector2,
		threat_positions: Array[Vector2], min_gain: float) -> bool:
	return _nearest_distance(point, threat_positions) \
			>= _nearest_distance(my_position, threat_positions) + min_gain


func _update_look(me: GoapAgent) -> void:
	var body := me.character
	if body == null or body.locomotion == null:
		return
	var look := Vector2.INF
	var threat_positions := _living_threat_positions(me.blackboard)
	if not threat_positions.is_empty():
		look = _nearest_position(body.global_position, threat_positions)
	elif me.blackboard.target != null:
		look = me.blackboard.target.global_position
	if look != Vector2.INF:
		body.locomotion.set_look_target(look)
	else:
		body.locomotion.clear_look_target()


func _nearest_position(from: Vector2, positions: Array[Vector2]) -> Vector2:
	var nearest := Vector2.INF
	var best := INF
	for position in positions:
		var distance := from.distance_squared_to(position)
		if distance < best:
			best = distance
			nearest = position
	return nearest


func _nearest_distance(from: Vector2, positions: Array[Vector2]) -> float:
	var best := INF
	for position in positions:
		best = minf(best, from.distance_to(position))
	return best


func _path_length_of(path: PackedVector2Array) -> float:
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length


func _nearest_threat(from: Vector2, blackboard: AgentBlackboard) -> Character:
	var nearest: Character = null
	var best := INF
	for list: Array[Character] in [blackboard.threats, blackboard.distant_enemies]:
		for enemy in list:
			if not is_instance_valid(enemy) or not enemy.is_alive():
				continue
			var distance := from.distance_squared_to(enemy.global_position)
			if distance < best:
				best = distance
				nearest = enemy
	return nearest
