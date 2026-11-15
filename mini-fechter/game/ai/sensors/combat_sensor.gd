class_name CombatSensor
extends AgentSensor
## Facts about the fight with the current target: TARGET_IN_REACH, TARGET_OPEN,
## GUARDING. Runs after TargetSensor and reads the target it chose.
##
## A target that is only remembered is never in reach and never open: there is
## nothing to hit at a remembered spot, and its state is unknown.


func sense(agent: GoapAgent, world: WorldState) -> void:
	var me := agent.character
	var blackboard := agent.blackboard
	var target := blackboard.target
	var in_reach := false
	var open := false
	if me != null and target != null and blackboard.target_visible:
		in_reach = is_in_reach(me, target)
		open = is_open_to(me, target)
	world.set_fact(Facts.TARGET_IN_REACH, in_reach)
	world.set_fact(Facts.TARGET_OPEN, open)
	world.set_fact(Facts.GUARDING, me != null and me.combat != null and me.combat.is_guarding())


# === Rules (shared with actions and other sensors) ===

## Whether target is close enough for my current attack.
## Center to center, so slightly stricter than the attack's real query,
## which also catches bodies whose edge is in reach.
static func is_in_reach(me: Character, target: Character) -> bool:
	if me.combat == null or me.combat.attack == null:
		return false
	return me.global_position.distance_to(target.global_position) <= me.combat.attack.reach


## Whether my next hit would land on target, judged by what I see of it now.
static func is_open_to(me: Character, target: Character) -> bool:
	if target.combat == null:
		return true
	var block_damage := 0.0
	if me.combat != null and me.combat.attack != null:
		block_damage = me.combat.attack.block_stamina_damage
	# Mirrors Character.receive_hit(): no stamina component means nothing to block with.
	var stamina_left: float = target.stamina.pool.get_current() if target.stamina != null else 0.0
	return is_target_open(target.combat.get_state(),
			target.can_block_from(me.global_position), stamina_left, block_damage)


## The rule behind TARGET_OPEN. A target is open when it is recovering or
## stunned, when its guard does not cover me (not raised, or I am outside its
## arc), or when it lacks the stamina to block my hit (the guard would break).
static func is_target_open(target_state: CombatComponent.State, blocks_me: bool,
		target_stamina: float, my_block_stamina_damage: float) -> bool:
	if target_state == CombatComponent.State.RECOVERY \
			or target_state == CombatComponent.State.STUNNED:
		return true
	if not blocks_me:
		return true
	return target_stamina < my_block_stamina_damage
