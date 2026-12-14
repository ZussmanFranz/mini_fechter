class_name AttackOrderGoal
extends OrderGoal
## Advances toward an ordered attack point/target. Priority scales
## proportionally with distance to the objective and fighter loyalty so squads
## push decisively toward distant orders while still fighting enemies right
## in front of them.


func _init() -> void:
	name = &"AttackOrder"
	desired_state[Facts.AT_ORDER_POSITION] = true


func _matches_order(order: Order) -> bool:
	return order is AttackOrder


func _compute_priority(agent: GoapAgent, order: Order) -> float:
	return priority_for_distance(_distance_to_anchor(agent, order),
			agent.tuning, _get_loyalty(agent))


static func priority_for_distance(distance: float, tuning: AgentTuning,
		loyalty: float = 1.0) -> float:
	var reach := tuning.order_attack_radius
	var far := maxf(tuning.order_attack_leash_radius, reach + 1.0)
	var t := clampf((distance - reach) / (far - reach), 0.0, 1.0)
	var weight := lerpf(tuning.order_attack_priority, tuning.order_attack_far_priority, t)
	return weight * maxf(loyalty, 0.0)
