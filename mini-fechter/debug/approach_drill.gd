class_name ApproachDrill
extends Node
## Sandbox helper: gives every AI fighter a temporary goal "get the target in
## reach", so ApproachAction can be watched before the real goals exist.
## Fighters walk up to their target and stop; if it walks away, they follow.
##
## Put it in a test scene next to the fighters. Remove it once KillGoal exists.
## Debug only: it reaches into the agents, which game code never does.

## Priority of the drill goal. Low, so real goals win once they are added.
@export var priority: float = 0.2


class ReachTargetGoal:
	extends GoapGoal

	func _init(goal_priority: float) -> void:
		name = &"ReachTarget"
		desired_state[Facts.TARGET_IN_REACH] = true
		base_priority = goal_priority

	func is_valid(agent: Object) -> bool:
		return (agent as GoapAgent).blackboard.target != null


func _ready() -> void:
	# Characters set up their controllers in their own _ready, which may come
	# after ours; wait one frame so every agent exists.
	await get_tree().process_frame
	for team_id: int in GameState.get_team_ids():
		for member: Variant in GameState.get_team(team_id):
			var character := member as Character
			if character == null:
				continue
			var controller := character.get_controller() as AIController
			if controller != null and controller.agent != null:
				controller.agent.goals.append(ReachTargetGoal.new(priority))
