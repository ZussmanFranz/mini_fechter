class_name WorldState
extends RefCounted
## A set of simple facts about the world as one agent sees it: StringName -> bool | int.
##
## Rich data (references to characters, positions) does not belong here; it goes
## to the agent's blackboard. Keys are StringName constants (see Facts), so a typo
## is an error, not a silent bug.
##
## A missing fact matches no condition: `in_danger: false` is NOT satisfied when
## `in_danger` is not set at all. A forgotten sensor then shows up as "no plan
## found" instead of a silently wrong plan.
##
## Values are compared strictly by type: `true` does not match `1`.

var _facts: Dictionary[StringName, Variant] = {}


func _init(facts: Dictionary = {}) -> void:
	for key: Variant in facts:
		_facts[StringName(str(key))] = facts[key]


# === Facts ===

## The value of a fact, or null if it is not set.
func get_fact(key: StringName) -> Variant:
	return _facts.get(key)


func has_fact(key: StringName) -> bool:
	return _facts.has(key)


func set_fact(key: StringName, value: Variant) -> void:
	_facts[key] = value


## A copy of all facts, for debugging and display.
func get_facts() -> Dictionary[StringName, Variant]:
	return _facts.duplicate()


# === Conditions ===

## True if every condition holds: the fact is set and has the same value.
func satisfies(conditions: Dictionary) -> bool:
	for key: Variant in conditions:
		if not _facts.has(key) or not _values_match(_facts[key], conditions[key]):
			return false
	return true


## How many conditions do not hold. Used by the planner's heuristic.
func count_unsatisfied(conditions: Dictionary) -> int:
	var count := 0
	for key: Variant in conditions:
		if not _facts.has(key) or not _values_match(_facts[key], conditions[key]):
			count += 1
	return count


# === Copies ===

## A NEW state with effects applied on top of this one. This state is not
## changed: the planner tries out thousands of future states this way.
func applied(effects: Dictionary) -> WorldState:
	var result := duplicate()
	for key: Variant in effects:
		result._facts[key] = effects[key]
	return result


func duplicate() -> WorldState:
	var result := WorldState.new()
	for key: StringName in _facts:
		result._facts[key] = _facts[key]
	return result


## Identifies the state by its content, independent of the order facts were
## set in. Two states with the same facts always get the same key.
func get_key() -> String:
	var parts := PackedStringArray()
	for key: StringName in _facts:
		parts.append("%s=%s" % [key, _facts[key]])
	parts.sort()
	return ";".join(parts)


func _to_string() -> String:
	return "{%s}" % get_key().replace(";", ", ")


# === Private ===

static func _values_match(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b
