class_name KillGoal
extends GoapGoal
## Wants the current target dead. Valid while there is a target, except when
## the fighter is in danger with no enemy close by: a wounded fighter should not
## charge across the street into a distant enemy just because Retreat hit a wall,
## and instead holds ground until the enemy closes in or leaves.
##
## The target_dead fact is written false by TargetSensor and never by a sensor
## after a kill, so this goal stays unmet while the target lives; when it dies,
## TargetSensor picks a new one or drops it, and the goal goes invalid.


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
	return me.character.stats.aggression
