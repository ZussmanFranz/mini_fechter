extends GutTest
## Tests for GoapPlanner on a toy example without the game:
## take an axe -> chop a tree -> get wood.
## Actions and goals are plain GoapAction / GoapGoal objects; agent is null.

const HAS_AXE := &"has_axe"
const HAS_WOOD := &"has_wood"
const AXE_AVAILABLE := &"axe_available"
const IS_WARM := &"is_warm"


# === Plan ===

func test_classic_chain_take_axe_then_chop() -> void:
	var plan := _planner().plan(_start(), {HAS_WOOD: true},
			[_take_axe(), _chop_tree()], null)
	assert_true(plan.is_found)
	assert_eq(_names(plan), [&"take_axe", &"chop_tree"])
	assert_almost_eq(plan.total_cost, 3.0, 0.001)


func test_action_order_in_list_does_not_change_plan() -> void:
	var plan := _planner().plan(_start(), {HAS_WOOD: true},
			[_chop_tree(), _take_axe()], null)
	assert_eq(_names(plan), [&"take_axe", &"chop_tree"])


func test_skips_take_axe_when_agent_already_has_one() -> void:
	var start := WorldState.new({HAS_AXE: true, HAS_WOOD: false, AXE_AVAILABLE: true})
	var plan := _planner().plan(start, {HAS_WOOD: true},
			[_take_axe(), _chop_tree()], null)
	assert_eq(_names(plan), [&"chop_tree"])


func test_goal_already_met_gives_found_empty_plan() -> void:
	var start := WorldState.new({HAS_WOOD: true})
	var plan := _planner().plan(start, {HAS_WOOD: true}, [_chop_tree()], null)
	assert_true(plan.is_found)
	assert_true(plan.is_empty())


func test_picks_cheaper_plan_over_shorter_one() -> void:
	# Collecting fallen branches is one action but costs more than axe + chop.
	var gather := _action(&"gather_branches", {}, {HAS_WOOD: true}, 5.0)
	var plan := _planner().plan(_start(), {HAS_WOOD: true},
			[gather, _take_axe(), _chop_tree()], null)
	assert_eq(_names(plan), [&"take_axe", &"chop_tree"])


func test_picks_shorter_plan_when_it_is_cheaper() -> void:
	var gather := _action(&"gather_branches", {}, {HAS_WOOD: true}, 2.0)
	var plan := _planner().plan(_start(), {HAS_WOOD: true},
			[gather, _take_axe(), _chop_tree()], null)
	assert_eq(_names(plan), [&"gather_branches"])


func test_no_plan_without_axe_source() -> void:
	var start := WorldState.new({HAS_AXE: false, HAS_WOOD: false, AXE_AVAILABLE: false})
	var plan := _planner().plan(start, {HAS_WOOD: true},
			[_take_axe(), _chop_tree()], null)
	assert_false(plan.is_found)
	assert_false(plan.hit_limit)


func test_no_plan_when_no_action_sets_goal_fact() -> void:
	var plan := _planner().plan(_start(), {IS_WARM: true},
			[_take_axe(), _chop_tree()], null)
	assert_false(plan.is_found)
	assert_eq(plan.nodes_expanded, 0)


func test_invalid_action_is_left_out() -> void:
	var take_axe := InvalidAction.new()
	take_axe.name = &"take_axe"
	take_axe.preconditions = {AXE_AVAILABLE: true}
	take_axe.effects = {HAS_AXE: true}
	var plan := _planner().plan(_start(), {HAS_WOOD: true},
			[take_axe, _chop_tree()], null)
	assert_false(plan.is_found)


func test_cost_comes_from_get_cost() -> void:
	var chop := ExpensiveAction.new()
	chop.name = &"chop_tree"
	chop.preconditions = {HAS_AXE: true}
	chop.effects = {HAS_WOOD: true}
	var plan := _planner().plan(_start(), {HAS_WOOD: true},
			[_take_axe(), chop], null)
	assert_almost_eq(plan.total_cost, 1.0 + ExpensiveAction.COST, 0.001)


func test_actions_that_change_nothing_do_not_hang_search() -> void:
	# Drop and take the axe again forever: the planner must still finish.
	var drop_axe := _action(&"drop_axe", {HAS_AXE: true}, {HAS_AXE: false, AXE_AVAILABLE: true})
	var plan := _planner().plan(_start(), {IS_WARM: true},
			[_take_axe(), drop_axe, _chop_tree(),
			_action(&"idle", {}, {})], null)
	assert_false(plan.is_found)


