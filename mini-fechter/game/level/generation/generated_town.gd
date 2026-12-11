extends "res://game/level/walkable_level.gd"

@export var settings: TownGenSettings = TownGenSettings.new()
## Picks a new random seed on every run instead of using settings.seed.
@export var randomize_seed: bool = false

var attempts := 0
var generated_seed: int
var building_approaches := PackedVector2Array()
var house_kinds: Array[TownLayout.HouseKind] = []
var obstruction_holes_dropped := 0
var off_street_area_before_fill := 0.0
var off_street_area_after_fill := 0.0
var off_street_footprint_loss := 0.0
var _base_seed: int = 0


func _ready() -> void:
	if spawn_teams:
		level_ready.connect(_spawn_match, CONNECT_ONE_SHOT)
	_generate.call_deferred()


func _get_team_sizes() -> PackedInt32Array:
	return settings.get_gang_sizes()


func _generate() -> void:
	var invalid_settings := settings.get_errors()
	if not invalid_settings.is_empty():
		level_failed.emit("\n".join(invalid_settings))
		push_warning("\n".join(invalid_settings))
		return
	_base_seed = randi() if randomize_seed else settings.seed
	_attempt_next("")


func _attempt_next(failure: String) -> void:
	while attempts < TownGenerator.MAX_ATTEMPTS:
		generated_seed = _base_seed + attempts
		attempts += 1
		var layout := TownGenerator.build(settings, generated_seed)
		if not layout.errors.is_empty():
			failure = "\n".join(layout.errors)
			push_warning("Town seed %d rejected: %s" % [generated_seed, failure])
			continue
		_discard_navigation()
		is_level_ready = false
		street_graph = layout.graph
		bounds = layout.bounds
		wall_outline = layout.wall_outline
		building_footprints = layout.buildings
		obstruction_outlines = layout.obstructions
		building_approaches = layout.building_approaches
		house_kinds = layout.house_kinds
		obstruction_holes_dropped = layout.obstruction_holes_dropped
		off_street_area_before_fill = layout.off_street_area_before_fill
		off_street_area_after_fill = layout.off_street_area_after_fill
		off_street_footprint_loss = layout.off_street_footprint_loss
		start_zones = layout.start_zones
		bake_level()
		return
	level_failed.emit(failure)


func _fail_bake(reason: String) -> void:
	push_warning("Town seed %d rejected: %s" % [generated_seed, reason])
	_attempt_next.call_deferred(reason)


func _reject_navigation(reason: String) -> void:
	_fail_bake(reason)


func _validate_navigation() -> PackedStringArray:
	var errors := LevelChecks.check_town_navigation(self, building_approaches, house_kinds)
	if errors.is_empty():
		LevelGeometry.build(self, bounds, building_footprints, true, street_graph, wall_outline)
	return errors
