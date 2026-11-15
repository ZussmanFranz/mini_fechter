class_name AIPlanDebugLayer
extends AgentDebugLayer
## Above every AI fighter: its goal and plan, the current step in [brackets],
## and below that the reason of the last replan.

const PLAN_OFFSET := Vector2(0.0, -48.0)
const REASON_OFFSET := Vector2(0.0, -36.0)
const NO_PLAN_COLOR := Color(1.0, 0.55, 0.45)


func _init() -> void:
	display_name = "AI: plan"


func _draw_agent(character: Character, agent: GoapAgent) -> void:
	var origin := character.global_position
	var plan := agent.get_plan()
	if plan == null or not plan.is_found:
		draw_centered_text(origin + PLAN_OFFSET, "no plan", NO_PLAN_COLOR)
	else:
		draw_centered_text(origin + PLAN_OFFSET, format_plan(agent))
	var reason := agent.get_last_replan_reason()
	if reason != &"":
		draw_centered_text(origin + REASON_OFFSET, String(reason), DIM_TEXT_COLOR,
				FONT_SIZE - 2)


## "Kill: [Approach] > Attack". Finished steps are left out.
static func format_plan(agent: GoapAgent) -> String:
	var steps := PackedStringArray()
	for action in agent.get_remaining_actions():
		var step := str(action)
		steps.append("[%s]" % step if action == agent.get_current_action() else step)
	var goal := str(agent.get_current_goal())
	if steps.is_empty():
		return "%s: done" % goal
	return "%s: %s" % [goal, " > ".join(steps)]
