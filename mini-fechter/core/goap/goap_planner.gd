class_name GoapPlanner
extends RefCounted
## Finds the cheapest sequence of actions that turns a world state into a
## desired one (plan), and picks which goal to pursue (plan_best).
##
## plan() is an A* search forward over world states:
## - g: cost of the actions taken so far;
## - h: a lower bound of the cost still needed (see _estimate), so the first
##   plan found is always the cheapest;
## - a node counts as the goal when it is taken from the open list, not when it
##   is added: that is what makes the result the cheapest.
## Actions that change nothing are skipped, so action loops cannot hang the
## search, and max_depth / max_nodes stop a bad configuration from freezing
## the game. Equal costs are resolved by the order of the action list, so the
## result is always the same for the same input.

## Longest plan, in actions.
var max_depth: int = 6
## States to examine before giving up.
var max_nodes: int = 500


## One state in the search.
class SearchNode:
	var state: WorldState
	var key: String
	## Cost of the actions from the start to here (g).
	var cost: float
	## cost + lower bound of the cost still needed (g + h).
	var estimate: float
	var depth: int
	var parent: SearchNode
	## The action that led here from parent; null at the start.
	var action: GoapAction
	## Creation order, to break ties the same way every time.
	var order: int


# === Planning ===

## The cheapest plan that makes `desired` hold, starting from `start`.
## Costs and validity of the actions are asked once, at the start.
func plan(start: WorldState, desired: Dictionary,
		actions: Array[GoapAction], agent: Object) -> GoapPlan:
	var result := GoapPlan.new()
	if start.satisfies(desired):
		result.is_found = true
		return result

	# Ask every action once: is it usable now, and what does it cost.
	var usable: Array[GoapAction] = []
	var costs: Array[float] = []
	var min_cost := INF
	var max_progress := 0
	for action in actions:
		if not action.is_valid(agent):
			continue
		var cost := maxf(action.get_cost(agent), 0.0)
		usable.append(action)
		costs.append(cost)
		min_cost = minf(min_cost, cost)
		max_progress = maxi(max_progress, _count_goal_effects(action, desired))
	# No usable action sets any desired fact: the goal cannot be reached.
	if max_progress == 0:
		return result

	var root := SearchNode.new()
	root.state = start
	root.key = start.get_key()
	root.cost = 0.0
	root.estimate = _estimate(start, desired, min_cost, max_progress)
	root.depth = 0
	root.order = 0
	var next_order := 1

	var open: Array[SearchNode] = [root]
	## Cheapest known cost to reach each state, by key.
	var best_cost: Dictionary[String, float] = {root.key: 0.0}

	while not open.is_empty():
		var node := _pop_best(open)
		# Stale entry: a cheaper way to this state was found after it was queued.
		if node.cost > best_cost[node.key]:
			continue
		if node.state.satisfies(desired):
			_fill_result(result, node)
			return result
		if result.nodes_expanded >= max_nodes:
			result.hit_limit = true
			break
		result.nodes_expanded += 1
		if node.depth >= max_depth:
			result.hit_limit = true
			continue

		for i in usable.size():
			var action := usable[i]
			if not node.state.satisfies(action.preconditions):
				continue
			var next_state := node.state.applied(action.effects)
			var next_key := next_state.get_key()
			# The action changes nothing here: skip it, or loops never end.
			if next_key == node.key:
				continue
			var next_cost := node.cost + costs[i]
			if best_cost.has(next_key) and best_cost[next_key] <= next_cost:
				continue
			best_cost[next_key] = next_cost

			var child := SearchNode.new()
			child.state = next_state
			child.key = next_key
			child.cost = next_cost
			child.estimate = next_cost + _estimate(next_state, desired, min_cost, max_progress)
			child.depth = node.depth + 1
			child.parent = node
			child.action = action
			child.order = next_order
			next_order += 1
			open.append(child)

	return result


## Picks the goal to pursue and plans for it.
## Valid goals are tried from the highest priority down; the first one that can
## be planned wins, so an unreachable goal gives way to the next one.
## current_goal gets current_goal_bonus added to its priority, so the agent does
## not switch back and forth between goals of almost equal priority.
## Returns a plan with `goal` set, or a not-found plan if no goal can be planned.
func plan_best(start: WorldState, goals: Array[GoapGoal], actions: Array[GoapAction],
		agent: Object, current_goal: GoapGoal = null,
		current_goal_bonus: float = 0.0) -> GoapPlan:
	var candidates: Array[GoapGoal] = []
	var priorities: Array[float] = []
	for goal in goals:
		if not goal.is_valid(agent):
			continue
		var priority := goal.get_priority(agent)
		if goal == current_goal:
			priority += current_goal_bonus
		candidates.append(goal)
		priorities.append(priority)

	# Highest priority first; equal priorities keep the order of `goals`.
	var order: Array[int] = []
	for i in candidates.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		if priorities[a] != priorities[b]:
			return priorities[a] > priorities[b]
		return a < b)

	var nodes_expanded := 0
	var hit_limit := false
	for i in order:
		var goal := candidates[i]
		var attempt := plan(start, goal.get_desired_state(agent), actions, agent)
		nodes_expanded += attempt.nodes_expanded
		hit_limit = hit_limit or attempt.hit_limit
		if attempt.is_found:
			attempt.goal = goal
			attempt.nodes_expanded = nodes_expanded
			return attempt

	var no_plan := GoapPlan.new()
	no_plan.nodes_expanded = nodes_expanded
	no_plan.hit_limit = hit_limit
	return no_plan


# === Private ===

## Lower bound of the cost still needed: every unmet desired fact needs an
## action, one action meets at most max_progress of them, and no action is
## cheaper than min_cost. Never more than the real cost, so A* stays optimal.
## (Plain "number of unmet facts" can overestimate when one action sets several
## desired facts at once, and then A* may return a more expensive plan.)
static func _estimate(state: WorldState, desired: Dictionary,
		min_cost: float, max_progress: int) -> float:
	var unmet := state.count_unsatisfied(desired)
	return ceilf(float(unmet) / max_progress) * min_cost


## How many desired facts the action's effects set to the desired value.
static func _count_goal_effects(action: GoapAction, desired: Dictionary) -> int:
	var count := 0
	for key: StringName in action.effects:
		if desired.has(key) and WorldState._values_match(action.effects[key], desired[key]):
			count += 1
	return count


## Takes the node with the lowest estimate out of the list; on a tie, the one
## created first. A plain scan is enough for a few hundred nodes.
static func _pop_best(open: Array[SearchNode]) -> SearchNode:
	var best_index := 0
	for i in range(1, open.size()):
		var candidate := open[i]
		var best := open[best_index]
		if candidate.estimate < best.estimate \
				or (candidate.estimate == best.estimate and candidate.order < best.order):
			best_index = i
	var node := open[best_index]
	open.remove_at(best_index)
	return node


static func _fill_result(result: GoapPlan, goal_node: SearchNode) -> void:
	result.is_found = true
	result.total_cost = goal_node.cost
	var steps: Array[GoapAction] = []
	var node := goal_node
	while node.parent != null:
		steps.append(node.action)
		node = node.parent
	steps.reverse()
	result.actions = steps
