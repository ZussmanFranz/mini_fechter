class_name GuardAction
extends GoapAction
## Holds the guard facing the target until the target opens, then succeeds so the
## plan moves on to Attack.
##
## Reaches back to the pure CombatSensor rule rather than waiting for the next
## sensor scan: the open window is short (a recovery lasting a few tenths), while
## a think tick happens only every think_interval seconds. A target is open also
## when it simply stops guarding or turns away, which the guard needs to notice
## while it still matters.
##
## A guard with less stamina than block_stamina_damage breaks on the first hit,
## so is_valid() refuses to raise one below guard_min_stamina; the planner then
## looks elsewhere (Survive, or standing in Idle while stamina returns).

var _time_left: float = 0.0


# === GoapAction ===

func _init() -> void:
	name = &"Guard"
	preconditions[Facts.HAS_TARGET] = true
	preconditions[Facts.TARGET_IN_REACH] = true
	effects[Facts.TARGET_OPEN] = true
	effects[Facts.GUARDING] = true
	base_cost = 1.0


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	if me.character == null or me.blackboard.target == null:
		return false
	if not me.blackboard.target_visible:
		return false
	var body := me.character
	if body.stamina == null:
		return false
	if body.stamina.is_exhausted():
		return false
	return body.stamina.pool.get_current() >= me.tuning.guard_min_stamina


func get_cost(agent: Object) -> float:
	return (agent as GoapAgent).tuning.guard_cost


func enter(agent: Object) -> void:
	var me := agent as GoapAgent
	_time_left = me.tuning.guard_timeout
	var body := me.character
	if body.navigation != null:
		body.navigation.stop()
	body.set_guarding(true)
	_update_look(me)


func tick(agent: Object, delta: float) -> Status:
	var me := agent as GoapAgent
	var body := me.character
	if body == null:
		return Status.FAILED
	var target := me.blackboard.target
	# Order matters: an open target wins even if it is about to leave reach.
	if target != null and me.blackboard.target_visible \
			and CombatSensor.is_open_to(body, target):
		return Status.SUCCEEDED
	if target == null or not me.blackboard.target_visible:
		return Status.FAILED
	if not CombatSensor.is_in_reach(body, target):
		return Status.FAILED
	if body.stamina != null and body.stamina.is_exhausted():
		return Status.FAILED

	_update_look(me)
	_time_left -= delta
	if _time_left <= 0.0:
		return Status.FAILED
	return Status.RUNNING


func exit(agent: Object) -> void:
	var body := (agent as GoapAgent).character
	if body == null:
		return
	body.set_guarding(false)
	if body.locomotion != null:
		body.locomotion.clear_look_target()


# === Private ===

func _update_look(me: GoapAgent) -> void:
	var body := me.character
	if body == null or body.locomotion == null:
		return
	if me.blackboard.target != null:
		body.locomotion.set_look_target(me.blackboard.target.global_position)