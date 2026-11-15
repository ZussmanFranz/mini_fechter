class_name AIRiskDebugLayer
extends AgentDebugLayer
## Under every AI fighter: its risk as a bar from green (safe) to red, with a
## tick at the danger threshold and the value next to it. The bar turns red
## and gets an outline while IN_DANGER is true.

const BAR_OFFSET := Vector2(-16.0, 22.0)
const BAR_SIZE := Vector2(32.0, 4.0)
const BACK_COLOR := Color(0.0, 0.0, 0.0, 0.6)
const SAFE_COLOR := Color(0.3, 0.85, 0.35)
const DANGER_COLOR := Color(0.95, 0.2, 0.2)
const TICK_COLOR := Color(1.0, 1.0, 1.0, 0.8)
const TEXT_GAP := 4.0


func _init() -> void:
	display_name = "AI: risk"


func _draw_agent(character: Character, agent: GoapAgent) -> void:
	var risk := agent.blackboard.risk
	var threshold := agent.tuning.danger_threshold
	var in_danger: bool = agent.world_state.get_fact(Facts.IN_DANGER) == true
	var corner := character.global_position + BAR_OFFSET
	draw_rect(Rect2(corner, BAR_SIZE), BACK_COLOR)
	var fill: Color = DANGER_COLOR if in_danger \
			else SAFE_COLOR.lerp(DANGER_COLOR, clampf(risk / maxf(threshold, 0.01), 0.0, 1.0))
	draw_rect(Rect2(corner, Vector2(BAR_SIZE.x * risk, BAR_SIZE.y)), fill)
	if in_danger:
		draw_rect(Rect2(corner, BAR_SIZE), DANGER_COLOR, false, 1.0)
	var tick_x := corner.x + BAR_SIZE.x * threshold
	draw_line(Vector2(tick_x, corner.y - 1.0), Vector2(tick_x, corner.y + BAR_SIZE.y + 1.0),
			TICK_COLOR, 1.0)
	draw_text(corner + Vector2(BAR_SIZE.x + TEXT_GAP, BAR_SIZE.y + 2.0), "%.2f" % risk,
			fill, FONT_SIZE - 2)
