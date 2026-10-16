extends Node
## Global signals only. No state, no logic.
## Autoload name: EventBus. No class_name (it would clash with the autoload name).
##
## Use it for events that several unrelated systems care about.
## Events local to one character stay as signals on its components.
## Signal names are past tense: they report what happened.

## A character died. Emitted by the character's health logic.
@warning_ignore("unused_signal")
signal character_died(character: Node2D)

## A character left the battlefield by fleeing. Emitted when it reaches an exit.
@warning_ignore("unused_signal")
signal character_fled(character: Node2D)

## A whole band broke and is retreating. Emitted by the morale system.
@warning_ignore("unused_signal")
signal band_routed(team_id: int)
