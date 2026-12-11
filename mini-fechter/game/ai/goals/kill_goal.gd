class_name KillGoal
extends GoapGoal
## Wants the current target dead. Valid while there is a target, except when
## the fighter is in danger with no enemy close by: a wounded fighter should not
## charge across the street into a distant enemy just because Retreat hit a wall,
## and instead holds ground until the enemy closes in or leaves.
##
## Priority equals character.stats.aggression when acting freely, and rises
## smoothly when bound by an order and an enemy closes into melee/self-defense
## range, so close-quarters survival outweighs returning to a distant station.


func _init() -> void:
	name = &"Kill"
	desired_state[Facts.TARGET_DEAD] = true


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	if me.blackboard.target == null:
		return false
	if me.world_state.get_fact(Facts.IN_DANGER) == true \
			and me.blackboard.threats.is_empty():
		return false
	return true


func get_priority(agent: Object) -> float:
	var me := agent as GoapAgent
	if me.character == null or me.character.stats == null:
		return 0.0
	var dist := INF
	if me.blackboard.target_position.is_finite():
		dist = me.character.global_position.distance_to(me.blackboard.target_position)
	return priority_for(me.character.stats.aggression, dist,
			not me.blackboard.threats.is_empty(), me.blackboard.order,
			me.character.stats.loyalty, me.tuning, me.blackboard.target)


## Pure priority rule: base aggression, plus close-range self-defense urgency
## under orders, plus commanded-assault boost for an active AttackOrder.
static func priority_for(aggression: float, target_distance: float,
		has_immediate_threat: bool, order: Order, loyalty: float,
		tuning: AgentTuning, current_target: Character = null) -> float:
	var priority := aggression
	if order == null or not order.is_valid():
		return priority
	var defense_r := tuning.kill_self_defense_radius
	if defense_r > 0.0 and is_finite(target_distance) and target_distance < defense_r:
		priority += tuning.kill_self_defense_bonus * (1.0 - target_distance / defense_r)
	elif has_immediate_threat:
		priority += tuning.kill_self_defense_bonus * 0.5
	if order is AttackOrder:
		var attack := order as AttackOrder
		if attack.target == null or attack.target == current_target:
			priority += tuning.order_attack_kill_bonus * maxf(loyalty, 0.0)
	return priority
