class_name AgentTuning
extends Resource
## Numbers that tune how the AI thinks. One shared .tres for now; personal
## differences (aggression, fear) live in CharacterStats instead.
## Shared .tres files are read-only at runtime.


@export_group("Thinking")
## Seconds between thinks. Each agent starts at a random point of the interval,
## so a crowd does not think in the same frame.
@export_range(0.05, 2.0, 0.05, "suffix:s") var think_interval: float = 0.2
## Added to the priority of the goal being pursued, so two goals of almost equal
## priority do not take turns every think.
@export_range(0.0, 10.0, 0.05) var current_goal_bonus: float = 0.5
## Replans kept in the agent's log for the debug overlay.
@export_range(1, 100, 1) var replan_log_size: int = 20


@export_group("Target")
## Added to the distance of an enemy that is only remembered, not seen:
## a seen enemy a bit farther away is preferred.
@export_range(0.0, 1000.0, 1.0, "suffix:px") var unseen_target_penalty: float = 150.0
## Taken off the distance of an enemy that is open to a hit right now.
@export_range(0.0, 1000.0, 1.0, "suffix:px") var open_target_bonus: float = 60.0
## The current target is kept unless another one scores better by this much,
## so the agent does not flip between two enemies at similar distances.
@export_range(0.0, 1000.0, 1.0, "suffix:px") var target_switch_margin: float = 80.0


@export_group("Danger")
## Seen enemies closer than this count as immediate threats.
@export_range(0.0, 1000.0, 1.0, "suffix:px") var threat_range: float = 120.0
## Seen allies closer than this count as support.
@export_range(0.0, 1000.0, 1.0, "suffix:px") var ally_range: float = 150.0
## Risk added by one close threat inside my guard arc.
@export_range(0.0, 1.0, 0.01) var risk_per_threat: float = 0.20
## A close threat outside my guard arc counts as this many threats in front of me.
@export_range(1.0, 5.0, 0.1) var flank_threat_multiplier: float = 2.0
## A seen enemy beyond threat_range counts as this many front threats.
@export_range(0.0, 1.0, 0.05) var distant_threat_multiplier: float = 0.5
## Each ally nearby cancels this many threats (never below zero threats).
@export_range(0.0, 5.0, 0.1) var ally_relief: float = 0.5
## Risk added when one more hit would kill (scaled down at 2-3 hits, 0 at 4+).
@export_range(0.0, 1.0, 0.01) var wound_risk: float = 0.50
## Fraction of own wound_risk cancelled when visible enemies are equally
## fragile (1 hit from death), so mutual-wound duels commit instead of dancing.
@export_range(0.0, 1.0, 0.05) var mutual_wound_relief: float = 0.75
## Direct risk reduction when all visible enemies together are near death
## (scaled by enemy fragility 0..1).
@export_range(0.0, 0.5, 0.05) var enemy_weakness_relief: float = 0.15
## Risk added at zero stamina (less with more stamina): no stamina, no guard.
@export_range(0.0, 1.0, 0.01) var exhaustion_risk: float = 0.25
## Risk at which IN_DANGER switches from false to true.
@export_range(0.0, 1.0, 0.01) var danger_enter_threshold: float = 0.60
## Risk below which IN_DANGER switches back to false (hysteresis).
@export_range(0.0, 1.0, 0.01) var danger_exit_threshold: float = 0.40
## Temporary risk spike added on taking a clean hit.
@export_range(0.0, 1.0, 0.01) var hit_shock_amount: float = 0.35
## Temporary risk spike added when the guard is broken.
@export_range(0.0, 1.0, 0.01) var guard_break_shock: float = 0.45
## Upper cap for stacked hit_shock.
@export_range(0.0, 1.0, 0.01) var hit_shock_max: float = 0.60
## How fast hit_shock decays per second at courage 1.0 (multiplied by courage).
@export_range(0.01, 2.0, 0.01, "suffix:/s") var hit_shock_decay: float = 0.20


