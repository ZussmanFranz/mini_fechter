# Project Conventions

## 1. Core principles

1. **Logic never touches visuals.** Visuals read continuous state (position, facing,
   attack progress, guard) themselves every frame and receive one-off events (hit,
   strike, death) through signals. Gameplay code never calls into visuals.
   A character must work with its visual nodes removed.
2. **Call down, signal up.** A parent may call methods on its children. A child
   gets its parent through `setup()` and may read its state, but reports back with
   signals instead of driving it. The one exception is a controller: deciding
   what the character does (`try_attack()`, `set_guarding()`) is its job.
   Siblings never call each other.
3. **GOAP core is scene-independent.** Everything in `res://core/goap/` extends
   `RefCounted` or `Resource`, never `Node`, and never references game classes.
   It must be testable without running a scene.
4. **Data lives in Resources.** Tunable values (stats, traits, action costs,
   appearance) go into `.tres` files, not hardcoded constants.
5. **Static typing everywhere.** Untyped code is an error.

---

## 2. Naming

| Item | Style | Example |
|---|---|---|
| Files (scripts, scenes, resources) | `snake_case` | `health_component.gd`, `town_square.tscn` |
| Folders | `snake_case` | `game/ai/actions/` |
| `class_name` | `PascalCase` | `class_name HealthComponent` |
| Node names in scene tree | `PascalCase` | `Perception`, `CharacterVisual` |
| Functions, variables | `snake_case` | `get_cost()`, `max_health` |
| Private members | `_snake_case` | `_current_plan`, `_rebuild_path()` |
| Constants, enum values | `CONSTANT_CASE` | `MAX_PLAN_DEPTH`, `Status.RUNNING` |
| Enums (type name) | `PascalCase` | `enum Status { RUNNING, SUCCESS, FAILED }` |
| Signals | `snake_case`, **past tense** | `died`, `hit_taken`, `morale_changed` |
| Boolean variables | question form | `is_alive`, `has_weapon`, `can_see_enemy` |
| Input actions | `snake_case` | `move_left`, `tactical_pause` |
| Signal handlers | `_on_<emitter>_<signal>` | `_on_health_died` |

The file name matches the class name: `class_name GoapPlanner` lives in `goap_planner.gd`.

### GOAP-specific naming

| Item | Style | Example |
|---|---|---|
| World state facts | `StringName`, `snake_case`, declared as constants | `&"enemy_visible"` |
| Actions | **verb phrase**, PascalCase, `Action` suffix | `MeleeAttackAction`, `FleeToExitAction` |
| Goals | **noun or state**, PascalCase, `Goal` suffix | `KillEnemyGoal`, `SelfPreservationGoal` |
| Sensors | PascalCase, `Sensor` suffix | `EnemyVisibilitySensor` |

All fact keys are defined in one place (`core/goap/facts.gd` or `game/ai/facts.gd`)
as constants, so typos become errors instead of silent bugs:

```gdscript
class_name Facts
const ENEMY_VISIBLE := &"enemy_visible"
const IN_MELEE_RANGE := &"in_melee_range"
```

World state facts are **simple values only** (`bool`, `int`). References to nodes,
positions and other rich data go to the blackboard.

---

## 3. Script layout

Keep members in this order (official guide order):

```gdscript
@tool                                  # 1. annotations (if any)
class_name HealthComponent             # 2. class name
extends Node                           # 3. extends
## Tracks hit points and emits death.  # 4. doc comment

signal damaged(amount: float, source: Node)   # 5. signals
signal died

enum State { ALIVE, DOWNED, DEAD }     # 6. enums

const REGEN_DELAY := 3.0               # 7. constants

@export var max_health: float = 100.0  # 8. @export variables

var current_health: float              # 9. public variables
var _state: State = State.ALIVE        # 10. private variables

@onready var _timer: Timer = $RegenTimer   # 11. @onready variables


# 12. built-in virtual methods: _init, _enter_tree, _ready, _process,
#     _physics_process, ...
func _init() -> void:
	pass


func _ready() -> void:
	current_health = max_health


func take_damage(amount: float, source: Node) -> void:   # 13. public methods
	...


func _die() -> void:                   # 14. private methods
	...
```

---

## 4. Formatting

- Indent with **tabs** (Godot editor default).
- Two blank lines between functions, one blank line to separate logical blocks inside a function.
- Use `and`, `or`, `not` instead of `&&`, `||`, `!`.
- Trailing commas in multi-line arrays and dictionaries.
- Prefer `:=` when the type is obvious from the right side; write the type explicitly otherwise.

```gdscript
var speed := 120.0                       # obvious
var target: Character = _pick_target()   # not obvious, write it out
```

- Always annotate function parameters and return types, including `-> void`.
- Group related members with section headers: `# === Section name ===`.
  Never use dash lines like `# --- Section ---------`.

---

## 5. Static typing

Enabled in **Project Settings -> Debug -> GDScript**:

