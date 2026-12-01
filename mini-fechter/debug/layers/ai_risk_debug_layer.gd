class_name AIRiskDebugLayer
extends AgentDebugLayer
## Under every AI fighter: its risk as a bar from green (safe) to red, with
## ticks at the exit (dim) and enter (bright) danger thresholds. Turns red with
## an outline while IN_DANGER is true; shows "+shock" when hit_shock is active.

const BAR_OFFSET := Vector2(-16.0, 22.0)
const BAR_SIZE := Vector2(32.0, 4.0)
const BACK_COLOR := Color(0.0, 0.0, 0.0, 0.6)
const SAFE_COLOR := Color(0.3, 0.85, 0.35)
const DANGER_COLOR := Color(0.95, 0.2, 0.2)
const ENTER_TICK_COLOR := Color(1.0, 1.0, 1.0, 0.9)
const EXIT_TICK_COLOR := Color(1.0, 1.0, 1.0, 0.4)
const TEXT_GAP := 4.0


func _init() -> void:
	display_name = "AI: risk"


func _draw_agent(character: Character, agent: GoapAgent) -> void:
	var risk := agent.blackboard.risk
	var enter_threshold := agent.tuning.danger_enter_threshold
	var exit_threshold := agent.tuning.danger_exit_threshold
	var in_danger: bool = agent.world_state.get_fact(Facts.IN_DANGER) == true
	var corner := character.global_position + BAR_OFFSET
	draw_rect(Rect2(corner, BAR_SIZE), BACK_COLOR)
	var fill: Color = DANGER_COLOR if in_danger \
			else SAFE_COLOR.lerp(DANGER_COLOR, clampf(risk / maxf(enter_threshold, 0.01), 0.0, 1.0))
	draw_rect(Rect2(corner, Vector2(BAR_SIZE.x * risk, BAR_SIZE.y)), fill)
	if in_danger:
		draw_rect(Rect2(corner, BAR_SIZE), DANGER_COLOR, false, 1.0)
	var exit_x := corner.x + BAR_SIZE.x * exit_threshold
	draw_line(Vector2(exit_x, corner.y), Vector2(exit_x, corner.y + BAR_SIZE.y),
			EXIT_TICK_COLOR, 1.0)
	var enter_x := corner.x + BAR_SIZE.x * enter_threshold
	draw_line(Vector2(enter_x, corner.y - 1.0), Vector2(enter_x, corner.y + BAR_SIZE.y + 1.0),
			ENTER_TICK_COLOR, 1.0)
	var label := "%.2f" % risk
	if agent.blackboard.hit_shock > 0.01:
		label += " (%.2f)" % agent.blackboard.hit_shock
	draw_text(corner + Vector2(BAR_SIZE.x + TEXT_GAP, BAR_SIZE.y + 2.0), label,
			fill, FONT_SIZE - 2)
