class_name AttackData
extends Resource
## One kind of attack: how hard, how far, how wide, how long, how tiring.
## Weapons and special moves are just different .tres files of this type.


@export_group("Hit")
@export_range(0.0, 500.0, 1.0) var damage: float = 25.0
## Distance from the attacker's center within which targets can be hit.
@export_range(0.0, 500.0, 1.0, "suffix:px") var reach: float = 40.0
## Full width of the hit sector in front of the attacker.
## Stored in radians, shown in degrees.
@export_range(0.0, 360.0, 1.0, "radians_as_degrees", "suffix:°") var arc: float = PI / 2.0

@export_group("Timing")
## Swing-up before the strike. Gives the opponent time to see it coming.
@export_range(0.0, 5.0, 0.01, "suffix:s") var windup: float = 0.3
## Time after the strike before the next attack. Windup + recovery = cooldown.
@export_range(0.0, 5.0, 0.01, "suffix:s") var recovery: float = 0.4

@export_group("Stamina")
## Stamina spent when the attack starts. Without enough stamina it cannot start.
@export_range(0.0, 500.0, 1.0) var stamina_cost: float = 20.0
## Max stamina lost for the rest of the fight each time this attack is used.
@export_range(0.0, 500.0, 0.5) var stamina_max_cost: float = 0.0
