extends GutTest
## Tests for ApproachAction: how it picks its way to the target, the flank
## point, when it stops, its cost, and success/failure on real characters.
##
## Geometry: the target stands at the origin facing right (+x). Its guard
## covers 120°, so anyone within 60° of +x is inside the guard arc.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const Mode := ApproachAction.Mode
const REACH := 40.0
const GUARD_ARC := TAU / 3.0
const FACING := Vector2.RIGHT

var _tuning: AgentTuning


func before_each() -> void:
	_tuning = AgentTuning.new()


# === choose_mode ===

func test_remembered_target_is_approached_by_memory() -> void:
	assert_eq(_mode(Vector2(30, 0), false), Mode.MEMORY)


func test_far_target_is_approached_directly_even_inside_its_guard() -> void:
	assert_eq(_mode(Vector2(200, 50), true), Mode.DIRECT)


func test_outside_guard_arc_goes_directly() -> void:
	assert_eq(_mode(_at_angle(90.0, 60.0), true), Mode.DIRECT, "at its side")
	assert_eq(_mode(_at_angle(180.0, 60.0), true), Mode.DIRECT, "behind it")


func test_target_facing_me_is_approached_from_the_front() -> void:
	assert_eq(_mode(_at_angle(0.0, 60.0), true), Mode.FRONT)
	assert_eq(_mode(_at_angle(-15.0, 60.0), true), Mode.FRONT, "within facing tolerance")


func test_inside_guard_arc_but_not_faced_means_flank() -> void:
	assert_eq(_mode(_at_angle(40.0, 60.0), true), Mode.FLANK)
	assert_eq(_mode(_at_angle(-40.0, 60.0), true), Mode.FLANK)


# === flank_point ===

func test_flank_point_is_past_the_guard_edge_on_my_side() -> void:
	var expected_angle := rad_to_deg(GUARD_ARC * 0.5 + _tuning.flank_margin)
	var left := ApproachAction.flank_point(Vector2.ZERO, FACING, _at_angle(40.0, 60.0),
			GUARD_ARC, REACH, _tuning)
	var right := ApproachAction.flank_point(Vector2.ZERO, FACING, _at_angle(-40.0, 60.0),
			GUARD_ARC, REACH, _tuning)
	assert_almost_eq(rad_to_deg(FACING.angle_to(left)), expected_angle, 0.01)
	assert_almost_eq(rad_to_deg(FACING.angle_to(right)), -expected_angle, 0.01)


func test_flank_point_is_within_reach_and_outside_guard() -> void:
	var point := ApproachAction.flank_point(Vector2.ZERO, FACING, _at_angle(40.0, 60.0),
			GUARD_ARC, REACH, _tuning)
	assert_almost_eq(point.length(), REACH * _tuning.approach_stand_factor, 0.01)
	assert_false(CombatComponent.is_in_guard_arc(FACING, point, GUARD_ARC))


func test_flank_point_follows_target_position() -> void:
	var offset := Vector2(500, 300)
	var at_origin := ApproachAction.flank_point(Vector2.ZERO, FACING, _at_angle(40.0, 60.0),
			GUARD_ARC, REACH, _tuning)
	var moved := ApproachAction.flank_point(offset, FACING, _at_angle(40.0, 60.0),
			GUARD_ARC, REACH, _tuning)
	assert_almost_eq(moved - offset, at_origin, Vector2(0.01, 0.01))


# === should_stop ===

func test_reach_is_enough_unless_flanking() -> void:
	assert_true(ApproachAction.should_stop(Mode.DIRECT, false))
	assert_true(ApproachAction.should_stop(Mode.FRONT, false))
	assert_true(ApproachAction.should_stop(Mode.MEMORY, false))
	assert_false(ApproachAction.should_stop(Mode.FLANK, false))


func test_flanking_stops_for_a_helpless_target() -> void:
	assert_true(ApproachAction.should_stop(Mode.FLANK, true))


# === Cost ===

func test_cost_grows_with_distance() -> void:
	var near := ApproachAction.cost_for_distance(50.0, 1.0, _tuning)
	var far := ApproachAction.cost_for_distance(300.0, 1.0, _tuning)
	assert_gt(far, near)
	assert_eq(ApproachAction.cost_for_distance(0.0, 1.0, _tuning), 1.0)


# === Real characters ===

func test_succeeds_at_once_when_target_already_in_reach() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	Helpers.spawn(self, Vector2(30, 0), 1)
	var agent := await _agent_with_target(me)
	var action := ApproachAction.new()
	action.enter(agent)
	assert_eq(action.tick(agent, 0.016), GoapAction.Status.SUCCEEDED)
	action.exit(agent)


func test_fails_without_target() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0)
	var agent := await _agent_with_target(me)
	var action := ApproachAction.new()
	assert_false(action.is_valid(agent))
	action.enter(agent)
	assert_eq(action.tick(agent, 0.016), GoapAction.Status.FAILED)


func test_valid_with_a_target_and_navigation() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	Helpers.spawn(self, Vector2(150, 0), 1)
	var agent := await _agent_with_target(me)
	assert_true(ApproachAction.new().is_valid(agent))


func test_memory_approach_gives_up_and_forgets_when_stalled() -> void:
	Helpers.spawn_walkable_floor(self)
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	me.get_controller().enabled = false
	var enemy := Helpers.spawn(self, Vector2(500, 0), 1)
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	me.perception.report_character(enemy, Vector2(100, 0), 0.0, 10.0)
	var agent := Helpers.make_agent(me)
	agent.tuning.memory_stall_timeout = 0.4
	TargetSensor.new().sense(agent, WorldState.new())

	var action := ApproachAction.new()
	action.enter(agent)
	me.navigation.tick(0.2)
	assert_eq(action.tick(agent, 0.2), GoapAction.Status.RUNNING)
	me.navigation.tick(0.25)
	assert_eq(action.tick(agent, 0.25), GoapAction.Status.FAILED)
	assert_false(me.perception.is_known(enemy))
	action.exit(agent)


# === Private ===

func _mode(to_me: Vector2, visible: bool) -> Mode:
	return ApproachAction.choose_mode(to_me, FACING, GUARD_ARC, REACH, visible, _tuning)


## A point at the given angle (degrees, from the target's facing) and distance.
func _at_angle(degrees: float, distance: float) -> Vector2:
	return FACING.rotated(deg_to_rad(degrees)) * distance


## Lets perception scan, then fills the agent's blackboard with TargetSensor.
func _agent_with_target(me: Character) -> GoapAgent:
	await wait_physics_frames(Helpers.PHYSICS_FRAMES)
	var agent := Helpers.make_agent(me)
	TargetSensor.new().sense(agent, WorldState.new())
	return agent
