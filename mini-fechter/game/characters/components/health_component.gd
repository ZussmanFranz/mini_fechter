class_name HealthComponent
extends Node
## Hit points of a character: takes hits, reports damage and death.
##
## Does not decide what death means for the character (stop moving, drop
## collision, notify the game). Character reacts to `died`.

## A hit took health away. amount is what was actually taken: an overkill hit
## reports only the health that was left.
signal damaged(hit: HitData, amount: float)
## Health reached zero. Emitted once, always after the `damaged` that caused it.
signal died

## The underlying values. Public so bars can bind to it; READ-ONLY for everyone
## else: change health only through this component, or death will be missed.
## Created right away so visuals can connect before setup() runs.
var pool: StatPool = StatPool.new()

var _character: Character = null
var _is_dead: bool = false


## Called by the owning Character before any hit can arrive.
func setup(character: Character) -> void:
	_character = character
	var max_health := character.stats.max_health if character.stats != null else 0.0
	pool.reset(max_health)
	_is_dead = false


func is_alive() -> bool:
	return not _is_dead


## Applies a hit. Returns how much health was actually taken.
## amount overrides hit.damage when given (>= 0): the hit outcome decides the
## final number, the hit itself stays as context for listeners.
## Hits on a dead character are ignored.
func take_damage(hit: HitData, amount: float = -1.0) -> float:
	if _is_dead:
		return 0.0
	var taken := pool.drain(amount if amount >= 0.0 else hit.damage)
	if taken > 0.0:
		damaged.emit(hit, taken)
	# Checked here, not through pool.depleted, so `died` comes after `damaged`.
	if pool.is_empty():
		_is_dead = true
		died.emit()
	return taken
