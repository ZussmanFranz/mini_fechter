class_name AIOrdersDebugLayer
extends AgentDebugLayer
## Draws each AI fighter's active Order: anchor radius ring and a dashed line
## from the fighter to the order anchor, using the order's own color.

const LINE_WIDTH := 1.5
const DASH := 7.0
const CROSS_SIZE := 6.0


func _init() -> void:
	display_name = "AI: orders"
	enabled = false


func _draw_agent(character: Character, agent: GoapAgent) -> void:
	var order := agent.blackboard.order
	if order == null or not order.is_valid():
		return
	var anchor := order.get_anchor(character.perception)
	if not anchor.is_finite():
		return
	var color := order.get_debug_color()
	var radius := order.get_radius(agent.tuning)
	draw_dashed_line(character.global_position, anchor, color, LINE_WIDTH, DASH)
	draw_arc(anchor, radius, 0.0, TAU, 28, Color(color, 0.35), LINE_WIDTH)
	draw_line(anchor + Vector2(-CROSS_SIZE, 0), anchor + Vector2(CROSS_SIZE, 0), color, LINE_WIDTH)
	draw_line(anchor + Vector2(0, -CROSS_SIZE), anchor + Vector2(0, CROSS_SIZE), color, LINE_WIDTH)
