class_name StaminaComponent
extends Node
## Stamina of a character: spent by actions, regenerates after a pause,
## and its maximum can be lowered for the rest of the fight.
##
## Exhaustion (stamina at zero) only emits signals for now. Its effects on
## gameplay are decided elsewhere and can be added without touching this class.

## Stamina dropped to zero.
signal exhausted
## Stamina regenerated past the recovery threshold after being exhausted.
signal recovered

## The underlying values. Public so bars can bind to it; READ-ONLY for everyone
## else: spend stamina through this component, or regeneration timing breaks.
## Created right away so visuals can connect before setup() runs.
var pool: StatPool = StatPool.new()
## Multiplier for stamina_regen from temporary effects (holding a guard, later
## wounds or traits). Base stats stay untouched. 1.0 = normal regeneration.
var regen_multiplier: float = 1.0

var _character: Character = null
## Time left before regeneration starts again.
var _regen_delay_left: float = 0.0
var _is_exhausted: bool = false


## Called by the owning Character before any tick().
func setup(character: Character) -> void:
	_character = character
	var max_stamina := character.stats.max_stamina if character.stats != null else 0.0
	pool.reset(max_stamina)
	regen_multiplier = 1.0
	_regen_delay_left = 0.0
	_is_exhausted = false
	if not pool.depleted.is_connected(_on_pool_depleted):
		pool.depleted.connect(_on_pool_depleted)


# === Queries ===

func can_afford(cost: float) -> bool:
	return pool.get_current() >= cost


func is_exhausted() -> bool:
	return _is_exhausted


# === Changes ===

## Spends cost if there is enough. Spending restarts the regeneration delay.
func try_spend(cost: float) -> bool:
	if not pool.try_spend(cost):
		return false
	if cost > 0.0:
		pause_regen()
	return true


## Takes as much as there is, up to amount. Returns how much was taken.
## For exertion that happens whether or not stamina is left (blocking a hit,
## a broken guard). Always pauses regeneration, even for amount 0.
func drain(amount: float) -> float:
	var taken := pool.drain(amount)
	pause_regen()
	return taken


## Restarts the pause before regeneration.
func pause_regen() -> void:
	if _character != null and _character.stats != null:
		_regen_delay_left = _character.stats.stamina_regen_delay


## Lowers max stamina for the rest of the fight (the grey zone).
## Returns how much the maximum was actually lowered.
func reduce_max(amount: float) -> float:
	return pool.reduce_max(amount)


# === Per-frame update (called by Character) ===

func tick(delta: float) -> void:
	var stats := _character.stats
	if stats == null:
		return
	if _regen_delay_left > 0.0:
		_regen_delay_left = maxf(_regen_delay_left - delta, 0.0)
		return
	if pool.is_full():
		return
	pool.restore(stats.stamina_regen * regen_multiplier * delta)
	if _is_exhausted and pool.get_fill_ratio() >= stats.exhaustion_recovery:
		_is_exhausted = false
		recovered.emit()


# === Signal handlers ===

func _on_pool_depleted() -> void:
	if _is_exhausted:
		return
	_is_exhausted = true
	exhausted.emit()
