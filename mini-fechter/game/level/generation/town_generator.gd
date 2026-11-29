@tool
class_name TownGenerator
extends RefCounted

const MAX_ATTEMPTS := 10

static func build(settings: TownGenSettings, seed_value: int) -> TownLayout:
	var layout := TownLayout.new()
	layout.errors = settings.get_errors()
	if not layout.errors.is_empty():
		return layout
	layout.bounds = Rect2(Vector2.ZERO, Vector2(settings.town_size))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	TownStreets.build(layout, settings, rng)
	if not layout.errors.is_empty():
		return layout
	TownBlocks.build(layout, settings, rng)
	layout.errors = LevelChecks.check_geometry(layout.graph, layout.bounds, layout.buildings,
			settings.max_edge_length)
	if layout.errors.is_empty():
		TownStartZones.build(layout, settings)
	return layout
