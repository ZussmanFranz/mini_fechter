extends GutTest
## Tests for DebugOverlay: layers get checkboxes and the toggle hides everything.

var _overlay: DebugOverlay
var _layer: DebugLayer


func before_each() -> void:
	_overlay = DebugOverlay.new()
	_layer = DebugLayer.new()
	_layer.display_name = "Test layer"
	_overlay.add_child(_layer)
	add_child_autofree(_overlay)


func test_starts_hidden_by_default() -> void:
	assert_false(_overlay.visible)


func test_set_debug_enabled_shows_overlay() -> void:
	_overlay.set_debug_enabled(true)
	assert_true(_overlay.visible)


func test_menu_has_checkbox_for_hand_placed_layer() -> void:
	assert_not_null(_find_box("Test layer"))


func test_layers_from_layers_dir_are_added_automatically() -> void:
	assert_not_null(_find_box("Paths"))
	assert_not_null(_find_box("Line of sight"))


func test_checkbox_switches_layer() -> void:
	_find_box("Test layer").button_pressed = false
	assert_false(_layer.enabled)


func _find_box(text: String) -> CheckBox:
	for box in _overlay.find_children("*", "CheckBox", true, false):
		if (box as CheckBox).text == text:
			return box as CheckBox
	return null
