extends GutTest
## Tests for WorldState: facts, condition checks, copies and keys.
## Toy example without the game: an agent that may hold an axe and wood.

const HAS_AXE := &"has_axe"
const HAS_WOOD := &"has_wood"
const WOOD_COUNT := &"wood_count"


# === Facts ===

func test_new_state_has_facts_from_dictionary() -> void:
	var state := WorldState.new({HAS_AXE: true})
	assert_true(state.has_fact(HAS_AXE))
	assert_eq(state.get_fact(HAS_AXE), true)


func test_string_keys_become_string_names() -> void:
	var state := WorldState.new({"has_axe": true})
	assert_true(state.has_fact(HAS_AXE))


func test_missing_fact_is_null() -> void:
	var state := WorldState.new()
	assert_false(state.has_fact(HAS_AXE))
	assert_null(state.get_fact(HAS_AXE))


func test_set_fact_overwrites_value() -> void:
	var state := WorldState.new({WOOD_COUNT: 1})
	state.set_fact(WOOD_COUNT, 3)
	assert_eq(state.get_fact(WOOD_COUNT), 3)


func test_get_facts_returns_copy() -> void:
	var state := WorldState.new({HAS_AXE: true})
	var facts := state.get_facts()
	facts[HAS_AXE] = false
	assert_eq(state.get_fact(HAS_AXE), true)


# === Conditions ===

func test_satisfies_matching_conditions() -> void:
	var state := WorldState.new({HAS_AXE: true, HAS_WOOD: false})
	assert_true(state.satisfies({HAS_AXE: true}))
	assert_true(state.satisfies({HAS_AXE: true, HAS_WOOD: false}))


func test_empty_conditions_always_hold() -> void:
	assert_true(WorldState.new().satisfies({}))


func test_does_not_satisfy_wrong_value() -> void:
	var state := WorldState.new({HAS_AXE: false})
	assert_false(state.satisfies({HAS_AXE: true}))


func test_missing_fact_does_not_satisfy_false() -> void:
	# A forgotten sensor must show up as "no plan", not as a silently wrong plan.
	assert_false(WorldState.new().satisfies({HAS_AXE: false}))


func test_values_are_compared_by_type() -> void:
	var state := WorldState.new({HAS_AXE: 1})
	assert_false(state.satisfies({HAS_AXE: true}))


func test_count_unsatisfied_counts_wrong_and_missing() -> void:
	var state := WorldState.new({HAS_AXE: true, HAS_WOOD: false})
	var conditions := {HAS_AXE: true, HAS_WOOD: true, WOOD_COUNT: 2}
	assert_eq(state.count_unsatisfied(conditions), 2)


# === Copies ===

func test_applied_returns_new_state_with_effects() -> void:
	var state := WorldState.new({HAS_AXE: true, HAS_WOOD: false})
	var next := state.applied({HAS_WOOD: true})
	assert_eq(next.get_fact(HAS_WOOD), true)
	assert_eq(next.get_fact(HAS_AXE), true)


func test_applied_does_not_change_original() -> void:
	var state := WorldState.new({HAS_WOOD: false})
	state.applied({HAS_WOOD: true})
	assert_eq(state.get_fact(HAS_WOOD), false)


func test_duplicate_is_independent() -> void:
	var state := WorldState.new({HAS_AXE: true})
	var copy := state.duplicate()
	copy.set_fact(HAS_AXE, false)
	assert_eq(state.get_fact(HAS_AXE), true)


# === Keys ===

func test_key_does_not_depend_on_fact_order() -> void:
	var a := WorldState.new({HAS_AXE: true, HAS_WOOD: false})
	var b := WorldState.new({HAS_WOOD: false, HAS_AXE: true})
	assert_eq(a.get_key(), b.get_key())


func test_different_facts_give_different_keys() -> void:
	var a := WorldState.new({HAS_AXE: true})
	var b := WorldState.new({HAS_AXE: false})
	assert_ne(a.get_key(), b.get_key())
