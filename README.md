# Mini Fechter

**Mini Fechter** is a small 2D real-time strategy game based on the **GOAP** (Goal-Oriented Action Planning) approach in AI.

It's purpose is to implement and publish a **demo** of GOAP-based game to **increase** its **understanding** and **popularity** among indie game developers.

## Project Structure

```txt
mini-fechter
  ├── core/goap/          # goal core components: world_state, action, goal, planner (without nodes)
  ├── game/characters/    # Character, components, controllers
  ├── game/ai/actions/    # specific actions logic (MoveTo, MeleeAttack, Flee…)
  ├── game/ai/goals/      # specific goals
  ├── game/ai/sensors/    # sensors logic
  ├── game/level/         # level contract, test levels, generation logic
  ├── game/ui/
  ├── visuals/            # all the visuals detached from logic
  ├── data/               # .tres resources
  ├── debug/              # overlays, tools
  └── tests/
```
  