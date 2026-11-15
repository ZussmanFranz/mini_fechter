class_name Facts
extends RefCounted
## Every world-state fact the AI uses, in one place, so a typo is an error
## instead of a silent "fact never matches".
##
## Facts are simple values (bool for now). Who and where the target is lives
## in AgentBlackboard; facts only say what is true about it.
## Who writes each fact:
## - TargetSensor: HAS_TARGET, TARGET_DEAD;
## - CombatSensor: TARGET_IN_REACH, TARGET_OPEN, GUARDING;
## - DangerSensor: IN_DANGER.

## A living enemy is chosen as the target (seen or remembered).
const HAS_TARGET := &"has_target"
## The target is seen and within this character's attack reach.
const TARGET_IN_REACH := &"target_in_reach"
## A hit on the target would land: it is recovering, stunned, not guarding,
## I am outside its guard arc, or it lacks the stamina to block my hit.
const TARGET_OPEN := &"target_open"
## The target is dead. Sensors always report false (a dead target is dropped);
## only Attack's effect makes it true, in the planner's imagination.
const TARGET_DEAD := &"target_dead"
## This character's guard is up.
const GUARDING := &"guarding"
## Risk is above the danger threshold (see DangerSensor).
const IN_DANGER := &"in_danger"

## All facts, e.g. for the debug overlay.
const ALL: Array[StringName] = [
	HAS_TARGET,
	TARGET_IN_REACH,
	TARGET_OPEN,
	TARGET_DEAD,
	GUARDING,
	IN_DANGER,
]
