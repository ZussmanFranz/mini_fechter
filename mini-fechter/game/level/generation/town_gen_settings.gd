@tool
class_name TownGenSettings
extends Resource

@export var seed: int = 1
@export var town_size := Vector2i(2400, 1800)
@export_range(80.0, 400.0) var street_step := 175.0
@export_range(1, 16) var plaza_count := 3
@export_range(0.0, 0.25, 0.01) var dead_end_ratio := 0.04
@export_range(48.0, 100.0) var alley_width := 52.0
@export_range(48.0, 100.0) var street_width := 68.0
@export_range(48.0, 120.0) var plaza_width := 92.0
@export_range(60.0, 300.0) var max_edge_length := 200.0
@export_range(40.0, 260.0) var max_building_size := 140.0
@export_range(1, 20) var max_gang_size := StartZone.DEFAULT_MAX_GANG_SIZE
@export_range(0.0, 4000.0) var min_start_distance := 0.0

func get_errors() -> PackedStringArray:
	if town_size.x < 360 or town_size.y < 360 or town_size.x > 6000 or town_size.y > 6000:
		return PackedStringArray(["Town sides must be between 360 and 6000 px."])
	if minf(street_width, alley_width) < StreetGraph.MIN_WIDTH or plaza_width < street_width:
		return PackedStringArray(["Road widths must be at least 48 px; plazas cannot be narrower than streets."])
	if street_step < maxf(plaza_width, alley_width) + 26.0 or max_edge_length < 60.0 \
			or max_edge_length > 200.0 or max_building_size < 40.0:
		return PackedStringArray(["Street spacing, edge length, or building size is out of range."])
	if max_gang_size < 1 or plaza_count < 1 or dead_end_ratio < 0.0 or dead_end_ratio > 0.25 \
			or min_start_distance < 0.0:
		return PackedStringArray(["Invalid plaza count, dead-end fraction, or start-zone settings."])
	return PackedStringArray()
