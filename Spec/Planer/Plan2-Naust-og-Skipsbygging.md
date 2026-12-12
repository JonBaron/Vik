# Plan 2 – Naust og Skipsbygging

> **Status:** bare delvis implementert, og implementasjonen avviker fra planen (naustet står ferdig ved
> gården, skip bygges på én tur, andre kostnader). Se `Spec/Implementasjon/Skip-rom-og-bygging.md` for dagens modell og
> hva som gjenstår (#11).

## Avhengigheter

Krever at Plan 1 (EventLogger) er implementert. `GameState.event_logger.log_event(...)` brukes gjennomgående.

## Arkitektur

```
Spiller klikker strand-tile
  → world.gd detekterer klikk
  → Åpner NaustOverlay (som LanghusOverlay)
    → Spiller velger skipsstørrelse + seil/årer
    → Klikker "Bygg naust" → GameState.place_naust(tile_pos)
    → Klikker "Bygg skip" → GameState.start_ship_construction(tile, rom, with_sail)
  → GameState.ship_constructions-kø teller ned per tur
  → ship_construction_completed.emit() → world.gd spawner spillerens skip
```

---

## Del 1: Bygnings-system i WorldGrid

### Endringer i `prototype/game_engine/tiles/tile_world.gd`

Legg til variabel øverst i klassen (etter `heightmap`-deklarasjonen):

```gdscript
# Buildings placed on tiles. Key: Vector2i tile_pos. Value: { "type": String, "built_tick": int }
var buildings: Dictionary = {}
```

Legg til disse fire metodene på slutten av filen:

```gdscript
## Place a building on tile_pos. Does NOT validate tile type or resources (GameState does that).
func place_building(tile_pos: Vector2i, building_type: String, built_tick: int = 0) -> void:
    buildings[tile_pos] = {"type": building_type, "built_tick": built_tick}

## Returns the building dict at tile_pos, or {} if none.
func get_building(tile_pos: Vector2i) -> Dictionary:
    return buildings.get(tile_pos, {})

## Returns true if tile_pos has a building of the given type.
func has_building(tile_pos: Vector2i, building_type: String) -> bool:
    return buildings.get(tile_pos, {}).get("type", "") == building_type

## Remove building at tile_pos (e.g. destroyed).
func remove_building(tile_pos: Vector2i) -> void:
    buildings.erase(tile_pos)
```

I `generate_world()`: legg til `buildings.clear()` etter `terrain_generated.emit()`.

---

## Del 2: Building-konstanter

### Ny fil: `prototype/game_engine/buildings/building_constants.gd`

```gdscript
extends RefCounted
class_name BuildingConstants

## Naust: boathouse / shipyard. Placed on beach tiles only.
const NAUST := {
    "id": "naust",
    "name": "Naust",
    "name_en": "Boathouse",
    "allowed_tiles": ["beach"],
    "cost": {"lumber": 10, "planks": 5},
    "description": "Skipsbyggeriplass ved stranden. Krever 10 tømmer og 5 planker."
}

## Ship construction costs by rom and propulsion choice.
## rom: number of rowing benches per side (2=færing, 4=snekke, 6=knarr, 8=langskip).
## with_sail: true adds cloth cost; false adds extra crops (food for oarsmen).
## Honor cost scales with ship size – reflects social capital needed to organise construction.
## Archaeological basis: Gokstad (rom~8) needed ~1500 iron nails. Scaled linearly.
static func get_ship_cost(rom: int, with_sail: bool) -> Dictionary:
    var cost := {
        "planks":     rom * 8,
        "iron":       rom * 6,
        "ship_parts": rom * 4,
        "honor":      get_ship_honor_cost(rom),
    }
    if with_sail:
        cost["cloth"] = rom * 3   # Sail cloth
    else:
        cost["crops"] = rom * 2   # Extra food for oarsmen (no sail = more rowing)
    return cost

## Honor (silver/prestige) required to build a ship. Small ships need none; large need a jarl's backing.
static func get_ship_honor_cost(rom: int) -> int:
    if rom <= 3: return 0
    if rom <= 5: return 5
    if rom <= 6: return 15
    return 30  # Langskip: needs a powerful jarl

## Build time in turns (seasons). Small ship = 2 seasons, large = 6.
static func get_ship_build_turns(rom: int) -> int:
    return clampi(rom - 1, 2, 6)

## Ship type display name from rom value.
static func get_ship_type_name(rom: int) -> String:
    if rom <= 2: return "Færing"
    if rom <= 4: return "Snekke"
    if rom <= 6: return "Knarr"
    return "Langskip"

## Generate unique hull variation parameters for a ship of given rom.
## All ships share the same "lest" (hull template) but get small variations.
## Returns a dict of variation params to store as ship metadata.
static func generate_ship_variant(rom: int) -> Dictionary:
    return {
        "rom": rom,
        "rib_count": rom * 2 + randi_range(-1, 1),  # Slight hull variation
        "bow_curve_offset": randf_range(-0.05, 0.05),
        "stern_curve_offset": randf_range(-0.05, 0.05),
        "sail_color_idx": randi() % 6,  # Index into Viking palette (set in world.gd)
    }
```

---

## Del 3: Naust og konstruksjonskø i GameState

### Endringer i `prototype/game_engine/game_state.gd`

**Legg til øverst (etter eksisterende const-linjer):**

```gdscript
const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")
```

**Nye signaler (legg til etter eksisterende signaler):**

```gdscript
## Emitted when a naust is successfully placed.
signal naust_placed(tile_pos: Vector2i)
## Emitted when a ship construction is complete. world.gd spawns the ship.
signal ship_construction_completed(naust_tile: Vector2i, rom: int, with_sail: bool, variant: Dictionary)
## Emitted each turn for UI to update construction progress.
signal ship_construction_updated(constructions: Array)
```

**Ny variabel (etter `var on_ship_exit`):**

```gdscript
# Active ship constructions.
# Each: { "naust_tile": Vector2i, "rom": int, "with_sail": bool,
#          "variant": Dictionary, "turns_left": int, "total_turns": int }
var ship_constructions: Array = []
```

**Ny metode – plasser naust:**

```gdscript
## Try to place a naust at tile_pos. Tile must be beach with no existing building.
## Returns true if successful.
func place_naust(tile_pos: Vector2i) -> bool:
    if not world_grid:
        return false
    var tile_type: String = world_grid.terrain[tile_pos.x][tile_pos.y]
    if tile_type != "beach":
        return false
    if not world_grid.get_building(tile_pos).is_empty():
        return false
    var cost: Dictionary = BuildingConstants.NAUST["cost"]
    if not spend_resources(cost):
        return false
    world_grid.place_building(tile_pos, "naust", tick_count)
    event_logger.log_event("human", "naust_placed", {
        "tile": [tile_pos.x, tile_pos.y], "cost": cost
    })
    naust_placed.emit(tile_pos)
    return true
```

**Ny metode – start skipsbygging:**

```gdscript
## Start building a ship at the naust on naust_tile.
## with_sail: true = seil, false = bare årer (ingen cloth-kostnad, men ekstra crops).
## Returns true if construction started.
func start_ship_construction(naust_tile: Vector2i, rom: int, with_sail: bool) -> bool:
    if not world_grid:
        return false
    if not world_grid.has_building(naust_tile, "naust"):
        return false
    for c in ship_constructions:
        if c["naust_tile"] == naust_tile:
            return false  # Naust already building
    var cost: Dictionary = BuildingConstants.get_ship_cost(rom, with_sail)
    if not spend_resources(cost):
        return false
    var turns: int = BuildingConstants.get_ship_build_turns(rom)
    var variant: Dictionary = BuildingConstants.generate_ship_variant(rom)
    ship_constructions.append({
        "naust_tile": naust_tile,
        "rom": rom,
        "with_sail": with_sail,
        "variant": variant,
        "turns_left": turns,
        "total_turns": turns
    })
    event_logger.log_event("human", "ship_construction_started", {
        "naust_tile": [naust_tile.x, naust_tile.y],
        "rom": rom, "with_sail": with_sail,
        "turns": turns, "cost": cost
    })
    ship_construction_updated.emit(ship_constructions)
    return true
```

**I `advance_turn()` – legg til etter matforbruk-seksjonen (før `turn_advanced.emit()`):**

```gdscript
var finished: Array = []
for construction in ship_constructions:
    construction["turns_left"] -= 1
    if construction["turns_left"] <= 0:
        finished.append(construction)
for construction in finished:
    ship_constructions.erase(construction)
    event_logger.log_event("human", "ship_construction_completed", {
        "naust_tile": [construction["naust_tile"].x, construction["naust_tile"].y],
        "rom": construction["rom"], "with_sail": construction["with_sail"]
    })
    ship_construction_completed.emit(
        construction["naust_tile"], construction["rom"],
        construction["with_sail"], construction["variant"]
    )
if not ship_constructions.is_empty() or not finished.is_empty():
    ship_construction_updated.emit(ship_constructions)
```

**I `reset_for_new_game()`:**

```gdscript
ship_constructions.clear()
```

---

## Del 4: Naust UI Overlay (som LanghusOverlay)

Naust UI følger nøyaktig samme mønster som Langhus UI:
- Extends `game_modal_overlay.gd`
- Har et artboard-bakgrunnsbilde (se grafikk-spec PART 6)
- Åpnes av `world.gd` ved klikk på naust-markøren

### Ny fil: `prototype/game_rendering/ui/naust/naust_overlay.gd`

```gdscript
extends "res://game_rendering/ui/common/game_modal_overlay.gd"
## Naust 2D UI overlay. Ship configuration and construction queue.

const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")

@onready var _artboard: Control = $CenterContainer/MainPanel/ArtboardCenter/Artboard
@onready var _modal_rect: Control = $CenterContainer
@onready var _resources_bar: HBoxContainer = $CenterContainer/MainPanel/ResourcesBar/ResourcesRow
@onready var _progress_label: Label = $CenterContainer/MainPanel/ProgressArea/ProgressLabel
@onready var _build_btn: Button = $CenterContainer/MainPanel/ProgressArea/BuildBtn

var _naust_tile: Vector2i = Vector2i(-1, -1)
var _selected_rom: int = 4         # Default: Snekke
var _with_sail: bool = true

## Call from world.gd when opening. tile_pos: the naust tile that was clicked.
func setup_for_naust(tile_pos: Vector2i) -> void:
    _naust_tile = tile_pos
    _refresh_ui()

func _ready() -> void:
    super._ready()
    gui_input.connect(_on_root_gui_input)
    GameState.ship_construction_updated.connect(_on_construction_updated)
    GameState.resources_changed.connect(_refresh_ui)
    _connect_artboard_slots()
    call_deferred("_scale_artboard_to_fit")
    call_deferred("_refresh_ui")

func _on_root_gui_input(event: InputEvent) -> void:
    if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
        return
    if not is_instance_valid(_modal_rect):
        return
    if not _modal_rect.get_global_rect().has_point(event.global_position):
        closed.emit()
        get_viewport().set_input_as_handled()

## Connect size-selector slots and sail-toggle slots in the artboard.
## Slot names in the artboard scene: SlotSmall, SlotMedium, SlotLarge, SlotSail, SlotOars.
func _connect_artboard_slots() -> void:
    if not is_instance_valid(_artboard):
        return
    for child in _artboard.get_children():
        match child.name:
            "SlotSmall":
                child.pressed.connect(func(): _selected_rom = 2; _refresh_ui())
            "SlotMedium":
                child.pressed.connect(func(): _selected_rom = 4; _refresh_ui())
            "SlotLarge":
                child.pressed.connect(func(): _selected_rom = 7; _refresh_ui())
            "SlotSail":
                child.pressed.connect(func(): _with_sail = true; _refresh_ui())
            "SlotOars":
                child.pressed.connect(func(): _with_sail = false; _refresh_ui())
    if _build_btn:
        _build_btn.pressed.connect(_on_build_pressed)

func _on_build_pressed() -> void:
    if _naust_tile == Vector2i(-1, -1):
        return
    # Check if naust already exists; if not, build naust first
    if not GameState.world_grid.has_building(_naust_tile, "naust"):
        if not GameState.place_naust(_naust_tile):
            return
    GameState.start_ship_construction(_naust_tile, _selected_rom, _with_sail)
    _refresh_ui()

func _refresh_ui() -> void:
    _update_resources_bar()
    _update_progress_display()

func _update_resources_bar() -> void:
    if not is_instance_valid(_resources_bar):
        return
    var cost: Dictionary = BuildingConstants.get_ship_cost(_selected_rom, _with_sail)
    for resource_block in _resources_bar.get_children():
        var rid: String = resource_block.name
        var amount_label = resource_block.get_node_or_null("AmountLabel") as Label
        if amount_label:
            var have: int = GameState.get_resource(rid)
            var need: int = cost.get(rid, 0)
            amount_label.text = "%d / %d" % [have, need]
            # Red if not enough
            amount_label.modulate = Color.RED if have < need else Color.WHITE

func _update_progress_display() -> void:
    if not is_instance_valid(_progress_label):
        return
    for c in GameState.ship_constructions:
        if c["naust_tile"] == _naust_tile:
            var pct: int = int((1.0 - float(c["turns_left"]) / float(c["total_turns"])) * 100)
            _progress_label.text = "%s – %d%% ferdig (%d sesonger igjen)" % [
                BuildingConstants.get_ship_type_name(c["rom"]),
                pct, c["turns_left"]
            ]
            if _build_btn:
                _build_btn.disabled = true
            return
    # No active construction
    var type_name: String = BuildingConstants.get_ship_type_name(_selected_rom)
    var turns: int = BuildingConstants.get_ship_build_turns(_selected_rom)
    var sail_str: String = "med seil" if _with_sail else "bare årer"
    _progress_label.text = "%s %s – %d sesonger byggetid" % [type_name, sail_str, turns]
    if _build_btn:
        var cost: Dictionary = BuildingConstants.get_ship_cost(_selected_rom, _with_sail)
        _build_btn.disabled = not GameState.has_resources(cost)

func _on_construction_updated(_constructions: Array) -> void:
    _refresh_ui()

const MAX_ARTBOARD_VIEW_FRACTION := 1.0
const ARTBOARD_BASE_SIZE := Vector2(2048, 1117)

func _scale_artboard_to_fit() -> void:
    if not is_instance_valid(_artboard):
        return
    var content: Control = _artboard.get_parent_control()
    if not is_instance_valid(content):
        return
    var view_size: Vector2 = content.size
    if view_size.x <= 0 or view_size.y <= 0:
        return
    var scale_x: float = view_size.x / ARTBOARD_BASE_SIZE.x
    var scale_y: float = view_size.y / ARTBOARD_BASE_SIZE.y
    var fit_scale: float = minf(scale_x, scale_y) * MAX_ARTBOARD_VIEW_FRACTION
    _artboard.custom_minimum_size = ARTBOARD_BASE_SIZE * fit_scale
    _artboard.scale = Vector2.ONE
```

### Scene-struktur `naust.tscn`

Kopierer strukturen fra `langhus.tscn` med disse endringene:
- Artboard bakgrunnsbilde: bruker Naust UI-bildet (PART 6 i grafikk-spec)
- Barn av Artboard:
  - `SlotSmall` (Button) – lille skip-ikon
  - `SlotMedium` (Button) – medium skip-ikon
  - `SlotLarge` (Button) – stort skip-ikon
  - `SlotSail` (Button) – seil-ikon
  - `SlotOars` (Button) – årer-ikon
- `ProgressArea` (VBoxContainer):
  - `ProgressLabel` (Label)
  - `BuildBtn` (Button, text: "Bygg skip")
- `ResourcesBar` (samme som langhus, men kun 6 ressurser: planks, iron, ship_parts, honor, cloth, crops)

---

## Del 5: Klikk og åpning i world.gd

### Naust-markør med klikk-area

```gdscript
func _create_naust_marker(tile_pos: Vector2i) -> void:
    var tile_size: float = world_grid.TILE_SIZE
    var wx: float = (tile_pos.x + 0.5) * tile_size
    var wz: float = (tile_pos.y + 0.5) * tile_size
    var height: float = terrain_renderer.get_terrain_surface_height_at(wx, wz)
    var node: Node3D = longhouse_scene.instantiate()
    node.name = "NaustMarker_%d_%d" % [tile_pos.x, tile_pos.y]
    node.position = Vector3(wx, height, wz)
    node.scale = Vector3.ONE * (tile_size / 60.0)
    add_child(node)
    _add_clickable_area(node, Vector3(15, 8, 10))
    node.set_meta("naust_tile", tile_pos)
```

### Åpne NaustOverlay ved klikk

Legg til preload i `world.gd`:

```gdscript
var naust_scene = preload("res://game_rendering/ui/naust/naust.tscn")
var naust_instance: Control = null
```

```gdscript
## Called when player clicks a clickable node. Check if it's a NaustMarker.
func _on_clickable_clicked(node: Node) -> void:
    if node.has_meta("naust_tile"):
        _open_naust_overlay(node.get_meta("naust_tile"))
    elif node == langhus_marker:
        _open_langhus_overlay()

func _open_naust_overlay(tile_pos: Vector2i) -> void:
    if naust_instance and is_instance_valid(naust_instance):
        naust_instance.queue_free()
    var overlay = naust_scene.instantiate()
    overlay.closed.connect(func(): naust_instance = null)
    $UI.add_child(overlay)
    overlay.setup_for_naust(tile_pos)
    naust_instance = overlay
```

### Koble GameState-signaler i `world.gd` `_ready()`

```gdscript
GameState.naust_placed.connect(_on_naust_placed)
GameState.ship_construction_completed.connect(_on_ship_construction_completed)
```

```gdscript
func _on_naust_placed(tile_pos: Vector2i) -> void:
    _create_naust_marker(tile_pos)

func _on_ship_construction_completed(naust_tile: Vector2i, rom: int, with_sail: bool, variant: Dictionary) -> void:
    _spawn_player_ship(naust_tile, rom, with_sail, variant)
```

### Spawn spillerens skip med variasjon

```gdscript
## Spawn a player-owned ship using variant parameters for uniqueness.
## All ships share the same hull template ("lest") but get small variations.
func _spawn_player_ship(naust_tile: Vector2i, rom: int, with_sail: bool, variant: Dictionary) -> void:
    var occupied = GameState.get_occupied_tile_positions()
    var water_tiles = world_grid.get_water_tiles_in_radius(naust_tile, 0.5, 2.0, occupied)
    if water_tiles.is_empty():
        push_warning("_spawn_player_ship: no water tile near naust %s" % str(naust_tile))
        return
    var water_tile: Vector2i = water_tiles[0]
    var use_oars: bool = not with_sail
    var ship = ShipGenerator.create_ship_from_rom(rom, false, with_sail, use_oars, 7)
    _apply_random_ship_colors(ship)
    ship.name = ShipNameGenerator.get_unique_name()
    # Store all variant data for hover tooltip and save/load
    ship.set_meta("rom", rom)
    ship.set_meta("rib_count", variant.get("rib_count", rom * 2))
    ship.set_meta("with_sail", with_sail)
    ship.set_meta("owner", "human")
    ship.set_meta("bow_curve_offset", variant.get("bow_curve_offset", 0.0))
    ship.set_meta("stern_curve_offset", variant.get("stern_curve_offset", 0.0))
    ship.set_meta("ship_type", BuildingConstants.get_ship_type_name(rom))
    _position_ship_at_tile(ship, water_tile)
    add_child(ship)
    ship.add_to_group("world_ships")
    ship.add_to_group("player_ships")
    GameState.event_logger.log_event("human", "player_ship_launched", {
        "ship_name": ship.name, "rom": rom, "with_sail": with_sail,
        "tile": [water_tile.x, water_tile.y]
    })
    print("  -> Player ship '%s' (rom %d, %s) launched from naust at %s" % [
        ship.name, rom, "seil" if with_sail else "årer", str(naust_tile)
    ])
```

---

## Del 6: Klikk på strand-tiles uten naust

For at spiller kan klikke på en strand-tile og starte prosessen uten at naust finnes først: NaustOverlay håndterer dette internt. `world.gd` trenger bare å detektere klikk på strand-tiles og åpne overlays.

Tillegg til tile-klikk-logikken i `world.gd`:

```gdscript
func _on_terrain_tile_clicked(tile_pos: Vector2i) -> void:
    if not world_grid:
        return
    var tile_type: String = world_grid.terrain[tile_pos.x][tile_pos.y]
    var building: Dictionary = world_grid.get_building(tile_pos)
    if tile_type == "beach":
        _open_naust_overlay(tile_pos)  # NaustOverlay handles both naust placement and ship build
```

---

## Filer som endres/opprettes

- Endret: `prototype/game_engine/tiles/tile_world.gd` – buildings-dictionary + 4 metoder
- Ny: `prototype/game_engine/buildings/building_constants.gd` – inkl. seil/årer-kostnad, ære-kostnad, `generate_ship_variant()`
- Endret: `prototype/game_engine/game_state.gd` – 3 signaler, `ship_constructions`, `place_naust()`, `start_ship_construction()`, `advance_turn()`-tillegg
- Ny: `prototype/game_rendering/ui/naust/naust_overlay.gd` – full overlay som LanghusOverlay
- Ny: `prototype/game_rendering/ui/naust/naust.tscn` – scene-struktur
- Endret: `prototype/game_rendering/world/world.gd` – tile-klikk, `_open_naust_overlay()`, naust-markør, `_spawn_player_ship()`
