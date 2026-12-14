class_name BandConfig
extends Resource
## Configuration applied to a band's members by BandSetup: captain promotion,
## base CharacterStats overrides, per-stat overrides/randomization, and optional
## automatic splitting into leader + escort squads.

## Palette slot, independent of the band's identity in the match.
@export var color_index: int = 0
## Marks member 0 as captain (is_captain = true) and applies captain_stats if set.
@export var promote_leader_to_captain: bool = true
## Stats applied to the band's captain (duplicated per character). Null keeps
## the stats already assigned on the spawned scene.
@export var captain_stats: CharacterStats
## Optional base stats applied to non-captain fighters (duplicated per character).
## Handy for presets like cowardly vs. brave bands.
@export var fighter_stats: CharacterStats
## Fixed numeric overrides applied to every member's duplicated stats:
## property_name -> value (e.g. {&"move_speed": 150.0}).
@export var stat_overrides: Dictionary[StringName, float] = {}
## Randomized numeric ranges applied to every member's duplicated stats:
## property_name -> Vector2(min, max). Applied after stat_overrides.
@export var stat_ranges: Dictionary[StringName, Vector2] = {}
## Splits members into squads on spawn: each squad's leader acts freely
## (patrols), while the rest receive EscortOrder on their squad leader.
@export var form_squads: bool = false
## Target number of fighters per squad (1 leader + squad_size - 1 escorts).
@export_range(1, 10) var squad_size: int = 3
