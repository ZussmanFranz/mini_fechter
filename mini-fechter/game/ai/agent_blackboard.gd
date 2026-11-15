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

## Seen living enemies close enough to strike soon.
var threats: Array[Character] = []
## Seen living allies close enough to help.
var allies: Array[Character] = []
## How dangerous the situation is, 0.0 (safe) .. 1.0 (deadly).
var risk: float = 0.0
