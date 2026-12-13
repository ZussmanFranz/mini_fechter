class_name AIInspectDebugLayer
extends AgentDebugLayer
## Hover the mouse over an AI fighter to see everything its agent knows:
## goal and plan, every fact, risk, target, and the recent replans with their
## reasons (newest at the bottom). Works during the tactical pause.

const HOVER_RADIUS := 32.0
const PANEL_OFFSET := Vector2(28.0, -20.0)
const PANEL_COLOR := Color(0.05, 0.05, 0.08, 0.85)
const PADDING := 6.0
const LINE_HEIGHT := 14.0
const HEADER_COLOR := Color(1.0, 0.85, 0.2)
## Replans shown; the agent keeps tuning.replan_log_size of them.
const LOG_LINES := 8


func _init() -> void:
	display_name = "AI: inspect (hover)"


func _draw_layer() -> void:
	var hovered := _find_hovered()
	if hovered != null:
		_draw_panel(hovered, get_agent(hovered))


func _find_hovered() -> Character:
	var mouse := get_global_mouse_position()
	var best: Character = null
	var best_distance := HOVER_RADIUS
	for character in get_characters():
		if not character.is_alive():
			continue
		var agent := get_agent(character)
		if agent == null or not agent.is_running():
			continue
		var distance := mouse.distance_to(character.global_position)
		if distance <= best_distance:
			best = character
			best_distance = distance
	return best


func _draw_panel(character: Character, agent: GoapAgent) -> void:
	var lines: Array[String] = []
	var colors: Array[Color] = []
	_add(lines, colors, "%s (team %d)" % [character.name, character.team_id + 1], HEADER_COLOR)
	var plan := agent.get_plan()
	var plan_text := "no plan"
	if plan != null and plan.is_found:
		plan_text = AIPlanDebugLayer.format_plan(agent)
	_add(lines, colors, plan_text, TEXT_COLOR)

	var target := agent.blackboard.target
	var target_text := "none"
	if target != null:
		var how: String = "seen" if agent.blackboard.target_visible else "remembered"
		target_text = "%s, %s" % [target.name, how]
	_add(lines, colors, "target: %s" % target_text, TEXT_COLOR)
	_add(lines, colors, "risk: %.2f (shock %.2f)  threats %d+%d  allies %d" % [
			agent.blackboard.risk, agent.blackboard.hit_shock,
			agent.blackboard.threats.size(), agent.blackboard.distant_enemies.size(),
			agent.blackboard.allies.size()], TEXT_COLOR)
	for fact in Facts.ALL:
		var value: Variant = agent.world_state.get_fact(fact)
		_add(lines, colors, "  %s = %s" % [fact, "?" if value == null else str(value)],
				AIFactsDebugLayer.TRUE_COLOR if value == true else DIM_TEXT_COLOR)
	_add(lines, colors, "replans:", HEADER_COLOR)
	var entries := agent.get_replan_log()
	for entry: String in entries.slice(maxi(entries.size() - LOG_LINES, 0)):
		_add(lines, colors, "  " + entry, DIM_TEXT_COLOR)

	var width := 0.0
	for line in lines:
		width = maxf(width, get_text_width(line))
	var panel_size := Vector2(width + PADDING * 2.0, lines.size() * LINE_HEIGHT + PADDING * 2.0)
	var corner := _keep_on_screen(character.global_position + PANEL_OFFSET, panel_size)
	draw_rect(Rect2(corner, panel_size), PANEL_COLOR)
	for i in lines.size():
		draw_text(corner + Vector2(PADDING, PADDING + (i + 1) * LINE_HEIGHT - 3.0),
				lines[i], colors[i])


## Moves the panel so it stays inside the visible part of the world.
func _keep_on_screen(corner: Vector2, panel_size: Vector2) -> Vector2:
	var view: Rect2 = get_canvas_transform().affine_inverse() * get_viewport_rect()
	var max_corner := view.end - panel_size
	return Vector2(clampf(corner.x, view.position.x, maxf(max_corner.x, view.position.x)),
			clampf(corner.y, view.position.y, maxf(max_corner.y, view.position.y)))


func _add(lines: Array[String], colors: Array[Color], text: String, color: Color) -> void:
	lines.append(text)
	colors.append(color)
