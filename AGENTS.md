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
  merged yet. `.github/workflows/update-pr-branches.yml` brings auto-merge PRs that fall behind
  `main` up to date one at a time. It cannot resolve conflicts: when your PR conflicts with `main`,
  rebase on `origin/main`, resolve the conflicts, rerun the tests and push; the PR then merges without
  further action.
- One logical change per commit, English commit messages. Keep PRs focused on one issue; reference it
  with `Resolves #N` / `Part of #N`.
- A PR that depends on another PR says so, and is rebased on `main` once the other one is merged.
  Do not base a PR on another feature branch: a PR merged into a feature branch never reaches
  `main` if that branch was merged first, so auto-merge only applies to PRs that target `main`.
  Wait for the other PR, or keep the dependent work as a draft until it is merged, then rebase and
  retarget to `main`.

## Linear issue queue (authoritative work order)

GitHub Issues is the continuously maintained work queue. The product owner and issue coordinator
choose scope and priority; agents implement the queue. This section supersedes older priority
rounds in issues/specs and the default parallel-lane workflow below when running one agent.

- A ready task has a title starting with `[P<number>]`, followed by its type (e.g. `[Task]` or
  `[Bug]`). Parse the number as an integer, NOT as a string. Lowest number goes first;
  ties: lowest GitHub issue number. Do not confuse the P number with the issue number.
- P0000–P0999 is reserved for urgent fixes, P1000–P1999 for stabilization,
  P2000–P2999 for economy/AI, P3000–P3999 for ships/trade, P4000–P4999 for settlements,
  P5000–P5999 for events/social gameplay, P6000–P6999 for families, P7000–P8999 for
  future mechanics, P9000–P9999 for deferred visual work. These are planning conventions,
  not hard phase gates. Numbers may extend beyond P9999 indefinitely. Normally leave gaps
  of 50–100; the coordinator can insert a higher-priority task at any available lower number.
  Never renumber or create new gameplay scope on your own.
- Skip `[Epic]`, `[Vision]`, unnumbered ideas and explicitly blocked tasks. Epics are design
  references, not implementation work, even if they have P numbers. Only concrete scoped
  tasks with sufficient acceptance criteria are eligible. Check current issue status,
  dependencies, comments, merged PRs and actual code in main before starting.
  An old plan/epic checklist is not a second work queue. The latest binding product decision
  and current issue status take precedence over superseded historical text.
- In single-agent mode, work across all `agent:` labels (they classify responsibility);
  have only one active implementation task/PR at a time. If explicitly assigned a lane/label
  by the coordinator, apply the same numeric ordering within that scope, respecting file
  reservations. No stacked PRs; all PRs target main.
- A task is eligible if its required concrete dependencies are integrated and no other PR
  reserves its files. An open parent epic is not a blocking dependency. If a dependency is
  already implemented in main but its issue is stale, reconcile evidence and status rather
  than repeating implementation. If a task requires missing manual/visual verification,
  a product decision or unavailable environment, leave a precise comment identifying
  what remains, the prerequisite/unblock condition and any evidence; skip it and proceed
  with the next eligible task. Do not reattempt the same blocker in a tight loop; reconsider
  when its prerequisite changes or the coordinator updates the issue. Never claim visual
  acceptance from headless tests alone.
- Before work, refresh main and the open PR/issue list; announce the issue, scope, files and
  create a draft PR immediately. Work on the smallest coherent slice. Avoid speculative
  mechanics, broad refactors and changes to binding gameplay/balance rules (#182 and newer
  product decisions). Use `Resolves #N` only for a full deliverable; use `Part of #N` when
  acceptance remains open.
- Run relevant tests, update Spec as needed and complete the acceptance criteria; mark the PR
  ready only then. Wait for actual merge to main with green CI before moving to the next
  implementation. If CI/conflicts can be fixed within scope, do so; if genuinely blocked,
  leave the PR draft and document the blocker before moving on. A merge into a feature
  branch is NOT completion. Do not bypass branch protection or weaken tests.
- After merge, verify the merge target and CI, add an issue comment with PR, test evidence
  and remaining acceptance work, and close the issue as completed only if all its
  acceptance criteria are met (including any required visual checks). If only partly done,
  leave it open and explicitly record the remaining work; do not reimplement merged code.
  Reconcile parent epic status and dependent issues as relevant. Never close an epic solely
  because a subset was implemented.
- Refresh the GitHub queue after every finished/blocked task. A newly inserted lower P
  number takes precedence at the next task boundary, not by interrupting work mid-PR.
  Continue while eligible work exists; if the queue is exhausted or all work is blocked,
  report the blockers and stop cleanly. Do not invent work, poll endlessly or claim that
  a session will run forever without platform support.

Suggested queue query: `gh issue list --state open --limit 1000 --json number,title,labels,body`.
Sort by the integer captured from the title prefix; inspect the selected issue and PRs in detail.
The queue lives in GitHub, not in a frozen copy of the roadmap.

## Parallel work

When multiple agents are explicitly assigned work concurrently, most merge conflicts come from a few shared files. Work
is split into lanes by the files it touches, not by topic. A single queue agent uses the linear rules above.

