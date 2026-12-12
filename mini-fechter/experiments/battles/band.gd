extends RefCounted
## A passive observer of six standard AI fighters. No changes to their logic.

const FIGHTER := preload("res://game/characters/fighter.tscn")
const SIZE := 6

var fighters: Array[Character] = []
var squads: Array[Array] = []
var agents: Array[GoapAgent] = []
var initial_hp := 0.0
var alive := SIZE
var plans := 0
var survive_plans := 0
var alive_ticks := 0
var survive_ticks := 0
var escort_distance_sum := 0.0
var escort_samples := 0


func spawn(parent: Node2D, on_left: bool, config: BandConfig, slots: PackedVector2Array,
		nav_map: RID = RID()) -> void:
	for slot in slots:
		var fighter := FIGHTER.instantiate() as Character
		fighter.team_id = 1 if on_left else 2
		fighter.position = Vector2(-slot.x if on_left else slot.x, slot.y)
		fighter.facing = Vector2.RIGHT if on_left else Vector2.LEFT
		fighters.append(fighter)

	BandSetup.apply_stats(fighters, config)
	for fighter in fighters:
		parent.add_child(fighter)
		if nav_map.is_valid():
			fighter.navigation.agent.set_navigation_map(nav_map)
		initial_hp += fighter.health.pool.get_current()
		var agent := (fighter.get_controller() as AIController).agent
		agents.append(agent)
		agent.plan_changed.connect(_on_plan_changed)
	if config.form_squads:
		squads = BandSetup.assign_squads(fighters, config.squad_size)


func matches_setup(profile: Vector3, with_squads: bool) -> bool:
	if fighters.size() != SIZE or squads.size() != (2 if with_squads else 0):
		return false
	for i: int in fighters.size():
		var body := fighters[i]
		var stats := body.stats
		if Vector3(stats.aggression, stats.fear, stats.loyalty) != profile:
			return false
		if agents[i].goals.size() != 7 or agents[i].actions.size() != 8:
			return false
		var order := (body.get_controller() as AIController).get_order()
		if with_squads and i % 3 != 0:
			if not order is EscortOrder or (order as EscortOrder).vip != fighters[i - i % 3]:
				return false
		elif order != null:
			return false
	return true


func sample() -> void:
	alive = 0
	for i: int in fighters.size():
		if fighters[i].is_alive():
			alive += 1
			alive_ticks += 1
			if agents[i].get_current_goal() is SurviveGoal:
				survive_ticks += 1
	for squad: Array in squads:
		var leader: Character = squad[0]
		if not leader.is_alive():
			continue
		for i: int in range(1, squad.size()):
			var escort: Character = squad[i]
			if escort.is_alive():
				escort_distance_sum += escort.global_position.distance_to(leader.global_position)
				escort_samples += 1


func leaders_alive() -> int:
	var count := 0
	for squad: Array in squads:
		var leader: Character = squad[0]
		if leader.is_alive():
			count += 1
	return count


func hp_percent() -> float:
	var remaining := 0.0
	for fighter in fighters:
		remaining += fighter.health.pool.get_current()
	return 100.0 * remaining / initial_hp


func _on_plan_changed(plan: GoapPlan, _reason: StringName) -> void:
	# Count selected courses, not failed searches or rechecks of the same plan.
	if plan.is_found:
		plans += 1
		if plan.goal is SurviveGoal:
			survive_plans += 1
