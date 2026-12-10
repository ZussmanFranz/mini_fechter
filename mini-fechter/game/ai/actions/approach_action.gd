class_name ApproachAction
extends GoapAction
## Walks to the current target until it is within attack reach.
##
## Follows whatever target TargetSensor holds, so a new target needs no replan.
## Where it walks to depends on the situation (see Mode). Farther than
## tuning.approach_far_reaches attack reaches it faces where it goes; closer it
## faces the target. Path following itself is done by AIController.
##
## Succeeds when the target is seen and in reach, except while flanking: then
## it keeps going to the flank point unless the target is helpless right now
## (recovering or stunned), which is a window not to miss.
## Fails when there is no target, when the target's last known position is
## reached and empty, or when the fighter stalls trying to reach a remembered
## spot (e.g. allies are already standing on it).

## How the agent gets to its target.
enum Mode {
	## Far away, or outside the target's guard arc: straight at it.
	DIRECT,
	## Inside the guard arc and the target faces me: straight at it.
	FRONT,
	## Inside the guard arc and the target faces someone else: to the edge of
	## the arc on my side, to strike past the guard.
	FLANK,
	## The target is only remembered: to its last known position.
	MEMORY,
}

## Displacement needed to prove the fighter is not physically stuck.
const STALL_MOVE_STEP := 16.0
## Progress toward the spot needed to prove the fighter is not circling it.
const STALL_APPROACH_STEP := 8.0
## Destination shift that counts as a new spot and resets stall tracking.
const DESTINATION_SHIFT_RESET := 24.0

var _repath_left: float = 0.0
var _mode: Mode = Mode.DIRECT
var _destination: Vector2 = Vector2.INF
var _stall_anchor: Vector2 = Vector2.INF
var _move_stall_time: float = 0.0
var _near_best_distance: float = INF
var _near_stall_time: float = 0.0


func _init() -> void:
	name = &"Approach"
	preconditions[Facts.HAS_TARGET] = true
	effects[Facts.TARGET_IN_REACH] = true


# === GoapAction ===

func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	var body := me.character
	return me.blackboard.target != null and body != null and body.navigation != null \
			and _get_reach(body) > 0.0


func get_cost(agent: Object) -> float:
	var me := agent as GoapAgent
	if me.character == null or me.blackboard.target == null:
		return base_cost
	var distance := me.character.global_position.distance_to(me.blackboard.target_position)
	return cost_for_distance(distance, base_cost, me.tuning)


func enter(agent: Object) -> void:
	_destination = Vector2.INF
	var body := (agent as GoapAgent).character
	_reset_stall(body.global_position if body != null else Vector2.INF)
	_repath(agent as GoapAgent)


func tick(agent: Object, delta: float) -> Status:
	var me := agent as GoapAgent
	var body := me.character
	var target := me.blackboard.target
	if target == null:
		return Status.FAILED

	var sees_target := _can_see(body, target)
	if sees_target and CombatSensor.is_in_reach(body, target) \
			and should_stop(_mode, _is_helpless(target)):
		return Status.SUCCEEDED

	_repath_left -= delta
	var arrived := body.navigation.is_finished()
	if _mode == Mode.MEMORY and not sees_target:
		if arrived or _is_memory_stalled(body, delta, me.tuning):
			if body.perception != null:
				body.perception.forget(target)
			return Status.FAILED
	if _repath_left <= 0.0 or arrived:
		_repath(me)
	_update_look(me)
	return Status.RUNNING


func exit(agent: Object) -> void:
	_reset_stall()
	var body := (agent as GoapAgent).character
	if body == null:
		return
	if body.navigation != null:
		body.navigation.stop()
	if body.locomotion != null:
		body.locomotion.clear_look_target()


# === Debug ===

## Where the agent is walking to; Vector2.INF before the first repath.
func get_destination() -> Vector2:
	return _destination


func get_mode() -> Mode:
	return _mode


# === Rules ===

## Picks how to approach. to_me points from the target to me.
static func choose_mode(to_me: Vector2, target_facing: Vector2, target_guard_arc: float,
		reach: float, target_visible: bool, tuning: AgentTuning) -> Mode:
	if not target_visible:
		return Mode.MEMORY
	if to_me.length() > reach * tuning.approach_far_reaches:
		return Mode.DIRECT
	if not CombatComponent.is_in_guard_arc(target_facing, to_me, target_guard_arc):
		return Mode.DIRECT
	if absf(target_facing.angle_to(to_me)) <= tuning.facing_tolerance:
		return Mode.FRONT
	return Mode.FLANK


