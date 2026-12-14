class_name AIPatrolDebugLayer
extends AgentDebugLayer
## Shows patrol state: team 0's street-node staleness (green = fresh, red = stale)
## and dashed lines from each patrolling AI fighter to its claimed node.

const FRESH_COLOR := Color(0.3, 0.85, 0.4, 0.85)
const STALE_COLOR := Color(0.95, 0.4, 0.25, 0.75)
const TEAM_COLORS: Array[Color] = [
	Color(0.95, 0.75, 0.3, 0.8),
	Color(1.0, 0.55, 0.4, 0.8),
	Color(0.55, 0.95, 0.6, 0.8),
	Color(0.7, 0.7, 1.0, 0.8),
]
const NODE_RADIUS := 5.0
const LINE_WIDTH := 1.5
const DASH := 8.0


func _init() -> void:
	display_name = "AI: patrol"
	enabled = false


func _draw_layer() -> void:
	_draw_team_staleness(0)
	super._draw_layer()


func _draw_agent(character: Character, agent: GoapAgent) -> void:
	var patrol := agent.get_current_action() as PatrolAction
	if patrol == null:
		return
	var target := patrol.get_destination()
	if not target.is_finite():
		return
	var color := TEAM_COLORS[posmod(character.color_index, TEAM_COLORS.size())]
	draw_dashed_line(character.global_position, target, color, LINE_WIDTH, DASH)
	draw_arc(target, NODE_RADIUS + 3.0, 0.0, TAU, 16, color, LINE_WIDTH)


func _draw_team_staleness(team_id: int) -> void:
	var knowledge: GangKnowledge = null
	var max_staleness := 60.0
	for character in get_characters():
		if character.team_id != team_id:
			continue
		var agent := get_agent(character)
		if agent != null and agent.blackboard.gang_knowledge != null:
			knowledge = agent.blackboard.gang_knowledge
			max_staleness = agent.tuning.patrol_max_staleness
			break
	if knowledge == null or max_staleness <= 0.0:
		return
	for id: int in knowledge.get_node_count():
		var pos := knowledge.get_node_position(id)
		var ratio := clampf(knowledge.get_staleness(id, max_staleness) / max_staleness, 0.0, 1.0)
		var color := FRESH_COLOR.lerp(STALE_COLOR, ratio)
		draw_circle(pos, NODE_RADIUS, color)
