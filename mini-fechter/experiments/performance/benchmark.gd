extends Node2D
## A controlled, rendered load test. Run this scene, not the main game.
## Each fighter uses the game's real controller, actions, goals and pathfinding.

const CpuProfile := preload("res://experiments/performance/cpu_profile.gd")
const FIGHTER := preload("res://game/characters/fighter.tscn")
const SIZES: Array[int] = [1, 5, 12, 25]
const TRIALS := 20
const WARMUP := 26
const MEASURE := 130
const ACTIONS := 8
const GOALS := 7


# A stable order normally needs only one plan. Ask for the same amount of work
# on every scheduled think, without waking an agent early or changing its facts.
class LoadSensor extends AgentSensor:
	func sense(agent: GoapAgent, _world: WorldState) -> void:
		agent.request_replan(&"benchmark")


class Sample:
	var tick: int = 0
	var events: Array[Array] = []
	var valid: bool = true
	var profile: CpuProfile


class TimedPlanner extends GoapPlanner:
	var sample: Sample
	var index: int

	func plan_best(start: WorldState, goals: Array[GoapGoal], actions: Array[GoapAction],
			agent: Object, current_goal: GoapGoal = null,
			current_goal_bonus: float = 0.0) -> GoapPlan:
		var cpu_begin := CpuProfile.thread_ns() if sample.profile else 0
		var begin := Time.get_ticks_usec()
		var result := super.plan_best(start, goals, actions, agent, current_goal, current_goal_bonus)
		var elapsed := Time.get_ticks_usec() - begin
		var cpu_end := CpuProfile.thread_ns() if sample.profile else 0
		if sample.tick > 0 and sample.tick <= MEASURE:
			if sample.profile:
				sample.profile.plans.append(cpu_end - cpu_begin)
			sample.events.append([sample.tick, index, elapsed, result.nodes_expanded])
			if not result.is_found or result.hit_limit or not result.goal is HoldOrderGoal \
					or result.actions.size() != 2 or not result.actions[0] is MoveToOrderAction \
					or not result.actions[1] is HoldStationAction:
				sample.valid = false
		return result


var _profile: CpuProfile
var _sample: Sample
var _file: FileAccess


# Godot consumes --fixed-fps before exposing OS.get_cmdline_args(). On the
# Linux test host check the launcher's own arguments, not the user's scene args.
# No command line is written to the trace.
func _realtime_launch() -> bool:
	var proc := FileAccess.open("/proc/self/cmdline", FileAccess.READ)
	if proc == null:
		return false
	var args := proc.get_buffer(8192)
	var begin := 0
	for i in args.size():
		if args[i] != 0:
			continue
		var token := args.slice(begin, i).get_string_from_utf8()
		if token == "--":
			return true
		if token in ["--fixed-fps", "--write-movie", "--disable-render-loop"]:
			return false
		begin = i + 1
	return false


func _ready() -> void:
	process_physics_priority = -100
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or (args.size() == 2 and args[1] not in ["pilot", "profile"]):
		_fail("Expected output JSONL path, optionally followed by pilot or profile.")
		return
	if DisplayServer.get_name() == "headless" or not _realtime_launch() \
			or Engine.time_scale != 1.0 or Engine.physics_ticks_per_second != 60 \
			or Engine.max_fps != 0 or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		_fail("Use Linux and real rendering, 60 Hz physics, no fixed FPS, cap or VSync.")
		return
	if args.size() == 2 and args[1] == "profile":
		_profile = CpuProfile.new()
		add_child(_profile)
		if not _profile.setup():
			_fail("Run the CPU profile launcher to build the measurement helper.")
			return
	if FileAccess.file_exists(args[0]):
		_fail("Refusing to overwrite an existing trace.")
		return
	_file = FileAccess.open(args[0], FileAccess.WRITE)
	if _file == null:
		_fail("Cannot create output file: " + error_string(FileAccess.get_open_error()))
		return
	var repeats := 1 if args.size() == 2 else TRIALS
	_write({
		"godot": Engine.get_version_info()["string"], "os": OS.get_distribution_name(),
		"cpu": OS.get_processor_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(), "display": DisplayServer.get_name(),
		"vsync": false, "max_fps": Engine.max_fps, "physics_hz": 60,
		"width": get_window().size.x, "height": get_window().size.y,
		"trials": repeats, "warmup_ticks": WARMUP, "sample_ticks": MEASURE,
		"actions": ACTIONS, "goals": GOALS, "started_utc": Time.get_datetime_string_from_system(true)
	})
	# Wait for the navigation map and rendering pipeline before spawning anyone.
	var region := $NavigationRegion as NavigationRegion2D
	var nav_map := region.get_navigation_map()
	for i in 60:
		await get_tree().physics_frame
		if NavigationServer2D.map_get_iteration_id(nav_map) > 0 \
				and NavigationServer2D.map_get_closest_point_owner(nav_map, _start(0)).is_valid():
			break
	if not NavigationServer2D.map_get_closest_point_owner(nav_map, _start(0)).is_valid():
		_fail("Navigation map is not ready.")
		return
	for trial in range(1, repeats + 1):
		# Rotate the sizes and alternate which phase condition runs first.
		for position in SIZES.size():
			var count := SIZES[(position + trial - 1) % SIZES.size()]
			if _profile and count not in [5, 25]:
				continue
			for pass_index in 2:
				var offset := (trial + pass_index) % 2
				if not await _run(count, trial, offset):
					_fail("Invalid scenario; discard the incomplete file.")
					return
	_file.close()
	get_tree().quit(0)


