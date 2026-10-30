class_name DebugOverlay
extends Node2D
## Runtime debug mode: the debug_toggle action (F3) shows or hides it.
##
## Every DebugLayer child is drawn in the world and gets a checkbox in the menu.
## Layers saved in LAYERS_DIR are added automatically; layers placed in the scene
## by hand work too.
## Put the overlay in test scenes only, it is not part of the game.

const LAYERS_DIR := "res://debug/layers"

@export var start_enabled: bool = false

var _menu: PanelContainer


func _ready() -> void:
	# Keeps drawing during the tactical pause: that is when you want to look.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_add_discovered_layers()
	_build_menu()
	set_debug_enabled(start_enabled)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_toggle"):
		set_debug_enabled(not visible)
		get_viewport().set_input_as_handled()


func set_debug_enabled(value: bool) -> void:
	visible = value
	_menu.visible = value


# === Private ===

func _add_discovered_layers() -> void:
	var files := Array(DirAccess.get_files_at(LAYERS_DIR))
	files.sort()
	for file: String in files:
		# Exported projects list scripts as "name.gd.remap".
		var path := "%s/%s" % [LAYERS_DIR, file.trim_suffix(".remap")]
		if not path.ends_with(".gd"):
			continue
		var script := load(path) as GDScript
		if script == null or not _extends_debug_layer(script) or _has_layer(script):
			continue
		add_child(script.new() as DebugLayer)


func _extends_debug_layer(script: GDScript) -> bool:
	var base := script.get_base_script()
	while base != null:
		if base == DebugLayer:
			return true
		base = base.get_base_script()
	return false


func _has_layer(script: GDScript) -> bool:
	for child in get_children():
		if child.get_script() == script:
			return true
	return false


func _build_menu() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	_menu = PanelContainer.new()
	_menu.position = Vector2(8, 8)
	canvas.add_child(_menu)
	var list := VBoxContainer.new()
	_menu.add_child(list)

	var title := Label.new()
	title.text = "Debug (F3)"
	list.add_child(title)
	for child in get_children():
		var layer := child as DebugLayer
		if layer == null:
			continue
		var box := CheckBox.new()
		box.text = layer.display_name
		box.button_pressed = layer.enabled
		box.toggled.connect(func(pressed: bool) -> void: layer.enabled = pressed)
		# Menu clicks must not become game clicks (attack, move orders).
		box.focus_mode = Control.FOCUS_NONE
		list.add_child(box)
