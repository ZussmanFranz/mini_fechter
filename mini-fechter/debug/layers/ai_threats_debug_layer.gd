class_name AIThreatsDebugLayer
extends AgentDebugLayer
## Thin lines from every AI fighter to what DangerSensor counted: red to
## threats, green to allies close by. Off by default: busy in a crowd.

const THREAT_COLOR := Color(0.95, 0.25, 0.2, 0.6)
const ALLY_COLOR := Color(0.3, 0.85, 0.35, 0.6)
const WIDTH := 1.0


func _init() -> void:
	display_name = "AI: threats & allies"
	enabled = false


func _draw_agent(character: Character, agent: GoapAgent) -> void:
	var from := character.global_position
	for threat in agent.blackboard.threats:
		if is_instance_valid(threat):
			draw_line(from, threat.global_position, THREAT_COLOR, WIDTH)
	for ally in agent.blackboard.allies:
		if is_instance_valid(ally):
			draw_line(from, ally.global_position, ALLY_COLOR, WIDTH)
