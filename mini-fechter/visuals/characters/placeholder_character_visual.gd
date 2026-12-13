class_name PlaceholderCharacterVisual
extends Node2D
## Debug look of a character: a circle in team color, a "nose" showing facing,
## and simple combat reactions: attack telegraph, strike, guard, block, recoil,
## hit flash, stun, corpse.
##
## Continuous state (facing, team, attack progress, guard, stun) is read every
## frame. One-off events (strike, hit, damage, death) arrive through signals.
## Never changes the character: gameplay keeps working if this node is removed.

## Palette shared with the pre-match menu.
const TEAM_COLORS: Array[Color] = [
	Color("b5894a"),
	Color("8c3b2e"),
	Color("4f6b52"), 
	Color("4d5a73"),
]
const OUTLINE_COLOR := Color("2b2118")
const NOSE_LENGTH_FACTOR := 1.5

const HIT_FLASH_COLOR := Color("f2e6c9")  # parchment
const HIT_FLASH_TIME := 0.15

const SECTOR_COLOR := Color("2b2118")
const SECTOR_SEGMENTS := 16
## Windup sector fades in from MIN to MAX alpha as the swing builds up.
const WINDUP_ALPHA_MIN := 0.08
const WINDUP_ALPHA_MAX := 0.35
## The strike shows as a brief, stronger sector that fades out.
const STRIKE_ALPHA := 0.6
const STRIKE_FLASH_TIME := 0.12

## Guard: a thick arc in front of the body, as wide as the guard sector.
const GUARD_COLOR := Color("2b2118")
const GUARD_WIDTH := 4.0
const GUARD_GAP := 5.0
const GUARD_SEGMENTS := 16
## A blocked hit lights the guard arc up for a moment.
const BLOCK_FLASH_COLOR := Color("f2e6c9")
const BLOCK_FLASH_TIME := 0.15

## Every hit, blocked or not, nudges the drawing along the hit direction.
## Purely visual: the body itself is moved by knockback.
const RECOIL_DISTANCE := 4.0
const RECOIL_TIME := 0.15

## Stun: a ring around the body that shrinks as the stun runs out.
const STUN_COLOR := Color("f2e6c9")
const STUN_GAP := 8.0
const STUN_WIDTH := 2.0

const CORPSE_ALPHA := 0.35
## The living are drawn one level above corpses. Corpses stay at 0, so they
## remain above the ground (which must not be above 0).
const ALIVE_Z_INDEX := 1
const CORPSE_Z_INDEX := 0

## The character this visual shows. Assign the scene root in the inspector.
@export var character: Character
## Should match the collision shape radius.
@export_range(1.0, 128.0, 0.5, "suffix:px") var radius: float = 16.0

var _hit_flash_left: float = 0.0
var _strike_flash_left: float = 0.0
var _block_flash_left: float = 0.0
var _recoil_left: float = 0.0
var _recoil_direction: Vector2 = Vector2.ZERO
## The attack that just struck, kept for its sector shape while it fades.
var _struck_attack: AttackData = null
var _is_corpse: bool = false


func _ready() -> void:
	z_index = ALIVE_Z_INDEX
	if character == null:
		push_error("PlaceholderCharacterVisual '%s' has no character assigned." % name)
		return
	# Children are ready before their parent, but exported component references
	# are already set, so connecting here is safe.
	character.hit_received.connect(_on_character_hit_received)
	if character.health != null:
		# Only health damage flashes: `damaged` does not fire for blocked hits.
		character.health.damaged.connect(_on_health_damaged)
		character.health.died.connect(_on_health_died)
	if character.combat != null:
		character.combat.attack_struck.connect(_on_combat_attack_struck)


