extends Level
## Level that spawns both bands at start_zones, wires FollowCamera,
## GangKnowledge and BandSetup, and starts the match once navigation is ready.

const CAPTAIN := preload("res://game/characters/captain.tscn")
const FIGHTER := preload("res://game/characters/fighter.tscn")
## Base stats for AI enemy captains when enemy_band.captain_stats is not set.
## Adjust path if captain_stats.tres lives in a subfolder.
const CAPTAIN_STATS: Resource = preload("res://data/characters/captain_stats.tres")
const CAPTAIN_VISIT_RADIUS := 80.0

## Camera to bind to the captain and clamp to level bounds. If left empty, a
## default FollowCamera is created at runtime.
@export var camera: FollowCamera
## Spawns both bands and starts the match once the level is ready.
@export var spawn_teams: bool = true
## Team sizes for authored levels (GeneratedTown reads them from TownGenSettings).
@export_range(1, 20) var player_team_size: int = StartZone.DEFAULT_MAX_GANG_SIZE
@export_range(1, 20) var enemy_team_size: int = StartZone.DEFAULT_MAX_GANG_SIZE
## Optional custom band setup for team 0 (defaults to captain + free allies).
@export var player_band: BandConfig
## Optional custom band setup for team 1 (defaults to AI captain + escort squads).
@export var enemy_band: BandConfig

## Backward-compatible alias used by existing level tests.
var spawn_captain: bool:
	get:
		return spawn_teams
	set(value):
		spawn_teams = value

var _gang_knowledge: Dictionary[int, GangKnowledge] = {}
var _player_captain: Character = null
var _tactical_pause: TacticalPauseController = null


func _ready() -> void:
	if spawn_teams:
		level_ready.connect(_spawn_match, CONNECT_ONE_SHOT)
	LevelGeometry.build(self, bounds, building_footprints, true, street_graph, wall_outline)
	super._ready()


func _physics_process(delta: float) -> void:
	for team_id: int in _gang_knowledge:
		_gang_knowledge[team_id].tick(delta)
	if is_instance_valid(_player_captain) and _player_captain.is_alive():
		var knowledge: GangKnowledge = _gang_knowledge.get(_player_captain.team_id)
		if knowledge != null:
			knowledge.mark_observed_visited(_player_captain.global_position,
					CAPTAIN_VISIT_RADIUS, _player_captain.perception)


## Shared patrol knowledge for the given team, or null if none.
func get_gang_knowledge(team_id: int) -> GangKnowledge:
	return _gang_knowledge.get(team_id)


# === Overridable hooks ===

func _get_team_sizes() -> PackedInt32Array:
	return PackedInt32Array([player_team_size, enemy_team_size])


func _get_walkable_perimeter() -> PackedVector2Array:
	if wall_outline.size() >= 3:
		return LevelGeometry.wall_inner_face(wall_outline)
	return super._get_walkable_perimeter()


# === Private ===

func _spawn_match() -> void:
	if start_zones.size() < 2:
		push_error("WalkableLevel needs two start zones to spawn teams.")
		return
	GameState.reset()
	_gang_knowledge.clear()
	if street_graph != null:
		_gang_knowledge[0] = GangKnowledge.new(street_graph, global_transform)
		_gang_knowledge[1] = GangKnowledge.new(street_graph, global_transform)
	var sizes := _get_team_sizes()
	_player_captain = _spawn_team(0, start_zones[0], sizes[0], true, _resolve_player_band())
	_spawn_team(1, start_zones[1], sizes[1], false, _resolve_enemy_band())
	_setup_camera(_player_captain)
	_setup_tactical_pause(_player_captain)
	GameState.start_match()


func _resolve_player_band() -> BandConfig:
	if player_band != null:
		return player_band
	var config := BandConfig.new()
	config.promote_leader_to_captain = true
	config.form_squads = false
	return config


func _resolve_enemy_band() -> BandConfig:
	if enemy_band != null:
		return enemy_band
	var config := BandConfig.new()
	config.promote_leader_to_captain = true
	config.captain_stats = CAPTAIN_STATS as CharacterStats
	config.form_squads = true
	config.squad_size = 3
	return config


## Spawns one band along zone.spawn_points (front to back), applies BandSetup,
## and returns its leader (index 0).
func _spawn_team(team_id: int, zone: StartZone, count: int, with_player_captain: bool,
		config: BandConfig) -> Character:
	var facing := zone.facing.normalized()
	if facing == Vector2.ZERO:
		facing = Vector2.RIGHT
	var spawns := order_front_to_back(zone.spawn_points, count, facing)
	var members: Array[Character] = []
	for i: int in spawns.size():
		var is_player_cap := with_player_captain and i == 0
		var is_enemy_cap := not with_player_captain and i == 0 and config != null \
				and config.promote_leader_to_captain
		var scene := CAPTAIN if is_player_cap else FIGHTER
		var character := scene.instantiate() as Character
		if is_player_cap:
			character.name = "Captain"
		elif is_enemy_cap:
			character.name = "EnemyCaptain"
		else:
			character.name = "Ally%d" % i if team_id == 0 else "Enemy%d" % (i + 1)
		character.team_id = team_id
		character.position = spawns[i]
		character.facing = facing
		members.append(character)

	# Apply captain status and stat overrides before _ready() so health/sight initialize from them.
	BandSetup.apply_stats(members, config)

	var knowledge: GangKnowledge = _gang_knowledge.get(team_id)
	for character in members:
		add_child(character)
		if character.navigation != null and character.navigation.agent != null:
			character.navigation.agent.set_navigation_map(get_navigation_map())
		var ai := character.get_controller() as AIController
		if ai != null and knowledge != null:
			ai.set_gang_knowledge(knowledge)

	if config != null and config.form_squads:
		BandSetup.assign_squads(members, config.squad_size)

	return members[0] if not members.is_empty() else null


func _setup_camera(target: Character) -> void:
	if camera == null:
		camera = FollowCamera.new()
		camera.name = "FollowCamera"
		add_child(camera)
	camera.target = target
	camera.set_bounds(global_transform * bounds)
	camera.snap_to_target()
	camera.make_current()


func _setup_tactical_pause(captain: Character) -> void:
	if _tactical_pause == null:
		_tactical_pause = TacticalPauseController.new()
		_tactical_pause.name = "TacticalPauseController"
		add_child(_tactical_pause)
	_tactical_pause.setup(captain)


# === Pure helpers ===

## Orders up to `limit` spawn points from front to back along `facing`, so the
## leader (index 0) spawns at the head of the column without breaking the level
## contract where StartZone.spawn_points[0] is the gate anchor.
static func order_front_to_back(points: PackedVector2Array, limit: int,
		facing: Vector2) -> Array[Vector2]:
	var count := mini(limit, points.size())
	var ordered: Array[Vector2] = []
	for i: int in count:
		ordered.append(points[i])
	var direction := facing.normalized()
	if direction == Vector2.ZERO:
		return ordered
	ordered.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.dot(direction) > b.dot(direction))
	return ordered
