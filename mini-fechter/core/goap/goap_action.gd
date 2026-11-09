class_name GoapAction
extends RefCounted
## Base class for something an agent can do: what it needs (preconditions),
## what it changes (effects), what it costs, and how it is carried out.
##
## Effects are fixed; everything that depends on the situation goes into
## get_cost() and is_valid(). "Attack an open enemy" and "attack into a guard"
## are the same action with different costs.
##
## Each agent owns its own instances: while running, an action may keep state
## (timers, a target) in its own variables.
##
## `agent` is whatever the game uses as an agent. The core never looks inside it;
## game actions cast it to their own type. Tests may pass null.

enum Status { RUNNING, SUCCEEDED, FAILED }

## Shown in debug output and plans.
var name: StringName = &""
## Facts that must hold before the action can start.
var preconditions: Dictionary[StringName, Variant] = {}
## Facts the action makes true when it succeeds.
var effects: Dictionary[StringName, Variant] = {}
## Cost used by get_cost() unless a subclass overrides it.
var base_cost: float = 1.0


# === Planning ===

## Checks that cannot be written as facts, e.g. "a retreat path exists".
## Invalid actions are left out of planning entirely.
func is_valid(_agent: Object) -> bool:
	return true


## How expensive the action is for this agent right now. Asked once per
## planning, not for every imagined future state. Must not be negative.
func get_cost(_agent: Object) -> float:
	return base_cost


# === Execution (called by the agent) ===

## The action becomes the current step of the plan.
func enter(_agent: Object) -> void:
	pass


## Called every frame while the action is the current step.
## Default: finishes at once.
func tick(_agent: Object, _delta: float) -> Status:
	return Status.SUCCEEDED


## The action stops being the current step: it succeeded, failed or was
## interrupted by a new plan.
func exit(_agent: Object) -> void:
	pass


## Whether a new plan may cut the action short. A swing that has started
## should finish; walking may stop at any time.
func is_interruptible(_agent: Object) -> bool:
	return true


func _to_string() -> String:
	return String(name) if name != &"" else "GoapAction"
