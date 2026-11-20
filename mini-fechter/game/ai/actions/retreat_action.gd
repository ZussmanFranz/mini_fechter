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
## No point (cornered, back to a wall, enemies on several sides) means the
## action is invalid, and the planner falls back to Kill (fight) or Idle.

## No retreat point was found.
const NO_POINT := Vector2.INF
## Angle below which the away direction counts as zero (threats on opposite
## sides cancel out).
const EPSILON := 0.0001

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
	if me.blackboard.threats.is_empty():
		return false
	return _compute_point(me) != NO_POINT


func get_cost(agent: Object) -> float:
	var me := agent as GoapAgent
	if _compute_point(me) == NO_POINT:
		return base_cost
	return cost_for_length(_path_length, me.tuning)


func enter(agent: Object) -> void:
	var me := agent as GoapAgent
	_time_left = me.tuning.retreat_timeout
	_repath_left = 0.0
	me.character.set_guarding(false)
	_repath(me)


func tick(agent: Object, delta: float) -> Status:
	var me := agent as GoapAgent
	var body := me.character
	if body == null or body.navigation == null:
		return Status.FAILED

	_time_left -= delta
	if _time_left <= 0.0:
		return Status.FAILED
	if body.navigation.is_finished():
		return Status.SUCCEEDED

	_repath_left -= delta
	if _repath_left <= 0.0:
		_repath(me)
		if _point == NO_POINT:
			return Status.FAILED
	_update_look(me)
	return Status.RUNNING


func exit(agent: Object) -> void:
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


## True when no path point brings the fighter closer to any threat than it
## stands now: the retreat must not pass by an enemy.
static func is_path_safe(path: PackedVector2Array, my_position: Vector2,
		threat_positions: Array[Vector2]) -> bool:
	for threat in threat_positions:
		var now := my_position.distance_to(threat)
		for point in path:
			if point.distance_to(threat) < now:
				return false
	return true


static func cost_for_length(length: float, tuning: AgentTuning) -> float:
	return 1.0 + length * tuning.retreat_cost_per_px


# === Private ===

func _repath(me: GoapAgent) -> void:
	_repath_left = me.tuning.repath_interval
	_point = _compute_point(me)
	if _point != NO_POINT:
		me.character.navigation.move_to(_point)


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
	var threats := me.blackboard.threats
	if body == null or threats.is_empty():
		return NO_POINT
	var my_position := body.global_position
	var threat_positions: Array[Vector2] = []
	for threat in threats:
		threat_positions.append(threat.global_position)

	var away := away_direction(my_position, threat_positions)
	if away == Vector2.ZERO:
		return NO_POINT

	var navigation := body.navigation
	var agent := navigation.agent
	var map := agent.get_navigation_map()
	if not map.is_valid() or NavigationServer2D.map_get_iteration_id(map) == 0:
		return NO_POINT

	var tuning := me.tuning
	var max_detour := tuning.retreat_distance * tuning.retreat_max_detour
	for direction in candidate_directions(away, tuning.retreat_angles):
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
		if not is_path_safe(path, my_position, threat_positions):
			continue
		_point = point
		_path_length = length
		return point
	return NO_POINT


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
	if not me.blackboard.threats.is_empty():
		look = _nearest_threat_position(body.global_position, me.blackboard.threats)
	elif me.blackboard.target != null:
		look = me.blackboard.target.global_position
	if look != Vector2.INF:
		body.locomotion.set_look_target(look)
	else:
		body.locomotion.clear_look_target()


func _nearest_threat_position(from: Vector2, threats: Array[Character]) -> Vector2:
	var nearest := Vector2.INF
	var best := INF
	for threat in threats:
		var distance := from.distance_squared_to(threat.global_position)
		if distance < best:
			best = distance
			nearest = threat.global_position
	return nearest


func _nearest_distance(from: Vector2, positions: Array[Vector2]) -> float:
	var best := INF
	for position in positions:
		best = minf(best, from.distance_to(position))
	return best


func _path_length_of(path: Array[Vector2]) -> float:
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length