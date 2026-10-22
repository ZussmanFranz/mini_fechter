class_name PlaceholderCharacterVisual
extends Node2D
## Debug look of a character: a circle in team color, a "nose" showing facing,
## and simple combat reactions: attack telegraph, strike, hit flash, corpse.
##
## Continuous state (facing, team, attack progress) is read every frame.
## One-off events (strike, hit, death) arrive through component signals.
## Never changes the character: gameplay keeps working if this node is removed.

## Colors indexed by team_id.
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
	if character.health != null:
		character.health.damaged.connect(_on_health_damaged)
		character.health.died.connect(_on_health_died)
	if character.combat != null:
		character.combat.attack_struck.connect(_on_combat_attack_struck)


func _process(delta: float) -> void:
	_hit_flash_left = maxf(_hit_flash_left - delta, 0.0)
	_strike_flash_left = maxf(_strike_flash_left - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	if character == null:
		return
	# Sector first, so the body is drawn on top of it.
	_draw_attack_sector()
	_draw_body()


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
	return TEAM_COLORS[posmod(character.team_id, TEAM_COLORS.size())]
