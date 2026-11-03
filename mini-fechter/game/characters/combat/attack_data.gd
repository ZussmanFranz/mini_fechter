class_name AttackData
extends Resource
## One kind of attack: how hard, how far, how wide, how long, how tiring.
## Weapons and special moves are just different .tres files of this type.
##
## Naming: *_damage affects the target, *_cost is paid by the attacker.


@export_group("Hit")
## Target's health taken by a clean (unblocked) hit.
@export_range(0.0, 500.0, 1.0) var damage: float = 25.0
## Target's max stamina lost for the rest of the fight on every hit, blocked or not.
@export_range(0.0, 500.0, 0.5) var stamina_max_damage: float = 2.0
## Speed the hit pushes the target with. Scaled by the target's knockback
## multipliers (body, guard).
@export_range(0.0, 2000.0, 5.0, "suffix:px/s") var knockback: float = 250.0
## Distance from the attacker's center within which targets can be hit.
@export_range(0.0, 500.0, 1.0, "suffix:px") var reach: float = 40.0
## Full width of the hit sector in front of the attacker.
## Stored in radians, shown in degrees.
@export_range(0.0, 360.0, 1.0, "radians_as_degrees", "suffix:°") var arc: float = PI / 2.0

@export_group("Against guard")
## Target's current stamina taken when this attack lands in their guard.
## If they do not have that much, the guard breaks.
@export_range(0.0, 500.0, 1.0) var block_stamina_damage: float = 25.0
## How long the target is stunned when this attack breaks their guard.
@export_range(0.0, 5.0, 0.05, "suffix:s") var guard_break_stun: float = 0.8
## Extra recovery for the attacker when the attack is blocked: the window for a counter.
@export_range(0.0, 5.0, 0.05, "suffix:s") var blocked_recovery: float = 0.4

@export_group("Timing")
## Swing-up before the strike. Gives the opponent time to see it coming.
@export_range(0.0, 5.0, 0.01, "suffix:s") var windup: float = 0.3
## Time after the strike before the next attack. Windup + recovery = cooldown.
@export_range(0.0, 5.0, 0.01, "suffix:s") var recovery: float = 0.4

@export_group("Cost")
## Attacker's stamina spent when the attack starts. Without enough it cannot start.
@export_range(0.0, 500.0, 1.0) var stamina_cost: float = 20.0
## Attacker's max stamina lost for the rest of the fight each time this attack is used.
@export_range(0.0, 500.0, 0.5) var stamina_max_cost: float = 0.0
