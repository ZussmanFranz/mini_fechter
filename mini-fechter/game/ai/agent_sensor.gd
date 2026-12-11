class_name AgentSensor
extends RefCounted
## Turns what the character perceives into facts and blackboard values.
##
## The agent calls every sensor at each think, in the order they were added,
## on a fresh WorldState: a sensor writes all of its facts every time, even
## false ones, because a missing fact never matches. A later sensor may read
## what an earlier one wrote (CombatSensor reads the target chosen by
## TargetSensor).
##
## Sensors learn about other characters only through the character's
## PerceptionComponent, never through GameState or the scene tree.


## Override: called when the agent starts running (e.g. connect signals).
func start(_agent: GoapAgent) -> void:
	pass


## Override: called when the agent stops running (e.g. disconnect signals).
func stop(_agent: GoapAgent) -> void:
	pass


## Override: read agent.character, write `world` and agent.blackboard.
func sense(_agent: GoapAgent, _world: WorldState) -> void:
	pass
