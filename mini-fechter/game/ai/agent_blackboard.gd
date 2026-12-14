class_name AgentBlackboard
extends RefCounted
## What an agent knows beyond plain facts: who, where, how much.
##
## Sensors write it at every think, actions and goals read it. Each field has
## one writer (named below), so sensors never fight over a value.
## Everything here comes from the character's own perception.

# === TargetSensor ===

## The enemy the agent fights. Null when there is none.
var target: Character = null
## Where the target is believed to be: its real position while seen, its last
## known position while only remembered. Vector2.INF without a target.
var target_position: Vector2 = Vector2.INF
## The target is seen right now (not only remembered).
var target_visible: bool = false

# === DangerSensor ===

## Seen living enemies within threat_range (close enough to strike soon).
var threats: Array[Character] = []
## Seen living enemies beyond threat_range (still visible, used for retreat and
## pre-engagement assessment).
var distant_enemies: Array[Character] = []
## Seen living allies close enough to help.
var allies: Array[Character] = []
## How dangerous the situation is, 0.0 (safe) .. 1.0 (deadly).
var risk: float = 0.0
## Persisted danger flag for hysteresis between danger_enter and danger_exit.
var in_danger: bool = false
## Short-lived risk spike from taking a clean hit or having the guard broken.
## Decays over time (faster for braver fighters) and stands still on pause.
var hit_shock: float = 0.0


# === Shared (injected by level / controller) ===

## Shared street-patrol memory of this character's band. Null on levels without
## a StreetGraph (e.g. unit-test arenas).
var gang_knowledge: GangKnowledge = null


# === Orders (injected by controller / commander) ===

## Current tactical order for this fighter, or null when acting freely.
var order: Order = null


func set_order(new_order: Order) -> void:
	order = new_order


func clear_order() -> void:
	order = null


func has_order() -> bool:
	return order != null and order.is_valid()
