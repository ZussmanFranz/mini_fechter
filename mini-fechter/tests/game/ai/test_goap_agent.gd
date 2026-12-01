extends GutTest
## Tests for GoapAgent: thinking rhythm, plan execution, replan reasons,
## interruptibility. Runs without a character: a stub sensor writes facts from
## a dictionary the test changes, stub actions report whatever status the
## test sets.
##
## The test world: approach (-> near) then attack (near -> dead) serves Kill;
## run (-> safe) serves Flee.

const FRAME := 0.016
const INTERVAL := 0.2


class StubAction:
	extends GoapAction
	var status: Status = Status.RUNNING
	var interruptible: bool = true
	var valid: bool = true
	var enter_count: int = 0
	var exit_count: int = 0

	func _init(action_name: StringName, pre: Dictionary, eff: Dictionary) -> void:
		name = action_name
		preconditions.assign(pre)
		effects.assign(eff)

	func is_valid(_agent: Object) -> bool:
		return valid

	func enter(_agent: Object) -> void:
		enter_count += 1

	func tick(_agent: Object, _delta: float) -> Status:
		return status

	func exit(_agent: Object) -> void:
		exit_count += 1

	func is_interruptible(_agent: Object) -> bool:
		return interruptible


class StubGoal:
	extends GoapGoal

	func _init(goal_name: StringName, desired: Dictionary, priority: float) -> void:
		name = goal_name
		desired_state.assign(desired)
		base_priority = priority


class StubSensor:
	extends AgentSensor
	var facts: Dictionary = {}
	var calls: int = 0

	func sense(_agent: GoapAgent, world: WorldState) -> void:
		calls += 1
		for key: StringName in facts:
			world.set_fact(key, facts[key])


var _agent: GoapAgent
var _sensor: StubSensor
var _approach: StubAction
var _attack: StubAction
var _run: StubAction
var _kill: StubGoal
var _flee: StubGoal
var _reasons: Array[StringName] = []


func before_each() -> void:
	var tuning := AgentTuning.new()
	tuning.think_interval = INTERVAL
	tuning.current_goal_bonus = 0.5
	_agent = GoapAgent.new(null, tuning)

	_sensor = StubSensor.new()
	_sensor.facts = {&"near": false, &"dead": false, &"safe": false}
	_approach = StubAction.new(&"approach", {}, {&"near": true})
	_attack = StubAction.new(&"attack", {&"near": true}, {&"dead": true})
	_run = StubAction.new(&"run", {}, {&"safe": true})
	_kill = StubGoal.new(&"kill", {&"dead": true}, 1.0)
	_flee = StubGoal.new(&"flee", {&"safe": true}, 0.0)

	_agent.sensors.append(_sensor)
	_agent.actions.append_array([_approach, _attack, _run])
	_agent.goals.append_array([_kill, _flee])
	_reasons.clear()
	_agent.plan_changed.connect(func(_plan: GoapPlan, reason: StringName) -> void:
		_reasons.append(reason))
	_agent.start(0.0)


# === Thinking rhythm ===

func test_first_tick_plans_and_enters_first_action() -> void:
	_agent.tick(FRAME)
	assert_eq(_agent.get_current_action(), _approach)
	assert_eq(_approach.enter_count, 1)
	assert_eq(_agent.get_current_goal(), _kill)
	assert_eq(_reasons, [GoapAgent.REASON_NO_PLAN])


func test_thinks_once_per_interval() -> void:
	_agent.tick(FRAME)
	assert_eq(_sensor.calls, 1)
	_agent.tick(INTERVAL * 0.5)
	assert_eq(_sensor.calls, 1, "no think before the interval is over")
	_agent.tick(INTERVAL * 0.6)
	assert_eq(_sensor.calls, 2)


func test_does_nothing_before_start() -> void:
	var idle := GoapAgent.new()
	idle.sensors.append(_sensor)
	idle.tick(1.0)
	assert_eq(_sensor.calls, 0)


# === Executing the plan ===

func test_success_moves_to_next_step_in_the_same_frame() -> void:
	_agent.tick(FRAME)
	_approach.status = GoapAction.Status.SUCCEEDED
	_sensor.facts[&"near"] = true
	_agent.tick(FRAME)
	assert_eq(_approach.exit_count, 1)
	assert_eq(_agent.get_current_action(), _attack)
	assert_eq(_attack.enter_count, 1)


func test_continuing_the_same_plan_is_not_reported_as_a_change() -> void:
	_agent.tick(FRAME)
	_approach.status = GoapAction.Status.SUCCEEDED
	_sensor.facts[&"near"] = true
	_agent.tick(FRAME)
	assert_eq(_reasons, [GoapAgent.REASON_NO_PLAN])


func test_replan_keeps_running_action_if_new_plan_starts_with_it() -> void:
	_agent.tick(FRAME)
	_agent.request_replan()
	_agent.tick(FRAME)
	assert_eq(_agent.get_current_action(), _approach)
	assert_eq(_approach.enter_count, 1, "not restarted")
	assert_eq(_approach.exit_count, 0)


func test_failed_action_triggers_replan_and_is_reported() -> void:
	_agent.tick(FRAME)
	_approach.status = GoapAction.Status.FAILED
	_agent.tick(FRAME)
	assert_eq(_approach.exit_count, 1)
	assert_eq(_reasons.back(), GoapAgent.REASON_ACTION_FAILED)
	assert_eq(_approach.enter_count, 2, "the same plan is tried again")


