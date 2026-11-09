class_name CharacterController
extends Node
## Base class for everything that decides what a Character does: the player, the AI.
##
## A controller only expresses intent through the character's components
## ("move this way", "look there"). It never moves the body directly.
## The character calls tick() every physics frame, before its components.

## A disabled controller keeps its state but stops issuing intent.
## Disabling also releases the current intent, so the character stops
## instead of walking on with the last command.
@export var enabled: bool = true:
	set(value):
		if enabled == value:
			return
		enabled = value
		if not enabled and character != null:
			_release_intent()

## Set by the owning Character in setup(). Null when not attached.
var character: Character = null


# === Lifecycle (called by Character) ===

## Called by the owning Character when the controller is attached.
func setup(target: Character) -> void:
	character = target
	_on_setup()


## Called by the owning Character before the controller is removed.
func teardown() -> void:
	_release_intent()
	_on_teardown()
	character = null


## Called by the owning Character every physics frame, before locomotion.
## Override in subclasses.
func tick(_delta: float) -> void:
	pass


# === Overridable hooks ===

## Override to initialize after the character reference is set.
func _on_setup() -> void:
	pass


## Override to clean up (disconnect signals) before detaching.
## Intent is already released at this point.
func _on_teardown() -> void:
	pass


# === Private ===

## Clears everything this controller asked the components to do,
## so the character does not keep walking after losing control.
func _release_intent() -> void:
	character.set_guarding(false)
	var locomotion := character.locomotion
	if locomotion != null:
		locomotion.stop()
		locomotion.clear_look_target()