@export_group("Approach")
## Farther than this many attack reaches, the agent walks straight at the target
## and faces where it goes; closer, it picks its side and faces the target.
@export_range(1.0, 10.0, 0.1) var approach_far_reaches: float = 2.0
## Inside the target's guard arc, a target whose facing is within this angle of
## me counts as facing me: I approach from the front instead of flanking.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees", "suffix:°") var facing_tolerance: float = deg_to_rad(20.0)
## How far past the edge of the target's guard arc the flank point lies.
## 15° with a 120° guard puts it 75° from where the target looks.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees", "suffix:°") var flank_margin: float = deg_to_rad(15.0)
## Distance of the flank point from the target, in attack reaches. Below 1 so
## the point is safely within reach.
@export_range(0.1, 1.0, 0.05) var approach_stand_factor: float = 0.85
## Seconds between recomputing where to go while the target moves.
@export_range(0.05, 2.0, 0.05, "suffix:s") var repath_interval: float = 0.3
## Cost of Approach per pixel to the target, on top of its base cost of 1.
@export_range(0.0, 1.0, 0.001) var approach_cost_per_px: float = 0.01
## Seconds without progress toward a remembered spot (e.g. blocked by allies
## already standing on it) before giving up the stale trail.
@export_range(0.1, 5.0, 0.1, "suffix:s") var memory_stall_timeout: float = 0.6
## Within this distance of a remembered spot, with clear line of sight to it,
## circling around allies without getting closer counts as stalled too.
@export_range(20.0, 200.0, 4.0, "suffix:px") var memory_check_radius: float = 64.0


@export_group("Attack")
## Cost of one swing.
@export_range(0.0, 10.0, 0.05) var attack_cost: float = 1.0
## Facing may differ from the direction to the target by this much and still swing.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees", "suffix:°") var aim_tolerance: float = deg_to_rad(20.0)
## How long to wait for the turn before the swing before giving up.
@export_range(0.05, 5.0, 0.05, "suffix:s") var aim_timeout: float = 0.5
## Stamina multiplier needed to press into a target's guard at courage 1.0:
## my_stamina >= target_stamina * press_stamina_ratio / courage.
@export_range(0.1, 3.0, 0.05) var press_stamina_ratio: float = 1.0


@export_group("Wait")
## Cost of waiting at safe spacing for an opening or stamina advantage.
@export_range(0.0, 10.0, 0.05) var wait_cost: float = 1.5
## Desired spacing from the target while waiting, in multiples of attack reach.
@export_range(1.1, 4.0, 0.05) var wait_distance_factor: float = 1.6
## How long to wait before reconsidering the situation.
@export_range(0.5, 20.0, 0.5, "suffix:s") var wait_timeout: float = 4.0


@export_group("Guard")
## Base cost of holding the guard at full stamina against one frontal threat.
@export_range(0.0, 10.0, 0.05) var guard_cost: float = 1.6
## Extra cost added linearly as stamina drops toward zero.
@export_range(0.0, 10.0, 0.05) var guard_low_stamina_cost: float = 2.5
## Extra cost when at least one threat stands outside my guard arc.
@export_range(0.0, 10.0, 0.05) var guard_flank_cost: float = 1.5
## Extra cost when facing more than one threat (retreating beats turtling).
@export_range(0.0, 10.0, 0.05) var guard_outnumbered_cost: float = 1.2
## Extra cost when one clean hit would kill (wounded fighters prefer retreat).
@export_range(0.0, 10.0, 0.05) var guard_critical_wound_cost: float = 1.5
## Below this stamina the guard would break on the first blocked hit: do not raise it.
@export_range(0.0, 500.0, 1.0) var guard_min_stamina: float = 25.0
## How long to hold the guard before reconsidering the situation.
@export_range(0.5, 20.0, 0.5, "suffix:s") var guard_timeout: float = 2.5
## Pause after a guard times out before raising it again. Breaks eternal-block
## stalemates by forcing the fighter to retreat or attack.
@export_range(0.0, 10.0, 0.1, "suffix:s") var guard_timeout_cooldown: float = 1.5


