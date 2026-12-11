class_name OrderVisuals
extends RefCounted
## Shared order drawing helper used by both AIOrdersDebugLayer (F3) and the
## tactical pause overlay so active orders render identically in both places.

const LINE_WIDTH := 1.5
const DASH := 7.0
const CROSS_SIZE := 6.0


static func draw_order(canvas: CanvasItem, character: Character, order: Order,
		tuning: AgentTuning, alpha: float = 1.0) -> void:
	if canvas == null or character == null or order == null or not order.is_valid():
		return
	var anchor := order.get_anchor(character.perception)
	if not anchor.is_finite():
		return
	var base := order.get_debug_color()
	var color := Color(base.r, base.g, base.b, base.a * alpha)
	var radius := order.get_radius(tuning)
	canvas.draw_dashed_line(character.global_position, anchor, color, LINE_WIDTH, DASH)
	canvas.draw_arc(anchor, radius, 0.0, TAU, 28, Color(color.r, color.g, color.b, color.a * 0.4), LINE_WIDTH)
	canvas.draw_line(anchor + Vector2(-CROSS_SIZE, 0), anchor + Vector2(CROSS_SIZE, 0), color, LINE_WIDTH)
	canvas.draw_line(anchor + Vector2(0, -CROSS_SIZE), anchor + Vector2(0, CROSS_SIZE), color, LINE_WIDTH)