func _physics_process(_delta: float) -> void:
	if _sample != null:
		_sample.tick += 1
		if _profile:
			_profile.before_tick()


func _run(count: int, trial: int, offset: int) -> bool:
	await get_tree().process_frame
	GameState.reset()
	var trial_seed := 420000 + trial * 100 + count
	seed(trial_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = trial_seed
	var phases := PackedInt32Array()
	var group := Node2D.new()
	add_child(group)
	_sample = Sample.new()
	_sample.profile = _profile
	_sample.tick = -WARMUP
	for index in count:
		var body := FIGHTER.instantiate() as Character
		body.team_id = 0
		body.position = _start(index)
		group.add_child(body)
		var controller := body.get_controller() as AIController
		controller.set_order(HoldOrder.new(body.position + Vector2(1000, 0)))
		var agent := controller.agent
		if agent.goals.size() != GOALS or agent.actions.size() != ACTIONS \
				or not is_equal_approx(agent.tuning.think_interval, 0.2):
			return false
		var timer := TimedPlanner.new()
		timer.sample = _sample
		timer.index = index
		agent.planner = timer
		agent.sensors.append(LoadSensor.new())
		var phase := rng.randf() * agent.tuning.think_interval if offset == 1 else 0.0
		phases.append(roundi(phase * 1000000.0))
		agent.start(phase)
	GameState.start_match()
	while _sample.tick < 0:
		await RenderingServer.frame_post_draw
	var actual_warmup := WARMUP + _sample.tick
	_sample.tick = 0
	_sample.events.clear()
	if _profile:
		_profile.start(MEASURE)
	var started := Time.get_ticks_usec()
	var last := started
	var drawn := Engine.get_frames_drawn()
	var intervals := PackedInt32Array()
	while _sample.tick < MEASURE:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if _profile:
			_profile.after_frame()
		intervals.append(now - last)
		last = now
	var n_frames := Engine.get_frames_drawn() - drawn
	if not _sample.valid or n_frames != intervals.size() or n_frames <= 0:
		printerr("Frames: ", n_frames, "/", intervals.size(), "; plans valid: ", _sample.valid)
		return false
	for index in count:
		var body := group.get_child(index) as Character
		if not body.is_alive() or body.position.x - _start(index).x < 100.0:
			return false
		# Disabling calls agent.stop(), disconnecting the sensors' references.
		body.get_controller().enabled = false
	GameState.reset()
	var record := {
		"trial": trial, "agents": count, "offset": offset, "seed": trial_seed,
		"started_monotonic_us": started, "finished_monotonic_us": last,
		"phase_us": phases, "warmup": actual_warmup, "render_ticks": _sample.tick,
		"frames": n_frames, "frame_us": intervals, "plans": _sample.events
	}
	if _profile:
		record.merge(_profile.finish())
	_write(record)
	print("trial=", trial, " n=", count, " offset=", offset, " plans=", _sample.events.size(),
			" frames=", n_frames, " physics=", _sample.tick)
	_sample = null
	group.queue_free()
	await get_tree().process_frame
	return true


func _start(index: int) -> Vector2:
	return Vector2(120 + 130 * (index % 5), 160 + 190 * floori(index / 5.0))


func _write(data: Dictionary) -> void:
	_file.store_line(JSON.stringify(data))
	_file.flush()


func _fail(reason: String) -> void:
	push_error(reason)
	get_tree().quit(1)
