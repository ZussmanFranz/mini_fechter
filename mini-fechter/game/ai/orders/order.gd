class_name Order
extends RefCounted
## Base class for tactical orders stored on AgentBlackboard.
## Subclasses hold only the fields they need and define their own validity,
## anchor position, station point, radii, completion rule, target priority
## bonus, and debug color.

static var _next_id: int = 1

var id: int
var issuer: Character = null
## Custom arrival/station radius. Values <= 0 fall back to AgentTuning defaults.
var radius: float = 0.0


func _init(custom_radius: float = 0.0, order_issuer: Character = null) -> void:
	id = _next_id
	_next_id += 1
	radius = custom_radius
	issuer = order_issuer


# === Overridable interface ===

func is_valid() -> bool:
	return false


## World anchor for this order (the VIP, defended point, or attack objective).
## Subclasses must never leak live positions of unseen enemies.
func get_anchor(_perception: PerceptionComponent = null) -> Vector2:
	return Vector2.INF


## Outer radius around get_move_target() within which AT_ORDER_POSITION is true.
func get_radius(_tuning: AgentTuning) -> float:
	return radius if radius > 0.0 else 80.0


## Inner radius where MoveToOrderAction considers movement complete. Smaller
## than get_radius() gives natural hysteresis so fighters do not oscillate on
## the boundary.
func get_stop_radius(tuning: AgentTuning) -> float:
	return get_radius(tuning)


## Exact station point to steer toward and measure arrival against. Defaults to
## the anchor; EscortOrder offsets it to a flank slot around the VIP.
func get_move_target(_my_position: Vector2, perception: PerceptionComponent,
		_tuning: AgentTuning) -> Vector2:
	return get_anchor(perception)


## Radius around get_anchor() within which known enemies are treated as direct
## threats to the guarded subject/post (relaxing leash pull so defenders engage).
## Values <= 0 mean no defensive zone.
func get_protection_radius(_tuning: AgentTuning) -> float:
	return 0.0


## Target-selection score bonus for TargetSensor (higher = higher priority
## enemy to engage under this order), scaled by fighter loyalty.
func score_target(_enemy_position: Vector2, _my_position: Vector2,
		_perception: PerceptionComponent, _tuning: AgentTuning,
		_loyalty: float = 1.0) -> float:
	return 0.0


## Scores a specific known enemy candidate for TargetSensor. Defaults to
## positional score_target() using the fighter's perceived position.
func score_candidate_target(candidate: Character, my_position: Vector2,
		perception: PerceptionComponent, tuning: AgentTuning,
		loyalty: float = 1.0) -> float:
	if candidate == null or perception == null:
		return 0.0
	return score_target(perception.get_last_known_position(candidate),
			my_position, perception, tuning, loyalty)


## True for orders that auto-clear once completed (AttackOrder).
## False for persistent orders held until replaced or cancelled (Hold, Escort).
func is_one_shot() -> bool:
	return false


## True when a one-shot order has been satisfied and should be cleared.
func is_completed(_body: Character, _has_target: bool, _tuning: AgentTuning,
		_at_position: bool) -> bool:
	return false


func get_debug_color() -> Color:
	return Color.WHITE
