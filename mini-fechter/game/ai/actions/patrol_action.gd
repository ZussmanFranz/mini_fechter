class_name PatrolAction
extends GoapAction
## Picks a stale StreetGraph node from GangKnowledge, walks there, and finishes
## once the node is checked (either on arrival or when an ally checks it while
## we are on the way).

const STALL_MOVE_STEP := 16.0

var _target_node: int = -1
var _destination: Vector2 = Vector2.INF
var _started_at: float = 0.0
var _stall_anchor: Vector2 = Vector2.INF
var _stall_time: float = 0.0


# === GoapAction ===

func _init() -> void:
	name = &"Patrol"
	effects[Facts.PATROLLED] = true
	base_cost = 1.0


func is_valid(agent: Object) -> bool:
	var me := agent as GoapAgent
	var body := me.character
	var knowledge := me.blackboard.gang_knowledge
	if body == null or body.navigation == null or knowledge == null:
		return false
	if _target_node >= 0:
		return true
	return knowledge.has_patrol_target(body.global_position, me.tuning)


func get_cost(agent: Object) -> float:
	return (agent as GoapAgent).tuning.patrol_cost


func enter(agent: Object) -> void:
	var me := agent as GoapAgent
	var body := me.character
	var knowledge := me.blackboard.gang_knowledge
	_reset_state()
	if body == null or body.navigation == null or knowledge == null:
		return
	var node_id := knowledge.pick_patrol_node(body.global_position, me.tuning)
	if node_id < 0:
		return
	_target_node = node_id
	_started_at = knowledge.get_clock()
	_stall_anchor = body.global_position
	var world_pos := knowledge.get_node_position(node_id)
	_destination = body.navigation.get_closest_point(world_pos)
	body.set_guarding(false)
	if body.locomotion != null:
		body.locomotion.clear_look_target()
	body.navigation.move_to(_destination)


func tick(agent: Object, delta: float) -> Status:
	var me := agent as GoapAgent
	var body := me.character
	var knowledge := me.blackboard.gang_knowledge
	if body == null or body.navigation == null or knowledge == null or _target_node < 0:
		return Status.FAILED

	# Checked since we started walking (either we entered visit_radius or an ally did).
	if knowledge.get_last_visited(_target_node) > _started_at:
		return Status.SUCCEEDED

	var arrived := body.navigation.is_finished() \
			or body.global_position.distance_to(_destination) <= me.tuning.patrol_arrival_radius
	if arrived:
		knowledge.mark_visited(_target_node)
		return Status.SUCCEEDED

	if _is_stalled(body, delta, me.tuning):
		return Status.FAILED
	return Status.RUNNING


func exit(agent: Object) -> void:
	var body := (agent as GoapAgent).character
	if body != null and body.navigation != null:
		body.navigation.stop()
	_reset_state()


# === Debug ===

func get_target_node() -> int:
	return _target_node


func get_destination() -> Vector2:
	return _destination


# === Private ===

func _is_stalled(body: Character, delta: float, tuning: AgentTuning) -> bool:
	var pos := body.global_position
	if not _stall_anchor.is_finite() or pos.distance_to(_stall_anchor) >= STALL_MOVE_STEP:
		_stall_anchor = pos
		_stall_time = 0.0
		return false
	_stall_time += delta
	return _stall_time >= tuning.patrol_stall_timeout


func _reset_state() -> void:
	_target_node = -1
	_destination = Vector2.INF
	_started_at = 0.0
	_stall_anchor = Vector2.INF
	_stall_time = 0.0
