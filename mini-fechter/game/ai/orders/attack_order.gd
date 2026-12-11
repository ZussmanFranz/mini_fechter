class_name AttackOrder
extends Order
## One-shot order: advance to `position` (and/or hunt `target`). Completes once
## `target` dies, or once the area is reached / clearly seen empty with no
## known enemy to fight.

var position: Vector2 = Vector2.INF
## Optional specific enemy to hunt. Null for an area-attack order.
var target: Character = null


func _init(at: Vector2, enemy: Character = null, custom_radius: float = 0.0,
		order_issuer: Character = null) -> void:
	super(custom_radius, order_issuer)
	target = enemy
	position = at if at.is_finite() else (
			enemy.global_position if is_instance_valid(enemy) else Vector2.INF)


static func for_target(enemy: Character, order_issuer: Character = null) -> AttackOrder:
	var at := enemy.global_position if is_instance_valid(enemy) else Vector2.INF
	return AttackOrder.new(at, enemy, 0.0, order_issuer)


func has_living_target() -> bool:
	return is_instance_valid(target) and target.is_alive()


func is_valid() -> bool:
	if target != null:
		return has_living_target() and position.is_finite()
	return position.is_finite()


func get_anchor(perception: PerceptionComponent = null) -> Vector2:
	if has_living_target() and perception != null and perception.is_known(target):
		return perception.get_last_known_position(target)
	return position


func get_radius(tuning: AgentTuning) -> float:
	return radius if radius > 0.0 else tuning.order_attack_radius


func score_target(enemy_position: Vector2, _my_position: Vector2,
		perception: PerceptionComponent, tuning: AgentTuning,
		loyalty: float = 1.0) -> float:
	var anchor := get_anchor(perception)
	if not anchor.is_finite():
		return 0.0
	var dist := enemy_position.distance_to(anchor)
	var focus_r := maxf(get_radius(tuning) * 2.5, 160.0)
	if dist > focus_r:
		return 0.0
	return tuning.order_protect_target_bonus * 0.75 * (1.0 - dist / focus_r) * maxf(loyalty, 0.0)


func score_candidate_target(candidate: Character, my_position: Vector2,
		perception: PerceptionComponent, tuning: AgentTuning,
		loyalty: float = 1.0) -> float:
	var bonus := super.score_candidate_target(candidate, my_position, perception, tuning, loyalty)
	if candidate != null and candidate == target:
		bonus += tuning.order_attack_target_bonus * maxf(loyalty, 0.0)
	return bonus


func is_one_shot() -> bool:
	return true


func is_completed(body: Character, has_target: bool, tuning: AgentTuning,
		at_position: bool) -> bool:
	if has_target:
		return false
	if has_living_target() and body != null and body.perception != null \
			and body.perception.is_known(target):
		return false
	if at_position:
		return true
	if body == null or body.perception == null:
		return false
	var anchor := get_anchor(body.perception)
	if not anchor.is_finite():
		return false
	return body.global_position.distance_to(anchor) <= tuning.order_clear_sight_radius \
			and body.perception.can_see_point(anchor)


func get_debug_color() -> Color:
	return Color(1.0, 0.35, 0.3, 0.85)
