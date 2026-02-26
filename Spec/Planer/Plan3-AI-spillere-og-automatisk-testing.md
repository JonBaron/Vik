# Plan 3 – AI-spillere og automatisk testing

## Avhengigheter

Krever Plan 1 (EventLogger). Plan 2 (Naust) ikke påkrevd for V1, men AI vil bygge naust i V2.

## Prinsipp

AI-en kaller **nøyaktig de samme metodene** som en menneskespiller kaller via UI. Ingen særbehandling i `game_state.gd`. AI-en er en observatør som reagerer på signaler og tar beslutninger.

```
turn_advanced signal
  → AiPlayerController._on_turn_advanced()
    → _decide_slots()        → GameState.set_langhus_slot_active(...)
    → _decide_pending_events() → GameState.resolve_event(unit, "yes"/"no")
  → Alle kall logges via EventLogger → session.jsonl
  → LLM-agent leser logg → skriver ny ai_player_controller.gd V2
```

---

## Del 1: AiPlayerController

### Ny fil: `prototype/game_engine/ai/ai_player_controller.gd`

```gdscript
extends RefCounted
class_name AiPlayerController
## AI decision-maker for one player. Observes GameState and calls the same
## public methods a human would. Triggered by GameState signals.
## V1: manages langhus slots and responds to events for the human player's state.
## This class does NOT modify GameState directly except through its public API.

## Called once at game start to connect signals.
func activate() -> void:
    GameState.turn_advanced.connect(_on_turn_advanced)
    print("AiPlayerController: activated.")

## Called to disconnect signals (e.g. when switching to human player).
func deactivate() -> void:
    if GameState.turn_advanced.is_connected(_on_turn_advanced):
        GameState.turn_advanced.disconnect(_on_turn_advanced)
    print("AiPlayerController: deactivated.")

## Called automatically each turn. Decides which slots to activate.
func _on_turn_advanced(_tick: int, _season: int) -> void:
    _decide_slots()
    _decide_pending_events()

## Core slot decision: priority order food → lumber → iron chain → ship parts.
func _decide_slots() -> void:
    var pop: int = GameState.langhus_population
    if pop == 0:
        return

    # Desired slot priority order (most important first)
    var priority: Array[String] = [
        "SlotFarmer",      # Food: always first
        "SlotLumber",      # Raw wood
        "SlotCarpenter",   # Planks (needs lumber)
        "SlotBogiron",     # Raw iron
        "SlotSmith",       # Smelted iron (needs bog_iron)
        "SlotShipbuilder", # Ship parts (needs iron + planks)
        "SlotHearder",     # Wool
        "SlotWeaver",      # Cloth (needs wool)
        "SlotJarl",        # Honor/silver
    ]

    # Adaptive: add second farmer if crops buffer is low
    var crops: int = GameState.get_resource("crops")
    if crops < GameState.langhus_population * 2 and priority.count("SlotFarmer") < 2:
        priority.insert(1, "SlotFarmer")

    # Build desired set (no duplicates, limited to pop count)
    var desired: Array[String] = []
    var seen: Dictionary = {}
    for slot in priority:
        if desired.size() >= pop:
            break
        if slot in seen:
            continue
        seen[slot] = true
        desired.append(slot)

    # Deactivate slots not in desired
    for slot_id in GameState.active_langhus_slots.keys():
        if slot_id not in desired:
            GameState.set_langhus_slot_active(slot_id, false)

    # Activate slots in desired
    for slot_id in desired:
        if not GameState.is_langhus_slot_active(slot_id):
            GameState.set_langhus_slot_active(slot_id, true)

## Respond to any pending ship events. Called after turn advancement.
func _decide_pending_events() -> void:
    for ai in GameState.ai_players:
        for unit in ai.units:
            if unit.get("event") and not unit.get("event_resolved", false):
                var choice: String = _evaluate_event(unit["event"])
                GameState.resolve_event(unit, choice)

## Evaluate an event and return "yes" or "no".
func _evaluate_event(ev: Dictionary) -> String:
    var ev_type: String = ev.get("type", "")
    match ev_type:
        "Raiders":
            return "yes"  # No choice; result is forced
        "WorkSeekers":
            # Accept if food buffer is sufficient (crops > population * 3)
            return "yes" if GameState.get_resource("crops") > GameState.langhus_population * 3 else "no"
        "Trade":
            return _evaluate_trade(ev.get("data", {}))
        _:
            return "no"

## Accept trade if the received resource is at least as useful as what is given.
func _evaluate_trade(data: Dictionary) -> String:
    var from_id: String = data.get("resource_from", "")
    var to_id: String = data.get("resource_to", "")
    if from_id.is_empty() or to_id.is_empty():
        return "no"
    # Usefulness ranking (higher = more useful to keep). Updated by LLM from log analysis.
    var usefulness: Dictionary = {
        "crops": 10, "lumber": 8, "planks": 7, "bog_iron": 6,
        "iron": 7, "ship_parts": 9, "cloth": 4, "wool": 3, "honor": 5
    }
    var giving_up: int = usefulness.get(from_id, 5)
    var receiving: int = usefulness.get(to_id, 5)
    return "yes" if receiving >= giving_up else "no"
```

---

## Del 2: Integrasjon i GameSession

### Endringer i `prototype/game_engine/game_session.gd`

Legg til øverst (etter eksisterende `var`-deklarasjoner):

```gdscript
const AiPlayerController = preload("res://game_engine/ai/ai_player_controller.gd")

## Active AI controller. null = human is playing. Set via use_ai_controller().
var ai_controller: AiPlayerController = null
```

Ny metode:

