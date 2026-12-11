class_name AttackOrderGoal
extends OrderGoal
## Advances toward an ordered attack point/target. Sits above Patrol and below
## Kill so fighters engage enemies met along the way and resume the push once
## those enemies fall.


func _init() -> void:
	name = &"AttackOrder"
	desired_state[Facts.AT_ORDER_POSITION] = true


func _matches_order(order: Order) -> bool:
	return order is AttackOrder


func _compute_priority(agent: GoapAgent, _order: Order) -> float:
	return agent.tuning.order_attack_priority