- `untyped_declaration` -> Error
- `inferred_declaration` -> Ignore
- `unsafe_*` warnings -> Warn

Use typed collections where possible: `Array[GoapAction]`, `Dictionary[StringName, Variant]`.

---

## 6. Scenes and nodes

- One root script per scene; the scene and script share a name.
- Reference child nodes through `@onready var` or `%UniqueName`, never with long
  hardcoded paths like `$"../../Foo/Bar"`.
- Never use `get_parent()` for gameplay logic. Inject dependencies through
  `@export` or a `setup()` method called by the parent.
- Components are child `Node`s of `Character`. They never call each other:
  `Character` sets them up, ticks them every physics frame in a fixed order and
  coordinates them. Components report back through signals.
- Actions that involve several components are `Character` methods
  (`try_attack()`, `set_guarding()`, `receive_hit()`), so the player and the AI
  go through the same rules.
- Rules that decide an outcome are pure functions, separate from the code that
  applies it (e.g. `CombatComponent.resolve_hit()` decides, `Character.receive_hit()`
  applies). Pure functions are unit-tested without a scene.
- Use groups for broad queries (`"characters"`, `"cover_points"`, `"spawn_points"`).
  Group names are `snake_case` and listed in `game/groups.gd` as constants.

### Character composition

```
Character (CharacterBody2D)        ← root: stats, team, facing, coordination
├── CollisionShape2D
├── HealthComponent
├── StaminaComponent
├── CombatComponent                ← attacks, guard, stun, hit rules
├── LocomotionComponent            ← the only code that moves the body
├── NavigationComponent            ← optional (AI): path to a point
│   └── uses NavigationAgent2D     ← direct child of the root
├── PerceptionComponent            ← who is seen and remembered
│   └── uses SightArea (Area2D)    ← direct child of the root
├── Controller                     ← PlayerController | AIController | debug controllers
├── PlaceholderCharacterVisual     ← visuals only
└── CharacterBars                  ← visuals only
```

Controllers only express intent ("move there", "look there", "hold guard",
"attack"); they never move the body or change components directly.

**AI knows only what it perceives.** AI controllers, GOAP sensors and actions
learn about other characters through `PerceptionComponent` (seen or remembered)
and, later, through orders. They never search `GameState` or the scene tree for
characters: that would let them see through walls. `GameState` is for game
rules (teams, win conditions), and debug tools may use it freely.

---

## 7. Signals and the EventBus

- Local events (inside one character) -> regular signals on the component.
- Global events (several unrelated systems care) -> `EventBus` autoload.
- Signal names are past tense and describe what **happened**, not what should happen:
  `character_died`, not `kill_character`.
- Always type signal parameters.
- Connect in code with callables: `health.died.connect(_on_health_died)`.
- Handler names: `_on_<emitter>_<signal>`.

---

## 8. Autoloads

Keep autoloads few and small. Current list:

| Name | Purpose |
|---|---|
| `EventBus` | Global signals only. No state, no logic. |
| `GameState` | Match state: teams, win/retreat conditions, pause. |

Before adding a new autoload, ask: could this be a Resource, a node in the level,
or a static function instead?

---

## 9. Resources

- Custom data types extend `Resource` and have a `class_name`.
- `.tres` files live in `res://data/<type>/`, e.g. `data/traits/coward.tres`.
- Resources shared between instances are **read-only at runtime**. If a character
  needs a mutable copy, call `duplicate()`.
- Resources hold **base** values. Temporary effects (wounds, morale, traits) are
  applied on top of them at runtime, never written back.
- Naming in attack data: `*_damage` affects the target, `*_cost` is paid by the attacker.

---

## 10. Comments and documentation

- Use `##` doc comments for classes, public methods and exported variables;
  they show up in the editor help.
- Comments explain **why**, not what.
- Mark unfinished work with `# TODO:` and hacks with `# HACK:` plus a short reason.

---

## 11. Tests

- Framework: **GUT**. Test scripts extend `GutTest`.
- Tests live in `res://tests/`, mirroring the source structure:
  `core/goap/goap_planner.gd` -> `tests/core/goap/test_goap_planner.gd`.
  GUT is configured to scan `res://tests/` with subdirectories included.
- Test script names start with `test_`; test method names start with `test_`
  and describe behavior: `test_returns_empty_plan_when_goal_unreachable`.
- GOAP core must have tests for every public behavior of the planner.
- Tests must pass before merging into `main`.

---

## 12. Debugging

- Debug-only code goes into `res://debug/` and is toggled at runtime,
  never commented out.
- Visual debug info goes into the debug overlay (F3): a `DebugLayer` subclass saved
  in `res://debug/layers/` gets its own checkbox automatically.
- Use `push_warning()` / `push_error()` for problems, `print()` only for temporary output.
- Every AI agent must be inspectable through the GOAP debug overlay
  (current goal, plan, action, key facts).
