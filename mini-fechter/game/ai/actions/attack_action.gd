class_name AttackAction
extends GoapAction
## One swing at the current target: turn to face it, strike, and finish the
## moment the strike lands, without waiting out the recovery.
##
## "Cheap into an open enemy, dear into a guard" cannot be priced: the planner
## asks get_cost() once against the real state, not the imagined state where the
## guarding step has already run. So openness is a precondition (TARGET_OPEN)
## instead of a cost. is_valid() refuses targets that cannot be hit right now:
## unseen, no attack, or not enough stamina to pay for the swing. Without it the
## planner would build a plan whose first step can never start.
##
## The swing's windup is not interruptible: the strike lands even if a better
## goal appears.

var _aim_timeout_left: float = 0.0
## True once this action has started a swing of its own. Until then, a recovery
## state means a previous action's swing is still finishing: wait for it.
var _swung: bool = false


# === GoapAction ===

func _init() -> void:
	name = &"Attack"
	preconditions[Facts.HAS_TARGET] = true
	preconditions[Facts.TARGET_IN_REACH] = true
	preconditions[Facts.TARGET_OPEN] = true
	effects[Facts.TARGET_DEAD] = true
	base_cost = 1.0


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	if me.character == null or me.blackboard.target == null:
		return false
	if not me.blackboard.target_visible:
		return false
	var body := me.character
	if body.combat == null or body.combat.attack == null:
		return false
	if body.stamina == null:
		return false
	return body.stamina.can_afford(body.combat.attack.stamina_cost)


func get_cost(agent: Object) -> float:
	return (agent as GoapAgent).tuning.attack_cost


func enter(agent: Object) -> void:
	var me := agent as GoapAgent
	_swung = false
	_aim_timeout_left = me.tuning.aim_timeout
	var body := me.character
	if body.navigation != null:
		body.navigation.stop()
	# Without this the guard rises again the frame after try_attack() lowers it.
	body.set_guarding(false)
	_update_look(me)


func tick(agent: Object, delta: float) -> Status:
	var me := agent as GoapAgent
	var body := me.character
	if body == null or body.combat == null:
		return Status.FAILED
	var target := me.blackboard.target
	# A forgotten or lost target can vanish mid-action: no target, no attack.
	if target == null or not me.blackboard.target_visible:
		return Status.FAILED

	var state := body.combat.get_state()
	# Our own swing: let it land, in the face of any interruption.
	if _swung:
		match state:
			CombatComponent.State.WINDUP:
				return Status.RUNNING
			CombatComponent.State.STUNNED:
				return Status.FAILED
			_:
				return Status.SUCCEEDED

	# Not our swing yet: a previous action's recovery is still finishing. Wait
	# ready without spending the aim timeout.
	if not body.combat.is_ready():
		if state == CombatComponent.State.STUNNED:
			return Status.FAILED
		_update_look(me)
		return Status.RUNNING

	_update_look(me)
	if is_aimed(body.facing, body.global_position.direction_to(target.global_position),
			me.tuning.aim_tolerance):
		if body.try_attack():
			_swung = true
			return Status.RUNNING
		return Status.FAILED
	# Turned not yet: wait for the turn to catch up, unless it took too long.
	_aim_timeout_left -= delta
	if _aim_timeout_left <= 0.0:
		return Status.FAILED
	return Status.RUNNING


func exit(agent: Object) -> void:
	var body := (agent as GoapAgent).character
	if body == null:
		return
	if body.locomotion != null:
		body.locomotion.clear_look_target()


func is_interruptible(agent: Object) -> bool:
	var body := (agent as GoapAgent).character
	if body == null or body.combat == null:
		return true
	return body.combat.get_state() != CombatComponent.State.WINDUP


# === Rules (pure, unit-tested) ===

## Whether facing is close enough to to_target to swing: within tolerance.
static func is_aimed(facing: Vector2, to_target: Vector2, tolerance: float) -> bool:
	if to_target.length_squared() <= 0.0001:
		return false
	return absf(facing.angle_to(to_target)) <= tolerance


# === Private ===

func _update_look(me: GoapAgent) -> void:
	var body := me.character
	if body == null or body.locomotion == null:
		return
	if me.blackboard.target != null:
		body.locomotion.set_look_target(me.blackboard.target.global_position)