```gdscript
## Enable AI to play on behalf of the human player. Call before or after start_new_game().
func use_ai_controller() -> void:
    if ai_controller:
        ai_controller.deactivate()
    ai_controller = AiPlayerController.new()
    ai_controller.activate()

## Disable AI controller (human takes over).
func use_human_controller() -> void:
    if ai_controller:
        ai_controller.deactivate()
        ai_controller = null
```

---

## Del 3: Headless Test Runner

### Ny fil: `prototype/game_engine/ai/headless_test_runner.gd`

Dette scriptet kjøres kun via `--script`-flagget i headless-modus. Det registreres IKKE som autoload i `project.godot`.

```gdscript
extends Node
## Headless test runner: runs N turns automatically with AI controller.
## NOT an autoload. Run with: godot --headless --script game_engine/ai/headless_test_runner.gd
## Requires: GameState and GameSession autoloads are in project.godot.

const MAX_TURNS: int = 40  # 40 seasons = 10 in-game years

var _turn_count: int = 0
var _ai: AiPlayerController = null

func _ready() -> void:
    print("HeadlessTestRunner: Starting %d-turn simulation..." % MAX_TURNS)
    await get_tree().process_frame
    _setup()

func _setup() -> void:
    # Create and register a minimal WorldGrid
    var WorldGridScript = load("res://game_engine/tiles/tile_world.gd")
    var wg = WorldGridScript.new()
    add_child(wg)
    GameSession.start_new_game(wg)

    _ai = AiPlayerController.new()
    _ai.activate()

    print("HeadlessTestRunner: World ready. Running turns...")
    _run_next_turn()

func _run_next_turn() -> void:
    if _turn_count >= MAX_TURNS or GameState.langhus_population <= 0:
        _finish()
        return
    _turn_count += 1
    GameState.advance_turn()
    await get_tree().process_frame
    _run_next_turn()

func _finish() -> void:
    var reason: String = "completed" if _turn_count >= MAX_TURNS else "game_over"
    print("HeadlessTestRunner: Simulation %s after %d turns." % [reason, _turn_count])
    print("  Final population: %d" % GameState.langhus_population)
    print("  Final resources: %s" % JSON.stringify(GameState.resources))
    print("  Log: %%APPDATA%%\\Godot\\app_userdata\\Vik\\logs\\")
    if _ai:
        _ai.deactivate()
    get_tree().quit()
```

### Kjørekommando (PowerShell)

```powershell
$GodotExe = "C:\Path\To\Godot_v4.x-stable_win64.exe"
$ProjectPath = "C:\Users\JonHermansen\Documents\Vik-code\Vik\prototype"
& $GodotExe --headless --path $ProjectPath --script "game_engine/ai/headless_test_runner.gd"
```

Logg skrives til: `%APPDATA%\Godot\app_userdata\Vik\logs\session_*.jsonl`

---

## Del 4: Logg-analyse-arbeidsflyt

### Steg for å forbedre AI etter simulering

1. Kjør headless-simulering (se kommando ovenfor)
2. Åpne loggfilen: `%APPDATA%\Godot\app_userdata\Vik\logs\session_*.jsonl`
3. Send logg + gjeldende AI-kode til LLM med denne prompten:

```
Du er en spillutvikler-assistent. Analyser denne spilloggen fra et norrønt bygge-spill.
Spilloggen er JSONL-format: en hendelse per linje med feltene:
  tick, season, player_id, action, data

OPPGAVE:
1. Identifiser ineffektive AI-beslutninger
   (f.eks. "aktiverte SlotWeaver uten å ha ull", "avslo WorkSeekers med nok mat")
2. Finn mønstre over tid
   (f.eks. "AI sulter alltid rundt tur 8 fordi SlotFarmer deaktiveres for tidlig")
3. Foreslå konkrete endringer til _decide_slots() og _evaluate_event()
4. Skriv ut komplett, oppdatert ai_player_controller.gd

Gjeldende ai_player_controller.gd:
[LIMER INN KODEN HER]

Spillogg (JSONL):
[LIMER INN LOGGINNHOLDET HER]
```

---

## Del 5: Mappestruktur etter alle tre planer

```
prototype/game_engine/
├── ai/
│   ├── ai_ship_controller.gd       # Eksisterende: beveger NPC-skip
│   ├── ai_player_controller.gd     # NY (Plan 3): beslutningslogikk
│   └── headless_test_runner.gd     # NY (Plan 3): automatisk testkjøring
├── buildings/
│   └── building_constants.gd       # NY (Plan 2): naust + skipskostnader
├── event_log/
│   └── event_logger.gd             # NY (Plan 1): JSONL-logging
├── game_state.gd                   # Endret: alle tre planer
└── game_session.gd                 # Endret: use_ai_controller()

prototype/game_rendering/ui/
├── langhus/                        # Eksisterende
├── naust/                          # NY (Plan 2)
│   ├── naust_overlay.gd
│   └── naust.tscn
└── common/
    └── game_modal_overlay.gd       # Eksisterende base-klasse

Spec/Planer/
├── Plan1-EventLogger-og-Aere-karma.md
├── Plan2-Naust-og-Skipsbygging.md
└── Plan3-AI-spillere-og-automatisk-testing.md
```

### Designprinsipper å overholde

- `ai_player_controller.gd` kaller **aldri** interne variabler i GameState direkte – kun offentlige metoder
- `headless_test_runner.gd` registreres **ikke** som autoload i `project.godot`
- Ingen ny global state – AI-logikk lever i `AiPlayerController`-instansen
- Logg-formatet (JSONL) er stabilt: nye actions legges til, eksisterende endres ikke

---

## Filer som endres/opprettes

- Ny: `prototype/game_engine/ai/ai_player_controller.gd`
- Ny: `prototype/game_engine/ai/headless_test_runner.gd`
- Endret: `prototype/game_engine/game_session.gd` – `use_ai_controller()` / `use_human_controller()`
