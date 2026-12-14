extends GutTest
## Tests for shared MoveToOrderAction and HoldStationAction across all order
## types: clear-sight attack completion, forward flank escort slots + velocity
## lead, crowd-stall perimeter yielding, and order replacement by ID.

const Helpers := preload("res://tests/game/ai/sensors/sensor_test_helpers.gd")
const Status := GoapAction.Status
const TOLERANCE := 0.001


# === Pure rules ===

func test_escort_slot_places_fighter_on_forward_flank_and_projects_velocity_lead() -> void:
	var tuning := AgentTuning.new()
	tuning.order_escort_flank_distance = 60.0
	tuning.order_escort_lead_time = 0.5
	tuning.order_escort_max_lead = 80.0
	var vip := Helpers.spawn(self, Vector2(100, 100), 0)
	vip.facing = Vector2.RIGHT
	vip.velocity = Vector2(100, 0)

	var right_order := EscortOrder.new(vip)
	var slot := right_order.get_move_target(Vector2(100, 200), null, tuning)
	# VIP at 100 + 50 lead = 150; + cos(55 deg) * 60 forward; + sin(55 deg) * 60 right (+Y).
	assert_gt(slot.x, 150.0, "slot sits ahead of lead-projected VIP position")
	assert_gt(slot.y, 140.0, "right flank sits on +Y side of facing RIGHT")


# === MoveToOrderAction ===

func test_attack_order_clears_when_empty_spot_is_clearly_visible() -> void:
	var floor_region := Helpers.spawn_walkable_floor(self)
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	me.get_controller().enabled = false
	await Helpers.wait_for_navigation(self, floor_region)
	var agent := Helpers.make_agent(me)
	agent.tuning.order_clear_sight_radius = 180.0
	agent.blackboard.set_order(AttackOrder.new(Vector2(150, 0)))

	var action := MoveToOrderAction.new()
	action.enter(agent)
	assert_eq(action.tick(agent, 0.05), Status.SUCCEEDED)
	assert_null(agent.blackboard.order, "completed attack order clears itself")
	action.exit(agent)


func test_persistent_order_yields_on_crowd_stall_without_pushing_or_clearing() -> void:
	var floor_region := Helpers.spawn_walkable_floor(self)
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	me.get_controller().enabled = false
	await Helpers.wait_for_navigation(self, floor_region)
	var agent := Helpers.make_agent(me)
	agent.tuning.order_hold_radius = 80.0
	agent.tuning.order_crowd_margin = 64.0
	agent.tuning.order_stall_timeout = 0.4
	# 110 px away: outside hold_radius (80) but inside crowd margin (144).
	var hold := HoldOrder.new(Vector2(110, 0))
	agent.blackboard.set_order(hold)

	var action := MoveToOrderAction.new()
	action.enter(agent)
	me.navigation.tick(0.2)
	assert_eq(action.tick(agent, 0.2), Status.RUNNING)
	assert_false(action.is_yielding())

	me.navigation.tick(0.25)
	assert_eq(action.tick(agent, 0.25), Status.RUNNING)
	assert_true(action.is_yielding(), "settles on perimeter instead of pushing allies")
	assert_true(me.navigation.is_finished(), "stops walking while yielding")
	assert_not_null(agent.blackboard.order, "HOLD order persists")

	hold.position = Vector2(300, 0)
	assert_eq(action.tick(agent, 0.05), Status.RUNNING)
	assert_false(action.is_yielding())
	assert_false(me.navigation.is_finished())
	action.exit(agent)


func test_attack_order_clears_on_arrival_and_fails_when_stalled_far() -> void:
	var floor_region := Helpers.spawn_walkable_floor(self)
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	me.get_controller().enabled = false
	await Helpers.wait_for_navigation(self, floor_region)
	var agent := Helpers.make_agent(me)
	agent.tuning.order_attack_radius = 70.0
	agent.tuning.order_crowd_margin = 64.0
	agent.tuning.order_stall_timeout = 0.4
	agent.blackboard.set_order(AttackOrder.new(Vector2(400, 0)))

	var action := MoveToOrderAction.new()
	action.enter(agent)
	me.navigation.tick(0.2)
	assert_eq(action.tick(agent, 0.2), Status.RUNNING)
	me.navigation.tick(0.25)
	assert_eq(action.tick(agent, 0.25), Status.FAILED, "stalled far from objective fails")
	action.exit(agent)

	me.global_position = Vector2(350, 0)
	action.enter(agent)
	assert_eq(action.tick(agent, 0.05), Status.SUCCEEDED)
	assert_null(agent.blackboard.order)
	action.exit(agent)


func test_escort_move_completes_at_flank_slot() -> void:
	var floor_region := Helpers.spawn_walkable_floor(self)
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var vip := Helpers.spawn(self, Vector2(200, 0), 0)
	vip.facing = Vector2.RIGHT
	me.get_controller().enabled = false
	await Helpers.wait_for_navigation(self, floor_region)
	var agent := Helpers.make_agent(me)
	var order := EscortOrder.new(vip)
	agent.blackboard.set_order(order)

	var action := MoveToOrderAction.new()
	action.enter(agent)
	assert_eq(action.tick(agent, 0.05), Status.RUNNING)
	vip.global_position -= order.get_move_target(me.global_position, null, agent.tuning)
	assert_eq(action.tick(agent, 0.05), Status.SUCCEEDED)
	action.exit(agent)


# === HoldStationAction ===

func test_hold_station_fails_on_order_replacement_or_vip_leaving_slot() -> void:
	var me := Helpers.spawn(self, Vector2.ZERO, 0, Helpers.FighterScene)
	var vip := Helpers.spawn(self, Vector2.ZERO, 0)
	vip.facing = Vector2.RIGHT
	me.get_controller().enabled = false
	var agent := Helpers.make_agent(me)
	var order := EscortOrder.new(vip)
	agent.blackboard.set_order(order)
	me.global_position = order.get_move_target(Vector2.ZERO, null, agent.tuning)

	var action := HoldStationAction.new()
	action.enter(agent)
	assert_eq(action.tick(agent, 0.05), Status.RUNNING)

	# VIP steps forward -> slot moves outside radius -> fails so MoveToOrder paces VIP.
	vip.global_position = Vector2(100, 0)
	assert_eq(action.tick(agent, 0.05), Status.FAILED)
	action.exit(agent)

	# Order replaced by a new HoldOrder -> fails immediately.
	agent.blackboard.set_order(HoldOrder.new(Vector2(10, 0)))
	action.enter(agent)
	assert_eq(action.tick(agent, 0.05), Status.RUNNING)
	agent.blackboard.set_order(HoldOrder.new(Vector2(300, 0)))
	assert_eq(action.tick(agent, 0.05), Status.FAILED)
	action.exit(agent)
