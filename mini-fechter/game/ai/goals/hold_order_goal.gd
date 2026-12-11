class_name HoldOrderGoal
extends OrderGoal
## Holds a tactical point with continuous distance-based pull: fights enemies
## threatening the post, never drifts off to patrol, and smoothly raises its
## priority above Kill as the defender is drawn toward order_hold_leash_radius.

const HYSTERESIS_BONUS := 0.15
const RETURN_SETTLE_FACTOR := 0.65

var _returning: bool = false


func _init() -> void:
	name = &"Hold"
	desired_state[Facts.ON_STATION] = true


func _matches_order(order: Order) -> bool:
	return order is HoldOrder


func _compute_priority(agent: GoapAgent, order: Order) -> float:
	var dist := _distance_to_anchor(agent, order)
	var leash := agent.tuning.order_hold_leash_radius
	if dist >= leash:
		_returning = true
	elif dist <= leash * RETURN_SETTLE_FACTOR:
		_returning = false
	var target_threatening := _is_target_near_anchor(agent, order)
	return priority_for_distance(dist, agent.tuning, _get_loyalty(agent),
			_returning, target_threatening)


## Pure priority rule: ramps proportionally from order_hold_priority at comfort
## radius to order_hold_return_priority at leash (and keeps rising beyond),
## scaled by loyalty and relaxed while engaging a threat inside the post zone.
static func priority_for_distance(distance: float, tuning: AgentTuning,
		loyalty: float = 1.0, returning: bool = false,
		target_threatening: bool = false) -> float:
	var comfort := tuning.order_hold_radius
	var leash := maxf(tuning.order_hold_leash_radius, comfort + 1.0)
	var t := clampf((distance - comfort) / (leash - comfort), 0.0, 1.0)
	var weight := lerpf(tuning.order_hold_priority, tuning.order_hold_return_priority, t)
	if distance > leash:
		weight += 0.25 * clampf((distance - leash) / leash, 0.0, 1.0)
	if returning:
		weight += HYSTERESIS_BONUS
	if target_threatening:
		weight = minf(weight, tuning.order_hold_priority + 0.1)
	return weight * maxf(loyalty, 0.0)


static func _is_target_near_anchor(agent: GoapAgent, order: Order) -> bool:
	if agent.blackboard.target == null or not agent.blackboard.target_position.is_finite():
		return false
	var protect_r := order.get_protection_radius(agent.tuning)
	if protect_r <= 0.0:
		return false
	var anchor := order.get_anchor(agent.character.perception)
	return anchor.is_finite() and agent.blackboard.target_position.distance_to(anchor) <= protect_r
