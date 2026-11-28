@tool
class_name TownLayout
extends RefCounted

var bounds: Rect2
var dimensions: Vector2i
var graph := StreetGraph.new()
var buildings: Array[PackedVector2Array] = []
var start_zones: Array[StartZone] = []
var errors := PackedStringArray()
var center := -1

func cell_outline(x: int, y: int) -> PackedVector2Array:
	var a := y * dimensions.x + x
	return PackedVector2Array([graph.positions[a], graph.positions[a + 1],
			graph.positions[a + dimensions.x + 1], graph.positions[a + dimensions.x]])
