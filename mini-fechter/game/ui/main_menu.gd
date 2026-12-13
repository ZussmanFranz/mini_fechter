extends Node
## Keeps the two menu screens and their settings alive between battles.

const Town := preload("res://game/level/generation/generated_town.gd")
const TOWN_SCENE := preload("res://game/level/generated_town.tscn")
const PALETTE := PlaceholderCharacterVisual.TEAM_COLORS
const COLOR_NAMES := ["Ochre", "Red", "Green", "Blue"]
const DEFAULT_STATS: CharacterStats = preload("res://data/characters/default_stats.tres")

var _town: Town
var _bands: Array[BandConfig] = [BandConfig.new(), BandConfig.new()]
var _palettes: Array[HBoxContainer] = []
var _player_team_id := GameState.NO_TEAM

@onready var _menu: Control = $Menu
@onready var _main: VBoxContainer = %Main
@onready var _setup: VBoxContainer = %Setup
@onready var _grid: GridContainer = %Bands
@onready var _play: Button = %Play
@onready var _exit: Button = %Exit
@onready var _start: Button = %Start
@onready var _back: Button = %Back


func _ready() -> void:
	_play.pressed.connect(_show_setup)
	_exit.pressed.connect(get_tree().quit)
	_start.pressed.connect(_start_battle)
	_back.pressed.connect(_show_main)
	_bands[1].form_squads = true
	_build_settings()
	_show_main()


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _town != null:
		_show_setup()
	elif _setup.visible:
		_show_main()
	else:
		get_tree().quit()


func _show_main() -> void:
	_setup.hide()
	_main.show()
	_play.grab_focus()


func _show_setup() -> void:
	if _town != null:
		_town.queue_free()
		_town = null
		GameState.reset()
	_main.hide()
	_menu.show()
	_setup.show()
	_start.grab_focus()


func _start_battle() -> void:
	_menu.hide()
	_town = TOWN_SCENE.instantiate() as Town
	_town.process_mode = Node.PROCESS_MODE_PAUSABLE
	_town.player_team_id = _player_team_id
	_town.player_band = _bands[0]
	_town.enemy_band = _bands[1]
	_town.level_failed.connect(_on_level_failed)
	add_child(_town)


func _on_level_failed(reason: String) -> void:
	push_warning(reason)
	_show_setup()


func _build_settings() -> void:
	var roles := ButtonGroup.new()
	_add_role(roles, GameState.NO_TEAM, "Spectate")
	for team_id: int in _bands.size():
		_add_role(roles, team_id, "Play as Team %d" % (team_id + 1))

	_grid.add_child(_label("Color"))
	for team_id: int in _bands.size():
		_bands[team_id].captain_stats = Town.CAPTAIN_STATS
		_bands[team_id].color_index = team_id
		_add_palette(team_id)

	_add_stat(&"aggression", CharacterStats.MAX_AGGRESSION)
	_add_stat(&"fear", CharacterStats.MAX_FEAR)
	_add_stat(&"loyalty", CharacterStats.MAX_LOYALTY)
	_grid.add_child(_label("Orders"))
	for band in _bands:
		var squads := CheckButton.new()
		squads.text = "Form squads"
		squads.button_pressed = band.form_squads
		squads.toggled.connect(func(enabled: bool) -> void: band.form_squads = enabled)
		_grid.add_child(squads)


func _add_role(group: ButtonGroup, team_id: int, title: String) -> void:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(188, 58)
	button.toggle_mode = true
	button.button_group = group
	button.button_pressed = team_id == _player_team_id
	button.pressed.connect(func() -> void: _player_team_id = team_id)
	_grid.add_child(button)


func _add_palette(team_id: int) -> void:
	var row := HBoxContainer.new()
	var group := ButtonGroup.new()
	_palettes.append(row)
	_grid.add_child(row)
	for index: int in PALETTE.size():
		var button := Button.new()
		button.custom_minimum_size = Vector2(64, 48)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.tooltip_text = COLOR_NAMES[index]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = index == _bands[team_id].color_index
		var swatch := ColorRect.new()
		swatch.color = PALETTE[index]
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(swatch)
		swatch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
		button.pressed.connect(_select_color.bind(team_id, index))
		row.add_child(button)


func _select_color(team_id: int, index: int) -> void:
	# Swap occupied colors so both teams always remain distinguishable.
	var other := 1 - team_id
	if _bands[other].color_index == index:
		var previous := _bands[team_id].color_index
		_bands[other].color_index = previous
		(_palettes[other].get_child(previous) as Button).button_pressed = true
	_bands[team_id].color_index = index


func _add_stat(stat: StringName, maximum: float) -> void:
	_grid.add_child(_label(stat.capitalize()))
	for band in _bands:
		var row := HBoxContainer.new()
		_grid.add_child(row)
		var slider := HSlider.new()
		slider.custom_minimum_size = Vector2(240, 44)
		slider.max_value = maximum
		slider.step = CharacterStats.BEHAVIOUR_STEP
		slider.value = float(DEFAULT_STATS.get(stat))
		var number := _label("%.2f" % slider.value)
		number.custom_minimum_size.x = 68
		slider.value_changed.connect(func(value: float) -> void:
			band.stat_overrides[stat] = value
			number.text = "%.2f" % value)
		row.add_child(slider)
		row.add_child(number)


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label
