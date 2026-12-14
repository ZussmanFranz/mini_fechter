@tool
class_name TownLayout
extends RefCounted

enum HouseKind { FRONT, WALL, INFILL, INTERIOR }

var bounds: Rect2
var wall_outline := PackedVector2Array()
## Inner face of the curtain wall (buildable & walkable boundary).
var wall_inner_face := PackedVector2Array()
## Distance from the outer wall outline used to place wall-backed houses.
var wall_house_clearance := 0.0
var graph := StreetGraph.new()
var buildings: Array[PackedVector2Array] = []
## Classification parallel to buildings. Street-front houses are placed first.
var house_kinds: Array[HouseKind] = []
## Merged per-block obstruction outlines for navmesh baking.
var obstructions: Array[PackedVector2Array] = []
## Enclosed contours omitted from the obstruction union.
var obstruction_holes_dropped := 0
## Off-street land inside the wall before and after the bake-only sliver pass,
## in px². Footprints do not change, so any difference is land no agent crosses.
var off_street_area_before_fill := 0.0
var off_street_area_after_fill := 0.0
## Footprint area change caused by the sliver pass; must stay zero.
var off_street_footprint_loss := 0.0
## One approach per street-front house, in building order.
var building_approaches := PackedVector2Array()
var start_zones: Array[StartZone] = []
var errors := PackedStringArray()
var center := -1
var anchor_nodes := PackedInt32Array()
