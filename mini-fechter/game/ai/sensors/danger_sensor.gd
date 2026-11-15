class_name DangerSensor
extends AgentSensor
## How dangerous the situation is: writes blackboard.threats, allies, risk and
## the fact IN_DANGER.
##
## Risk grows with the enemies close by (those outside my guard arc count
## more), with how few hits I can still take, and with how little stamina I
## have left to guard; allies close by take some of it away. With no enemy
## close by the risk is zero, however wounded the character is.
## Only seen characters count: a remembered enemy cannot strike right now.


func sense(agent: GoapAgent, world: WorldState) -> void:
	var me := agent.character
	var blackboard := agent.blackboard
	var tuning := agent.tuning
	blackboard.threats.clear()
	blackboard.allies.clear()
	blackboard.risk = 0.0
	if me != null and me.perception != null:
		blackboard.risk = _assess(me, blackboard, tuning)
	world.set_fact(Facts.IN_DANGER, blackboard.risk >= tuning.danger_threshold)


# === Rules ===

## Risk 0..1. front/flank: threats inside/outside my guard arc; allies: allies
## close by; hits_left: hits I can still take (0 = unknown); stamina_ratio 0..1.
static func compute_risk(front: int, flank: int, allies: int, hits_left: int,
		stamina_ratio: float, tuning: AgentTuning) -> float:
	if front + flank == 0:
		return 0.0
	var threats := maxf(
			front + flank * tuning.flank_threat_multiplier - allies * tuning.ally_relief, 0.0)
	var fragility: float = 1.0 / hits_left if hits_left > 0 else 0.0
	var exhaustion := 1.0 - clampf(stamina_ratio, 0.0, 1.0)
	var risk: float = threats * tuning.risk_per_threat \
			+ fragility * tuning.wound_risk \
			+ exhaustion * tuning.exhaustion_risk
	return clampf(risk, 0.0, 1.0)


## Hits of the given damage it takes to bring health to zero. 0 = unknown.
static func count_hits_left(health: float, damage: float) -> int:
	if damage <= 0.0:
		return 0
	return ceili(health / damage)


# === Private ===

## Fills threats and allies, returns the risk.
func _assess(me: Character, blackboard: AgentBlackboard, tuning: AgentTuning) -> float:
	var front := 0
	var flank := 0
	var strongest_hit := 0.0
	var guard_arc: float = me.stats.guard_arc if me.stats != null else 0.0
	for other in me.perception.get_visible_characters():
		var offset := other.global_position - me.global_position
		var distance := offset.length()
		if not GameState.are_enemies(me.team_id, other.team_id):
			if distance <= tuning.ally_range:
				blackboard.allies.append(other)
			continue
		if distance > tuning.threat_range:
			continue
		blackboard.threats.append(other)
		if CombatComponent.is_in_guard_arc(me.facing, offset, guard_arc):
			front += 1
		else:
			flank += 1
		if other.combat != null and other.combat.attack != null:
			strongest_hit = maxf(strongest_hit, other.combat.attack.damage)

	var health_left: float = me.health.pool.get_current() if me.health != null else 0.0
	var stamina_ratio: float = me.stamina.pool.get_fill_ratio() if me.stamina != null else 1.0
	return compute_risk(front, flank, blackboard.allies.size(),
			count_hits_left(health_left, strongest_hit), stamina_ratio, tuning)
