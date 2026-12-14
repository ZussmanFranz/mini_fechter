class_name WaitAction
extends GoapAction
## Holds just outside attack reach, facing the target without guard, until the
## target becomes attackable (opens up or we gain enough stamina advantage to
## press its guard).
##
## Resets TARGET_IN_REACH in its effects so the planner builds
## Wait -> Approach -> Attack rather than walking into reach first and then
## stepping back.

const SPACING_MARGIN := 6.0
const MIN_STEP := 8.0
const EPSILON := 0.0001

var _time_left: float = 0.0
var _repath_left: float = 0.0


# === GoapAction ===

func _init() -> void:
	name = &"Wait"
	preconditions[Facts.HAS_TARGET] = true
	effects[Facts.TARGET_ATTACKABLE] = true
	effects[Facts.TARGET_IN_REACH] = false
	base_cost = 1.5


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	var body := me.character
	if body == null or me.blackboard.target == null or not me.blackboard.target_visible:
		return false
	return body.combat != null and body.combat.attack != null


func get_cost(agent: Object) -> float:
	return (agent as GoapAgent).tuning.wait_cost


func enter(agent: Object) -> void:
	var me := agent as GoapAgent
	_time_left = me.tuning.wait_timeout
	_repath_left = 0.0
	me.character.set_guarding(false)
	_update_spacing(me)
	_update_look(me)


func tick(agent: Object, delta: float) -> Status:
	var me := agent as GoapAgent
	var body := me.character
	if body == null:
		return Status.FAILED
	var target := me.blackboard.target
	if target == null or not me.blackboard.target_visible or not target.is_alive():
		return Status.FAILED
	if CombatSensor.is_attackable_to(body, target, me.tuning):
		return Status.SUCCEEDED

	_time_left -= delta
	if _time_left <= 0.0:
		return Status.FAILED
	_repath_left -= delta
	if _repath_left <= 0.0:
		_update_spacing(me)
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

## Where to stand while waiting: directly away from the target at
## reach * wait_distance_factor. Returns Vector2.INF when already far enough.
static func desired_stand_point(my_position: Vector2, target_position: Vector2,
		my_facing: Vector2, reach: float, tuning: AgentTuning) -> Vector2:
	var desired := reach * tuning.wait_distance_factor
	var offset := my_position - target_position
	var distance := offset.length()
	if distance >= desired - SPACING_MARGIN:
		return Vector2.INF
	var away := offset / distance if distance > EPSILON else -my_facing.normalized()
	if away.length_squared() <= EPSILON:
		away = Vector2.LEFT
	return target_position + away * desired


# === Private ===

func _update_spacing(me: GoapAgent) -> void:
	_repath_left = me.tuning.repath_interval
	var body := me.character
	var target := me.blackboard.target
	if body == null or target == null or body.navigation == null:
		return
	var point := desired_stand_point(body.global_position, target.global_position,
			body.facing, body.combat.attack.reach, me.tuning)
	if not point.is_finite():
		body.navigation.stop()
		return
	var snapped := body.navigation.get_closest_point(point)
	if snapped.distance_to(body.global_position) > MIN_STEP:
		body.navigation.move_to(snapped)
	else:
		body.navigation.stop()


func _update_look(me: GoapAgent) -> void:
	var body := me.character
	if body == null or body.locomotion == null:
		return
	if me.blackboard.target != null:
		body.locomotion.set_look_target(me.blackboard.target.global_position)
