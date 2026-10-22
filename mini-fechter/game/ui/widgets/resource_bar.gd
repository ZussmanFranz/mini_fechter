class_name ResourceBar
extends Control
## A bar for any StatPool: health, stamina, later psyche.
##
## From left to right: the fill, a trail of recent loss that catches up with
## the fill after a short delay, the missing part, and the grey zone of
## capacity lost for the rest of the fight. All widths are shares of base_max,
## so the bar never shrinks when the maximum drops.
##
## Values update only when the pool emits `changed`; the trail animates itself.

@export_group("Colors")
@export var fill_color: Color = Color("a33b2f")
@export var trail_color: Color = Color("e8dcc0")
@export var empty_color: Color = Color(0.17, 0.13, 0.09, 0.6)
@export var penalty_color: Color = Color("7a7268")
@export var border_color: Color = Color("1a140e")
@export_range(0.0, 4.0, 0.5, "suffix:px") var border_width: float = 1.0

@export_group("Trail")
## Pause after a loss before the trail starts catching up.
@export_range(0.0, 3.0, 0.05, "suffix:s") var trail_delay: float = 0.4
## How fast the trail catches up, in shares of the whole bar per second.
@export_range(0.05, 5.0, 0.05) var trail_speed: float = 0.8

var _pool: StatPool = null
var _fill_ratio: float = 0.0
var _penalty_ratio: float = 0.0
var _trail_ratio: float = 0.0
var _trail_delay_left: float = 0.0


func _init() -> void:
	# Bars live over the game world: they must never swallow clicks meant for it.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


## Shows the given pool. Pass null to unbind.
func bind(pool: StatPool) -> void:
	if _pool != null and _pool.changed.is_connected(_on_pool_changed):
		_pool.changed.disconnect(_on_pool_changed)
	_pool = pool
	if pool != null:
		pool.changed.connect(_on_pool_changed)
		_fill_ratio = pool.get_fill_ratio()
		_penalty_ratio = pool.get_penalty_ratio()
	else:
		_fill_ratio = 0.0
		_penalty_ratio = 0.0
	_trail_ratio = _fill_ratio
	set_process(false)
	queue_redraw()


# === Displayed values (read by tests and other UI) ===

func get_displayed_fill() -> float:
	return _fill_ratio


func get_displayed_trail() -> float:
	return _trail_ratio


func get_displayed_penalty() -> float:
	return _penalty_ratio


# === Godot callbacks ===

func _process(delta: float) -> void:
	var catch_up_time := delta
	if _trail_delay_left > 0.0:
		_trail_delay_left -= delta
		if _trail_delay_left > 0.0:
			return
		# Use the part of this frame left after the delay ended.
		catch_up_time = -_trail_delay_left
		_trail_delay_left = 0.0
	_trail_ratio = maxf(_trail_ratio - trail_speed * catch_up_time, _fill_ratio)
	if _trail_ratio <= _fill_ratio:
		set_process(false)
	queue_redraw()


func _draw() -> void:
	var width := size.x
	var height := size.y
	draw_rect(Rect2(0.0, 0.0, width, height), empty_color)
	if _penalty_ratio > 0.0:
		var penalty_width := width * _penalty_ratio
		draw_rect(Rect2(width - penalty_width, 0.0, penalty_width, height), penalty_color)
	if _trail_ratio > _fill_ratio:
		draw_rect(Rect2(0.0, 0.0, width * _trail_ratio, height), trail_color)
	if _fill_ratio > 0.0:
		draw_rect(Rect2(0.0, 0.0, width * _fill_ratio, height), fill_color)
	if border_width > 0.0:
		draw_rect(Rect2(0.0, 0.0, width, height), border_color, false, border_width)


# === Signal handlers ===

func _on_pool_changed() -> void:
	var new_fill := _pool.get_fill_ratio()
	if new_fill < _fill_ratio:
		# A loss: the trail stays where the fill was and waits before following.
		_trail_ratio = maxf(_trail_ratio, _fill_ratio)
		_trail_delay_left = trail_delay
		set_process(true)
	_fill_ratio = new_fill
	_penalty_ratio = _pool.get_penalty_ratio()
	# A gain overtakes the trail: nothing left to show.
	_trail_ratio = maxf(_trail_ratio, _fill_ratio)
	queue_redraw()
