class_name CharacterStats
extends Resource
## Base stats of a character, edited in the inspector or generated procedurally.
##
## These are BASE values. Temporary effects (wounds, morale, traits) never write
## here; components compute effective values on top of them.
## Shared .tres files are read-only at runtime: call duplicate() if a character
## needs its own mutable copy.


const BEHAVIOUR_STEP := 0.05
const MAX_AGGRESSION := 3.0
const MAX_FEAR := 3.0
const MAX_LOYALTY := 2.0

@export_group("Movement")
## Top movement speed.
@export_range(0.0, 1000.0, 1.0, "suffix:px/s") var move_speed: float = 140.0
## How fast the character reaches move_speed. 900 px/s² reaches 140 px/s in ~0.15 s.
@export_range(0.0, 10000.0, 1.0, "suffix:px/s²") var acceleration: float = 900.0
## How fast the character stops when there is no input. Higher than acceleration
## so stopping feels responsive.
@export_range(0.0, 10000.0, 1.0, "suffix:px/s²") var friction: float = 1200.0
## Maximum turning speed of the facing direction. Stored in radians per second,
## shown in degrees in the inspector. TAU = 360°/s, a half turn takes 0.5 s.
@export_range(0.0, 1440.0, 1.0, "radians_as_degrees", "suffix:°/s") var turn_speed: float = TAU
## How easily hits push the character around. 1 = normal, 0.5 = heavy, 0 = immovable.
@export_range(0.0, 3.0, 0.05) var knockback_multiplier: float = 1.0

@export_group("Perception")
## How far the character can see. Walls still block the view inside this range.
@export_range(0.0, 2000.0, 1.0, "suffix:px") var sight_range: float = 300.0
## How long a character that left sight is still remembered, with its last
## known position. 0 forgets at once.
@export_range(0.0, 30.0, 0.1, "suffix:s") var sight_memory: float = 2.5

@export_group("Comms")
## Maximum distance a shout reaches in open space. Each wall between speaker
## and listener cuts the remaining range (see CommsComponent.wall_attenuation).
@export_range(0.0, 2000.0, 10.0, "suffix:px") var comms_range: float = 380.0
## How long an enemy reported by an ally (or an order) stays in memory.
@export_range(0.0, 60.0, 0.5, "suffix:s") var comms_memory: float = 10.0

@export_group("Health")
## Health at the start of a fight.
@export_range(1.0, 1000.0, 1.0) var max_health: float = 100.0

@export_group("Stamina")
## Stamina at the start of a fight.
@export_range(0.0, 1000.0, 1.0) var max_stamina: float = 100.0
## Stamina restored per second once regeneration has started.
@export_range(0.0, 200.0, 0.5, "suffix:/s") var stamina_regen: float = 15.0
## Pause after the last spend before regeneration starts.
@export_range(0.0, 10.0, 0.05, "suffix:s") var stamina_regen_delay: float = 1.0
## Share of base max stamina to regain before exhaustion ends. Keeps the
## character from flickering between exhausted and not near zero.
@export_range(0.0, 1.0, 0.01) var exhaustion_recovery: float = 0.25

@export_group("Guard")
## Width of the sector in front of the character that the guard covers.
## Hits from outside it (sides, back) cannot be blocked.
@export_range(0.0, 360.0, 1.0, "radians_as_degrees", "suffix:°") var guard_arc: float = TAU / 3.0
## Share of normal stamina regeneration kept while holding the guard.
## Lets a guarding fighter catch their breath, but slower than an unguarded one.
@export_range(0.0, 1.0, 0.05) var guard_stamina_regen_multiplier: float = 0.3
## Time it takes to lower the guard before returning to ready (added to windup
## when attacking straight out of the guard). Keeps the guard from turning into
## an instant counter-attack stance.
@export_range(0.0, 2.0, 0.05, "suffix:s") var guard_exit_time: float = 0.3
## Movement speed multiplier while the guard is up.
@export_range(0.0, 1.0, 0.05) var guard_move_multiplier: float = 0.5
## Share of a blocked hit's knockback that still pushes the character.
@export_range(0.0, 1.0, 0.05) var guard_knockback_multiplier: float = 0.4

@export_group("Behaviour")
## How much this fighter wants to attack. Feeds the Kill goal's priority.
@export_range(0.0, MAX_AGGRESSION, BEHAVIOUR_STEP) var aggression: float = 1.0
## How much this fighter wants to stay safe. Feeds the Survive goal's priority.
@export_range(0.0, MAX_FEAR, BEHAVIOUR_STEP) var fear: float = 1.0
## How strongly this fighter obeys tactical orders over personal impulses
## (0 = ignores orders, 1 = disciplined soldier, >1 = zealous obedience).
@export_range(0.0, MAX_LOYALTY, BEHAVIOUR_STEP) var loyalty: float = 1.0


## Willingness to press into a guard or shrug off shocks.
## Derived from aggression and fear so personality stays two numbers.
func get_courage() -> float:
	return aggression / maxf(fear, 0.1)
