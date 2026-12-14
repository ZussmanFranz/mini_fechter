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
## controller (what do I want) -> guard (raise/hold/lower) -> locomotion and
## combat (do it) -> stamina (regenerate after this frame's spending).
##
## Two ways to give a character a controller:
## - In the editor: add a controller node as a child and drag it into
##   initial_controller.
## - From code (spawners, generators): call set_controller() BEFORE adding the
##   character to the scene tree.

signal controller_changed(new_controller: CharacterController)
## A hit landed on this character, whatever its result. Emitted before health
## changes, so `damaged`/`died` always come after it.
signal hit_received(hit: HitData, outcome: HitOutcome)

@export var stats: CharacterStats
@export var team_id: int = 0
@export var color_index: int = 0
## True for a band's captain (player captain or enemy band leader).
@export var is_captain: bool = false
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
## Optional: communication with allies.
@export var comms: CommsComponent

## Normalized direction the character is looking at.
## Written only by the locomotion component, read by everyone else.
var facing: Vector2 = Vector2.RIGHT

var _controller: CharacterController = null
## Whether the controller wants the guard up. The guard follows it when it can.
var _wants_guard: bool = false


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
		perception.character_spotted.connect(_on_perception_character_spotted)
	if comms != null:
		comms.setup(self)
		comms.message_received.connect(_on_comms_message_received)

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
	if comms != null:
		comms.tick(delta)
	if navigation != null:
		navigation.tick(delta)
	if _controller != null and _controller.enabled:
		_controller.tick(delta)
	_update_guard()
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


## Whether a hit from attacker_position would meet this character's raised
## guard. Stamina is not considered: a guard that meets a hit may still break.
func can_block_from(attacker_position: Vector2) -> bool:
	if combat == null or stats == null or not combat.is_guarding():
		return false
	return CombatComponent.is_in_guard_arc(
			facing, attacker_position - global_position, stats.guard_arc)


# === Actions ===
# High-level actions coordinate several components, so the player and the AI
# go through the same rules instead of each re-implementing them.

## Starts the current attack if the character can swing and can pay for it.
## Attacking out of the guard drops it and adds guard_exit_time to windup;
## failing the stamina check keeps the guard intact.
func try_attack() -> bool:
	if not is_alive() or combat == null or stamina == null:
		return false
	if not combat.can_start_attack():
		return false
	var attack := combat.attack
	if not stamina.try_spend(attack.stamina_cost):
		return false
	if attack.stamina_max_cost > 0.0:
		stamina.reduce_max(attack.stamina_max_cost)
	return combat.start_attack()


## Wish to hold the guard up (true) or down (false). Kept until changed, like
## movement intent. The guard rises only when the character can raise it:
## not attacking, not exiting guard, not stunned, not exhausted.
func set_guarding(value: bool) -> void:
	_wants_guard = value


## Entry point for every hit landing on this character. The rules live in
## CombatComponent.resolve_hit(); this only applies the outcome.
## Returns the outcome, or null if the hit was ignored (corpse).
func receive_hit(hit: HitData) -> HitOutcome:
	if not is_alive():
		return null
	var is_guarding := combat != null and combat.is_guarding()
	var stamina_left := stamina.pool.get_current() if stamina != null else 0.0
	var outcome := CombatComponent.resolve_hit(hit, is_guarding, facing, stamina_left, stats)

	if stamina != null:
		if outcome.stamina_damage > 0.0:
			stamina.drain(outcome.stamina_damage)
		if outcome.stamina_max_damage > 0.0:
			stamina.reduce_max(outcome.stamina_max_damage)
	velocity += outcome.knockback
	if combat != null and outcome.result == HitOutcome.Result.GUARD_BROKEN:
		combat.stun(outcome.stun)
	hit_received.emit(hit, outcome)
	if health != null and outcome.health_damage > 0.0:
		health.take_damage(hit, outcome.health_damage)
	if is_alive() and (outcome.result == HitOutcome.Result.HIT
			or outcome.result == HitOutcome.Result.GUARD_BROKEN):
		call_for_help(hit.source)
	return outcome

## Entry point for a voice message from an ally.
func receive_comms(message: CommsMessage) -> bool:
	if not is_alive() or comms == null:
		return false
	return comms.receive_message(message)


## Shouts for help to nearby allies, optionally naming the threat.
func call_for_help(threat: Character = null) -> void:
	if is_alive() and comms != null:
		comms.broadcast_help_needed(threat)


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
	

func _on_perception_character_spotted(other: Character) -> void:
	if comms != null and GameState.are_enemies(team_id, other.team_id):
		comms.broadcast_enemy_spotted(other)


func _on_comms_message_received(message: CommsMessage) -> void:
	if perception == null:
		return
	var subject := message.subject
	if subject != null and is_instance_valid(subject) and subject.is_alive() \
			and GameState.are_enemies(team_id, subject.team_id):
		perception.report_character(subject, message.position, message.age)


# === Private ===

## What death means for the body. The node stays in the scene as a corpse:
## it no longer thinks or acts, and others pass through it, but it still has
## physics, so it can slide to a stop and later be pushed around.
func _die() -> void:
	if combat != null:
		combat.cancel()
	if navigation != null:
		navigation.deactivate()
	if perception != null:
		perception.deactivate()
	_wants_guard = false
	if _controller != null:
		# Disabling also releases the controller's movement and aim intent.
		_controller.enabled = false
	if locomotion != null:
		# No velocity reset: a character that dies running slides to a stop.
		locomotion.stop()
	if comms != null:
		comms.clear()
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


## Raises, holds or lowers the guard according to _wants_guard, and applies
## its penalties: slower stamina regeneration and slower movement.
func _update_guard() -> void:
	if combat == null or stats == null:
		return
	var can_hold := stamina == null or not stamina.is_exhausted()
	if _wants_guard and can_hold:
		# Fails quietly while attacking, exiting guard or stunned; retried next frame.
		combat.start_guard()
	else:
		combat.stop_guard()

	var guarding := combat.is_guarding()
	if stamina != null:
		stamina.regen_multiplier = stats.guard_stamina_regen_multiplier if guarding else 1.0
	if locomotion != null:
		locomotion.speed_multiplier = stats.guard_move_multiplier if guarding else 1.0


func _attach_controller(controller: CharacterController) -> void:
	var parent := controller.get_parent()
	if parent == null:
		add_child(controller)
	elif parent != self:
		controller.reparent(self)
	_controller = controller
