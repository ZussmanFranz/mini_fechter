class_name CharacterBars
extends Node2D
## Health and stamina bars above a character. Hidden on corpses.
##
## Builds two ResourceBars in code and binds them to the character's pools.
## Never changes the character.

const HEALTH_COLOR := Color("a33b2f")  # dried blood
const STAMINA_COLOR := Color("c8a85a")  # straw
## Above characters (1) and corpses (0).
const BARS_Z_INDEX := 2

## The character whose bars are shown. Assign the scene root in the inspector.
@export var character: Character
@export var bar_size: Vector2 = Vector2(32.0, 4.0)
## Gap between the health and the stamina bar.
@export_range(0.0, 16.0, 0.5, "suffix:px") var spacing: float = 2.0
## Vertical position of the top bar relative to the character's center.
@export_range(-200.0, 0.0, 1.0, "suffix:px") var offset_y: float = -30.0

var _health_bar: ResourceBar = null
var _stamina_bar: ResourceBar = null


func _ready() -> void:
	z_index = BARS_Z_INDEX
	if character == null:
		push_error("CharacterBars '%s' has no character assigned." % name)
		return
	# The pools already exist: bars bound now catch the values set in the
	# character's setup, which runs after this (children are ready first).
	if character.health != null:
		_health_bar = _make_bar(HEALTH_COLOR, 0)
		_health_bar.bind(character.health.pool)
		character.health.died.connect(_on_health_died)
	if character.stamina != null:
		_stamina_bar = _make_bar(STAMINA_COLOR, 1)
		_stamina_bar.bind(character.stamina.pool)


# === Private ===

func _make_bar(color: Color, row: int) -> ResourceBar:
	var bar := ResourceBar.new()
	bar.fill_color = color
	add_child(bar)
	# Size and position after add_child, so anchors do not override them.
	bar.size = bar_size
	bar.position = Vector2(-bar_size.x * 0.5, offset_y + row * (bar_size.y + spacing))
	return bar


# === Signal handlers ===

func _on_health_died() -> void:
	visible = false
