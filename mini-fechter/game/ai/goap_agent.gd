class_name GoapAgent
extends RefCounted
## The GOAP "brain" of one AI character: senses, picks a goal, plans, and
## carries the plan out step by step.
##
## Owned by AIController, which calls tick() every physics frame.
## A think happens every tuning.think_interval seconds, and right away after a
## step ends or when something important happens (a hit, request_replan()).
## A think rebuilds world_state from the sensors, then replans only if there is
## a reason (see the REASON_* constants). A running action that is not
## interruptible (a swing) is never cut short: the reason waits until it ends.
##
## Contract for actions, goals and sensors: the `agent` they receive is this
## object. Cast it and use its fields:
##     var me := agent as GoapAgent
##     me.character, me.blackboard, me.tuning, me.world_state
## In unit tests character may be null.

## The plan was replaced by one that differs from what was left of the old one.
## Not emitted when replanning ends up with the same course.
signal plan_changed(plan: GoapPlan, reason: StringName)

# === Replan reasons ===
## Someone called request_replan() without a reason.
const REASON_REQUESTED := &"requested"
## The character was hit (blocked hits too).
const REASON_HIT_RECEIVED := &"hit_received"
## There is no plan yet, or the last planning found none.
const REASON_NO_PLAN := &"no_plan"
## A step succeeded and more steps follow: check the rest is still the best way.
const REASON_STEP_DONE := &"step_done"
## The last step succeeded.
const REASON_PLAN_FINISHED := &"plan_finished"
## The current action reported FAILED.
const REASON_ACTION_FAILED := &"action_failed"
## The goal of the plan stopped being valid.
const REASON_GOAL_INVALID := &"goal_invalid"
## The goal held with nothing to do, and now it does not.
const REASON_GOAL_UNMET := &"goal_unmet"
## Another goal outweighs the current one even with current_goal_bonus.
const REASON_BETTER_GOAL := &"better_goal"
## The current action's preconditions or is_valid() no longer hold.
const REASON_PRECONDITIONS_BROKEN := &"preconditions_broken"

## The character this agent drives. Null in unit tests.
var character: Character = null
var blackboard: AgentBlackboard = AgentBlackboard.new()
var tuning: AgentTuning = null
var planner: GoapPlanner = GoapPlanner.new()
## Filled once by the owner before the first tick. Each agent owns its own
## action instances: actions keep per-run state.
var goals: Array[GoapGoal] = []
var actions: Array[GoapAction] = []
## Called in this order at every think.
var sensors: Array[AgentSensor] = []
## Rebuilt by the sensors at every think. Read-only outside sensors.
var world_state: WorldState = WorldState.new()

var _is_running: bool = false
var _plan: GoapPlan = null
## Index of the current step in _plan.actions.
var _step: int = 0
var _current_action: GoapAction = null
## Why the next think must replan; empty when there is no such reason yet.
var _pending_reason: StringName = &""
var _think_left: float = 0.0
## Own time, advanced by tick(): stands still during the tactical pause.
var _clock: float = 0.0
var _replan_log: Array[String] = []
var _last_replan_reason: StringName = &""
## Facts already reported as missing, so each is warned about once.
var _warned_facts: Dictionary[StringName, bool] = {}


func _init(body: Character = null, agent_tuning: AgentTuning = null) -> void:
	character = body
	tuning = agent_tuning if agent_tuning != null else AgentTuning.new()


# === Lifecycle ===

## Starts thinking. first_think_delay < 0 picks a random delay within one
## think interval, so agents spawned together do not think in the same frame.
func start(first_think_delay: float = -1.0) -> void:
	if _is_running:
		return
	_is_running = true
	_think_left = first_think_delay if first_think_delay >= 0.0 \
			else randf() * tuning.think_interval
	if character != null:
		character.hit_received.connect(_on_character_hit_received)


## Stops thinking and leaves the current action (calling its exit()).
## start() begins again from scratch.
func stop() -> void:
	if not _is_running:
		return
	_is_running = false
	_exit_current_action()
	_plan = null
	_step = 0
	_pending_reason = &""
	if character != null and character.hit_received.is_connected(_on_character_hit_received):
		character.hit_received.disconnect(_on_character_hit_received)


func is_running() -> bool:
	return _is_running


## Called by the owner every physics frame.
func tick(delta: float) -> void:
	if not _is_running:
		return
	_clock += delta
	_decay_hit_shock(delta)
	_think_left -= delta
	var urgent := _pending_reason != &"" and _can_interrupt()
	if _think_left <= 0.0 or urgent:
		think()
	_tick_current_action(delta)

# === Thinking ===

## Senses and replans if there is a reason. Called by tick(); public so tests
## and debug tools can force a think.
func think() -> void:
	_think_left = tuning.think_interval
	_sense()
	var reason := _pending_reason
	if reason == &"":
		reason = _find_replan_reason()
	if reason == &"":
		return
	if not _can_interrupt():
		# Keep the reason: the plan is revised as soon as the action allows it.
		_pending_reason = reason
		return
	_pending_reason = &""
	_replan(reason)


## Asks for a replan at the next tick (or as soon as the current action can be
## interrupted). Stage 5 orders will come in through here.
func request_replan(reason: StringName = REASON_REQUESTED) -> void:
	if _pending_reason == &"":
		_pending_reason = reason


# === Queries (debug overlay, tests) ===

## The plan being carried out, or null before the first planning.
## Check is_found: a not-found plan means the agent has nothing to do.
func get_plan() -> GoapPlan:
	return _plan


func get_current_goal() -> GoapGoal:
	return _plan.goal if _plan != null else null


func get_current_action() -> GoapAction:
	return _current_action


## The current and following steps; empty when there is nothing to do.
func get_remaining_actions() -> Array[GoapAction]:
	if _plan == null:
		return []
	return _plan.actions.slice(_step)


