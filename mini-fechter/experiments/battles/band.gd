extends RefCounted
## A passive observer of six standard AI fighters. No changes to their logic.

const SIZE := 6

var fighters: Array[Character] = []
var agents: Array[GoapAgent] = []
## One-based index of the actual VIP from EscortOrder, or the leader's own slot.
var leader_slots := PackedInt32Array()
var leaders := 0
var initial_hp := 0.0
var alive := SIZE
var plans := 0
var survive_plans := 0
var alive_ticks := 0
var survive_ticks := 0
var escort_distance_sum := 0.0
var escort_samples := 0


func observe(team_id: int) -> void:
	fighters.assign(GameState.get_team(team_id))
	for i: int in fighters.size():
		var fighter := fighters[i]
		var ai := fighter.get_controller() as AIController
		if ai == null or ai.agent == null:
			return
		initial_hp += fighter.health.pool.get_current()
		agents.append(ai.agent)
		ai.agent.plan_changed.connect(_on_plan_changed)
		var order := ai.get_order()
		if order == null:
			leaders += 1
			leader_slots.append(i + 1)
		elif order is EscortOrder:
			leader_slots.append(fighters.find((order as EscortOrder).vip) + 1)
		else:
			return


func matches_setup(profile: Vector3, knowledge: GangKnowledge) -> bool:
	if agents.size() != SIZE or leaders != 2 or knowledge == null:
		return false
	if leader_slots != PackedInt32Array([1, 1, 1, 4, 4, 4]):
		return false
	for i: int in fighters.size():
		var body := fighters[i]
		var stats := body.stats
		if Vector3(stats.aggression, stats.fear, stats.loyalty) != profile:
			return false
		if body.is_captain != (i == 0) or stats.comms_range != (700.0 if i == 0 else 380.0):
			return false
		if agents[i].goals.size() != 7 or agents[i].actions.size() != 8:
			return false
		if agents[i].blackboard.gang_knowledge != knowledge:
			return false
		var order := (body.get_controller() as AIController).get_order()
		if (order == null) != (leader_slots[i] == i + 1):
			return false
	return true


func sample() -> void:
	alive = 0
	for i: int in fighters.size():
		var fighter := fighters[i]
		if not fighter.is_alive():
			continue
		alive += 1
		alive_ticks += 1
		if agents[i].get_current_goal() is SurviveGoal:
			survive_ticks += 1
		var leader := fighters[leader_slots[i] - 1]
		if fighter != leader and leader.is_alive():
			escort_distance_sum += fighter.global_position.distance_to(leader.global_position)
			escort_samples += 1


func leaders_alive() -> int:
	var count := 0
	for i: int in fighters.size():
		if leader_slots[i] == i + 1 and fighters[i].is_alive():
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
