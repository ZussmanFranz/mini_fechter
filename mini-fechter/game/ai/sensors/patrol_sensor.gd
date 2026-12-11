class_name PatrolSensor
extends AgentSensor
## Keeps GangKnowledge up to date with nodes this character passes by, and
## writes the PATROLLED fact so PatrolGoal can plan when no higher goal applies.


func sense(agent: GoapAgent, world: WorldState) -> void:
	var me := agent.character
	var knowledge := agent.blackboard.gang_knowledge
	if me != null and knowledge != null:
		knowledge.mark_observed_visited(me.global_position, agent.tuning.patrol_visit_radius,
				me.perception)
	# Patrol is ongoing: only PatrolAction's effect satisfies it inside the planner.
	world.set_fact(Facts.PATROLLED, false)
