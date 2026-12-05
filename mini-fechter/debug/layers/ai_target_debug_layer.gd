class_name AITargetDebugLayer
extends AgentDebugLayer
## A line from every AI fighter to its target, and the reach of its attack.
## Solid line: target seen; dashed: only remembered (to its last known spot).
## Thick line: target in reach. Filled marker: target open to a hit.
## While Approach runs: a cross where the agent is walking to, labelled with
## how it approaches (direct, front, flank, memory).

const COLOR := Color(1.0, 0.85, 0.2, 0.85)
const REACH_COLOR := Color(1.0, 0.85, 0.2, 0.25)
const WIDTH := 1.0
const IN_REACH_WIDTH := 3.0
const DASH := 6.0
const MARKER_RADIUS := 6.0
const DESTINATION_COLOR := Color(0.4, 0.9, 1.0, 0.9)
const CROSS_SIZE := 4.0
const LABEL_OFFSET := Vector2(0.0, -8.0)


func _init() -> void:
	display_name = "AI: target"
	enabled = false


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
	if world.get_fact(Facts.TARGET_ATTACKABLE) == true:
		draw_circle(to, MARKER_RADIUS, COLOR)
	else:
		draw_arc(to, MARKER_RADIUS, 0.0, TAU, 16, COLOR, WIDTH)

	var combat := character.combat
	if combat != null and combat.attack != null:
		draw_arc(from, combat.attack.reach, 0.0, TAU, 32, REACH_COLOR, WIDTH)

	var approach := agent.get_current_action() as ApproachAction
	if approach != null:
		_draw_destination(approach)


func _draw_destination(approach: ApproachAction) -> void:
	var point := approach.get_destination()
	if not point.is_finite():
		return
	draw_line(point + Vector2(-CROSS_SIZE, -CROSS_SIZE), point + Vector2(CROSS_SIZE, CROSS_SIZE),
			DESTINATION_COLOR, 2.0)
	draw_line(point + Vector2(-CROSS_SIZE, CROSS_SIZE), point + Vector2(CROSS_SIZE, -CROSS_SIZE),
			DESTINATION_COLOR, 2.0)
	var mode_name := String(ApproachAction.Mode.find_key(approach.get_mode())).to_lower()
	draw_centered_text(point + LABEL_OFFSET, mode_name, DESTINATION_COLOR, FONT_SIZE - 2)
