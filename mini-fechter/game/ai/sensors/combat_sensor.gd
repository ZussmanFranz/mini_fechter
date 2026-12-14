class_name CombatSensor
extends AgentSensor
## Facts about the fight with the current target: TARGET_IN_REACH,
## TARGET_ATTACKABLE, GUARDING. Runs after TargetSensor and reads the target it chose.
##
## A target that is only remembered is never in reach and never attackable:
## there is nothing to hit at a remembered spot, and its state is unknown.


func sense(agent: GoapAgent, world: WorldState) -> void:
	var me := agent.character
	var blackboard := agent.blackboard
	var target := blackboard.target
	var in_reach := false
	var attackable := false
	if me != null and target != null:
		if blackboard.target_visible:
			in_reach = is_in_reach(me, target)
			attackable = is_attackable_to(me, target, agent.tuning)
		else:
			# Positive estimation for target from memory
			attackable = true
	world.set_fact(Facts.TARGET_IN_REACH, in_reach)
	world.set_fact(Facts.TARGET_ATTACKABLE, attackable)
	world.set_fact(Facts.GUARDING, me != null and me.combat != null and me.combat.is_guarding())


# === Rules (shared with actions and other sensors) ===

## Whether target is close enough for my current attack.
## Center to center, so slightly stricter than the attack's real query,
## which also catches bodies whose edge is in reach.
static func is_in_reach(me: Character, target: Character) -> bool:
	if me.combat == null or me.combat.attack == null:
		return false
	return me.global_position.distance_to(target.global_position) <= me.combat.attack.reach


## Whether my next hit would land cleanly on target, judged by what I see now.
## Used by TargetSensor to prefer open targets even for brave fighters.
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


## Whether I can and am willing to strike target right now: I have enough
## stamina for the swing, and target is either open or I have enough courage
## and stamina advantage to press into its guard.
static func is_attackable_to(me: Character, target: Character, tuning: AgentTuning) -> bool:
	if me.combat == null or me.combat.attack == null or me.stamina == null:
		return false
	var my_stamina := me.stamina.pool.get_current()
	var attack_cost := me.combat.attack.stamina_cost
	var target_stamina: float = target.stamina.pool.get_current() if target.stamina != null else 0.0
	var courage: float = me.stats.get_courage() if me.stats != null else 1.0
	return is_target_attackable(is_open_to(me, target), my_stamina, attack_cost,
			target_stamina, courage, tuning.press_stamina_ratio)


## Pure rule for openness: recovering, stunned, guard does not cover me, or not
## enough stamina to block my hit (guard would break).
static func is_target_open(target_state: CombatComponent.State, blocks_me: bool,
		target_stamina: float, my_block_stamina_damage: float) -> bool:
	if target_state == CombatComponent.State.RECOVERY \
			or target_state == CombatComponent.State.STUNNED:
		return true
	if not blocks_me:
		return true
	return target_stamina < my_block_stamina_damage


## Pure rule for TARGET_ATTACKABLE: must afford the swing; then either the
## target is open, or my_stamina >= target_stamina * press_ratio / courage.
static func is_target_attackable(target_open: bool, my_stamina: float,
		my_attack_cost: float, target_stamina: float, my_courage: float,
		press_ratio: float) -> bool:
	if my_stamina < my_attack_cost:
		return false
	if target_open:
		return true
	var effective_courage := maxf(my_courage, 0.05)
	return my_stamina >= target_stamina * press_ratio / effective_courage
