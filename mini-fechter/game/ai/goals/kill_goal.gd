class_name KillGoal
extends GoapGoal
## Wants the current target dead. Valid while there is a target, except when
## the fighter is in danger with no enemy close by and the target is not a
## vulnerable finisher: a wounded fighter should not charge across the street
## into a distant healthy enemy just because Retreat hit a wall, while two
## mutually wounded fighters stay eligible to commit to a decisive exchange.
##
## Priority starts at character.stats.aggression, drops when wounded against a
## distant healthier target, rises sharply when a visible target is near death
## (finisher urgency), and includes close-range self-defense / AttackOrder
## boosts under active orders.


func _init() -> void:
	name = &"Kill"
	desired_state[Facts.TARGET_DEAD] = true


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	if me.blackboard.target == null:
		return false
	if me.world_state.get_fact(Facts.IN_DANGER) == true \
			and me.blackboard.threats.is_empty():
		var my_frag := _compute_my_fragility(me.character, me.blackboard.target)
		var target_frag := _compute_target_fragility(
				me.character, me.blackboard.target, me.blackboard.target_visible)
		if target_frag <= 0.0 or target_frag < my_frag:
			return false
	return true


func get_priority(agent: Object) -> float:
	var me := agent as GoapAgent
	if me.character == null or me.character.stats == null:
		return 0.0
	var dist := INF
	if me.blackboard.target_position.is_finite():
		dist = me.character.global_position.distance_to(me.blackboard.target_position)
	var my_frag := _compute_my_fragility(me.character, me.blackboard.target)
	var target_frag := _compute_target_fragility(
			me.character, me.blackboard.target, me.blackboard.target_visible)
	return priority_for(me.character.stats.aggression, dist,
			not me.blackboard.threats.is_empty(), me.blackboard.order,
			me.character.stats.loyalty, me.tuning, me.blackboard.target,
			my_frag, target_frag)


## Pure priority rule: base aggression adjusted by wounded distance hesitation
## (when more fragile than a distant target), finisher urgency (against visible
## near-death targets), and active order bonuses.
static func priority_for(aggression: float, target_distance: float,
		has_immediate_threat: bool, order: Order, loyalty: float,
		tuning: AgentTuning, current_target: Character = null,
		my_fragility: float = 0.0, target_fragility: float = 0.0) -> float:
	var priority := aggression

	var caution_gap := maxf(my_fragility - target_fragility, 0.0)
	if caution_gap > 0.0 and is_finite(target_distance) and target_distance > tuning.threat_range:
		var ramp := clampf(
				(target_distance - tuning.threat_range) / maxf(tuning.threat_range, 1.0),
				0.0, 1.0)
		var factor := lerpf(0.5, 1.0, ramp)
		priority *= 1.0 - caution_gap * tuning.kill_wounded_distance_penalty * factor

	if target_fragility > 0.0:
		priority += target_fragility * tuning.kill_finisher_bonus

	if order == null or not order.is_valid():
		return priority
	var defense_r := tuning.kill_self_defense_radius
	if defense_r > 0.0 and is_finite(target_distance) and target_distance < defense_r:
		priority += tuning.kill_self_defense_bonus * (1.0 - target_distance / defense_r)
	elif has_immediate_threat:
		priority += tuning.kill_self_defense_bonus * 0.5
	if order is AttackOrder:
		var attack := order as AttackOrder
		if attack.target == null or attack.target == current_target:
			priority += tuning.order_attack_kill_bonus * maxf(loyalty, 0.0)
	return priority


# === Private ===

static func _compute_my_fragility(body: Character, target: Character) -> float:
	if body == null or body.health == null or not is_instance_valid(target):
		return 0.0
	if target.combat == null or target.combat.attack == null:
		return 0.0
	var hits_left := DangerSensor.count_hits_left(
			body.health.pool.get_current(), target.combat.attack.damage)
	return DangerSensor.compute_fragility(hits_left)


static func _compute_target_fragility(body: Character, target: Character,
		target_visible: bool) -> float:
	if not target_visible or body == null or not is_instance_valid(target):
		return 0.0
	if body.combat == null or body.combat.attack == null or target.health == null:
		return 0.0
	var hits_left := DangerSensor.count_hits_left(
			target.health.pool.get_current(), body.combat.attack.damage)
	return DangerSensor.compute_fragility(hits_left)
