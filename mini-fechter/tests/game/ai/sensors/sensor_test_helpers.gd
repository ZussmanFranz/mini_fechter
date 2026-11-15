extends RefCounted
## Shared setup for sensor tests: real characters in the scene tree, scanning
## every frame, and an agent around the observer.

const CharacterScene := preload("res://game/characters/character.tscn")
const PHYSICS_FRAMES := 3


static func spawn(test: GutTest, at: Vector2, team_id: int) -> Character:
	var character: Character = CharacterScene.instantiate()
	character.position = at
	character.team_id = team_id
	# Before add_child: setup() picks the first scan offset from it.
	character.perception.scan_interval = 0.0
	test.add_child_autofree(character)
	return character


static func make_agent(character: Character) -> GoapAgent:
	return GoapAgent.new(character, AgentTuning.new())
