class_name PatrolGoal
extends GoapGoal
## Keeps unengaged fighters without an order scouting the town's street graph.
## Priority sits above IdleGoal and below combat, survival and orders.


func _init() -> void:
	name = &"Patrol"
	desired_state[Facts.PATROLLED] = true


func is_valid(agent: Object) -> bool:
	if GameState.match_state == GameState.MatchState.ENDED:
		return false
	var knowledge := (agent as GoapAgent).blackboard.gang_knowledge
	return knowledge != null and knowledge.get_node_count() > 0


func get_priority(agent: Object) -> float:
	return (agent as GoapAgent).tuning.patrol_priority