func get_last_replan_reason() -> StringName:
	return _last_replan_reason


## Recent replans, oldest first: "time reason plan".
func get_replan_log() -> Array[String]:
	return _replan_log.duplicate()

## Own time advanced by tick(); stands still during the tactical pause.
func get_clock() -> float:
	return _clock


# === Private: thinking ===

func _sense() -> void:
	world_state = WorldState.new()
	for sensor in sensors:
		sensor.sense(self, world_state)


func _can_interrupt() -> bool:
	return _current_action == null or _current_action.is_interruptible(self)


## Why the current plan should be revised, or &"" if it is fine.
func _find_replan_reason() -> StringName:
	if _plan == null or not _plan.is_found:
		return REASON_NO_PLAN
	if not _plan.goal.is_valid(self):
		return REASON_GOAL_INVALID
	if _current_action != null:
		if not _current_action.is_valid(self) \
				or not world_state.satisfies(_current_action.preconditions):
			return REASON_PRECONDITIONS_BROKEN
	elif not world_state.satisfies(_plan.goal.get_desired_state(self)):
		return REASON_GOAL_UNMET
	if _has_better_goal():
		return REASON_BETTER_GOAL
	return &""


## A cheap check before planning: some other valid goal outweighs the current
## one even with the bonus. Whether it can be planned is decided by _replan().
func _has_better_goal() -> bool:
	var current := _plan.goal
	var current_priority := current.get_priority(self) + tuning.current_goal_bonus
	for goal in goals:
		if goal != current and goal.is_valid(self) \
				and goal.get_priority(self) > current_priority:
			return true
	return false


func _replan(reason: StringName) -> void:
	_warn_about_missing_facts()
	var current_goal := get_current_goal()
	var plan := planner.plan_best(world_state, goals, actions, self,
			current_goal, tuning.current_goal_bonus)
	if reason == REASON_BETTER_GOAL and plan.is_found and plan.goal == current_goal:
		# The more wanted goal cannot be planned right now: carry on.
		return
	_set_plan(plan, reason)


## Adopts a plan. If it starts with the action already running, that action
## keeps running (no exit/enter), so replanning does not restart walks.
func _set_plan(plan: GoapPlan, reason: StringName) -> void:
	var is_new_course := reason == REASON_ACTION_FAILED or not _is_same_course(plan)
	var first: GoapAction = null
	if plan.is_found and not plan.is_empty():
		first = plan.actions[0]
	if first != _current_action:
		_exit_current_action()
	_plan = plan
	_step = 0
	if first != null and first != _current_action:
		_current_action = first
		first.enter(self)
	if is_new_course:
		_last_replan_reason = reason
		_log_replan(plan, reason)
		plan_changed.emit(plan, reason)


## Whether the plan is exactly what was left of the current one.
func _is_same_course(plan: GoapPlan) -> bool:
	if _plan == null or plan.is_found != _plan.is_found:
		return false
	if not plan.is_found:
		return true
	return plan.goal == _plan.goal and plan.actions == get_remaining_actions()


func _log_replan(plan: GoapPlan, reason: StringName) -> void:
	_replan_log.append("%.2f %s %s" % [_clock, reason, plan])
	while _replan_log.size() > tuning.replan_log_size:
		_replan_log.pop_front()


## Warns once per fact that an action or goal needs but no sensor writes:
## such a fact never matches, and the agent silently never uses that action.
func _warn_about_missing_facts() -> void:
	for action in actions:
		for key: StringName in action.preconditions:
			_check_fact_is_sensed(key, str(action))
	for goal in goals:
		for key: StringName in goal.get_desired_state(self):
			_check_fact_is_sensed(key, str(goal))


func _check_fact_is_sensed(key: StringName, user: String) -> void:
	if world_state.has_fact(key) or _warned_facts.has(key):
		return
	_warned_facts[key] = true
	var who: StringName = character.name if character != null else &"(no character)"
	push_warning("GoapAgent '%s': fact '%s' needed by %s is written by no sensor."
			% [who, key, user])

func _decay_hit_shock(delta: float) -> void:
	if blackboard.hit_shock <= 0.0:
		return
	var courage: float = character.stats.get_courage() \
			if character != null and character.stats != null else 1.0
	blackboard.hit_shock = maxf(
			blackboard.hit_shock - tuning.hit_shock_decay * maxf(courage, 0.1) * delta, 0.0)

# === Private: acting ===

func _tick_current_action(delta: float) -> void:
	if _current_action == null:
		return
	var status := _current_action.tick(self, delta)
	if status == GoapAction.Status.RUNNING:
		return
	_exit_current_action()
	if status == GoapAction.Status.FAILED:
		_pending_reason = REASON_ACTION_FAILED
	else:
		_step += 1
		_pending_reason = REASON_PLAN_FINISHED if _step >= _plan.actions.size() \
				else REASON_STEP_DONE
	# Decide on the next step right away instead of standing idle until the
	# next think. The new action is ticked from the next frame on.
	think()


func _exit_current_action() -> void:
	if _current_action == null:
		return
	var action := _current_action
	_current_action = null
	action.exit(self)


# === Signal handlers ===

func _on_character_hit_received(_hit: HitData, outcome: HitOutcome) -> void:
	if outcome != null:
		match outcome.result:
			HitOutcome.Result.HIT:
				blackboard.hit_shock = minf(
						blackboard.hit_shock + tuning.hit_shock_amount, tuning.hit_shock_max)
			HitOutcome.Result.GUARD_BROKEN:
				blackboard.hit_shock = minf(
						blackboard.hit_shock + tuning.guard_break_shock, tuning.hit_shock_max)
	request_replan(REASON_HIT_RECEIVED)
