class_name AIOrdersDebugLayer
extends AgentDebugLayer
## Draws each AI fighter's active Order using the shared OrderVisuals helper.


func _init() -> void:
	display_name = "AI: orders"
	enabled = false


func _draw_agent(character: Character, agent: GoapAgent) -> void:
	OrderVisuals.draw_order(self, character, agent.blackboard.order, agent.tuning)