## Point just past the edge of the target's guard arc, on my side of it,
## within reach. to_me points from the target to me.
static func flank_point(target_position: Vector2, target_facing: Vector2, to_me: Vector2,
		target_guard_arc: float, reach: float, tuning: AgentTuning) -> Vector2:
	var side := 1.0 if target_facing.angle_to(to_me) >= 0.0 else -1.0
	var angle := target_guard_arc * 0.5 + tuning.flank_margin
	var direction := target_facing.normalized().rotated(side * angle)
	return target_position + direction * reach * tuning.approach_stand_factor


## Whether being in reach is enough to stop. While flanking, only a helpless
## target (recovering, stunned) is worth stopping for before the flank point.
static func should_stop(mode: Mode, target_helpless: bool) -> bool:
	return mode != Mode.FLANK or target_helpless


static func cost_for_distance(distance: float, base: float, tuning: AgentTuning) -> float:
	return base + distance * tuning.approach_cost_per_px


# === Private ===

func _repath(me: GoapAgent) -> void:
	_repath_left = me.tuning.repath_interval
	var body := me.character
	var target := me.blackboard.target
	if body == null or target == null or body.navigation == null:
		return
	var sees_target := _can_see(body, target)
	# While seen, the live position; otherwise where it was last seen.
	var target_position: Vector2 = target.global_position if sees_target \
			else me.blackboard.target_position
	var to_me := body.global_position - target_position
	var guard_arc: float = target.stats.guard_arc if target.stats != null else 0.0
	var reach := _get_reach(body)
	_mode = choose_mode(to_me, target.facing, guard_arc, reach, sees_target, me.tuning)
	var point := target_position
	if _mode == Mode.FLANK:
		point = flank_point(target_position, target.facing, to_me, guard_arc, reach, me.tuning)
	var next_destination := body.navigation.get_closest_point(point)
	if _mode != Mode.MEMORY or not _destination.is_finite() \
			or _destination.distance_to(next_destination) > DESTINATION_SHIFT_RESET:
		_reset_stall(body.global_position)
	_destination = next_destination
	body.navigation.move_to(_destination)


## Detects when a fighter cannot reach a remembered spot: either stuck in place
## (jammed behind allies) or circling right next to the visible empty spot.
func _is_memory_stalled(body: Character, delta: float, tuning: AgentTuning) -> bool:
	if not _destination.is_finite():
		return false
	var my_pos := body.global_position
	if not _stall_anchor.is_finite() or my_pos.distance_to(_stall_anchor) >= STALL_MOVE_STEP:
		_stall_anchor = my_pos
		_move_stall_time = 0.0
	else:
		_move_stall_time += delta
		if _move_stall_time >= tuning.memory_stall_timeout:
			return true

	var distance := my_pos.distance_to(_destination)
	if distance <= tuning.memory_check_radius \
			and body.perception != null and body.perception.can_see_point(_destination):
		if distance < _near_best_distance - STALL_APPROACH_STEP:
			_near_best_distance = distance
			_near_stall_time = 0.0
		else:
			_near_stall_time += delta
			if _near_stall_time >= tuning.memory_stall_timeout:
				return true
	else:
		_near_best_distance = INF
		_near_stall_time = 0.0
	return false


func _reset_stall(anchor: Vector2 = Vector2.INF) -> void:
	_stall_anchor = anchor
	_move_stall_time = 0.0
	_near_best_distance = INF
	_near_stall_time = 0.0


func _update_look(me: GoapAgent) -> void:
	var body := me.character
	if body.locomotion == null:
		return
	var target := me.blackboard.target
	var target_position: Vector2 = target.global_position if _can_see(body, target) \
			else me.blackboard.target_position
	var near := body.global_position.distance_to(target_position) \
			<= _get_reach(body) * me.tuning.approach_far_reaches
	if near:
		body.locomotion.set_look_target(target_position)
	else:
		body.locomotion.clear_look_target()


static func _can_see(body: Character, target: Character) -> bool:
	return body.perception != null and body.perception.can_see(target)


static func _get_reach(body: Character) -> float:
	if body.combat == null or body.combat.attack == null:
		return 0.0
	return body.combat.attack.reach


static func _is_helpless(target: Character) -> bool:
	if target.combat == null:
		return false
	var state := target.combat.get_state()
	return state == CombatComponent.State.RECOVERY or state == CombatComponent.State.STUNNED
