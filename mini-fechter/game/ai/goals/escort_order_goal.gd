class_name EscortOrderGoal
extends OrderGoal
## Protects a VIP ally with continuous distance-based cohesion: engages threats
## near the VIP, never drifts off to patrol, and smoothly raises its priority
## above Kill as separation approaches order_escort_leash_radius.

const HYSTERESIS_BONUS := 0.15
const RETURN_SETTLE_FACTOR := 0.65

var _returning: bool = false


func _init() -> void:
	name = &"Escort"
	desired_state[Facts.ON_STATION] = true


func _matches_order(order: Order) -> bool:
	return order is EscortOrder


func _compute_priority(agent: GoapAgent, order: Order) -> float:
	var dist := _distance_to_anchor(agent, order)
	var leash := agent.tuning.order_escort_leash_radius
	if dist >= leash:
		_returning = true
	elif dist <= leash * RETURN_SETTLE_FACTOR:
		_returning = false
	var target_threatening := HoldOrderGoal._is_target_near_anchor(agent, order)
	return priority_for_distance(dist, agent.tuning, _get_loyalty(agent),
			_returning, target_threatening)


## Pure priority rule: ramps proportionally from order_escort_priority near the
## VIP to order_escort_catchup_priority at leash (and keeps rising beyond),
## scaled by loyalty and relaxed while fighting a threat inside the VIP's zone.
static func priority_for_distance(distance: float, tuning: AgentTuning,
		loyalty: float = 1.0, returning: bool = false,
		target_threatening: bool = false) -> float:
	var comfort := tuning.order_escort_flank_distance + tuning.order_escort_slot_radius
	var leash := maxf(tuning.order_escort_leash_radius, comfort + 1.0)
	var t := clampf((distance - comfort) / (leash - comfort), 0.0, 1.0)
	var weight := lerpf(tuning.order_escort_priority, tuning.order_escort_catchup_priority, t)
	if distance > leash:
		weight += 0.25 * clampf((distance - leash) / leash, 0.0, 1.0)
	if returning:
		weight += HYSTERESIS_BONUS
	if target_threatening:
		weight = minf(weight, tuning.order_escort_priority + 0.1)
	return weight * maxf(loyalty, 0.0)