@export_group("Retreat")
## How far back to step.
@export_range(20.0, 500.0, 5.0, "suffix:px") var retreat_distance: float = 120.0
## A retreat point must be this much farther from the nearest threat than now.
@export_range(0.0, 500.0, 5.0, "suffix:px") var retreat_min_gain: float = 60.0
## Longest allowed path as a multiple of the straight retreat distance.
@export_range(1.0, 5.0, 0.05) var retreat_max_detour: float = 1.5
## How many pixels closer to a threat a retreat path may dip (e.g. around a wall
## corner) and still count as safe.
@export_range(0.0, 60.0, 1.0, "suffix:px") var retreat_path_tolerance: float = 12.0
## Deviations tried from the away direction, in both directions, in radians.
@export var retreat_angles: Array[float] = [
	deg_to_rad(30.0),
	deg_to_rad(60.0),
	deg_to_rad(90.0),
]
## Cost added per pixel of the retreat path.
@export_range(0.0, 1.0, 0.001) var retreat_cost_per_px: float = 0.01
## Fail if the retreat point is not reached in this long.
@export_range(0.5, 20.0, 0.5, "suffix:s") var retreat_timeout: float = 3.0
## Fail early if physically wedged while retreating (e.g. pinned against a
## wall or allies) so the agent can raise guard or try another direction.
@export_range(0.1, 5.0, 0.1, "suffix:s") var retreat_stall_timeout: float = 0.6


@export_group("Patrol")
## Cost of patrolling one street node.
@export_range(0.0, 10.0, 0.05) var patrol_cost: float = 1.0
## Upper cap on node staleness in seconds (unvisited nodes use this value).
@export_range(5.0, 300.0, 5.0, "suffix:s") var patrol_max_staleness: float = 60.0
## Score added per second of staleness.
@export_range(0.0, 10.0, 0.1) var patrol_staleness_weight: float = 1.0
## Score subtracted per pixel of distance to a candidate node.
@export_range(0.0, 1.0, 0.005) var patrol_distance_penalty: float = 0.04
## Score bonus for plazas (important hubs to check).
@export_range(0.0, 50.0, 0.5) var patrol_square_bonus: float = 6.0
## Score bonus for street crossings.
@export_range(0.0, 50.0, 0.5) var patrol_crossing_bonus: float = 2.0
## Random score spread added when picking a patrol node so fighters split
## naturally at forks instead of marching in a single file.
@export_range(0.0, 50.0, 0.5) var patrol_score_jitter: float = 12.0
## Graph nodes within this distance of a fighter are marked freshly visited.
@export_range(10.0, 300.0, 5.0, "suffix:px") var patrol_visit_radius: float = 80.0
## Within this distance of the target node counts as arrived.
@export_range(10.0, 200.0, 5.0, "suffix:px") var patrol_arrival_radius: float = 40.0
## Seconds without physical movement while patrolling before giving up the node.
@export_range(0.2, 10.0, 0.1, "suffix:s") var patrol_stall_timeout: float = 1.5


