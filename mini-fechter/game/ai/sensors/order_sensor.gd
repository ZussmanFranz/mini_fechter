class_name OrderSensor
extends AgentSensor
## Validates the current blackboard order, clears expired or completed one-shot
## orders, and writes AT_ORDER_POSITION and ON_STATION into WorldState.


func sense(agent: GoapAgent, world: WorldState) -> void:
	var me := agent.character
	var order := agent.blackboard.order

	if order != null and not order.is_valid():
		agent.blackboard.clear_order()
		order = null

	if me == null or order == null:
		world.set_fact(Facts.AT_ORDER_POSITION, false)
		world.set_fact(Facts.ON_STATION, true)
		return

	var station := order.get_move_target(me.global_position, me.perception, agent.tuning)
	var radius := order.get_radius(agent.tuning)
	var at_position := station.is_finite() and me.global_position.distance_to(station) <= radius

	if order.is_one_shot() and order.is_completed(
			me, agent.blackboard.target != null, agent.tuning, at_position):
		agent.blackboard.clear_order()
		world.set_fact(Facts.AT_ORDER_POSITION, true)
		world.set_fact(Facts.ON_STATION, true)
		return

	world.set_fact(Facts.AT_ORDER_POSITION, at_position)
	world.set_fact(Facts.ON_STATION, order.is_one_shot())
