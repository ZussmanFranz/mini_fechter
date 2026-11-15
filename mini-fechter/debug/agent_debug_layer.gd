class_name AgentDebugLayer
extends DebugLayer
## Base for layers that show what a GOAP agent thinks. Draws only living
## characters run by an AIController whose agent is running.
##
## Lives outside res://debug/layers/ so the overlay does not add it on its own.
## Subclasses override _draw_agent().

const FONT_SIZE := 11
const TEXT_COLOR := Color(1.0, 1.0, 1.0)
const DIM_TEXT_COLOR := Color(0.75, 0.75, 0.75)
const OUTLINE_COLOR := Color(0.0, 0.0, 0.0, 0.85)
const OUTLINE_SIZE := 3
## Width of the box centered text is laid out in; longer text overflows it.
const TEXT_BOX_WIDTH := 300.0


func _draw_layer() -> void:
	for character in get_characters():
		if not character.is_alive():
			continue
		var agent := get_agent(character)
		if agent != null and agent.is_running():
			_draw_agent(character, agent)


## Override: draw for one character and its agent, in world coordinates.
func _draw_agent(_character: Character, _agent: GoapAgent) -> void:
	pass


## The agent of character, or null if it is not run by GOAP.
static func get_agent(character: Character) -> GoapAgent:
	var controller := character.get_controller() as AIController
	if controller == null:
		return null
	return controller.agent


## Outlined text centered on center.x, with its baseline at center.y.
func draw_centered_text(center: Vector2, text: String, color: Color = TEXT_COLOR,
		font_size: int = FONT_SIZE) -> void:
	var origin := Vector2(center.x - TEXT_BOX_WIDTH * 0.5, center.y)
	_draw_outlined(origin, text, HORIZONTAL_ALIGNMENT_CENTER, TEXT_BOX_WIDTH, color, font_size)


## Outlined text starting at origin (left end of the baseline).
func draw_text(origin: Vector2, text: String, color: Color = TEXT_COLOR,
		font_size: int = FONT_SIZE) -> void:
	_draw_outlined(origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, color, font_size)


func get_text_width(text: String, font_size: int = FONT_SIZE) -> float:
	return ThemeDB.fallback_font.get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x


func _draw_outlined(origin: Vector2, text: String, alignment: HorizontalAlignment,
		width: float, color: Color, font_size: int) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font, origin, text, alignment, width, font_size, OUTLINE_SIZE,
			OUTLINE_COLOR)
	draw_string(font, origin, text, alignment, width, font_size, color)
