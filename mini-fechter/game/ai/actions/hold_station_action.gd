class_name HoldStationAction
extends GoapAction
## Maintains any persistent order's station (HoldOrder, EscortOrder) once
## AT_ORDER_POSITION is satisfied. Fails if the order changes, expires, or the
## station point moves outside the order's outer radius — letting the planner
## compose [MoveToOrder -> HoldStation] again.

var _order_id: int = -1


func _init() -> void:
	name = &"HoldStation"
	preconditions[Facts.AT_ORDER_POSITION] = true
	effects[Facts.ON_STATION] = true


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	var order := me.blackboard.order
	return me.character != null and order != null and order.is_valid() \
			and not order.is_one_shot()


func get_cost(agent: Object) -> float:
	return (agent as GoapAgent).tuning.order_action_cost


func enter(agent: Object) -> void:
	var me := agent as GoapAgent
	var body := me.character
	_order_id = me.blackboard.order.id if me.blackboard.order != null else -1
	if body == null:
		return
	body.set_guarding(false)
	if body.navigation != null:
		body.navigation.stop()
	if body.locomotion != null:
		body.locomotion.stop()
		body.locomotion.clear_look_target()


func tick(agent: Object, _delta: float) -> Status:
	var me := agent as GoapAgent
	var body := me.character
	var order := me.blackboard.order
	if body == null or order == null or order.id != _order_id or not order.is_valid():
		return Status.FAILED

	var station := order.get_move_target(body.global_position, body.perception, me.tuning)
	if not station.is_finite() or body.global_position.distance_to(station) > order.get_radius(me.tuning):
		return Status.FAILED

	if body.locomotion != null:
		if me.blackboard.target != null and me.blackboard.target_position.is_finite():
			body.locomotion.set_look_target(me.blackboard.target_position)
		else:
			body.locomotion.clear_look_target()
	return Status.RUNNING


func exit(agent: Object) -> void:
	_order_id = -1
	var body := (agent as GoapAgent).character
	if body != null and body.locomotion != null:
		body.locomotion.clear_look_target()
