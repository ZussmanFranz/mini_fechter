extends GutTest
## Tests for GangKnowledge: staleness tracking, node scoring and jittered
## patrol selection.

const TOLERANCE := 0.001

var _graph: StreetGraph
var _knowledge: GangKnowledge
var _tuning: AgentTuning


func before_each() -> void:
	_tuning = AgentTuning.new()
	_graph = StreetGraph.new()
	_graph.positions = PackedVector2Array([
		Vector2(0, 0),
		Vector2(150, 0),
		Vector2(300, 0),
		Vector2(150, 150),
	])
	_graph.kinds = PackedInt32Array([
		StreetGraph.Kind.BEND,
		StreetGraph.Kind.CROSSING,
		StreetGraph.Kind.SQUARE,
		StreetGraph.Kind.DEAD_END,
	])
	_graph.edges = PackedInt32Array([0, 1, 1, 2, 1, 3])
	_graph.widths = PackedFloat32Array([64, 64, 64])
	_knowledge = GangKnowledge.new(_graph)


# === Staleness ===

func test_unvisited_nodes_start_at_max_staleness() -> void:
	assert_almost_eq(_knowledge.get_staleness(0, _tuning.patrol_max_staleness),
			_tuning.patrol_max_staleness, TOLERANCE)


func test_mark_visited_resets_staleness_and_grows_with_clock() -> void:
	_knowledge.mark_visited(1)
	assert_almost_eq(_knowledge.get_staleness(1, _tuning.patrol_max_staleness), 0.0, TOLERANCE)
	_knowledge.tick(12.5)
	assert_almost_eq(_knowledge.get_staleness(1, _tuning.patrol_max_staleness), 12.5, TOLERANCE)


func test_mark_nearby_visited_only_marks_nodes_within_radius() -> void:
	_knowledge.mark_nearby_visited(Vector2(20, 0), 50.0)
	assert_almost_eq(_knowledge.get_staleness(0, 60.0), 0.0, TOLERANCE)
	assert_almost_eq(_knowledge.get_staleness(1, 60.0), 60.0, TOLERANCE)


# === Scoring & selection ===

func test_staler_and_closer_nodes_and_plazas_score_higher() -> void:
	var fresh := GangKnowledge.score_node(5.0, 100.0, StreetGraph.Kind.BEND, _tuning)
	var stale := GangKnowledge.score_node(40.0, 100.0, StreetGraph.Kind.BEND, _tuning)
	var far := GangKnowledge.score_node(40.0, 400.0, StreetGraph.Kind.BEND, _tuning)
	var plaza := GangKnowledge.score_node(40.0, 100.0, StreetGraph.Kind.SQUARE, _tuning)
	assert_gt(stale, fresh)
	assert_gt(stale, far)
	assert_gt(plaza, stale)


func test_pick_skips_node_already_at_position_and_prefers_unvisited() -> void:
	_knowledge.mark_visited(0)
	_knowledge.mark_visited(1)
	# Node 0 is within arrival radius; node 1 was just visited; nodes 2 and 3 are unvisited.
	var picked := _knowledge.pick_patrol_node(Vector2.ZERO, _tuning)
	assert_true(picked == 2 or picked == 3, "picked an unvisited node (%d)" % picked)


func test_jitter_splits_choices_between_equal_nodes() -> void:
	var fork := StreetGraph.new()
	fork.positions = PackedVector2Array([Vector2(0, 0), Vector2(150, 100), Vector2(150, -100)])
	fork.kinds = PackedInt32Array([StreetGraph.Kind.CROSSING, StreetGraph.Kind.BEND, StreetGraph.Kind.BEND])
	fork.edges = PackedInt32Array([0, 1, 0, 2])
	fork.widths = PackedFloat32Array([64, 64])
	var knowledge := GangKnowledge.new(fork)
	_tuning.patrol_score_jitter = 12.0

	var seen: Dictionary[int, bool] = {}
	for _i: int in 30:
		seen[knowledge.pick_patrol_node(Vector2.ZERO, _tuning)] = true
	assert_true(seen.has(1) and seen.has(2), "jitter should pick both symmetric branches")


func test_has_patrol_target_false_when_only_node_is_at_position() -> void:
	var tiny := StreetGraph.new()
	tiny.positions = PackedVector2Array([Vector2.ZERO])
	tiny.kinds = PackedInt32Array([StreetGraph.Kind.BEND])
	var knowledge := GangKnowledge.new(tiny)
	assert_false(knowledge.has_patrol_target(Vector2.ZERO, _tuning))
	assert_eq(knowledge.pick_patrol_node(Vector2.ZERO, _tuning), -1)
