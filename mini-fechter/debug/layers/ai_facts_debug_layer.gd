class_name AIFactsDebugLayer
extends AgentDebugLayer
## Under every AI fighter: its facts in one line, true ones bright, false ones
## dim, missing ones (no sensor wrote them) red with a "?".
## Off by default: hovering a fighter with "AI: inspect" shows the same.

const OFFSET := Vector2(0.0, 40.0)
const TRUE_COLOR := Color(0.45, 1.0, 0.5)
const FALSE_COLOR := Color(0.6, 0.6, 0.6, 0.8)
const MISSING_COLOR := Color(1.0, 0.35, 0.3)
const SEPARATOR := "  "


func _init() -> void:
	display_name = "AI: facts"


func _draw_agent(character: Character, agent: GoapAgent) -> void:
	var words: Array[String] = []
	var colors: Array[Color] = []
	for fact in Facts.ALL:
		var word := short_name(fact)
		if not agent.world_state.has_fact(fact):
			words.append(word + "?")
			colors.append(MISSING_COLOR)
		else:
			words.append(word)
			colors.append(TRUE_COLOR if agent.world_state.get_fact(fact) == true else FALSE_COLOR)

	var line_width := get_text_width(SEPARATOR.join(words))
	var x := character.global_position.x - line_width * 0.5
	var y := character.global_position.y + OFFSET.y
	for i in words.size():
		draw_text(Vector2(x, y), words[i], colors[i])
		x += get_text_width(words[i] + SEPARATOR)


## "target_in_reach" -> "reach", "has_target" -> "target", "in_danger" -> "danger".
static func short_name(fact: StringName) -> String:
	return String(fact).trim_prefix("has_").trim_prefix("target_").trim_prefix("in_")
