@tool
class_name TownLayout
extends RefCounted

var bounds: Rect2
var wall_outline := PackedVector2Array()
var graph := StreetGraph.new()
var buildings: Array[PackedVector2Array] = []
var building_approaches := PackedVector2Array()
var start_zones: Array[StartZone] = []
var errors := PackedStringArray()
var center := -1
var anchor_nodes := PackedInt32Array()