| Lane | Typical files |
|---|---|
| `motor-skip` | `game_engine/ship/`, `game_engine/trade/`, ship parts of `game_ai/` |
| `motor-bygd` | `game_engine/settlement/`, `game_engine/economy/`, `game_engine/player/`, `game_engine/event/` |
| `world-3d` | `game_rendering/world/`, `game_rendering/buildings/` |
| `skip-3d` | `game_rendering/ship/`, `game_rendering/people/` |
| `terreng` | `game_rendering/terrain/`, `game_rendering/shaders/` |
| `ui` | `game_rendering/ui/`, `start_screen/`, HUD |
| `solo` | Refactorings and changes across many areas; nothing else in the touched files meanwhile |

Hotspots – files most PRs used to touch. A change to one of these is listed explicitly under
"Berører" in the issue, and only one open PR at a time may change it:
`game_rendering/world/world.gd`, `game_rendering/world/world_settlement_markers.gd`,
`game_engine/game_state.gd`, `game_engine/simulation/game_simulation.gd`,
`game_engine/settlement/settlement_economy.gd`, `Spec/Implementasjon/Skip.md`,
`Spec/Implementasjon/Bygninger.md`.
(R1–R6: `Skip.md`/`Bygninger.md`, `world.gd`, `game_state.gd`, save/events, village people and the
large test files were split; prefer the new area files over growing these leftovers.)

### Issues (the organizing agent)

- New issues may be free-form ideas, bug reports or tasks. The "Oppgave" template only requires
  a description; technical details are optional at intake.
- Before releasing a task for implementation, the organizing agent clarifies scope and acceptance
  criteria and records the lane (`Spor`), expected files/hotspots (`Berører`) and dependencies
  (`Avhenger av`) where relevant. Keep simple tasks simple; no mandatory section format.
- Assign a numeric P prefix with gaps and release a task only when its dependencies are merged and no open PR touches the same hotspot.
  Tasks in different lanes without shared files may run in parallel only in explicitly assigned parallel mode; tasks in one lane run one after another.
- After a merge, close the resolved issue (if `Resolves #N` did not), and update issues that
  depended on it or that describe the merged work as still open.
- Split a task that needs both engine and rendering changes into an engine issue and a rendering
  issue; the rendering issue depends on the engine issue.

### Pull requests (the implementing agents)

- Take the next eligible task by numeric P order (within your assigned lane only if explicitly scoped). Before starting, check open PRs
  (`gh pr list --json number,files`); if one touches the same hotspot, wait or pick another task.
- Open a **draft PR immediately when starting an issue**, not when implementation is complete.
  Create the feature branch from current `main`, link the issue, and push the initial commit
  as early as possible. If GitHub requires a commit before opening the draft, use an initial
  task-specific commit; do not wait for the full solution. Until the draft exists, announce
  the start and planned files in the issue.
- The draft PR description states the issue, lane, planned files/hotspots and dependencies.
  Treat these planned files as reserved even before they appear in the PR diff. Check other
  drafts as well as ready PRs before starting or expanding work.
- Keep the PR in draft while implementing, testing or awaiting required review. Mark it ready
  only after the acceptance criteria are met, required tests have passed and any required
  review is complete; ready PRs are eligible for auto-merge.
- Stay within the files listed under `Berører`. If the task needs another hotspot, say so in the
  issue instead of quietly widening the PR.
- Keep PRs small: engine and rendering in separate PRs, preferably under ~10 files. No drive-by
  reformatting or renames in shared files.
- Add new code in new files where reasonable (a new presenter, controller, service or test file)
  rather than growing a hotspot.
- Before every push: `git fetch origin main && git rebase origin/main`, then rerun the tests.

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
- A new feature gets its own specification file in `Spec/Implementasjon/`, instead of extending a
  shared file. `Skip.md` and `Bygninger.md` are indexes that link to those files.

## Tests

- New or changed game logic gets unit tests in `prototype/tests/test_<area>.gd`:

  ```gdscript
  extends "res://tests/test_suite.gd"

  func _run_tests() -> void:
	check_eq(BuildingConstants.ship_honor_threshold(3), 10, "first sailship needs honor")
	check(not ShipwreckRisk.is_exposed(docked_unit), "docked ship is safe")
```

  Tests run inside `tests/test_runner.tscn`, so autoloads (`GameState`, `GameSession`, ...) exist.
  Do not write standalone `extends SceneTree` test scripts for `--script`: autoloads are missing
  there, and CI rejects them outside `prototype/tests/`.
  `_run_tests()` may `await get_tree().process_frame` for tests that need a running scene.
- Bug fixes get a regression check that fails without the fix.
- `test_load_all` loads every script/scene/shader/resource; `test_turn_smoke` plays 40 turns in the
  real world scene. Keep both green; they catch most integration errors.
- New features get their own `prototype/tests/test_<area>.gd`. Do not grow `test_world_farmsteads.gd`,
  `test_world_farm_work.gd` or the `test_simulation*.gd` suite with unrelated checks; add a sibling
  file instead. World-scene coverage stays grouped (placement vs work) so CI does not multiply slow
  scene loads.
- `test_simulation` / `test_simulation_reproducible` / `test_simulation_events` play AI-only games
  without the world scene (`GameSimulation`): engine rules and balance, seed reproducibility, and
  events/exploration. Game logic must therefore work without rendering: put new rules in the engine
  and let rendering listen to signals.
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
