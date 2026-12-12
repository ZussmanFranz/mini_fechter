extends Node
## Mounted only in "profile" mode. The parent starts each physics interval
## at priority -100, the standard characters update at 0, this node ends at 100.
const CLOCK := &"PlanningCpuClock"
const CLOCK_PATH := "res://.godot/performance-cpu/clock.gdextension"

var ticks: Array[Array] = []
var plans: Array[int] = []
var frames: Array[int] = []
var _active := false
var _begin_ns: int
var _begin_us: int
var _limit: int


static func thread_ns() -> int:
	return int(ClassDB.class_call_static(CLOCK, &"thread_ns"))


static func process_ns() -> int:
	return int(ClassDB.class_call_static(CLOCK, &"process_ns"))


func setup() -> bool:
	process_physics_priority = 100
	if GDExtensionManager.load_extension(CLOCK_PATH) != GDExtensionManager.LOAD_STATUS_OK:
		return false
	return thread_ns() > 0 and process_ns() > 0


func start(limit: int) -> void:
	_limit = limit
	ticks = []
	plans = []
	frames = [process_ns()]
	_active = true


func before_tick() -> void:
	if _active and ticks.size() < _limit:
		_begin_us = Time.get_ticks_usec()
		_begin_ns = thread_ns()


func _physics_process(_delta: float) -> void:
	if _active and ticks.size() < _limit:
		var elapsed := thread_ns() - _begin_ns
		ticks.append([_begin_us, elapsed])


func after_frame() -> void:
	frames.append(process_ns())


func finish() -> Dictionary:
	_active = false
	return {"tick_wall_us_cpu_ns": ticks, "plan_cpu_ns": plans, "frame_process_ns": frames}
