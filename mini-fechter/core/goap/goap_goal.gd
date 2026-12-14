class_name GoapGoal
extends RefCounted
## Base class for something an agent may want: the facts it wants to be true,
## how much it wants that right now, and whether it makes sense at all.
##
## `agent` is whatever the game uses as an agent, the core never looks inside it.

## Shown in debug output and plans.
var name: StringName = &""
## Facts the goal wants. Used by get_desired_state() unless a subclass overrides it.
var desired_state: Dictionary[StringName, Variant] = {}
## Priority used by get_priority() unless a subclass overrides it.
var base_priority: float = 1.0


## The facts this goal wants right now. Override when they depend on the
## situation, e.g. an obey-order goal whose wish comes from the current order.
func get_desired_state(_agent: Object) -> Dictionary[StringName, Variant]:
	return desired_state


## How much the agent wants this goal right now. Higher wins.
func get_priority(_agent: Object) -> float:
	return base_priority


## Whether the goal makes sense right now, e.g. no order -> no obey-order goal.
## Invalid goals are not considered at all.
func is_valid(_agent: Object) -> bool:
	return true


func _to_string() -> String:
	return String(name) if name != &"" else "GoapGoal"
