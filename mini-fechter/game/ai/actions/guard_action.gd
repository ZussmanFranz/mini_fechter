class_name GuardAction
extends GoapAction
## Holds the guard facing the nearest threat to weather danger (Survive goal).
##
## Competes with RetreatAction inside Survive:
## - healthy, fresh and facing one frontal threat -> Guard is competitive with
##   Retreat (brief defensive brace);
## - wounded (1 hit left), low on stamina, flanked or outnumbered -> Guard
##   becomes dearer than Retreat, so the fighter retreats whenever there is room;
## - cornered (Retreat invalid) -> Guard is the fallback until stamina drops
##   below guard_min_stamina or guard_timeout expires.
##
## A timed-out guard enters a short cooldown so two guarded fighters cannot lock
## into an eternal stalemate; once Guard is unavailable and Retreat has no path,
## the planner falls back to Kill (desperate attack).

var _time_left: float = 0.0
## Clock time before which Guard refuses to start again after a timeout.
var _cooldown_until: float = 0.0


# === GoapAction ===

func _init() -> void:
	name = &"Guard"
	effects[Facts.IN_DANGER] = false
	effects[Facts.GUARDING] = true
	base_cost = 1.6


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	var body := me.character
	if body == null or body.combat == null or body.stamina == null:
		return false
	if me.get_clock() < _cooldown_until:
		return false
	if not _has_living_threat(me.blackboard.threats):
		return false
	if body.combat.is_stunned() or body.stamina.is_exhausted():
		return false
	return body.stamina.pool.get_current() >= me.tuning.guard_min_stamina


func get_cost(agent: Object) -> float:
	var me := agent as GoapAgent
	var body := me.character
	if body == null or body.stamina == null:
		return me.tuning.guard_cost
	var front := 0
	var flank := 0
	var strongest_hit := 0.0
	var guard_arc: float = body.stats.guard_arc if body.stats != null else 0.0
	for threat in me.blackboard.threats:
		if not is_instance_valid(threat) or not threat.is_alive():
			continue
		var offset := threat.global_position - body.global_position
		if CombatComponent.is_in_guard_arc(body.facing, offset, guard_arc):
			front += 1
		else:
			flank += 1
		if threat.combat != null and threat.combat.attack != null:
			strongest_hit = maxf(strongest_hit, threat.combat.attack.damage)
	var health_left: float = body.health.pool.get_current() if body.health != null else 0.0
	var hits_left := DangerSensor.count_hits_left(health_left, strongest_hit)
	return cost_for_situation(body.stamina.pool.get_fill_ratio(), front, flank,
			hits_left, me.tuning)


func enter(agent: Object) -> void:
	var me := agent as GoapAgent
	_time_left = me.tuning.guard_timeout
	var body := me.character
	if body.navigation != null:
		body.navigation.stop()
	body.set_guarding(true)
	body.call_for_help(_nearest_threat(body.global_position, me.blackboard.threats))
	_update_look(me)


func tick(agent: Object, delta: float) -> Status:
	var me := agent as GoapAgent
	var body := me.character
	if body == null or body.combat == null:
		return Status.FAILED
	if not _has_living_threat(me.blackboard.threats):
		return Status.SUCCEEDED
	if body.combat.is_stunned():
		return Status.FAILED
	if body.stamina != null and body.stamina.is_exhausted():
		return Status.FAILED

	_update_look(me)
	_time_left -= delta
	if _time_left <= 0.0:
		_cooldown_until = me.get_clock() + me.tuning.guard_timeout_cooldown
		return Status.FAILED
	return Status.RUNNING


func exit(agent: Object) -> void:
	var body := (agent as GoapAgent).character
	if body == null:
		return
	body.set_guarding(false)
	if body.locomotion != null:
		body.locomotion.clear_look_target()


# === Rules (pure, unit-tested) ===

## Cost of guarding right now: rises with fatigue, flanking, being outnumbered
## or being one hit from death, so Retreat wins whenever there is room.
static func cost_for_situation(stamina_ratio: float, front_threats: int,
		flank_threats: int, hits_left: int, tuning: AgentTuning) -> float:
	var cost := tuning.guard_cost
	cost += (1.0 - clampf(stamina_ratio, 0.0, 1.0)) * tuning.guard_low_stamina_cost
	if flank_threats > 0:
		cost += tuning.guard_flank_cost
	if front_threats + flank_threats > 1:
		cost += tuning.guard_outnumbered_cost
	if hits_left == 1:
		cost += tuning.guard_critical_wound_cost
	return cost


# === Private ===

func _update_look(me: GoapAgent) -> void:
	var body := me.character
	if body == null or body.locomotion == null:
		return
	var threat := _nearest_threat(body.global_position, me.blackboard.threats)
	if threat != null:
		body.locomotion.set_look_target(threat.global_position)
	elif me.blackboard.target != null:
		body.locomotion.set_look_target(me.blackboard.target.global_position)
	else:
		body.locomotion.clear_look_target()


static func _has_living_threat(threats: Array[Character]) -> bool:
	for threat in threats:
		if is_instance_valid(threat) and threat.is_alive():
			return true
	return false


static func _nearest_threat(from: Vector2, threats: Array[Character]) -> Character:
	var nearest: Character = null
	var best := INF
	for threat in threats:
		if not is_instance_valid(threat) or not threat.is_alive():
			continue
		var distance := from.distance_squared_to(threat.global_position)
		if distance < best:
			best = distance
			nearest = threat
	return nearest