func test_broken_preconditions_trigger_replan() -> void:
	_agent.tick(FRAME)
	_approach.status = GoapAction.Status.SUCCEEDED
	_sensor.facts[&"near"] = true
	_agent.tick(FRAME)
	assert_eq(_agent.get_current_action(), _attack)

	_approach.status = GoapAction.Status.RUNNING
	_sensor.facts[&"near"] = false
	_agent.tick(INTERVAL)
	assert_eq(_agent.get_current_action(), _approach)
	assert_eq(_reasons.back(), GoapAgent.REASON_PRECONDITIONS_BROKEN)


func test_goal_that_stops_holding_is_replanned() -> void:
	_sensor.facts[&"dead"] = true
	_agent.tick(FRAME)
	assert_true(_agent.get_plan().is_found)
	assert_null(_agent.get_current_action(), "goal holds: nothing to do")

	_sensor.facts[&"dead"] = false
	_agent.tick(INTERVAL)
	assert_eq(_agent.get_current_action(), _approach)
	assert_eq(_reasons.back(), GoapAgent.REASON_GOAL_UNMET)


func test_no_plan_is_reported_once() -> void:
	_approach.valid = false
	_run.valid = false
	_agent.tick(FRAME)
	_agent.tick(INTERVAL)
	_agent.tick(INTERVAL)
	assert_false(_agent.get_plan().is_found)
	assert_eq(_reasons, [GoapAgent.REASON_NO_PLAN])


func test_stop_exits_current_action() -> void:
	_agent.tick(FRAME)
	_agent.stop()
	assert_eq(_approach.exit_count, 1)
	assert_null(_agent.get_current_action())
	assert_false(_agent.is_running())


# === Goals ===

func test_switches_to_goal_that_outweighs_bonus() -> void:
	_agent.tick(FRAME)
	_flee.base_priority = 1.6
	_agent.tick(INTERVAL)
	assert_eq(_agent.get_current_goal(), _flee)
	assert_eq(_agent.get_current_action(), _run)
	assert_eq(_reasons.back(), GoapAgent.REASON_BETTER_GOAL)
	assert_eq(_approach.exit_count, 1)


func test_keeps_goal_within_bonus() -> void:
	_agent.tick(FRAME)
	_flee.base_priority = 1.4
	_agent.tick(INTERVAL)
	assert_eq(_agent.get_current_goal(), _kill)


func test_keeps_goal_if_better_goal_cannot_be_planned() -> void:
	_agent.tick(FRAME)
	_run.valid = false
	_flee.base_priority = 5.0
	_agent.tick(INTERVAL)
	assert_eq(_agent.get_current_goal(), _kill)
	assert_eq(_reasons, [GoapAgent.REASON_NO_PLAN])


# === Interruptibility ===

func test_uninterruptible_action_finishes_before_replan() -> void:
	_agent.tick(FRAME)
	_approach.interruptible = false
	_flee.base_priority = 5.0
	_agent.tick(INTERVAL)
	_agent.tick(INTERVAL)
	assert_eq(_agent.get_current_action(), _approach, "not cut short")
	assert_eq(_approach.exit_count, 0)

	_approach.status = GoapAction.Status.SUCCEEDED
	_sensor.facts[&"near"] = true
	_agent.tick(FRAME)
	assert_eq(_agent.get_current_goal(), _flee)
	assert_eq(_agent.get_current_action(), _run)


func test_pending_reason_is_applied_once_action_allows_it() -> void:
	_agent.tick(FRAME)
	_approach.interruptible = false
	_flee.base_priority = 5.0
	_agent.tick(INTERVAL)
	_approach.interruptible = true
	_agent.tick(FRAME)
	assert_eq(_agent.get_current_action(), _run, "replanned without waiting a full interval")


# === Log ===

func test_replan_log_keeps_recent_entries() -> void:
	_agent.tuning.replan_log_size = 2
	_agent.tick(FRAME)
	for i in 3:
		_approach.status = GoapAction.Status.FAILED
		_agent.tick(FRAME)
	var entries := _agent.get_replan_log()
	assert_eq(entries.size(), 2)
	assert_string_contains(entries.back(), "action_failed")

# === Hit shock ===

func test_clean_hit_adds_shock_and_decays_with_courage() -> void:
	var body: Character = autofree(Character.new())
	body.stats = CharacterStats.new()
	body.stats.aggression = 2.0
	body.stats.fear = 1.0  # courage = 2.0
	var shocked_agent := GoapAgent.new(body, _agent.tuning)
	shocked_agent.start(10.0)

	var hit_outcome := HitOutcome.new()
	hit_outcome.result = HitOutcome.Result.HIT
	body.hit_received.emit(HitData.new(30.0), hit_outcome)
	assert_almost_eq(shocked_agent.blackboard.hit_shock,
			shocked_agent.tuning.hit_shock_amount, 0.001)

	# Decay = hit_shock_decay (0.20) * courage (2.0) * 0.5 s = 0.20
	shocked_agent.tick(0.5)
	assert_almost_eq(shocked_agent.blackboard.hit_shock,
			shocked_agent.tuning.hit_shock_amount - 0.20, 0.001)
	shocked_agent.stop()


func test_blocked_hit_adds_no_shock() -> void:
	var body: Character = autofree(Character.new())
	body.stats = CharacterStats.new()
	var shocked_agent := GoapAgent.new(body, _agent.tuning)
	shocked_agent.start(10.0)

	var blocked := HitOutcome.new()
	blocked.result = HitOutcome.Result.BLOCKED
	body.hit_received.emit(HitData.new(30.0), blocked)
	assert_almost_eq(shocked_agent.blackboard.hit_shock, 0.0, 0.001)
	shocked_agent.stop()
