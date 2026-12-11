class_name MoveToOrderAction
extends GoapAction
## Walks to any active Order's move target until AT_ORDER_POSITION is reached.
##
## Shared by all order goals (Attack, Hold, Escort).
## - One-shot orders clear themselves on completion or when crowd-stalled right
##   beside allies already at the target.
## - Persistent orders succeed once inside stop_radius (or inside radius when
##   stalled/finished), letting HoldStationAction take over with natural
##   hysteresis. If blocked by allies/walls just outside the outer radius,
##   yields on the perimeter instead of endlessly pushing teammates.

## Seconds a perimeter-yielding fighter waits before checking if space opened.
const YIELD_RETRY_INTERVAL := 1.0

var _order_id: int = -1
var _destination: Vector2 = Vector2.INF
var _repath_left: float = 0.0
var _yielding: bool = false
var _yield_retry_left: float = 0.0


func _init() -> void:
	name = &"MoveToOrder"
	effects[Facts.AT_ORDER_POSITION] = true


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	var order := me.blackboard.order
	return me.character != null and me.character.navigation != null \
			and order != null and order.is_valid()


func get_cost(agent: Object) -> float:
	return (agent as GoapAgent).tuning.order_action_cost


func enter(agent: Object) -> void:
	var me := agent as GoapAgent
	var body := me.character
	var order := me.blackboard.order
	_reset()
	if body == null or body.navigation == null or order == null:
		return
	_order_id = order.id
	body.set_guarding(false)
	if body.locomotion != null:
		body.locomotion.clear_look_target()
	_repath(me, order)


func tick(agent: Object, delta: float) -> Status:
	var me := agent as GoapAgent
	var body := me.character
	var order := me.blackboard.order
	if body == null or body.navigation == null or order == null or order.id != _order_id:
		return Status.FAILED
	if not order.is_valid():
		me.blackboard.clear_order()
		return Status.FAILED

	var station := order.get_move_target(body.global_position, body.perception, me.tuning)
	if not station.is_finite():
		return Status.FAILED

	var radius := order.get_radius(me.tuning)
	var stop_radius := order.get_stop_radius(me.tuning)
	var distance := body.global_position.distance_to(station)
	var at_position := distance <= radius
	var near_crowd := distance <= radius + me.tuning.order_crowd_margin

	if order.is_one_shot() and order.is_completed(
			body, me.blackboard.target != null, me.tuning, at_position):
		me.blackboard.clear_order()
		return Status.SUCCEEDED

	if not order.is_one_shot() and distance <= stop_radius:
		return Status.SUCCEEDED

	if _yielding:
		_yield_retry_left -= delta
		_update_yield_look(me, body)
		if not near_crowd or _yield_retry_left <= 0.0:
			_yielding = false
			_repath(me, order)
		return Status.RUNNING

	var stalled := body.navigation.is_stalled(me.tuning.order_stall_timeout)
	var finished := body.navigation.is_finished()
	if stalled or finished:
		if order.is_one_shot():
			if near_crowd or (finished and at_position):
				if order.is_completed(body, me.blackboard.target != null, me.tuning, true):
					me.blackboard.clear_order()
				return Status.SUCCEEDED
			if stalled:
				return Status.FAILED
		else:
			if at_position:
				return Status.SUCCEEDED
			if near_crowd:
				_enter_yield(body)
				return Status.RUNNING
			if stalled:
				return Status.FAILED

	_repath_left -= delta
	if _repath_left <= 0.0 or finished:
		_repath(me, order)
	return Status.RUNNING


func exit(agent: Object) -> void:
	var body := (agent as GoapAgent).character
	if body != null:
		if body.navigation != null:
			body.navigation.stop()
		if body.locomotion != null:
			body.locomotion.clear_look_target()
	_reset()


# === Debug / Queries ===

func get_destination() -> Vector2:
	return _destination


func is_yielding() -> bool:
	return _yielding


# === Private ===

func _repath(me: GoapAgent, order: Order) -> void:
	_repath_left = me.tuning.repath_interval
	var body := me.character
	var raw := order.get_move_target(body.global_position, body.perception, me.tuning)
	if not raw.is_finite():
		return
	_destination = body.navigation.get_closest_point(raw)
	body.navigation.move_to(_destination)


func _enter_yield(body: Character) -> void:
	_yielding = true
	_yield_retry_left = YIELD_RETRY_INTERVAL
	_destination = Vector2.INF
	body.navigation.stop()


func _update_yield_look(me: GoapAgent, body: Character) -> void:
	if body.locomotion == null:
		return
	if me.blackboard.target != null and me.blackboard.target_position.is_finite():
		body.locomotion.set_look_target(me.blackboard.target_position)
	else:
		body.locomotion.clear_look_target()


func _reset() -> void:
	_order_id = -1
	_destination = Vector2.INF
	_repath_left = 0.0
	_yielding = false
	_yield_retry_left = 0.0
