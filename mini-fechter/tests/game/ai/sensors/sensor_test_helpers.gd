extends RefCounted
## Shared setup for sensor tests: real characters in the scene tree, scanning
## every frame, and an agent around the observer.

const CharacterScene := preload("res://game/characters/character.tscn")
## With navigation and an AIController (its agent has no goals in tests).
const FighterScene := preload("res://game/characters/fighter.tscn")
const PHYSICS_FRAMES := 3


static func spawn(test: GutTest, at: Vector2, team_id: int,
		scene: PackedScene = CharacterScene) -> Character:
	var character: Character = scene.instantiate()
	character.position = at
	character.team_id = team_id
	# Before add_child: setup() picks the first scan offset from it.
	character.perception.scan_interval = 0.0
	test.add_child_autofree(character)
	return character


static func make_agent(character: Character) -> GoapAgent:
	return GoapAgent.new(character, AgentTuning.new())
