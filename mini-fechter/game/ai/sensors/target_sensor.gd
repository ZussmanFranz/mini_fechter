class_name TargetSensor
extends AgentSensor
## Chooses the enemy to fight: writes blackboard.target, target_position,
## target_visible and the facts HAS_TARGET, TARGET_DEAD. Runs first.
##
## Candidates are living enemies the character sees or remembers. Each gets a
## score (lower is better): the distance to where it is believed to be, plus a
## penalty if it is only remembered, minus a bonus if it is open to a hit.
## The current target is kept until another one is better by a margin.


func sense(agent: GoapAgent, world: WorldState) -> void:
	var me := agent.character
	var blackboard := agent.blackboard
	var target: Character = null
	if me != null and me.perception != null:
		target = _choose_target(me, blackboard.target, agent.tuning)

	blackboard.target = target
	blackboard.target_visible = target != null and me.perception.can_see(target)
	blackboard.target_position = me.perception.get_last_known_position(target) \
			if target != null else Vector2.INF
	world.set_fact(Facts.HAS_TARGET, target != null)
	# A dead target is never kept, so it is never dead "now"; only Attack's
	# effect makes this true, inside the planner.
	world.set_fact(Facts.TARGET_DEAD, false)


# === Rules ===

## Score of a candidate, lower is better.
static func score_candidate(distance: float, is_visible: bool, is_open: bool,
		tuning: AgentTuning) -> float:
	var score := distance
	if not is_visible:
		score += tuning.unseen_target_penalty
	if is_open:
		score -= tuning.open_target_bonus
	return score


## Whether to drop the current target for the best candidate.
## current_score is INF when there is no current target or it is no longer
## a candidate (dead, forgotten).
static func should_switch(current_score: float, best_score: float, margin: float) -> bool:
	if is_inf(current_score):
		return true
	return best_score < current_score - margin


# === Private ===

func _choose_target(me: Character, current: Character, tuning: AgentTuning) -> Character:
	var best: Character = null
	var best_score := INF
	var current_score := INF
	for other in me.perception.get_known_characters():
		if not GameState.are_enemies(me.team_id, other.team_id):
			continue
		var score := _score(me, other, tuning)
		if other == current:
			current_score = score
		if score < best_score:
			best = other
			best_score = score
	if best == null:
		return null
	if current != null and not should_switch(current_score, best_score,
			tuning.target_switch_margin):
		return current
	return best


func _score(me: Character, other: Character, tuning: AgentTuning) -> float:
	var perception := me.perception
	var is_visible := perception.can_see(other)
	var distance := me.global_position.distance_to(perception.get_last_known_position(other))
	# The state of a remembered enemy is unknown: no open bonus for it.
	var is_open := is_visible and CombatSensor.is_open_to(me, other)
	return score_candidate(distance, is_visible, is_open, tuning)
