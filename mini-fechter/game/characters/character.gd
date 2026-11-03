class_name Character
extends CharacterBody2D
## Gameplay root of a fighter: physics body, identity and shared state.
##
## Knows nothing about input or visuals. A CharacterController decides what to do,
## components do it, visuals read the resulting state.
##
## Character drives its children explicitly every physics frame, always in the
## same order, independent of node order in the scene tree:
## perception (what do I see) -> navigation (where can I go) ->
## controller (what do I do) -> locomotion and
## combat (do it) -> stamina (regenerate after this frame's spending).
##
## Two ways to give a character a controller:
## - In the editor: add a controller node as a child and drag it into
##   initial_controller.
## - From code (spawners, generators): call set_controller() BEFORE adding the
##   character to the scene tree.

signal controller_changed(new_controller: CharacterController)

@export var stats: CharacterStats
@export var team_id: int = 0
## Controller placed in the editor. Must be a child of this character.
## Read once in _ready(); at runtime use set_controller() instead.
@export var initial_controller: CharacterController
## What a corpse still collides with. Should be the world layer only: corpses
## stop at walls (e.g. when knocked back) but others walk through them.
@export_flags_2d_physics var corpse_collision_mask: int = 1

@export_group("Components")
@export var health: HealthComponent
@export var stamina: StaminaComponent
@export var combat: CombatComponent
@export var locomotion: LocomotionComponent
## Optional: only characters that path-find need it (AI for now).
@export var navigation: NavigationComponent
## Optional: only characters that need to know who they see.
@export var perception: PerceptionComponent

## Normalized direction the character is looking at.
## Written only by the locomotion component, read by everyone else.
var facing: Vector2 = Vector2.RIGHT

var _controller: CharacterController = null


func _ready() -> void:
	# Top-down: no gravity, no floor. The default (grounded) mode is for platformers.
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	if stats == null:
		push_error("Character '%s' has no CharacterStats assigned." % name)

	# Components first: controllers may use them in their own setup.
	if health == null:
		push_error("Character '%s' has no HealthComponent assigned." % name)
	else:
		health.setup(self)
		health.died.connect(_on_health_died)
	if stamina == null:
		push_error("Character '%s' has no StaminaComponent assigned." % name)
	else:
		stamina.setup(self)
	if combat == null:
		push_error("Character '%s' has no CombatComponent assigned." % name)
	else:
		combat.setup(self)
	if locomotion == null:
		push_error("Character '%s' has no LocomotionComponent assigned." % name)
	else:
		locomotion.setup(self)
	if navigation != null:
		navigation.setup(self)
	if perception != null:
		perception.setup(self)

	# A controller set from code before _ready() wins over the editor one.
	if _controller == null and initial_controller != null:
		_attach_controller(initial_controller)
	if _controller == null:
		push_warning(("Character '%s' has no controller: assign initial_controller "
				+ "or call set_controller() before adding it to the tree.") % name)
	else:
		_controller.setup(self)

	GameState.register_character(self, team_id)


func _physics_process(delta: float) -> void:
	if not is_alive():
		_tick_corpse(delta)
		return
	if perception != null:
		perception.tick(delta)
	if navigation != null:
		navigation.tick(delta)
	if _controller != null and _controller.enabled:
		_controller.tick(delta)
	if locomotion != null:
		locomotion.tick(delta)
	if combat != null:
		combat.tick(delta)
	if stamina != null:
		stamina.tick(delta)


# === Queries ===

## A character without a HealthComponent counts as alive: it cannot be hurt.
func is_alive() -> bool:
	return health == null or health.is_alive()


# === Actions ===
# High-level actions coordinate several components, so the player and the AI
# go through the same rules instead of each re-implementing them.

## Starts the current attack if the character is ready and can pay for it.
## Returns true if the attack started.
func try_attack() -> bool:
	if not is_alive() or combat == null or stamina == null:
		return false
	# Check readiness first so stamina is never spent on an attack that cannot start.
	if not combat.is_ready():
		return false
	var attack := combat.attack
	if not stamina.try_spend(attack.stamina_cost):
		return false
	if attack.stamina_max_cost > 0.0:
		stamina.reduce_max(attack.stamina_max_cost)
	return combat.start_attack()


## Entry point for every hit landing on this character.
## Hits on a corpse are ignored.
func receive_hit(hit: HitData) -> void:
	if not is_alive():
		return
	# Max stamina is worn down by every hit, blocked or not.
	if stamina != null and hit.stamina_max_damage > 0.0:
		stamina.reduce_max(hit.stamina_max_damage)
	if health != null:
		health.take_damage(hit)


# === Controller ===

func get_controller() -> CharacterController:
	return _controller


## Replaces the current controller, e.g. to hand the captain over to the AI
## or to possess another fighter. The old controller is freed.
## Safe to call before the character enters the tree (spawners do this).
func set_controller(new_controller: CharacterController) -> void:
	if new_controller == _controller:
		return
	if _controller != null:
		if is_node_ready():
			_controller.teardown()
		_controller.queue_free()
	_controller = null
	if new_controller != null:
		_attach_controller(new_controller)
		# Before _ready() the character is not set up yet; _ready() calls setup().
		if is_node_ready():
			_controller.setup(self)
	controller_changed.emit(_controller)


# === Signal handlers ===

func _on_health_died() -> void:
	_die()


# === Private ===

## What death means for the body. The node stays in the scene as a corpse:
## it no longer thinks or acts, and others pass through it, but it still has
## physics, so it can slide to a stop and later be pushed around.
func _die() -> void:
	if combat != null:
		combat.cancel()
	if navigation != null:
		navigation.deactivate()
	if _controller != null:
		# Disabling also releases the controller's movement and aim intent.
		_controller.enabled = false
	if locomotion != null:
		# No velocity reset: a character that dies running slides to a stop.
		locomotion.stop()
	# Deferred: death can happen in the middle of another character's physics
	# query (its strike), and collision should not change under that query.
	set_deferred(&"collision_layer", 0)
	set_deferred(&"collision_mask", corpse_collision_mask)
	EventBus.character_died.emit(self)


## A corpse only moves: friction brings it to rest, walls still stop it.
## Knockback later = give the corpse a velocity; this keeps it working.
func _tick_corpse(delta: float) -> void:
	if locomotion != null:
		locomotion.tick(delta)


func _attach_controller(controller: CharacterController) -> void:
	var parent := controller.get_parent()
	if parent == null:
		add_child(controller)
	elif parent != self:
		controller.reparent(self)
	_controller = controller
