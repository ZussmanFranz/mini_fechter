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
## Seen enemies closer than this count as threats.
@export_range(0.0, 1000.0, 1.0, "suffix:px") var threat_range: float = 120.0
## Seen allies closer than this count as support.
@export_range(0.0, 1000.0, 1.0, "suffix:px") var ally_range: float = 150.0
## Risk added by one threat inside my guard arc.
@export_range(0.0, 1.0, 0.01) var risk_per_threat: float = 0.25
## A threat outside my guard arc counts as this many threats in front of me.
@export_range(1.0, 5.0, 0.1) var flank_threat_multiplier: float = 2.0
## Each ally nearby cancels this many threats (never below zero threats).
@export_range(0.0, 5.0, 0.1) var ally_relief: float = 0.5
## Risk added when one more hit would kill (half of it with two hits left,
## a third with three...). Only while there are threats.
@export_range(0.0, 1.0, 0.01) var wound_risk: float = 0.5
## Risk added at zero stamina (less with more stamina): no stamina, no guard.
@export_range(0.0, 1.0, 0.01) var exhaustion_risk: float = 0.25
## Risk at which the IN_DANGER fact becomes true.
@export_range(0.0, 1.0, 0.01) var danger_threshold: float = 0.6
