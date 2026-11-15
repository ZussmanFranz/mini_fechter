class_name AITargetDebugLayer
extends AgentDebugLayer
## A line from every AI fighter to its target, and the reach of its attack.
## Solid line: target seen; dashed: only remembered (to its last known spot).
## Thick line: target in reach. Filled marker: target open to a hit.

const COLOR := Color(1.0, 0.85, 0.2, 0.85)
const REACH_COLOR := Color(1.0, 0.85, 0.2, 0.25)
const WIDTH := 1.0
const IN_REACH_WIDTH := 3.0
const DASH := 6.0
const MARKER_RADIUS := 6.0


func _init() -> void:
	display_name = "AI: target"


func _draw_agent(character: Character, agent: GoapAgent) -> void:
	var blackboard := agent.blackboard
	if blackboard.target == null:
		return
	var from := character.global_position
	var to := blackboard.target_position
	var world := agent.world_state
	var width: float = IN_REACH_WIDTH if world.get_fact(Facts.TARGET_IN_REACH) == true else WIDTH
	if blackboard.target_visible:
		draw_line(from, to, COLOR, width)
	else:
		draw_dashed_line(from, to, COLOR, width, DASH)
	if world.get_fact(Facts.TARGET_OPEN) == true:
		draw_circle(to, MARKER_RADIUS, COLOR)
	else:
		draw_arc(to, MARKER_RADIUS, 0.0, TAU, 16, COLOR, WIDTH)

	var combat := character.combat
	if combat != null and combat.attack != null:
		draw_arc(from, combat.attack.reach, 0.0, TAU, 32, REACH_COLOR, WIDTH)
