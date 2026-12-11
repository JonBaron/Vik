# Plan 1 – EventLogger og Ære-karma

> Historisk plan: delen om ære som sølv/valuta er erstattet av #103. Se Spec/Implementasjon/Aere-og-handel.md.

## Avhengigheter

Ingen. Dette er grunnlaget for alle andre planer.

## Del A: EventLogger

### Ny fil: `prototype/game_engine/event_log/event_logger.gd`

```gdscript
extends RefCounted
class_name EventLogger

var _file: FileAccess = null

func open_session() -> void:
    var timestamp = Time.get_datetime_string_from_system().replace(":", "-")
    DirAccess.make_dir_recursive_absolute("user://logs")
    var path = "user://logs/session_%s.jsonl" % timestamp
    _file = FileAccess.open(path, FileAccess.WRITE)
    if not _file:
        push_error("EventLogger: Could not open log file at %s" % path)

func log_event(player_id: String, action: String, data: Dictionary = {}) -> void:
    if not _file:
        return
    var entry := {
        "tick": GameState.tick_count,
        "season": ["winter","spring","summer","autumn"][clampi(GameState.season,0,3)],
        "player_id": player_id,
        "action": action,
        "data": data
    }
    _file.store_line(JSON.stringify(entry))

func close_session() -> void:
    if _file:
        _file.close()
        _file = null
```

### Endringer i `prototype/game_engine/game_state.gd`

1. Legg til øverst i filen (etter eksisterende `const`-linjer):

```gdscript
const EventLogger = preload("res://game_engine/event_log/event_logger.gd")
var event_logger: EventLogger = null
```

2. I `_ready()` – åpne logger:

```gdscript
event_logger = EventLogger.new()
event_logger.open_session()
```

3. Wrap disse eksisterende metodene med logging (legg til `event_logger.log_event(...)` kall):

| Metode | Action-streng | Data |
|--------|--------------|------|
| `set_langhus_slot_active(slot_id, true)` | `"slot_activated"` | `{"slot": slot_id}` |
| `set_langhus_slot_active(slot_id, false)` | `"slot_deactivated"` | `{"slot": slot_id}` |
| `add_resource(id, amount)` | `"resource_gained"` | `{"resource": id, "amount": amount}` |
| `remove_resource(id, amount)` | `"resource_spent"` | `{"resource": id, "amount": amount}` |
| `advance_turn()` – starten | `"turn_started"` | `{"tick": tick_count, "season": season}` |
| `advance_turn()` – matforbruk | `"food_consumed"` | `{"amount": food_consumed, "population": langhus_population}` |
| `advance_turn()` – sultedød | `"population_died"` | `{"new_population": langhus_population}` |
| `register_ai_player_with_unit` | `"ship_arrived"` | `{"ship_id": ai_id, "tile": [tile_pos.x, tile_pos.y]}` |

4. Legg til wrapper-metode `resolve_event()` – erstatter direkte kall til `Events.apply_event_choice`:

```gdscript
func resolve_event(unit: Dictionary, choice: String) -> void:
    var ev_type: String = unit.get("event", {}).get("type", "unknown")
    event_logger.log_event("human", "event_responded", {"event_type": ev_type, "choice": choice})
    Events.apply_event_choice(unit, choice)
```

I `world.gd`: erstatt alle kall til `Events.apply_event_choice(unit, choice)` med `GameState.resolve_event(unit, choice)`.

5. Logg skip-spawning i `world.gd` `_on_request_ship_spawn()` – etter `GameState.register_ai_player_with_unit(...)`:

```gdscript
GameState.event_logger.log_event("world", "ship_spawned", {
    "ship_id": ship.name, "tile": [tile_pos.x, tile_pos.y],
    "rom": rom, "propulsion": "sail" if use_sail else "oars"
})
```

---

## Del B: Ære som Sølv/Karma

### Konsept

`honor`-ressursen representerer ære og sølv (samme i norrønt tankesett). Mengden ære bestemmer hvilken størrelse skip som seiler til langhuset. Lite ære → bare små færinger. Mye ære → store knarrar og langskip.

### Tabell: Ære → Skip-størrelse (`rom`)

| Ære | rom (romtall) | Skip-type |
|-----|--------------|-----------|
| 0–9 | 2–3 | Færing/liten jolle |
| 10–29 | 3–5 | Snekke |
| 30–59 | 5–6 | Knarr |
| 60+ | 6–8 | Langskip |

### Ny hjelpefunksjon i `game_state.gd`

```gdscript
## Returns a random rom value biased by current honor (silver/prestige).
func get_honor_biased_rom() -> int:
    var h: int = get_resource("honor")
    var rom_min: int
    var rom_max: int
    if h < 10:
        rom_min = 2; rom_max = 3
    elif h < 30:
        rom_min = 3; rom_max = 5
    elif h < 60:
        rom_min = 5; rom_max = 6
    else:
        rom_min = 6; rom_max = 8
    return randi_range(rom_min, rom_max)
```

### Endring i `world.gd` `_on_request_ship_spawn()`

Erstatt:

```gdscript
var rom = randi_range(2, 8)
```

Med:

```gdscript
var rom = GameState.get_honor_biased_rom()
```

Legg til ære i spawn-loggen:

```gdscript
GameState.event_logger.log_event("world", "ship_spawned", {
    "ship_id": ship.name, "tile": [tile_pos.x, tile_pos.y],
    "rom": rom, "honor_at_spawn": GameState.get_resource("honor"),
    "propulsion": "sail" if use_sail else "oars"
})
```

### Endring i `resource_constants.gd`

Endre kommentaren for SlotJarl til:

```gdscript
const HONOR := "honor"           # SlotJarl (ære/sølv – bestemmer skip-karma)
```

---

## Filer som endres/opprettes

- Ny: `prototype/game_engine/event_log/event_logger.gd`
- Endret: `prototype/game_engine/game_state.gd` – EventLogger + `get_honor_biased_rom()` + `resolve_event()`
- Endret: `prototype/game_rendering/world/world.gd` – bruk `resolve_event()`, bruk `get_honor_biased_rom()`, logg spawn
- Endret: `prototype/game_engine/economy/resource_constants.gd` – kommentaroppdatering
