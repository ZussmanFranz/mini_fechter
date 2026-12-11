class_name Facts
extends RefCounted
## Every world-state fact the AI uses, in one place, so a typo is an error
## instead of a silent "fact never matches".
##
## Facts are simple values (bool for now). Who and where the target is lives
## in AgentBlackboard; facts only say what is true about it.
## Who writes each fact:
## - TargetSensor: HAS_TARGET, TARGET_DEAD;
## - CombatSensor: TARGET_IN_REACH, TARGET_ATTACKABLE, GUARDING;
## - DangerSensor: IN_DANGER;
## - PatrolSensor: PATROLLED.

## A living enemy is chosen as the target (seen or remembered).
const HAS_TARGET := &"has_target"
## The target is seen and within this character's attack reach.
const TARGET_IN_REACH := &"target_in_reach"
## I can and am willing to strike the target: I can afford the swing, and the
## target is either open or I have the courage and stamina to press its guard.
const TARGET_ATTACKABLE := &"target_attackable"
## The target is dead. Sensors always report false (a dead target is dropped);
## only Attack's effect makes it true, in the planner's imagination.
const TARGET_DEAD := &"target_dead"
## This character's guard is up.
const GUARDING := &"guarding"
## Risk is above the danger threshold (see DangerSensor).
const IN_DANGER := &"in_danger"
## The band's next patrol node has been checked. PatrolSensor always writes
## false; only PatrolAction's effect makes it true, inside the planner.
const PATROLLED := &"patrolled"

## All facts, e.g. for the debug overlay.
const ALL: Array[StringName] = [
	HAS_TARGET,
	TARGET_IN_REACH,
	TARGET_ATTACKABLE,
	TARGET_DEAD,
	GUARDING,
	IN_DANGER,
	PATROLLED,
]
