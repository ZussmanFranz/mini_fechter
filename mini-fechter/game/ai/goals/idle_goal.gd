class_name IdleGoal
extends GoapGoal
## Wants nothing and is always valid, so "nothing to do" is a real plan (an
## empty one) rather than "no plan". Idles with the lowest priority, so any
## actionable goal wins while waiting for the plan to make sense.

func _init() -> void:
	name = &"Idle"


func get_priority(agent: Object) -> float:
	return (agent as GoapAgent).tuning.idle_priority