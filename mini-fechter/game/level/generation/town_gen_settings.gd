@tool
class_name TownGenSettings
extends Resource

## Physical passage floor for generated streets: two agent radii plus a walking
## margin (2 * Level.AGENT_RADIUS + 10 = 44 px). Constrains generator formulas.
const MIN_STREET_WIDTH := 2.0 * Level.AGENT_RADIUS + 10.0

const MIN_DENSITY_SCALE := 0.2
const MIN_WALL_EDGE_IN_TOWER_DIAMETERS := 2.5
const TOWER_CLEARANCE_FACTOR := 1.1

# === Layout ===

## Seed for street, wall and house placement.
@export var seed: int = 1
## Rectangular envelope for the town, in pixels.
@export var town_size := Vector2i(2400, 1800)
## Number of plazas, including the central hub.
@export_range(1, 4) var plaza_count := 3
## Maximum length of a street graph edge, in pixels.
@export_range(60.0, 200.0, 10.0) var max_edge_length := 200.0
## Number of spawn points reserved for team 0 (player's band).
@export_range(1, 20) var player_gang_size := StartZone.DEFAULT_MAX_GANG_SIZE
## Number of spawn points reserved for team 1 (enemy band).
@export_range(1, 20) var enemy_gang_size := StartZone.DEFAULT_MAX_GANG_SIZE
## Minimum street distance between gang anchors, in pixels.
@export_range(0.0, 4000.0) var min_start_distance := 0.0

## Backward-compatible alias: setting it assigns both gangs equally.
var max_gang_size: int:
	get:
		return maxi(player_gang_size, enemy_gang_size)
	set(value):
		player_gang_size = value
		enemy_gang_size = value
## Spawn counts for start zones 0 and 1.
func get_gang_sizes() -> PackedInt32Array:
	return PackedInt32Array([player_gang_size, enemy_gang_size])

# === Wall and streets ===

## Controls how far the wall departs from a regular outline.
@export_range(0.0, 1.0, 0.05) var wall_irregularity := 0.55
## Blends the street envelope toward a broad town body.
@export_range(0.0, 1.0, 0.05) var wall_body_fill := 0.85
## Target distance between wall vertices, in pixels. Tower clearance sets a lower bound.
@export_range(24.0, 160.0, 4.0) var wall_vertex_spacing := 90.0
## Number of entrances through the wall.
@export_range(2, 6) var gate_count := 3

## Multiplier for base street widths.
@export_range(0.4, 2.0, 0.05) var street_width_scale := 1.0
## Number of secondary streets to grow.
@export_range(0, 6) var secondary_count := 3
## Target growth step for arteries, in pixels.
@export_range(120.0, 400.0, 10.0) var artery_step := 210.0
## Reserves enough space behind streets for houses and clearance.
@export_range(120.0, 400.0, 10.0) var min_block_depth := 220.0
## Maximum usable land depth from a street edge: two default 84 px house rows and a 64 px yard, rounded up.
@export_range(130.0, 500.0, 10.0) var max_block_depth := 240.0
## Minimum enclosed land area: two 78 x 46 px house footprints, rounded up.
@export_range(1000.0, 50000.0, 100.0) var min_block_area := 7200.0
## Keeps streets from meeting at angles too sharp to use.
@export_range(15.0, 60.0, 1.0) var min_junction_angle_deg := 30.0

