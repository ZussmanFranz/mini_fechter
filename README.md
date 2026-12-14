# mini_fechter

A decoupled **Goal Oriented Action Planning (GOAP)** implementation in GDScript for **Godot 4.x**, paired with a minimalist 2D tactical melee sandbox.

The project separates the A* planning core from all game and scene dependencies, making `core/goap/` easy to inspect, test in isolation, or drop directly into other Godot 4 projects.

## Highlights

- **Standalone GOAP Core (`core/goap/`)** — Pure `RefCounted` classes (`WorldState`, `GoapAction`, `GoapGoal`, `GoapPlan`, `GoapPlanner`) with zero scene-tree or physics dependencies.
- **Tactical AI Without Telepathy** — Agents plan using local line-of-sight perception, short-term memory, and wall-attenuated voice callouts between allies.
- **14-Layer Debug Overlay (`F3`)** — Real-time, read-only visualization of active plans, world facts, threat/risk bars, perception cones, voice comms, navigation paths, and a hover inspector (works while paused).
- **Tactical Pause & Orders** — Pause at any moment to select squadmates and issue `Hold`, `Attack`, or `Escort` orders, then watch the planner adapt immediately.
- **Automated Test Suite** — Comprehensive unit and integration tests built with [GUT (Godot Unit Test)](https://gut.readthedocs.io/).

---

## Controls

### Movement & Combat

| Input | Action |
| :--- | :--- |
| `W` `A` `S` `D` | Move character |
| `LMB` | Attack |
| `RMB` | Block |

<!-- TODO: create a gif -->
![Movement and Combat](media/controls_combat.gif)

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

<!-- TODO: create a gif -->
![Tactical Pause and Orders](media/controls_tactical_pause.gif)

---

### Debug Overlay

Inspect AI decision-making in real time or step-by-step during tactical pause.

| Input | Action |
| :--- | :--- |
| `F3` | Toggle debug overlay panel |
| `LMB` on layer toggles | Enable / disable individual diagnostic layers (plans, facts, risk, targets, perception, comms, paths) |
| Hover cursor over an agent | Open the live inspector (blackboard, world facts, replan history) when the inspect layer is active |

<!-- TODO: create a gif -->
![Debug Overlay](media/controls_debug.gif)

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
│   └── ui/             # HUD and TacticalPauseController
├── debug/              # Modular DebugOverlay and 14 read-only diagnostic layers
├── visuals/            # Minimalist 2D presentation layer
└── tests/              # GUT unit and integration test suite
```

### How the GOAP Loop Works

1. **Sense** — A 5-stage sensor pipeline (`Target` → `Combat` → `Danger` → `Patrol` → `Order`) reads local character components, builds a symbolic `WorldState` (9 boolean keys from `Facts`), and writes continuous/object data into `AgentBlackboard`.
2. **Plan** — `GoapAgent` invokes `GoapPlanner.plan_best()` only when needed (staggered `think_interval`, action failure, broken preconditions, or a higher-priority goal). The planner runs forward A* search with an admissible heuristic, goal hysteresis, and `max_depth` / `max_nodes` safety limits.
3. **Act** — The active `GoapAction` (`Approach`, `Attack`, `Wait`, `Guard`, `Retreat`, `Patrol`, `MoveToOrder`, `HoldStation`) translates the plan step into high-level movement or combat intents for the character components.

### Reusing the GOAP Core

1. To use the planner in your own Godot 4 project, copy `mini-fechter/core/goap/`. 

2. Subclass `GoapAction` and `GoapGoal`, populate a `WorldState` dictionary with your own `StringName` keys.

3. Call `GoapPlanner.plan()` to solve a single desired state dictionary, or `GoapPlanner.plan_best()` to pick the highest-priority achievable goal from an array of `GoapGoal`s (with hysteresis and automatic fallback).

---

## Getting Started

### Requirements

- **Godot Engine 4.x** (GDScript, Forward+)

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