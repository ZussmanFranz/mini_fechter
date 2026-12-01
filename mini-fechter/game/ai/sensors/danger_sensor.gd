class_name DangerSensor
extends AgentSensor
## How dangerous the situation is: writes blackboard.threats, distant_enemies,
## allies, risk, in_danger and the fact IN_DANGER.
##
## Close seen enemies (within threat_range) count at full weight (more outside
## the guard arc); distant seen enemies count at a reduced weight so wounded
## fighters assess the fight before closing in and retreat out of sight instead
## of bouncing across the threat_range boundary.
##
## Hysteresis (danger_enter_threshold / danger_exit_threshold) combined with
## decaying blackboard.hit_shock produces natural brief guard/retreat rhythms
## without flickering on every think.

## Hits left at or above which the fighter counts as healthy (zero wound risk).
const HEALTHY_HITS := 4


func sense(agent: GoapAgent, world: WorldState) -> void:
	var me := agent.character
	var blackboard := agent.blackboard
	var tuning := agent.tuning
	blackboard.threats.clear()
	blackboard.distant_enemies.clear()
	blackboard.allies.clear()
	blackboard.risk = 0.0
	if me != null and me.perception != null:
		blackboard.risk = _assess(me, blackboard, tuning)
	blackboard.in_danger = update_in_danger(blackboard.in_danger, blackboard.risk, tuning)
	world.set_fact(Facts.IN_DANGER, blackboard.in_danger)


# === Rules ===

## Risk 0..1. front/flank: close threats inside/outside my guard arc; distant:
## seen enemies beyond threat_range; allies: allies close by; hits_left: hits I
## can still take (0 = unknown); stamina_ratio 0..1; hit_shock: decaying spike.
static func compute_risk(front: int, flank: int, distant: int, allies: int,
		hits_left: int, stamina_ratio: float, hit_shock: float,
		tuning: AgentTuning) -> float:
	if front + flank + distant == 0:
		return 0.0
	var threats := maxf(
			front + flank * tuning.flank_threat_multiplier
			+ distant * tuning.distant_threat_multiplier
			- allies * tuning.ally_relief, 0.0)
	var fragility := compute_fragility(hits_left)
	var exhaustion := 1.0 - clampf(stamina_ratio, 0.0, 1.0)
	var risk: float = threats * tuning.risk_per_threat \
			+ fragility * tuning.wound_risk \
			+ exhaustion * tuning.exhaustion_risk \
			+ maxf(hit_shock, 0.0)
	return clampf(risk, 0.0, 1.0)


## 0.0 when healthy (4+ hits left or unknown), rising smoothly to 1.0 at 1 hit left.
static func compute_fragility(hits_left: int) -> float:
	if hits_left <= 0 or hits_left >= HEALTHY_HITS:
		return 0.0
	var floor_ratio := 1.0 / float(HEALTHY_HITS)
	return clampf((1.0 / float(hits_left) - floor_ratio) / (1.0 - floor_ratio), 0.0, 1.0)


## Two-threshold hysteresis so risk near the threshold does not flicker IN_DANGER.
static func update_in_danger(was_in_danger: bool, risk: float,
		tuning: AgentTuning) -> bool:
	if was_in_danger:
		return risk >= tuning.danger_exit_threshold
	return risk >= tuning.danger_enter_threshold


## Hits of the given damage it takes to bring health to zero. 0 = unknown.
static func count_hits_left(health: float, damage: float) -> int:
	if damage <= 0.0:
		return 0
	return ceili(health / damage)


# === Private ===

## Fills threats, distant_enemies and allies, returns the risk.
func _assess(me: Character, blackboard: AgentBlackboard, tuning: AgentTuning) -> float:
	var front := 0
	var flank := 0
	var distant := 0
	var strongest_hit := 0.0
	var guard_arc: float = me.stats.guard_arc if me.stats != null else 0.0
	for other in me.perception.get_visible_characters():
		var offset := other.global_position - me.global_position
		var distance := offset.length()
		if not GameState.are_enemies(me.team_id, other.team_id):
			if distance <= tuning.ally_range:
				blackboard.allies.append(other)
			continue
		if other.combat != null and other.combat.attack != null:
			strongest_hit = maxf(strongest_hit, other.combat.attack.damage)
		if distance > tuning.threat_range:
			blackboard.distant_enemies.append(other)
			distant += 1
			continue
		blackboard.threats.append(other)
		if CombatComponent.is_in_guard_arc(me.facing, offset, guard_arc):
			front += 1
		else:
			flank += 1

	var health_left: float = me.health.pool.get_current() if me.health != null else 0.0
	var stamina_ratio: float = me.stamina.pool.get_fill_ratio() if me.stamina != null else 1.0
	return compute_risk(front, flank, distant, blackboard.allies.size(),
			count_hits_left(health_left, strongest_hit), stamina_ratio,
			blackboard.hit_shock, tuning)
