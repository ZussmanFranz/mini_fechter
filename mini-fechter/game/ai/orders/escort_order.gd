class_name EscortOrder
extends Order
## Persistent order: guard living ally `vip` from a forward flank slot,
## projecting ahead of the VIP's movement velocity so escorts march abreast of
## the VIP instead of trailing behind or blocking the center corridor.

## Forward-flank angle (55 deg off VIP's facing).
const FLANK_ANGLE := 0.96

var vip: Character = null


func _init(target_vip: Character, custom_radius: float = 0.0,
		order_issuer: Character = null) -> void:
	super(custom_radius, order_issuer)
	vip = target_vip


func is_valid() -> bool:
	return is_instance_valid(vip) and vip.is_alive()


func get_anchor(_perception: PerceptionComponent = null) -> Vector2:
	return vip.global_position if is_valid() else Vector2.INF


func get_radius(tuning: AgentTuning) -> float:
	return radius if radius > 0.0 else tuning.order_escort_slot_radius


func get_stop_radius(tuning: AgentTuning) -> float:
	return minf(tuning.order_escort_stop_radius, get_radius(tuning) * 0.75)


func get_move_target(my_position: Vector2, _perception: PerceptionComponent,
		tuning: AgentTuning) -> Vector2:
	if not is_valid():
		return Vector2.INF
	var lead := Vector2.ZERO
	if vip.velocity.length_squared() > 25.0 and tuning.order_escort_lead_time > 0.0:
		lead = (vip.velocity * tuning.order_escort_lead_time).limit_length(
				tuning.order_escort_max_lead)
	var fallback_side := 1.0 if get_instance_id() % 2 == 0 else -1.0
	return escort_slot(my_position, vip.global_position + lead, vip.facing,
			tuning.order_escort_flank_distance, fallback_side)


func get_protection_radius(tuning: AgentTuning) -> float:
	return tuning.order_escort_protect_radius


func score_target(enemy_position: Vector2, _my_position: Vector2,
		_perception: PerceptionComponent, tuning: AgentTuning,
		loyalty: float = 1.0) -> float:
	if not is_valid():
		return 0.0
	var protect_r := get_protection_radius(tuning)
	if protect_r <= 0.0:
		return 0.0
	var dist := enemy_position.distance_to(vip.global_position)
	if dist > protect_r:
		return 0.0
	return tuning.order_protect_target_bonus * (1.0 - dist / protect_r) * maxf(loyalty, 0.0)


func get_debug_color() -> Color:
	return Color(0.35, 0.95, 0.55, 0.85)


# === Pure rules (unit-tested) ===

## Picks the forward flank (+-55 deg off `vip_facing`) on whichever side of
## the VIP's movement axis `my_position` sits, falling back to `fallback_side`
## when dead-center so fighters split left and right naturally.
static func escort_slot(my_position: Vector2, vip_anchor: Vector2,
		vip_facing: Vector2, stand_distance: float, fallback_side: float = 1.0) -> Vector2:
	var forward := vip_facing.normalized() if vip_facing.length_squared() > 0.01 else Vector2.RIGHT
	var offset := my_position - vip_anchor
	var side := fallback_side
	if offset.length_squared() > 1.0:
		var cross := forward.cross(offset)
		if absf(cross) > 0.01:
			side = 1.0 if cross > 0.0 else -1.0
	return vip_anchor + forward.rotated(side * FLANK_ANGLE) * stand_distance
