# Vik – guidelines for contributors and agents

Godot 4.7 / GDScript project in `prototype/`. Specs live in `Spec/`, game data in `prototype/GameData/`.

## Workflow

- `main` is protected. All changes go through a pull request from a feature branch.
- A PR is merged only when the `godot-tests` CI check is green. Run the same checks locally:

  ```bash
  GODOT=/path/to/Godot_v4.7.2-stable tools/ci/run_godot_tests.sh             # everything
  GODOT=/path/to/Godot_v4.7.2-stable tools/ci/run_godot_tests.sh test_buildings   # one test
  ```

  The script imports the project (any parse/compile error fails) and runs every
  `prototype/tests/test_*.gd` in its own Godot process (a failed check, non-zero exit or any
  `SCRIPT ERROR` fails). It also fails if a test lives anywhere else (`*_test.gd`, `test_*.gd` or
  an `extends SceneTree` script outside `prototype/tests/`), since nothing would run it.
- Ready (non-draft) PRs from branches in this repository get auto-merge (squash) enabled by
  `.github/workflows/auto-merge.yml`: GitHub merges them as soon as `godot-tests` is green and the
  branch is up to date with `main`. Open the PR as a draft, or convert it to draft, if it must not be
  merged yet. When `main` has moved on, rebase on `origin/main`, resolve conflicts, rerun the tests and
  push; the PR then merges without further action.
- One logical change per commit, English commit messages. Keep PRs focused on one issue; reference it
  with `Resolves #N` / `Part of #N`.
- A PR that depends on another PR says so, and is rebased on `main` once the other one is merged.

## Architecture (separation of concerns)

| Folder | Owns | May use |
|---|---|---|
| `game_engine/` | Rules and state: world grid, players, fleet, economy, families, turns, save data | Only itself and `system/` autoloads |
| `game_ai/` | Decisions for AI and outside players | `game_engine/` |
| `game_rendering/` | Scenes, meshes, materials, animation, UI, input | `game_engine/`, `game_ai/` |
| `dev_tools/` | Test scenes and tools for visual inspection | everything |
| `system/` | Autoload infrastructure (logging, screenshots) | – |

- The engine never touches nodes, meshes, materials or the scene tree of the world. It exposes
  state and emits signals (`GameState.ship_spawned`, `ship_removed`, `shipwrecked`, ...); rendering listens and
  presents. `tests/test_architecture.gd` fails if `game_engine/` or `game_ai/` refer to a class or
  path in `game_rendering/`, `dev_tools/` or `start_screen/` (comments and strings excluded).
- Put decisions in small data-in/data-out functions (`static func`, `RefCounted` classes) so they can
  be unit tested without a running world: e.g. `ShipwreckRisk.should_wreck(unit, seed, tick)`,
  `BuildingConstants.choose_ai_ship_rom(...)`, `BuildingValidation`.
- Randomness that affects game state is seeded (world seed, tick, ids), so results are reproducible
  and testable.
- Persisted fields go through `to_dict()` / `from_dict()` with defaults, so older saves still load.
- Keep files focused. When a script grows beyond one responsibility, split it (see the
  `world_*_presenter.gd` / `world_*_controller.gd` split of `world.gd`).

## Tests

- New or changed game logic gets unit tests in `prototype/tests/test_<area>.gd`:

  ```gdscript
  extends "res://tests/test_suite.gd"

  func _run_tests() -> void:
  	check_eq(BuildingConstants.unlocked_ship_rom(0), 2, "smallest class at start")
  	check(not ShipwreckRisk.is_exposed(docked_unit), "docked ship is safe")
  ```

  Tests run inside `tests/test_runner.tscn`, so autoloads (`GameState`, `GameSession`, ...) exist.
  Do not write standalone `extends SceneTree` test scripts for `--script`: autoloads are missing
  there, and CI rejects them outside `prototype/tests/`.
  `_run_tests()` may `await get_tree().process_frame` for tests that need a running scene.
- Bug fixes get a regression check that fails without the fix.
- `test_load_all` loads every script/scene/shader/resource; `test_turn_smoke` plays 40 turns in the
  real world scene. Keep both green; they catch most integration errors.
- `test_simulation` plays whole AI-only games without the world scene (`GameSimulation`) and checks
  engine rules every turn, reproducibility from the seed and coarse balance. Game logic must therefore
  work without rendering: put new rules in the engine and let rendering listen to signals.
- Balance and long games: console mode plays AI-only games without graphics in seconds and prints a
  table per year (ships, wrecks, cargo, population and resources per player), optionally a CSV:

  ```bash
  GODOT=/path/to/Godot_v4.7.2-stable tools/simulate.sh --seed 1,2,3 --turns 400 --csv logs/sim/run.csv
  ```

  Compare runs before and after a rule change; options are listed in `prototype/dev_tools/simulate.gd`.
  `--events PATH` writes events and a summary per settlement as JSON lines; how to read them is in
  `Spec/Implementasjon/Simulering.md`.
- Visual work: add or extend a scene in `dev_tools/` and attach screenshots to the PR.

## GDScript

Follow `.cursor/rules/godot-4.6.mdc`: tabs, `snake_case`, static typing. Give values read from
untyped containers an explicit type (`var h: float = heights[i]`); `:=` on an untyped value is a
parse error.
