class_name OrderGoal
extends GoapGoal
## Base class for GOAP goals driven by an Order on AgentBlackboard.
## Subclasses match a specific Order subclass, declare their desired WorldState,
## and compute their priority solely from agent state and AgentTuning.


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	var order := _get_order(me)
	return me.character != null and order != null and order.is_valid() and _matches_order(order)


func get_priority(agent: Object) -> float:
	var me := agent as GoapAgent
	return _compute_priority(me, _get_order(me))


# === Overridable hooks ===

func _matches_order(_order: Order) -> bool:
	return false


func _compute_priority(_agent: GoapAgent, _order: Order) -> float:
	return 0.0


# === Shared helpers ===

static func _get_order(agent: GoapAgent) -> Order:
	return agent.blackboard.order if agent != null and agent.blackboard != null else null


static func _distance_to_anchor(agent: GoapAgent, order: Order) -> float:
	if agent.character == null or order == null:
		return 0.0
	var anchor := order.get_anchor(agent.character.perception)
	if not anchor.is_finite():
		return 0.0
	return agent.character.global_position.distance_to(anchor)


static func _get_loyalty(agent: GoapAgent) -> float:
	if agent != null and agent.character != null and agent.character.stats != null:
		return maxf(agent.character.stats.loyalty, 0.0)
	return 1.0
