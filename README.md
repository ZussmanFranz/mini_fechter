# mini_fechter

A decoupled **Goal Oriented Action Planning (GOAP)** implementation in GDScript for **Godot 4.x**, paired with a minimalist 2D tactical melee sandbox.

The project separates the A* planning core from all game and scene dependencies, making `core/goap/` easy to inspect, test in isolation, or drop directly into other Godot 4 projects.

## Highlights

- **Standalone GOAP Core (`core/goap/`)** - Pure `RefCounted` classes (`WorldState`, `GoapAction`, `GoapGoal`, `GoapPlan`, `GoapPlanner`) with zero scene-tree or physics dependencies.
- **Tactical AI Without Telepathy** - Agents plan using local line-of-sight perception, short-term memory, and wall-attenuated voice callouts between allies.
- **14-Layer Debug Overlay (`F3`)** - Real-time, read-only visualization of active plans, world facts, threat/risk bars, perception cones, voice comms, navigation paths, and a hover inspector (works while paused).
- **Tactical Pause & Orders** - Pause at any moment to select squadmates and issue `Hold`, `Attack`, or `Escort` orders, then watch the planner adapt immediately.
- **Automated Test Suite** - Unit and integration tests built with [GUT (Godot Unit Test)](https://gut.readthedocs.io/).

## Pre-built Binaries

Download the latest standalone build for **Windows** or **Linux** (`x86_64`) from the [Releases](https://github.com/ZussmanFranz/mini_fechter/releases/latest) page.

- **Windows:** extract the `mini-fechter-windows-x86_64.zip` archive and run `MiniFechter.exe`.
- **Linux:** extract the `mini-fechter-linux-x86_64.tar.gz` archive and run `MiniFechter.x86_64`.


---

## Controls

### Movement & Combat

| Input | Action |
| :--- | :--- |
| `W` `A` `S` `D` | Move character |
| `LMB` | Attack |
| `RMB` | Block |

![Movement and Combat](media/fight.gif)

---

### Tactical Pause & Orders

Pause the simulation to command nearby allies within voice range.

| Input | Action |
| :--- | :--- |
| `Space` | Toggle tactical pause |
| `LMB` (click / drag) | Select allies and issue orders (`Hold`, `Attack`, `Escort`) |
| `Shift` + `LMB` | Cycle / click-through overlapping units |
| `Alt` + `LMB` | Inverse selection / deselect |
| `RMB` | Cancel active order |

![Tactical Pause and Orders](media/tactical_pause.gif)

---

### Debug Overlay

Inspect AI decision-making in real time or step-by-step during tactical pause.

| Input | Action |
| :--- | :--- |
| `F3` | Toggle debug overlay panel |
| `LMB` on layer toggles | Enable / disable individual diagnostic layers (plans, facts, risk, targets, perception, comms, paths) |
| Hover cursor over an agent | Open the live inspector (blackboard, world facts, replan history) when the inspect layer is active |

![Debug Overlay](media/debug.gif)

---

## Architecture & Project Structure

The Godot project lives inside `mini-fechter/` and is organized into four decoupled layers:

```text
mini-fechter/
├── core/
│   └── goap/           # Domain-agnostic GOAP core (WorldState, GoapPlanner, GoapAction, GoapGoal, GoapPlan)
├── game/
│   ├── ai/             # Tactical AI domain: GoapAgent, AgentBlackboard, Facts, AgentTuning,
│   │                   #   5 sensors, 7 goals, 8 actions, 3 polymorphic orders
│   ├── characters/     # Component-based Character (locomotion, navigation, combat, perception, comms)
│   ├── level/          # Procedural street layout, NavMesh, and StreetGraph
│   └── ui/             # Main menu, match result UI, and TacticalPauseController
├── data/               # Tunable .tres resources (AgentTuning, CharacterStats, AttackData)
├── debug/              # Modular DebugOverlay and 14 read-only diagnostic layers
├── visuals/            # Minimalist 2D presentation layer detached from logic
└── tests/              # GUT unit and integration test suite
```

### How the GOAP Loop Works

1. **Sense** - A 5-stage sensor pipeline (`Target` → `Combat` → `Danger` → `Patrol` → `Order`) reads local character components, builds a symbolic `WorldState` (9 boolean keys from `Facts`), and writes continuous/object data into `AgentBlackboard`.
2. **Plan** - `GoapAgent` invokes `GoapPlanner.plan_best()` only when needed (staggered `think_interval`, action failure, broken preconditions, or a higher-priority goal). The planner runs forward A* search with an admissible heuristic, goal hysteresis, and `max_depth` / `max_nodes` safety limits.
3. **Act** - The active `GoapAction` (`Approach`, `Attack`, `Wait`, `Guard`, `Retreat`, `Patrol`, `MoveToOrder`, `HoldStation`) translates the plan step into high-level movement or combat intents for the character components.

### Reusing the GOAP Core

1. Copy `mini-fechter/core/goap/` into your Godot 4 project.
2. Subclass `GoapAction` and `GoapGoal`, and populate a `WorldState` dictionary with your own `StringName` keys.
3. Call `GoapPlanner.plan()` to solve a single desired state dictionary, or `GoapPlanner.plan_best()` to pick the highest-priority achievable goal from an array of `GoapGoal`s (with hysteresis and automatic fallback).

```gdscript
var state := WorldState.new({&"has_target": true, &"target_in_reach": false})

var approach := GoapAction.new()
approach.name = &"Approach"
approach.preconditions = {&"has_target": true}
approach.effects = {&"target_in_reach": true}

var strike := GoapAction.new()
strike.name = &"Attack"
strike.preconditions = {&"has_target": true, &"target_in_reach": true}
strike.effects = {&"target_dead": true}

var kill := GoapGoal.new()
kill.name = &"Kill"
kill.desired_state = {&"target_dead": true}

var planner := GoapPlanner.new()
var plan := planner.plan_best(state, [kill], [approach, strike], null)
# plan.is_found == true, plan.actions == [approach, strike]
```

#### Core API (`core/goap/`)

| Class | Responsibility | Key Members & Methods |
| :--- | :--- | :--- |
| `WorldState` | Immutable-friendly symbolic fact map (`StringName` → `Variant`) with strict type matching | `get_fact()`, `set_fact()`, `has_fact()`, `satisfies()`, `count_unsatisfied()`, `applied()`, `get_key()` |
| `GoapAction` | Abstract step with declarative conditions/effects and execution lifecycle | `preconditions`, `effects`, `base_cost`, `is_valid()`, `get_cost()`, `enter()`, `tick()`, `exit()`, `is_interruptible()` |
| `GoapGoal` | Abstract desired state with dynamic validity and priority | `desired_state`, `base_priority`, `is_valid()`, `get_priority()`, `get_desired_state()` |
| `GoapPlan` | Planning result container with search diagnostics | `is_found`, `actions`, `total_cost`, `goal`, `nodes_expanded`, `hit_limit`, `is_empty()` |
| `GoapPlanner` | Stateless forward A* planner with depth/node limits and goal hysteresis | `max_depth`, `max_nodes`, `plan()`, `plan_best()` |

---

## Getting Started

### Requirements

- **Godot Engine 4.x** (GDScript, Forward+, developed on 4.7)

### Running the Project

1. Clone the repository:

   ```bash
   git clone https://github.com/ZussmanFranz/mini_fechter.git
   ```

2. Open **Godot 4.x**, click **Import**, and select `mini-fechter/project.godot`.

3. Press `F5` to run the main scene.

### Running Tests (GUT)

Tests can be executed either from the **GUT** panel inside the Godot editor or headlessly from the command line:

```bash
godot --headless --path mini-fechter -s addons/gut/gut_cmdln.gd -gexit
```

---

## Implementation Reference

<details>
<summary><strong>Tactical AI Domain (<code>game/ai/</code>) - Coordinator, Facts, Sensors, Goals, Actions, Orders</strong></summary>

#### Runtime & Shared Context

| Class | Role |
| :--- | :--- |
| `GoapAgent` | Per-agent runtime loop: staggered sensor ticks, selective replanning, uninterruptible action protection, and circular replan log |
| `AgentBlackboard` | Per-agent continuous and object context (`target`, `target_position`, `threats`, `allies`, `risk`, `hit_shock`, `order`, `gang_knowledge`) |
| `AgentTuning` | `Resource` (`data/ai/agent_tuning.tres`) centralizing all AI thresholds, action costs, and goal weights |
| `GangKnowledge` | Team-shared street node visit timestamps used for coordinated patrolling |
| `BandSetup` / `BandConfig` | Squad spawning and initial leader/escort order assignment |

#### World State Facts (`Facts`)

| Fact Constant | Writer Sensor | Purpose in Planning |
| :--- | :--- | :--- |
| `HAS_TARGET` | `TargetSensor` | Precondition for `Approach`, `Attack`, and `Wait` |
| `TARGET_DEAD` | `TargetSensor` | Always `false` in live state; desired by `KillGoal`, satisfied by `AttackAction` |
| `TARGET_IN_REACH` | `CombatSensor` | Precondition for `AttackAction`; set by `ApproachAction`, cleared by `WaitAction` |
| `TARGET_ATTACKABLE` | `CombatSensor` | Precondition for `AttackAction`; satisfied by `WaitAction` when target guards or stamina is low |
| `GUARDING` | `CombatSensor` | Reflects active guard stance; secondary effect of `GuardAction` |
| `IN_DANGER` | `DangerSensor` | Activates `SurviveGoal` (seeks `false`); cleared by `RetreatAction` and `GuardAction` |
| `PATROLLED` | `PatrolSensor` | Always `false` in live state; desired by `PatrolGoal`, satisfied by `PatrolAction` |
| `AT_ORDER_POSITION` | `OrderSensor` | Desired by `AttackOrderGoal`, precondition for `HoldStationAction`, effect of `MoveToOrderAction` |
| `ON_STATION` | `OrderSensor` | Desired by `HoldOrderGoal` and `EscortOrderGoal`; satisfied by `HoldStationAction` |

#### Sensor Pipeline (`game/ai/sensors/`, executed in order)

| Sensor | Responsibility |
| :--- | :--- |
| `TargetSensor` | Scores visible and remembered enemies (distance, openness, active order bonus, switch margin) |
| `CombatSensor` | Evaluates attack reach, target openness, guard pressure (stamina & courage), and own guard state |
| `DangerSensor` | Tracks hit shock, counts frontal/flanking/distant threats vs nearby allies, computes `risk` and `IN_DANGER` with hysteresis |
| `PatrolSensor` | Marks nearby and visible dead-end street nodes as visited in `GangKnowledge` |
| `OrderSensor` | Validates/clears expired or completed orders and updates `AT_ORDER_POSITION` / `ON_STATION` |

#### Goals (`game/ai/goals/`)

| Goal | Desired Fact | Activation & Priority Rule |
| :--- | :--- | :--- |
| `KillGoal` | `TARGET_DEAD = true` | Active with a target; scales with `aggression`, finisher bonus, close-range self-defense, and `AttackOrder` bonus |
| `SurviveGoal` | `IN_DANGER = false` | Active only in danger; priority equals `fear * risk * survive_weight` |
| `HoldOrderGoal` | `ON_STATION = true` | Active under `HoldOrder`; priority ramps with distance from post (scaled by `loyalty`), eases when defending the post |
| `EscortOrderGoal` | `ON_STATION = true` | Active under `EscortOrder`; continuous return pull toward the VIP (scaled by `loyalty`), eases when threats approach VIP |
| `AttackOrderGoal` | `AT_ORDER_POSITION = true` | Active under `AttackOrder`; ramps with distance to the ordered objective (scaled by `loyalty`) |
| `PatrolGoal` | `PATROLLED = true` | Active while a street graph is available; low priority above `IdleGoal` |
| `IdleGoal` | `{}` | Always valid fallback with the lowest priority, ensuring a valid empty plan |

#### Actions (`game/ai/actions/`)

| Action | Preconditions | Effects | Behavior & Cost Model |
| :--- | :--- | :--- | :--- |
| `ApproachAction` | `HAS_TARGET` | `TARGET_IN_REACH` | Direct, frontal, flanking, or last-known-position approach; cost scales with distance |
| `AttackAction` | `HAS_TARGET`, `TARGET_IN_REACH`, `TARGET_ATTACKABLE` | `TARGET_DEAD` | Turns to aim and strikes; **uninterruptible** during `WINDUP` |
| `WaitAction` | `HAS_TARGET` | `TARGET_ATTACKABLE`, `not TARGET_IN_REACH` | Holds outside reach for stamina/opening; resetting reach yields `Wait -> Approach -> Attack` |
| `GuardAction` | - | `not IN_DANGER`, `GUARDING` | Raises guard toward nearest threat; cost rises with fatigue, flanking, outnumbering, and critical wounds |
| `RetreatAction` | - | `not IN_DANGER` | Computes NavMesh-verified retreat point away from threats; cost scales with path length |
| `PatrolAction` | - | `PATROLLED` | Picks a stale `StreetGraph` node from `GangKnowledge` with jitter to split squads |
| `MoveToOrderAction` | - | `AT_ORDER_POSITION` | Shared movement step for all orders with crowd-perimeter yielding |
| `HoldStationAction` | `AT_ORDER_POSITION` | `ON_STATION` | Shared station-keeping step for persistent orders (`Hold`, `Escort`) |

#### Orders (`game/ai/orders/`)

| Order | Lifecycle | Behavior |
| :--- | :--- | :--- |
| `HoldOrder` | Persistent | Anchors fighter to a world position with a protect radius and leash until replaced or cancelled |
| `EscortOrder` | Persistent | Guards a living VIP ally from a forward flank slot projected along VIP velocity until replaced, cancelled, or VIP dies |
| `AttackOrder` | Self-completing | Advances to a point or hunts a target without leaking live unseen coordinates; clears automatically once the target dies or the point is reached |

</details>

<details>
<summary><strong>Character Architecture (<code>game/characters/</code>) - Body, Controllers, Components</strong></summary>

Characters follow strict separation between **decision-making** (controllers), **execution/sensing** (components), and **presentation** (`visuals/`). Visual nodes read character state and signals passively and can be removed without affecting simulation logic.

| Class | Role |
| :--- | :--- |
| `Character` | `CharacterBody2D` gameplay root owning identity (`team_id`), `CharacterStats`, and child components |
| `CharacterController` | Base class for decision makers (`PlayerController` for keyboard/mouse input, `AIController` wrapping `GoapAgent`) |
| `LocomotionComponent` | Applies acceleration, friction, turning, and knockback to `Character.velocity` |
| `NavigationComponent` | NavMesh pathfinding, obstacle avoidance, and stall detection |
| `CombatComponent` | Melee attack state machine (`WINDUP` → `STRIKE` → `RECOVERY`), directional guard, stun, and hit resolution (`AttackData`, `HitData`, `HitOutcome`) |
| `HealthComponent` / `StaminaComponent` | Bounded `StatPool` resources handling damage, death signals, stamina spend, and delayed regeneration |
| `PerceptionComponent` | Staggered line-of-sight scans (`Area2D` + raycasts) and short-term position memory |
| `CommsComponent` | Wall-attenuated ally shout propagation (`ENEMY_SPOTTED`, `HELP_NEEDED`) with relay delay and hop limits |

</details>