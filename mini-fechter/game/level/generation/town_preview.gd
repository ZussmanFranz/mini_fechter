@tool
extends Node2D

@export var settings: TownGenSettings = TownGenSettings.new()
@export_tool_button("Generate") var generate := _generate
@export_multiline var validation_report: String:
	get:
		return _report

var _report := ""
var _preview: Node2D

func _generate() -> void:
	if is_instance_valid(_preview):
		remove_child(_preview)
		_preview.queue_free()
	var layout := TownGenerator.build(settings, settings.seed)
	_report = "\n".join(layout.errors)
	if _report.is_empty():
		_preview = Node2D.new()
		add_child(_preview)
		LevelGeometry.build(_preview, layout.bounds, layout.buildings, false, layout.graph, layout.wall_outline)
		_report = "Geometry and spawn-zone checks passed. Run generated_town.tscn to check navigation."
	notify_property_list_changed()
