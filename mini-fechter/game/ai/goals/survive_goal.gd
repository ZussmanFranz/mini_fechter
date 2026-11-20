class_name SurviveGoal
extends GoapGoal
## Wants to be out of danger. Valid only while the IN_DANGER fact holds, so this
## goal competes with Kill exactly when retreat matters.

func _init() -> void:
	name = &"Survive"
	desired_state[Facts.IN_DANGER] = false


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	return me.world_state.has_fact(Facts.IN_DANGER) \
			and me.world_state.get_fact(Facts.IN_DANGER) == true


func get_priority(agent: Object) -> float:
	var me := agent as GoapAgent
	if me.character == null or me.character.stats == null:
		return 0.0
	return me.character.stats.fear * me.blackboard.risk * me.tuning.survive_weight