@export_group("Street widths")
## Unscaled artery width in pixels.
@export_range(44.0, 190.0, 0.01) var artery_base_width := 94.0
## Upper width limit for scaled arteries, in pixels.
@export_range(44.0, 250.0, 0.01) var artery_max_width := 190.0
## Unscaled secondary street width in pixels.
@export_range(44.0, 140.0, 0.01) var secondary_base_width := 70.0
## Upper width limit for scaled secondary streets, in pixels.
@export_range(44.0, 250.0, 0.01) var secondary_max_width := 140.0
## Plaza width relative to the scaled artery width.
@export_range(1.0, 2.0, 0.01) var plaza_width_ratio := 1.25
@export_group("Street growth")
## Caps artery reach in growth steps.
@export_range(1, 32) var max_artery_steps := 14
## Caps secondary link length in artery steps.
@export_range(1.0, 12.0, 0.01) var max_secondary_steps := 6.0
## Minimum partial gate step as a fraction of an artery step.
@export_range(0.1, 0.8, 0.01) var min_gate_step := 0.28
## Spacing between four bend candidates, in minimum block depths.
@export_range(0.25, 1.0, 0.01) var secondary_bend_spacing := 0.5
## Maximum hub offset as a fraction of the shorter town side, before irregularity.
@export_range(0.0, 0.2, 0.01) var center_jitter := 0.06
## Maximum angle offset as a fraction of gate spacing, before irregularity.
@export_range(0.0, 0.4, 0.01) var gate_angle_jitter := 0.25
## Maximum fractional reduction in artery reach, before irregularity.
@export_range(0.0, 0.6, 0.01) var artery_reach_variation := 0.3
## Minimum heading oscillations over an artery.
@export_range(0.5, 8.0, 0.01) var artery_frequency_min := 2.0
## Maximum heading oscillations over an artery.
@export_range(0.5, 8.0, 0.01) var artery_frequency_max := 5.0
## Amplitude of heading oscillation in radians, before irregularity.
@export_range(0.0, 0.6, 0.01) var artery_heading_swing := 0.35
## Maximum random heading offset in radians, before irregularity.
@export_range(0.0, 0.2, 0.01) var artery_heading_jitter := 0.06
## Maximum fractional variation above or below the artery step.
@export_range(0.0, 0.4, 0.01) var artery_step_variation := 0.2
## Fraction of the edge limit targeted during subdivision.
@export_range(0.75, 1.0, 0.01) var edge_subdivision_factor := 0.9
@export_group("Wall shape")
## Number of sides on the street footprint discs.
@export_range(6, 32) var junction_sides := 12
## Minimum accepted wall vertices.
@export_range(6, 32) var min_wall_vertices := 10
## Maximum radial samples and target vertex cap for simplification.
@export_range(10, 64) var max_wall_vertices := 28
## Base radius of the wall body relative to its bounding ellipse.
@export_range(0.5, 1.5, 0.01) var wall_body_radius := 0.97
## Amplitude of the radial wall lobes, before irregularity.
@export_range(0.0, 1.0, 0.01) var wall_lobe_amplitude := 0.62
## Fraction of minimum block depth retained by wall chords.
@export_range(0.5, 1.0, 0.01) var wall_clearance_fraction := 0.85
## Multiplies vertex spacing when choosing the radial sample count.
@export_range(1.0, 5.0, 0.01) var wall_spacing_scale := 2.8
## Number of lobes in the primary radial wave.
@export_range(1.0, 8.0, 0.01) var wall_lobe_harmonic := 3.0
## Number of lobes in the secondary radial wave.
@export_range(1.0, 8.0, 0.01) var wall_secondary_harmonic := 2.0
@export_group("")

# === Houses ===

## Changes frontage and wall rows: sparser gaps below 1, deeper houses and a second row above 1.
## Does not control yard-row infill. Scales the placement chance for detached interior houses.
@export_range(MIN_DENSITY_SCALE, 2.0, 0.05) var density_scale := 1.0
## Maximum depth multiplier at density 2.0; rows still respect passage clearance.
@export_range(1.0, 3.0, 0.05) var dense_depth_multiplier := 3.0
## Narrowest house face along a street, in pixels.
@export_range(28.0, 80.0, 2.0) var house_frontage_min := 36.0
## Widest house face along a street, in pixels.
@export_range(40.0, 160.0, 2.0) var house_frontage_max := 78.0
## Shallowest house footprint, in pixels.
@export_range(30.0, 90.0, 2.0) var house_depth_min := 46.0
## Deepest house footprint, in pixels.
@export_range(40.0, 140.0, 2.0) var house_depth_max := 84.0
## Gap between a street edge and the house front, in pixels.
@export_range(0.0, 16.0, 1.0) var front_setback := 4.0
## Extra setback beyond the clearance derived from the wall band, towers and eaves.
@export_range(0.0, 32.0, 1.0) var wall_house_setback := 0.0
## Fraction of eligible residual courtyard parcels to fill, after density sets the row pattern.
@export_range(0.0, 1.0, 0.05) var courtyard_fill := 0.5
## Minimum open gap between rows and walls, in pixels.
@export_range(44.0, 200.0, 2.0) var min_courtyard_width := 64.0
## Extra end spacing between groups of houses at the sparsest density, in pixels.
@export_range(0.0, 160.0, 2.0) var sparse_row_gap := 80.0
## Offset along a frontage between attempts to find a buildable row, in pixels.
@export_range(2.0, 20.0, 1.0) var frontage_search_step := 8.0

