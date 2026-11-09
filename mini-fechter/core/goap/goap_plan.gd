class_name GoapPlan
extends RefCounted
## The result of planning.
##
## An empty plan is ambiguous on its own, so the result says what happened:
## - is_found and no actions: the goal already holds, nothing to do;
## - is_found with actions: do them in order;
## - not is_found: no plan; hit_limit tells whether the search gave up early.

var is_found: bool = false
var actions: Array[GoapAction] = []
## Sum of the costs of all actions.
var total_cost: float = 0.0
## The goal this plan serves. Set by GoapPlanner.plan_best(); null after plan().
var goal: GoapGoal = null
## States examined; for debugging and performance.
var nodes_expanded: int = 0
## The search stopped at max_nodes or cut branches at max_depth: a plan might
## exist beyond the limits.
var hit_limit: bool = false


func is_empty() -> bool:
	return actions.is_empty()


func _to_string() -> String:
	if not is_found:
		return "<no plan%s>" % (", hit limit" if hit_limit else "")
	var names := PackedStringArray()
	for action in actions:
		names.append(str(action))
	return "<%s: %s (cost %.2f)>" % [goal, " -> ".join(names), total_cost]
