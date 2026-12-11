class_name DangerSensor
extends AgentSensor
## How dangerous the situation is: writes blackboard.threats, distant_enemies,
## allies, risk, in_danger, hit_shock and the fact IN_DANGER.
##
## Close seen enemies (within threat_range) count at full weight (more outside
## the guard arc); distant seen enemies count at a reduced weight so wounded
## fighters assess the fight before closing in and retreat out of sight instead
## of bouncing across the threat_range boundary.
##
## Relative fragility: when all visible enemies together are also near death
## (e.g. a 1v1 mutual-wound duel), own wound_risk is relieved so both fighters
## commit to a decisive exchange instead of oscillating across threat_range.
##
## Hysteresis (danger_enter_threshold / danger_exit_threshold) combined with
## decaying blackboard.hit_shock produces natural brief guard/retreat rhythms
## without flickering on every think.

## Hits left at or above which the fighter counts as healthy (zero wound risk).
const HEALTHY_HITS := 4

var _agent: GoapAgent = null
var _last_clock: float = -1.0


func start(agent: GoapAgent) -> void:
	_agent = agent
	_last_clock = agent.get_clock()
	if agent.character != null \
			and not agent.character.hit_received.is_connected(_on_character_hit_received):
		agent.character.hit_received.connect(_on_character_hit_received)


func stop(agent: GoapAgent) -> void:
	if agent.character != null \
			and agent.character.hit_received.is_connected(_on_character_hit_received):
		agent.character.hit_received.disconnect(_on_character_hit_received)
	_agent = null


func sense(agent: GoapAgent, world: WorldState) -> void:
	_decay_shock_to(agent, agent.get_clock())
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
## can still take (0 = unknown); stamina_ratio 0..1; hit_shock: decaying spike;
## enemy_hits_left: combined hits to drop visible enemies (0 = unknown/healthy).
static func compute_risk(front: int, flank: int, distant: int, allies: int,
		hits_left: int, stamina_ratio: float, hit_shock: float,
		tuning: AgentTuning, enemy_hits_left: int = 0) -> float:
	if front + flank + distant == 0:
		return 0.0
	var threats := maxf(
			front + flank * tuning.flank_threat_multiplier
			+ distant * tuning.distant_threat_multiplier
			- allies * tuning.ally_relief, 0.0)
	var fragility := compute_fragility(hits_left)
	var enemy_fragility := compute_fragility(enemy_hits_left)
	var effective_wound_risk := fragility * tuning.wound_risk \
			* (1.0 - enemy_fragility * tuning.mutual_wound_relief)
	var exhaustion := 1.0 - clampf(stamina_ratio, 0.0, 1.0)
	var risk: float = threats * tuning.risk_per_threat \
			+ effective_wound_risk \
			+ exhaustion * tuning.exhaustion_risk \
			+ maxf(hit_shock, 0.0) \
			- enemy_fragility * tuning.enemy_weakness_relief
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


## Updated hit_shock after a hit lands. Blocked hits add no shock.
static func apply_hit_shock(current_shock: float, result: HitOutcome.Result,
		tuning: AgentTuning) -> float:
	match result:
		HitOutcome.Result.HIT:
			return minf(current_shock + tuning.hit_shock_amount, tuning.hit_shock_max)
		HitOutcome.Result.GUARD_BROKEN:
			return minf(current_shock + tuning.guard_break_shock, tuning.hit_shock_max)
	return current_shock


## Decayed hit_shock after `elapsed` seconds. Braver fighters recover faster.
static func decay_hit_shock(current_shock: float, elapsed: float, courage: float,
		tuning: AgentTuning) -> float:
	if current_shock <= 0.0 or elapsed <= 0.0:
		return maxf(current_shock, 0.0)
	var rate := tuning.hit_shock_decay * maxf(courage, 0.1)
	return maxf(current_shock - rate * elapsed, 0.0)


## Hits of the given damage it takes to bring health to zero. 0 = unknown.
static func count_hits_left(health: float, damage: float) -> int:
	if damage <= 0.0:
		return 0
	return ceili(health / damage)


# === Private ===

func _decay_shock_to(agent: GoapAgent, now: float) -> void:
	if _last_clock < 0.0:
		_last_clock = now
		return
	var elapsed := maxf(now - _last_clock, 0.0)
	_last_clock = now
	if elapsed <= 0.0 or agent.blackboard.hit_shock <= 0.0:
		return
	var courage: float = agent.character.stats.get_courage() \
			if agent.character != null and agent.character.stats != null else 1.0
	agent.blackboard.hit_shock = decay_hit_shock(
			agent.blackboard.hit_shock, elapsed, courage, agent.tuning)


## Fills threats, distant_enemies and allies, returns the risk.
func _assess(me: Character, blackboard: AgentBlackboard, tuning: AgentTuning) -> float:
	var front := 0
	var flank := 0
	var distant := 0
	var strongest_hit := 0.0
	var my_damage: float = me.combat.attack.damage \
			if me.combat != null and me.combat.attack != null else 0.0
	var enemy_hits_total := 0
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
		if my_damage > 0.0 and other.health != null:
			enemy_hits_total += count_hits_left(other.health.pool.get_current(), my_damage)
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
			blackboard.hit_shock, tuning, enemy_hits_total)


# === Signal handlers ===

func _on_character_hit_received(_hit: HitData, outcome: HitOutcome) -> void:
	if _agent == null or outcome == null:
		return
	_decay_shock_to(_agent, _agent.get_clock())
	_agent.blackboard.hit_shock = apply_hit_shock(
			_agent.blackboard.hit_shock, outcome.result, _agent.tuning)