@export_group("Interior houses")
## Allows detached houses in street-linked interior land.
@export var are_interior_houses_enabled := true
## Probability per eligible slot, scaled by density_scale cubed and capped at 1.
## Sparse towns leave most parcels open even though their shorter rows leave more eligible land.
@export_range(0.0, 1.0, 0.05) var interior_fill := 0.5
## Minimum width of the open loop around a detached house, in pixels.
@export_range(MIN_STREET_WIDTH, 200.0, 1.0) var interior_min_gap := MIN_STREET_WIDTH
## Minimum area of the street-linked parcel available to a detached house, in px².
@export_range(1380.0, 50000.0, 100.0) var interior_min_parcel_area := 7200.0
## Maximum detached houses in one block.
@export_range(1, 8) var interior_max_per_block := 2


## Returns the edge length needed to leave room for towers at both ends.
func min_wall_edge_length() -> float:
	var diameter := 2.0 * LevelGeometry.WALL_THICKNESS * LevelGeometry.TOWER_RADIUS_RATIO
	return maxf(wall_vertex_spacing, MIN_WALL_EDGE_IN_TOWER_DIAMETERS * diameter)


## Returns validation errors for settings, including values set outside the inspector.
func get_errors() -> PackedStringArray:
	if town_size.x < 360 or town_size.y < 360 or town_size.x > 6000 or town_size.y > 6000:
		return PackedStringArray(["Town sides must be between 360 and 6000 px."])
	if not (max_edge_length >= 60.0 and max_edge_length <= 200.0):
		return PackedStringArray(["Street edge length limit is out of range."])
	if not (player_gang_size >= 1 and player_gang_size <= 20 \
			and enemy_gang_size >= 1 and enemy_gang_size <= 20 \
			and plaza_count >= 1 and plaza_count <= 4 \
			and min_start_distance >= 0.0 and min_start_distance <= 4000.0):
		return PackedStringArray(["Invalid plaza count or start-zone settings."])
	if not (density_scale >= MIN_DENSITY_SCALE and density_scale <= 2.0 \
			and dense_depth_multiplier >= 1.0 and dense_depth_multiplier <= 3.0 \
			and front_setback >= 0.0 and front_setback <= 16.0 \
			and wall_house_setback >= 0.0 and wall_house_setback <= 32.0 \
			and courtyard_fill >= 0.0 and courtyard_fill <= 1.0 \
			and min_courtyard_width >= MIN_STREET_WIDTH and min_courtyard_width <= 200.0 \
			and sparse_row_gap >= 0.0 and sparse_row_gap <= 160.0 \
			and frontage_search_step >= 2.0 and frontage_search_step <= 20.0):
		return PackedStringArray(["House density, spacing, or courtyard settings are out of range."])
	if not (house_frontage_min >= 28.0 and house_frontage_min <= 80.0 \
			and house_frontage_max >= 40.0 and house_frontage_max <= 160.0 \
			and house_depth_min >= 30.0 and house_depth_min <= 90.0 \
			and house_depth_max >= 40.0 and house_depth_max <= 140.0):
		return PackedStringArray(["House frontage or depth is out of range."])
	if house_frontage_min >= house_frontage_max:
		return PackedStringArray(["Minimum house frontage must be below maximum house frontage."])
	if house_depth_min >= house_depth_max:
		return PackedStringArray(["Minimum house depth must be below maximum house depth."])
	if min_block_depth < house_depth_max + 20.0:
		return PackedStringArray(["Minimum block depth must exceed the deepest house by at least 20 px."])
	if not (interior_fill >= 0.0 and interior_fill <= 1.0 \
			and interior_min_gap >= MIN_STREET_WIDTH and interior_min_gap <= 200.0 \
			and interior_min_parcel_area >= house_frontage_min * house_depth_min \
			and interior_min_parcel_area <= 50000.0 \
			and interior_max_per_block >= 1 and interior_max_per_block <= 8):
		return PackedStringArray(["Interior house fill, spacing, parcel area, or count is out of range."])
	if not (min_block_area >= house_frontage_min * house_depth_min and min_block_area <= 50000.0):
		return PackedStringArray(["Minimum block area must fit a house and be at most 50000 px²."])
	if not (max_block_depth > min_block_depth and max_block_depth <= 500.0):
		return PackedStringArray(["Maximum block depth must exceed minimum block depth and be at most 500 px."])
	if not (wall_body_fill >= 0.0 and wall_body_fill <= 1.0 \
			and wall_irregularity >= 0.0 and wall_irregularity <= 1.0) \
			or not (wall_vertex_spacing >= 24.0 and wall_vertex_spacing <= 160.0):
		return PackedStringArray(["Wall fill, irregularity, or vertex spacing is out of range."])
	if not (artery_base_width >= 44.0 and artery_base_width <= 190.0 \
			and artery_max_width >= 44.0 and artery_max_width <= 250.0 \
			and secondary_base_width >= 44.0 and secondary_base_width <= 140.0 \
			and secondary_max_width >= 44.0 and secondary_max_width <= 250.0 \
			and plaza_width_ratio >= 1.0 and plaza_width_ratio <= 2.0):
		return PackedStringArray(["Street widths settings are out of range."])
	if not (max_artery_steps >= 1 and max_artery_steps <= 32 \
			and max_secondary_steps >= 1.0 and max_secondary_steps <= 12.0 \
			and min_gate_step >= 0.1 and min_gate_step <= 0.8 \
			and secondary_bend_spacing >= 0.25 and secondary_bend_spacing <= 1.0 \
			and center_jitter >= 0.0 and center_jitter <= 0.2 \
			and gate_angle_jitter >= 0.0 and gate_angle_jitter <= 0.4 \
			and artery_reach_variation >= 0.0 and artery_reach_variation <= 0.6 \
			and artery_frequency_min >= 0.5 and artery_frequency_min <= 8.0 \
			and artery_frequency_max >= 0.5 and artery_frequency_max <= 8.0 \
			and artery_heading_swing >= 0.0 and artery_heading_swing <= 0.6 \
			and artery_heading_jitter >= 0.0 and artery_heading_jitter <= 0.2 \
			and artery_step_variation >= 0.0 and artery_step_variation <= 0.4 \
			and edge_subdivision_factor >= 0.75 and edge_subdivision_factor <= 1.0):
		return PackedStringArray(["Street growth settings are out of range."])
	if not (junction_sides >= 6 and junction_sides <= 32 \
			and min_wall_vertices >= 6 and min_wall_vertices <= 32 \
			and max_wall_vertices >= 10 and max_wall_vertices <= 64 \
			and wall_body_radius >= 0.5 and wall_body_radius <= 1.5 \
			and wall_lobe_amplitude >= 0.0 and wall_lobe_amplitude <= 1.0 \
			and wall_clearance_fraction >= 0.5 and wall_clearance_fraction <= 1.0 \
			and wall_spacing_scale >= 1.0 and wall_spacing_scale <= 5.0 \
			and wall_lobe_harmonic >= 1.0 and wall_lobe_harmonic <= 8.0 \
			and wall_secondary_harmonic >= 1.0 and wall_secondary_harmonic <= 8.0):
		return PackedStringArray(["Wall shape settings are out of range."])
	if artery_max_width < MIN_STREET_WIDTH or secondary_max_width < MIN_STREET_WIDTH \
			or artery_base_width > artery_max_width or secondary_base_width > secondary_max_width \
			or artery_frequency_min > artery_frequency_max or min_wall_vertices > max_wall_vertices \
			or not (street_width_scale >= 0.4 and street_width_scale <= 2.0) \
			or not (gate_count >= 2 and gate_count <= 6) \
			or not (secondary_count >= 0 and secondary_count <= 6) \
			or not (artery_step >= 120.0 and artery_step <= 400.0) \
			or not (min_junction_angle_deg >= 15.0 and min_junction_angle_deg <= 60.0):
		return PackedStringArray(["Street or wall settings have incompatible limits."])
	if minf(town_size.x, town_size.y) * 0.5 < min_block_depth + 174.0:
		return PackedStringArray(["Town is too small for the requested block depth."])
	return PackedStringArray()
