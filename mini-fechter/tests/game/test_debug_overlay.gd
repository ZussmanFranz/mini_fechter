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


func test_menu_has_checkbox_per_layer() -> void:
	var boxes := _overlay.find_children("*", "CheckBox", true, false)
	assert_eq(boxes.size(), 1)
	assert_eq((boxes[0] as CheckBox).text, "Test layer")


func test_checkbox_switches_layer() -> void:
	var box := _overlay.find_children("*", "CheckBox", true, false)[0] as CheckBox
	box.button_pressed = false
	assert_false(_layer.enabled)
