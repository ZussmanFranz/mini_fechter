class_name HoldOrder
extends Order
## Persistent order: move to `position` and hold it until replaced or cancelled.

const STOP_RADIUS_FACTOR := 0.75

var position: Vector2 = Vector2.INF


func _init(at: Vector2, custom_radius: float = 0.0, order_issuer: Character = null) -> void:
	super(custom_radius, order_issuer)
	position = at


func is_valid() -> bool:
	return position.is_finite()


func get_anchor(_perception: PerceptionComponent = null) -> Vector2:
	return position


func get_radius(tuning: AgentTuning) -> float:
	return radius if radius > 0.0 else tuning.order_hold_radius


func get_stop_radius(tuning: AgentTuning) -> float:
	return get_radius(tuning) * STOP_RADIUS_FACTOR


func get_protection_radius(tuning: AgentTuning) -> float:
	return tuning.order_hold_protect_radius


func score_target(enemy_position: Vector2, _my_position: Vector2,
		_perception: PerceptionComponent, tuning: AgentTuning,
		loyalty: float = 1.0) -> float:
	var protect_r := get_protection_radius(tuning)
	if protect_r <= 0.0 or not position.is_finite():
		return 0.0
	var dist := enemy_position.distance_to(position)
	if dist > protect_r:
		return 0.0
	return tuning.order_protect_target_bonus * (1.0 - dist / protect_r) * maxf(loyalty, 0.0)


func get_debug_color() -> Color:
	return Color(0.35, 0.75, 1.0, 0.85)
