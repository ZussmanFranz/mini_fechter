class_name AIController
extends CharacterController
## Controller driven by a GoapAgent.
##
## The agent decides; its actions express intent through the character:
## navigation.move_to() for where to go, locomotion look target for where to
## face, try_attack() / set_guarding() for combat. This controller only runs
## the agent and walks the navigation path every frame, whoever set it
## (an action or a debug move order).

## Thinking parameters shared by all AI. Left empty, the defaults are used.
@export var tuning: AgentTuning

## The brain. Null for subclasses that do without one (SparringController).
var agent: GoapAgent = null

var _gang_knowledge: GangKnowledge = null
var _order: Order = null


func _exit_tree() -> void:
	# Leaving a battle with living fighters must release the sensors' agent references.
	if agent != null:
		agent.stop()


func _on_setup() -> void:
	if character.navigation == null:
		push_error("AIController on '%s' needs a NavigationComponent." % character.name)
	if character.locomotion != null:
		# No aim point: the character faces its movement direction.
		character.locomotion.clear_look_target()
	agent = _create_agent()


func _on_teardown() -> void:
	agent = null


func tick(delta: float) -> void:
	if agent != null:
		if not agent.is_running():
			# Started here rather than in setup, so re-enabling resumes thinking.
			agent.start()
		agent.tick(delta)
	_follow_navigation()


# === Commands ===

## Injects the band's shared street knowledge. Safe before or after setup().
func set_gang_knowledge(knowledge: GangKnowledge) -> void:
	_gang_knowledge = knowledge
	if agent != null:
		agent.blackboard.gang_knowledge = knowledge


## Assigns a tactical order to this fighter (or clears it when null).
## Safe before or after setup().
func set_order(order: Order) -> void:
	_order = order
	if agent != null:
		agent.blackboard.set_order(order)


func clear_order() -> void:
	set_order(null)


## Current active order on the agent's blackboard, or null.
func get_order() -> Order:
	return agent.blackboard.order if agent != null else _order


## TEMPORARY: direct move order. Stage 5 replaces it with orders injected into
## the GOAP agent as goals; keep callers few so the switch stays cheap.
## While the agent runs a moving action, that action overrides the order.
func command_move_to(world_position: Vector2) -> void:
	if character == null or character.navigation == null:
		return
	character.navigation.move_to(world_position)


# === Overridable hooks ===

## Builds the agent with its sensors, goals and actions. Override to return
## null for a controller without GOAP.
func _create_agent() -> GoapAgent:
	var new_agent := GoapAgent.new(character, tuning)
	new_agent.blackboard.gang_knowledge = _gang_knowledge
	new_agent.blackboard.set_order(_order)
	# Order matters: later sensors read what earlier ones chose.
	new_agent.sensors.append_array([
		TargetSensor.new(),
		CombatSensor.new(),
		DangerSensor.new(),
		PatrolSensor.new(),
		OrderSensor.new(),
	])
	new_agent.actions.append_array([
		ApproachAction.new(),
		AttackAction.new(),
		WaitAction.new(),
		GuardAction.new(),
		RetreatAction.new(),
		PatrolAction.new(),
		MoveToOrderAction.new(),
		HoldStationAction.new(),
	])
	new_agent.goals.append_array([
		KillGoal.new(),
		SurviveGoal.new(),
		HoldOrderGoal.new(),
		AttackOrderGoal.new(),
		EscortOrderGoal.new(),
		PatrolGoal.new(),
		IdleGoal.new(),
	])
	return new_agent


# === Private ===

## Stops thinking and walking too, not only moving and guarding.
func _release_intent() -> void:
	super._release_intent()
	if agent != null:
		agent.stop()
	if character.navigation != null:
		character.navigation.stop()


func _follow_navigation() -> void:
	var locomotion := character.locomotion
	var navigation := character.navigation
	if locomotion == null or navigation == null:
		return
	if navigation.is_finished():
		locomotion.stop()
	else:
		locomotion.set_move_direction(navigation.get_move_direction())
