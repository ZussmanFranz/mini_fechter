class_name CharacterController
extends Node
## Base class for everything that decides what a Character does: the player, the AI.
##
## A controller only expresses intent through the character's components
## ("move this way", "look there"). It never moves the body directly.
## The character calls tick() every physics frame, before its components.

## A disabled controller keeps its state but stops issuing intent.
@export var enabled: bool = true

## Set by the owning Character in setup(). Null when not attached.
var character: Character = null


## Called by the owning Character when the controller is attached.
func setup(target: Character) -> void:
	character = target
	_on_setup()


## Called by the owning Character before the controller is removed.
func teardown() -> void:
	_on_teardown()
	character = null


## Called by the owning Character every physics frame, before locomotion.
## Override in subclasses.
func tick(_delta: float) -> void:
	pass


## Override to initialize after the character reference is set.
func _on_setup() -> void:
	pass


## Override to clean up (disconnect signals, clear intent) before detaching.
func _on_teardown() -> void:
	pass