func _process(delta: float) -> void:
	_hit_flash_left = maxf(_hit_flash_left - delta, 0.0)
	_strike_flash_left = maxf(_strike_flash_left - delta, 0.0)
	_block_flash_left = maxf(_block_flash_left - delta, 0.0)
	_recoil_left = maxf(_recoil_left - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	if character == null:
		return
	# Recoil shifts the whole drawing; it springs back as _recoil_left runs out.
	var recoil := _recoil_direction * RECOIL_DISTANCE * (_recoil_left / RECOIL_TIME)
	draw_set_transform(recoil)
	# Sector first, so the body is drawn on top of it.
	_draw_attack_sector()
	_draw_body()
	_draw_guard()
	_draw_stun()


# === Drawing ===

func _draw_body() -> void:
	var color := _get_team_color()
	if _hit_flash_left > 0.0:
		color = color.lerp(HIT_FLASH_COLOR, _hit_flash_left / HIT_FLASH_TIME)
	draw_circle(Vector2.ZERO, radius, color)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, OUTLINE_COLOR, 2.0, true)
	if not _is_corpse:
		# The body never rotates, so the global facing direction is also local here.
		draw_line(Vector2.ZERO, character.facing * radius * NOSE_LENGTH_FACTOR,
				OUTLINE_COLOR, 3.0, true)


func _draw_attack_sector() -> void:
	var combat := character.combat
	if _is_corpse or combat == null:
		return
	if _strike_flash_left > 0.0 and _struck_attack != null:
		_draw_sector(_struck_attack, STRIKE_ALPHA * _strike_flash_left / STRIKE_FLASH_TIME)
	elif combat.get_state() == CombatComponent.State.WINDUP:
		var alpha := lerpf(WINDUP_ALPHA_MIN, WINDUP_ALPHA_MAX, combat.get_state_progress())
		_draw_sector(combat.get_current_attack(), alpha)


func _draw_guard() -> void:
	var combat := character.combat
	if _is_corpse or combat == null or character.stats == null:
		return
	if not combat.is_guarding() and _block_flash_left <= 0.0:
		return
	var arc := character.stats.guard_arc
	var start_angle := character.facing.angle() - arc * 0.5
	var color := GUARD_COLOR
	if _block_flash_left > 0.0:
		color = GUARD_COLOR.lerp(BLOCK_FLASH_COLOR, _block_flash_left / BLOCK_FLASH_TIME)
	draw_arc(Vector2.ZERO, radius + GUARD_GAP, start_angle, start_angle + arc,
			GUARD_SEGMENTS, color, GUARD_WIDTH, true)


func _draw_stun() -> void:
	var combat := character.combat
	if _is_corpse or combat == null or not combat.is_stunned():
		return
	# The ring shrinks from a full circle to nothing as the stun wears off.
	var left := 1.0 - combat.get_state_progress()
	if left <= 0.01:
		return
	var start_angle := -PI * 0.5
	draw_arc(Vector2.ZERO, radius + STUN_GAP, start_angle, start_angle + TAU * left,
			32, STUN_COLOR, STUN_WIDTH, true)


func _draw_sector(attack: AttackData, alpha: float) -> void:
	# A near-zero arc would give a degenerate polygon that cannot be drawn.
	if attack == null or attack.arc <= 0.01 or attack.reach <= 0.0:
		return
	var points := PackedVector2Array([Vector2.ZERO])
	var start_angle := character.facing.angle() - attack.arc * 0.5
	for i: int in range(SECTOR_SEGMENTS + 1):
		var angle := start_angle + attack.arc * i / SECTOR_SEGMENTS
		points.append(Vector2.from_angle(angle) * attack.reach)
	var color := SECTOR_COLOR
	color.a = alpha
	draw_colored_polygon(points, color)


# === Signal handlers ===

func _on_character_hit_received(hit: HitData, outcome: HitOutcome) -> void:
	_recoil_direction = hit.direction
	_recoil_left = RECOIL_TIME
	if outcome.result == HitOutcome.Result.BLOCKED:
		_block_flash_left = BLOCK_FLASH_TIME


func _on_health_damaged(_hit: HitData, _amount: float) -> void:
	_hit_flash_left = HIT_FLASH_TIME


func _on_health_died() -> void:
	_is_corpse = true
	modulate.a = CORPSE_ALPHA
	# Corpses lie under the living, but above the ground.
	z_index = CORPSE_Z_INDEX


func _on_combat_attack_struck(attack: AttackData, _targets: Array[Character]) -> void:
	_struck_attack = attack
	_strike_flash_left = STRIKE_FLASH_TIME


# === Private ===

func _get_team_color() -> Color:
	return TEAM_COLORS[posmod(character.color_index, TEAM_COLORS.size())]
