class_name StatPool
extends RefCounted
## A bounded value with a maximum that can be lowered for the rest of the fight:
## health, stamina, later psyche.
##
## effective_max = base_max - max_penalty. The penalty is the grey zone at the
## right end of a bar: capacity lost until the end of the fight. current never
## goes above effective_max and never below zero.
##
## State changes only through methods, so `changed` always fires.
## Pure logic without nodes: unit-tested without a scene.

## Current value, effective max or penalty changed. Read the new values with getters.
signal changed
## current reached zero. Fires once per drop to zero, not on every spend at zero.
signal depleted

## Values below this count as zero.
const SNAP_EPSILON := 0.0001

var _base_max: float = 0.0
var _max_penalty: float = 0.0
var _current: float = 0.0


func _init(max_value: float = 0.0) -> void:
	reset(max_value)


# === Queries ===

func get_current() -> float:
	return _current


func get_base_max() -> float:
	return _base_max


## Capacity lost for the rest of the fight (the grey zone).
func get_max_penalty() -> float:
	return _max_penalty


## The highest value current can reach right now.
func get_effective_max() -> float:
	return _base_max - _max_penalty


func is_empty() -> bool:
	return _current <= 0.0


func is_full() -> bool:
	return _current >= get_effective_max()


## Share of base_max that is filled, 0..1. For bars.
func get_fill_ratio() -> float:
	return _current / _base_max if _base_max > 0.0 else 0.0


## Share of base_max lost to the penalty, 0..1. For the grey zone of bars.
func get_penalty_ratio() -> float:
	return _max_penalty / _base_max if _base_max > 0.0 else 0.0


# === Changes ===

## Full pool with no penalty. Use at the start of a fight.
func reset(max_value: float) -> void:
	_base_max = maxf(max_value, 0.0)
	_max_penalty = 0.0
	_current = _base_max
	changed.emit()


## All or nothing: spends only if there is enough. For costs (stamina for an attack).
func try_spend(amount: float) -> bool:
	if not _is_valid_amount(amount):
		return false
	if amount > _current:
		return false
	_apply(_current - amount, _max_penalty)
	return true


## Takes as much as there is, up to amount. Returns how much was taken.
## For damage: a hit bigger than the remaining health still empties it.
func drain(amount: float) -> float:
	if not _is_valid_amount(amount):
		return 0.0
	var taken := minf(amount, _current)
	_apply(_current - taken, _max_penalty)
	return taken


## Adds up to effective_max; the grey zone cannot be filled.
## Returns how much was actually added.
func restore(amount: float) -> float:
	if not _is_valid_amount(amount):
		return 0.0
	var added := minf(amount, get_effective_max() - _current)
	_apply(_current + added, _max_penalty)
	return added


## Lowers the maximum for the rest of the fight. current is cut down if it no
## longer fits. The penalty never exceeds base_max.
## Returns how much the maximum was actually lowered.
func reduce_max(amount: float) -> float:
	if not _is_valid_amount(amount):
		return 0.0
	var lowered := minf(amount, get_effective_max())
	var new_penalty := _max_penalty + lowered
	_apply(minf(_current, _base_max - new_penalty), new_penalty)
	return lowered


# === Private ===

## Single place that writes state and emits signals.
func _apply(new_current: float, new_penalty: float) -> void:
	var penalty := clampf(new_penalty, 0.0, _base_max)
	var current := clampf(new_current, 0.0, _base_max - penalty)
	# Float dust: a pool drained in many small steps (a guard burning stamina
	# every frame) ends up at 1e-13 instead of 0. Snap it, so it really empties.
	if current < SNAP_EPSILON:
		current = 0.0
	if current == _current and penalty == _max_penalty:
		return
	var was_empty := is_empty()
	_max_penalty = penalty
	_current = current
	changed.emit()
	if not was_empty and is_empty():
		depleted.emit()


func _is_valid_amount(amount: float) -> bool:
	if amount < 0.0:
		push_error("StatPool: amount must not be negative, got %s." % amount)
		return false
	return true