@export_group("Orders")
## Cost of moving to an order station or holding station.
@export_range(0.0, 10.0, 0.05) var order_action_cost: float = 1.0
## Default radius around a HOLD point considered "on station".
@export_range(20.0, 300.0, 5.0, "suffix:px") var order_hold_radius: float = 80.0
## Distance from a HOLD point where returning to station reaches full priority.
@export_range(80.0, 600.0, 10.0, "suffix:px") var order_hold_leash_radius: float = 200.0
## Enemies within this distance of a HOLD point count as threatening the post.
@export_range(60.0, 400.0, 10.0, "suffix:px") var order_hold_protect_radius: float = 170.0
## Default arrival radius for an ATTACK area order.
@export_range(20.0, 300.0, 5.0, "suffix:px") var order_attack_radius: float = 70.0
## Distance over which AttackOrder priority ramps from base to far priority.
@export_range(80.0, 800.0, 10.0, "suffix:px") var order_attack_leash_radius: float = 350.0
## Within this distance, clear line of sight to an empty ATTACK point counts as checked.
@export_range(40.0, 400.0, 10.0, "suffix:px") var order_clear_sight_radius: float = 180.0
## Lateral distance from the VIP at which escort flank slots sit.
@export_range(30.0, 160.0, 4.0, "suffix:px") var order_escort_flank_distance: float = 62.0
## Radius around an escort's own flank slot considered "in formation".
@export_range(20.0, 150.0, 5.0, "suffix:px") var order_escort_slot_radius: float = 42.0
## Escort stops stepping closer once inside this distance of its flank slot.
@export_range(10.0, 100.0, 5.0, "suffix:px") var order_escort_stop_radius: float = 22.0
## Seconds ahead of VIP's velocity used to project escort slots while moving.
@export_range(0.0, 1.5, 0.05, "suffix:s") var order_escort_lead_time: float = 0.45
## Maximum forward lead projection distance for escort slots.
@export_range(0.0, 150.0, 5.0, "suffix:px") var order_escort_max_lead: float = 65.0
## Distance from the VIP where escort return priority reaches full strength.
@export_range(80.0, 500.0, 10.0, "suffix:px") var order_escort_leash_radius: float = 160.0
## Enemies within this distance of the VIP count as threatening the VIP.
@export_range(60.0, 400.0, 10.0, "suffix:px") var order_escort_protect_radius: float = 150.0
## Target-selection score bonus for enemies threatening the guarded VIP or post.
@export_range(0.0, 600.0, 10.0) var order_protect_target_bonus: float = 320.0
## Target-selection score bonus for the specific enemy designated by AttackOrder.
@export_range(0.0, 1000.0, 20.0) var order_attack_target_bonus: float = 600.0
## KillGoal priority bonus when hunting an AttackOrder's target or area (scaled by loyalty).
@export_range(0.0, 2.0, 0.05) var order_attack_kill_bonus: float = 0.55
## Extra margin outside an order's radius where stalling behind allies settles
## the fighter on the perimeter instead of endlessly pushing teammates.
@export_range(16.0, 200.0, 4.0, "suffix:px") var order_crowd_margin: float = 64.0
## Seconds of physical stall before an order movement yields or fails.
@export_range(0.2, 5.0, 0.1, "suffix:s") var order_stall_timeout: float = 0.8
## Base priority of holding a position when on station (scaled by loyalty).
@export_range(0.0, 3.0, 0.05) var order_hold_priority: float = 0.85
## Priority of returning to a HOLD point at order_hold_leash_radius (scaled by loyalty).
@export_range(0.0, 3.0, 0.05) var order_hold_return_priority: float = 1.65
## Base priority of advancing toward an ATTACK objective when near (scaled by loyalty).
@export_range(0.0, 3.0, 0.05) var order_attack_priority: float = 1.15
## Priority of advancing toward a distant ATTACK objective (scaled by loyalty).
@export_range(0.0, 3.0, 0.05) var order_attack_far_priority: float = 1.45
## Base priority of escorting when in formation (scaled by loyalty).
@export_range(0.0, 3.0, 0.05) var order_escort_priority: float = 0.85
## Priority of catching up to the VIP at order_escort_leash_radius (scaled by loyalty).
@export_range(0.0, 3.0, 0.05) var order_escort_catchup_priority: float = 1.65


@export_group("Goals")
## How strong fear counts against risk in the Survive goal: fear × risk × this.
@export_range(0.0, 10.0, 0.1) var survive_weight: float = 2.0
## Priority of patrolling streets when there is no order or fight.
@export_range(0.0, 1.0, 0.05) var patrol_priority: float = 0.3
## Priority of "do nothing". Lowest, so any actionable goal wins.
@export_range(0.0, 1.0, 0.05) var idle_priority: float = 0.1
## Distance within which an enemy threatens an ordered fighter directly,
## boosting KillGoal priority so self-defense competes with order leash pull.
@export_range(30.0, 250.0, 5.0, "suffix:px") var kill_self_defense_radius: float = 120.0
## Maximum priority bonus added to KillGoal at point-blank range under an order.
@export_range(0.0, 2.0, 0.05) var kill_self_defense_bonus: float = 1.35
## Priority bonus added to KillGoal when the visible target is near death
## (scaled by target fragility 0..1), driving wounded duels to a decisive end.
@export_range(0.0, 2.0, 0.05) var kill_finisher_bonus: float = 0.7
## Maximum fraction by which a wounded fighter's KillGoal drops when a healthier
## target is beyond threat_range, preventing ping-pong re-engagement.
@export_range(0.0, 1.0, 0.05) var kill_wounded_distance_penalty: float = 0.75
