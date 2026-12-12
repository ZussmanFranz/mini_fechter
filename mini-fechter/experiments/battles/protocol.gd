extends RefCounted
## Chapter 7. A is the factor under test; side is physical, not a team label.
## These explicit presets can be changed without touching the game or RNG.

const TOTAL := 305
const TIMEOUT_SECONDS := 60
const HZ := 60
const SEED_BASE := 2026121200

# Working contrasts for experiments 1 and 2, symmetric about the 1.0 default.
# Experiment 3 is defined independently by the chapter's sweep equation.
const BRAVE := Vector3(1.8, 0.2, 1.0) # aggression, fear, loyalty
const COWARDLY := Vector3(0.2, 1.8, 1.0)
const LOYAL := Vector3(1.0, 1.0, 1.8)
const DISOBEDIENT := Vector3(1.0, 1.0, 0.2)

const HEADER := "experiment,step,trial,seed,side_a," \
		+ "aggression_a,fear_a,loyalty_a,aggression_b,fear_b,loyalty_b," \
		+ "winner,duration_s,alive_a,alive_b,hp_pct_a,hp_pct_b," \
		+ "plans_a,plans_b,survive_plans_a,survive_plans_b," \
		+ "alive_ticks_a,alive_ticks_b,survive_ticks_a,survive_ticks_b," \
		+ "leaders_a,leaders_b,leaders_alive_a,leaders_alive_b," \
		+ "escort_distance_sum_a,escort_distance_sum_b,escort_samples_a,escort_samples_b"

var experiment: String
var step := 0
var trial: int
var battle_seed: int
var a_on_left: bool
var profile_a: Vector3
var profile_b: Vector3


func _init(index: int) -> void:
	assert(index >= 0 and index < TOTAL)
	battle_seed = SEED_BASE + index
	a_on_left = index % 2 == 0
	if index < 100:
		experiment = "bravery"
		trial = index + 1
		profile_a = BRAVE
		profile_b = COWARDLY
	elif index < 200:
		experiment = "loyalty"
		trial = index - 99
		profile_a = LOYAL
		profile_b = DISOBEDIENT
	else:
		experiment = "sensitivity"
		step = floori((index - 200) / 5.0)
		trial = (index - 200) % 5 + 1
		profile_a = Vector3(1.0 + 0.04 * step, 1.0 - 0.04 * step, 1.0)
		profile_b = Vector3.ONE


func config(for_a: bool) -> BandConfig:
	var profile := profile_a if for_a else profile_b
	var band := BandConfig.new()
	band.promote_leader_to_captain = false
	band.form_squads = experiment == "loyalty"
	band.squad_size = 3
	band.stat_overrides = {
		&"aggression": profile.x, &"fear": profile.y, &"loyalty": profile.z,
	}
	return band


func fields() -> PackedStringArray:
	return PackedStringArray([
		experiment, str(step), str(trial), str(battle_seed), "left" if a_on_left else "right",
		"%.2f" % profile_a.x, "%.2f" % profile_a.y, "%.2f" % profile_a.z,
		"%.2f" % profile_b.x, "%.2f" % profile_b.y, "%.2f" % profile_b.z,
	])


static func outcome(alive_a: int, alive_b: int, deadline: bool) -> String:
	# Evaluate elimination first, including on the very last tick.
	if alive_a == 0:
		return "draw" if alive_b == 0 else "b"
	if alive_b == 0:
		return "a"
	return "timeout" if deadline else ""