func test_max_depth_stops_long_plans() -> void:
	var planner := _planner()
	planner.max_depth = 1
	var plan := planner.plan(_start(), {HAS_WOOD: true},
			[_take_axe(), _chop_tree()], null)
	assert_false(plan.is_found)
	assert_true(plan.hit_limit)


func test_max_nodes_stops_search() -> void:
	var planner := _planner()
	planner.max_nodes = 1
	var plan := planner.plan(_start(), {HAS_WOOD: true},
			[_take_axe(), _chop_tree()], null)
	assert_false(plan.is_found)
	assert_true(plan.hit_limit)


# === Plan best goal ===

func test_plan_best_takes_highest_priority_goal() -> void:
	var wood := _goal(&"get_wood", {HAS_WOOD: true}, 1.0)
	var axe := _goal(&"get_axe", {HAS_AXE: true}, 2.0)
	var plan := _planner().plan_best(_start(), [wood, axe],
			[_take_axe(), _chop_tree()], null)
	assert_eq(plan.goal, axe)
	assert_eq(_names(plan), [&"take_axe"])


func test_plan_best_falls_back_when_top_goal_is_unreachable() -> void:
	var warm := _goal(&"keep_warm", {IS_WARM: true}, 10.0)
	var wood := _goal(&"get_wood", {HAS_WOOD: true}, 1.0)
	var plan := _planner().plan_best(_start(), [warm, wood],
			[_take_axe(), _chop_tree()], null)
	assert_eq(plan.goal, wood)
	assert_eq(_names(plan), [&"take_axe", &"chop_tree"])


func test_plan_best_skips_invalid_goals() -> void:
	var axe := InvalidGoal.new()
	axe.desired_state = {HAS_AXE: true}
	axe.base_priority = 10.0
	var wood := _goal(&"get_wood", {HAS_WOOD: true}, 1.0)
	var plan := _planner().plan_best(_start(), [axe, wood],
			[_take_axe(), _chop_tree()], null)
	assert_eq(plan.goal, wood)


func test_current_goal_bonus_keeps_current_goal() -> void:
	var wood := _goal(&"get_wood", {HAS_WOOD: true}, 1.0)
	var axe := _goal(&"get_axe", {HAS_AXE: true}, 1.5)
	var plan := _planner().plan_best(_start(), [wood, axe],
			[_take_axe(), _chop_tree()], null, wood, 1.0)
	assert_eq(plan.goal, wood)


func test_plan_best_without_reachable_goal_is_not_found() -> void:
	var warm := _goal(&"keep_warm", {IS_WARM: true}, 1.0)
	var plan := _planner().plan_best(_start(), [warm],
			[_take_axe(), _chop_tree()], null)
	assert_false(plan.is_found)
	assert_null(plan.goal)


# === Helpers ===

class InvalidAction extends GoapAction:
	func is_valid(_agent: Object) -> bool:
		return false


class ExpensiveAction extends GoapAction:
	const COST := 7.0

	func get_cost(_agent: Object) -> float:
		return COST


class InvalidGoal extends GoapGoal:
	func is_valid(_agent: Object) -> bool:
		return false


func _planner() -> GoapPlanner:
	return GoapPlanner.new()


func _start() -> WorldState:
	return WorldState.new({HAS_AXE: false, HAS_WOOD: false, AXE_AVAILABLE: true})


func _take_axe() -> GoapAction:
	return _action(&"take_axe", {AXE_AVAILABLE: true, HAS_AXE: false},
			{HAS_AXE: true, AXE_AVAILABLE: false})


func _chop_tree() -> GoapAction:
	return _action(&"chop_tree", {HAS_AXE: true}, {HAS_WOOD: true}, 2.0)


func _action(action_name: StringName, preconditions: Dictionary[StringName, Variant],
		effects: Dictionary[StringName, Variant], cost: float = 1.0) -> GoapAction:
	var action := GoapAction.new()
	action.name = action_name
	action.preconditions = preconditions
	action.effects = effects
	action.base_cost = cost
	return action


func _goal(goal_name: StringName, desired: Dictionary[StringName, Variant],
		priority: float) -> GoapGoal:
	var goal := GoapGoal.new()
	goal.name = goal_name
	goal.desired_state = desired
	goal.base_priority = priority
	return goal


func _names(plan: GoapPlan) -> Array[StringName]:
	var result: Array[StringName] = []
	for action in plan.actions:
		result.append(action.name)
	return result
