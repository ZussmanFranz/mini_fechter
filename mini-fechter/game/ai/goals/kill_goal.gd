class_name KillGoal
extends GoapGoal
## Wants the current target dead. Valid while there is a target at all.
##
## The target_dead fact is written false by TargetSensor and never by a sensor
## after a kill, so this goal stays unmet while the target lives; when it dies,
## TargetSensor picks a new one or drops it, and the goal goes invalid.

func _init() -> void:
	name = &"Kill"
	desired_state[Facts.TARGET_DEAD] = true


func is_valid(agent: Object) -> bool:
	return (agent as GoapAgent).blackboard.target != null


func get_priority(agent: Object) -> float:
	var me := agent as GoapAgent
	if me.character == null or me.character.stats == null:
		return 0.0
	return me.character.stats.aggression