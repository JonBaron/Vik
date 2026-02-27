# Plan 7 – Større verden, tåke og oppdagelse

## Avhengigheter

Krever Plan 1 (EventLogger). Plan 2 (Naust) anbefalt for at spilleren faktisk har skip.
Plan 3 (AI) anbefalt for at andre settlementar har fungerende logikk.

## Konsept

Spilleren starter i et lite kjent hjørne av en stor verden. Alt utenfor nærmiljøet er tåke.
For å oppdage verden – andre landsbyar, ressurser, handelsmuligheter – må spilleren bygge skip
og seile ut. Fremmede skip kan fremdeles dukke opp fra tåken, som handelsmenn eller plyndrere
fra steder spilleren ikke kjenner.

```
Spillerens langhus
  → Avslører 4 tiles rundt seg (statisk synlighet)
  → Spillerens skip avslører 3 tiles rundt seg (dynamisk, oppdateres per tur)

Ukjente AI-settlementar
  → Skjult (usynlig i 3D) inntil oppdaget
  → Kan sende skip til spilleren selv om de er uoppdaget (handel, plyndring)
  → Oppdagelse: spillers skip innen 3 tiles av AI-langhus → settlement_discovered-event

NPC-skip fra kanten
  → Kommer fra havet (uansett oppdagelse) som nå
  → Ære bestemmer størrelse (Plan 1)
```

---

## Del 1: Større verden

### Endringer i `prototype/game_engine/game_session.gd`

Endre standardstørrelse fra 32 til 128:

```gdscript
var pending_new_game_grid_size: int = 128
```

128×128 tiles × 32m/tile = 4096m × 4096m ≈ 4km × 4km.

### Endring i `prototype/game_engine/tiles/tile_world.gd`

Havringen rundt kanten (for skip-spawning og naturlig begrensning) skalerer automatisk med `grid_size`.
Startområdet (5×5) beregnes alltid i sentrum. Ingen andre endringer nødvendig i world-logikken.

### Validering av TerrainRenderer med 128×128

`terrain_renderer.gd` bygger én sammenhengende mesh for hele verdenen. For 128×128 med
4 subdivisions per tile = ~524 288 triangler. Dette kan være tungt.

**V1:** Test om 128×128 kjører akseptabelt. Reduser til 64×64 hvis for tregt.

**Endre i `prototype/game_engine/game_session.gd` for enkel tilpasning:**

```gdscript
## World sizes: 64 = liten test (2km), 128 = standard (4km), 256 = stor (8km, krev chunk-rendering)
var pending_new_game_grid_size: int = 128
```

### Kamera-rekkevidden i `world.gd`

Søk etter der kamera-Pan-limit er satt (typisk i `camera/` eller i `world.gd`). Endre slik at
grensen er `grid_size * TILE_SIZE` i stedet for en hardkodet verdi.

Eksempel: finn og erstatt `clamp(... 0.0, 32 * 32.0 ...)` med:

```gdscript
var world_size: float = world_grid.grid_size * world_grid.TILE_SIZE
# Bruk world_size som maks for kamera-pan i X og Z
```

---

## Del 2: WorldDiscovery – spilllogikk for tåke

### Ny fil: `prototype/game_engine/discovery/world_discovery.gd`

```gdscript
extends RefCounted
class_name WorldDiscovery
## Tracks which tiles the human player has explored (fog of war).
## Also holds the list of AI settlements and discovery state.
## Owned by GameState. One instance per game session.

## Tile visibility states
const HIDDEN := 0      # Never seen
const EXPLORED := 1    # Previously seen (greyed out in future; for now: fully visible)
const VISIBLE := 2     # Currently visible (within sight range of langhus or ship)

var grid_size: int = 128

## 2D array [x][y] → int (HIDDEN / EXPLORED / VISIBLE)
var visibility: Array[Array] = []

## AI settlements placed at world gen. Each:
## { "tile": Vector2i, "player_id": String, "discovered": bool, "has_sent_ship": bool }
var ai_settlements: Array = []

## Sight radius around langhus (static, always visible)
const LANGHUS_SIGHT_RADIUS: int = 4

## Sight radius around any ship
const SHIP_SIGHT_RADIUS: int = 3

## Discovery radius: how close a player's ship must be to discover an AI settlement
const DISCOVERY_RADIUS: int = 3


func setup(size: int) -> void:
    grid_size = size
    visibility.clear()
    for x in range(grid_size):
        visibility.append([])
        for y in range(grid_size):
            visibility[x].append(HIDDEN)


## Reveal tiles around a center tile within radius. Marks them VISIBLE (and EXPLORED).
## Returns Array[Vector2i] of newly revealed tiles (for rendering update).
func reveal_around(center: Vector2i, radius: int) -> Array:
    var newly_revealed: Array = []
    for dx in range(-radius, radius + 1):
        for dy in range(-radius, radius + 1):
            var tx: int = center.x + dx
            var ty: int = center.y + dy
            if tx < 0 or tx >= grid_size or ty < 0 or ty >= grid_size:
                continue
            var pos := Vector2i(tx, ty)
            var prev: int = visibility[tx][ty]
            visibility[tx][ty] = VISIBLE
            if prev == HIDDEN:
                newly_revealed.append(pos)
    return newly_revealed


## Reset all VISIBLE tiles to EXPLORED (called at end of turn; ships move).
## In V1 we keep all as VISIBLE for simplicity; revisit in V2.
func reset_visible_to_explored() -> void:
    for x in range(grid_size):
        for y in range(grid_size):
            if visibility[x][y] == VISIBLE:
                visibility[x][y] = EXPLORED


## Returns true if an AI settlement at settlement_tile is within discovery radius of ship_tile.
func check_discovery(ship_tile: Vector2i) -> Dictionary:
    for settlement in ai_settlements:
        if settlement["discovered"]:
            continue
        var d: Vector2i = settlement["tile"] - ship_tile
        if abs(d.x) <= DISCOVERY_RADIUS and abs(d.y) <= DISCOVERY_RADIUS:
            settlement["discovered"] = true
            return settlement
    return {}


## Register an AI settlement (called at world gen).
func register_ai_settlement(tile: Vector2i, player_id: String) -> void:
    ai_settlements.append({
        "tile": tile,
        "player_id": player_id,
        "discovered": false,
        "has_sent_ship": false
    })


## Returns all discovered settlements (for rendering).
func get_discovered_settlements() -> Array:
    var out: Array = []
    for s in ai_settlements:
        if s["discovered"]:
            out.append(s)
    return out
```

---

## Del 3: Integrasjon i GameState

### Endringer i `prototype/game_engine/game_state.gd`

**Legg til øverst:**

```gdscript
const WorldDiscovery = preload("res://game_engine/discovery/world_discovery.gd")
```

**Ny variabel:**

```gdscript
## Fog of war: tracks explored tiles and AI settlements.
var discovery: WorldDiscovery = null
```

**Nytt signal:**

```gdscript
## Emitted when new tiles are revealed (fog lifted). tiles: Array[Vector2i].
signal tiles_revealed(tiles: Array)
## Emitted when an AI settlement is discovered for the first time.
signal settlement_discovered(settlement: Dictionary)
```

**I `reset_for_new_game()`:**

```gdscript
if world_grid:
    discovery = WorldDiscovery.new()
    discovery.setup(world_grid.grid_size)
    # Reveal starting area around langhus
    var center: Vector2i = world_grid.get_start_center_tile()
    var revealed: Array = discovery.reveal_around(center, WorldDiscovery.LANGHUS_SIGHT_RADIUS)
    if not revealed.is_empty():
        tiles_revealed.emit(revealed)
```

**I `advance_turn()` – etter ship movement (etter `AiShipController.process_ai_turn(...)`):**

```gdscript
# Fog of war: reveal tiles around player's ships and check discovery
if discovery:
    var all_revealed: Array = []
    for ship in get_tree().get_nodes_in_group("player_ships"):
        if not is_instance_valid(ship):
            continue
        var ship_tile: Vector2i = _get_tile_for_node(ship)
        if ship_tile == Vector2i(-1, -1):
            continue
        var revealed: Array = discovery.reveal_around(ship_tile, WorldDiscovery.SHIP_SIGHT_RADIUS)
        all_revealed.append_array(revealed)
        # Check for settlement discovery
        var found: Dictionary = discovery.check_discovery(ship_tile)
        if not found.is_empty():
            event_logger.log_event("human", "settlement_discovered", {
                "tile": [found["tile"].x, found["tile"].y],
                "player_id": found["player_id"]
            })
            settlement_discovered.emit(found)
    if not all_revealed.is_empty():
        tiles_revealed.emit(all_revealed)
```

**Ny hjelpemetode (legges til i game_state.gd):**

```gdscript
## Get tile position for a ship node using its current world position and world_grid.
func _get_tile_for_node(node: Node3D) -> Vector2i:
    if not world_grid:
        return Vector2i(-1, -1)
    var tile_size: float = world_grid.TILE_SIZE
    var tx: int = int(node.global_position.x / tile_size)
    var ty: int = int(node.global_position.z / tile_size)
    if tx < 0 or tx >= world_grid.grid_size or ty < 0 or ty >= world_grid.grid_size:
        return Vector2i(-1, -1)
    return Vector2i(tx, ty)
```

---

## Del 4: AI-settlementar ved world gen

### Endringer i `prototype/game_engine/game_session.gd`

AI-settlementar plasseres når verden er generert. Legg til ny metode og koble inn i `start_new_game()`:

```gdscript
## Number of AI settlements to place in the world (adjust based on world size).
const AI_SETTLEMENT_COUNT: int = 5

## Minimum tile distance from human start and from each other.
const AI_SETTLEMENT_MIN_DIST: int = 20
```

Legg til kall i `start_new_game()` etter `tile_world_node.generate_world()`:

```gdscript
_place_ai_settlements(tile_world_node)
```

**Ny metode:**

```gdscript
func _place_ai_settlements(wg: Node) -> void:
    if not GameState.discovery:
        return
    var human_center: Vector2i = wg.get_start_center_tile()
    var placed: Array[Vector2i] = []
    var attempts: int = 0
    var max_attempts: int = 500

    while placed.size() < AI_SETTLEMENT_COUNT and attempts < max_attempts:
        attempts += 1
        var rx: int = randi_range(5, wg.grid_size - 5)
        var ry: int = randi_range(5, wg.grid_size - 5)
        var candidate := Vector2i(rx, ry)

        # Must be on buildable land (meadow, clearing, farmland)
        var tile_type: String = wg.terrain[rx][ry]
        if tile_type not in ["meadow", "clearing", "farmland"]:
            continue

        # Must be far enough from human start
        var dist_human: int = (candidate - human_center).length()
        if dist_human < AI_SETTLEMENT_MIN_DIST:
            continue

        # Must be far enough from other AI settlements
        var too_close: bool = false
        for p in placed:
            if (candidate - p).length() < AI_SETTLEMENT_MIN_DIST:
                too_close = true
                break
        if too_close:
            continue

        var ai_id: String = "ai_settlement_%d" % placed.size()
        placed.append(candidate)
        GameState.discovery.register_ai_settlement(candidate, ai_id)

        # Register as game entity in players list
        players.append({"id": ai_id, "is_human": false, "langhus_tile": candidate})

    print("GameSession: Placed %d AI settlements." % placed.size())
```

---

## Del 5: Discovery Event (ny event-type)

### Endringer i `prototype/game_engine/event/events.gd`

Legg til ny statisk metode for å generere en oppdagelses-hendelse:

```gdscript
## Generate event for discovering an AI settlement. Called from world.gd on settlement_discovered signal.
static func generate_discovery_event(settlement: Dictionary) -> Dictionary:
    return {
        "type": "SettlementDiscovered",
        "title": "Ukjent landsby oppdaget",
        "body": "Skipet ditt seiler inn i ukjent farvann og oppdager en landsby. Vil du sende en hilsen?",
        "data": {"settlement_player_id": settlement.get("player_id", ""), "tile": settlement.get("tile", Vector2i.ZERO)}
    }
```

### Endringer i `prototype/game_rendering/world/world.gd`

Koble discovery-signal i `_ready()`:

```gdscript
GameState.settlement_discovered.connect(_on_settlement_discovered)
```

```gdscript
func _on_settlement_discovered(settlement: Dictionary) -> void:
    var ev: Dictionary = Events.generate_discovery_event(settlement)
    _show_event_modal(ev)
    # Create a visual marker for the discovered settlement
    _create_ai_langhus_marker(settlement["tile"])

## Create a 3D longhouse marker at tile_pos for a newly discovered AI settlement.
func _create_ai_langhus_marker(tile_pos: Vector2i) -> void:
    var tile_size: float = world_grid.TILE_SIZE
    var wx: float = (tile_pos.x + 0.5) * tile_size
    var wz: float = (tile_pos.y + 0.5) * tile_size
    var height: float = terrain_renderer.get_terrain_surface_height_at(wx, wz)
    var node: Node3D = longhouse_scene.instantiate()
    node.name = "AiLanghus_%d_%d" % [tile_pos.x, tile_pos.y]
    node.position = Vector3(wx, height, wz)
    node.scale = Vector3.ONE * (world_grid.TILE_SIZE / 30.0)
    node.modulate = Color(0.8, 0.7, 0.6)  # Slightly different tint from player's langhus
    add_child(node)
    node.add_to_group("ai_langhus_markers")
```

---

## Del 6: Fog-rendering i 3D

Tåken implementeres som et stort flatt plan (MeshInstance3D) som dekker hele kart-overflaten,
med en ShaderMaterial som bruker en tåke-tekstur. Teksturen er ett piksel per tile:
svart (ugjennomsiktig) = uoppdaget, gjennomsiktig = sett.

### Ny fil: `prototype/game_rendering/world/fog_overlay.gd`

```gdscript
extends MeshInstance3D
class_name FogOverlay
## 3D fog-of-war overlay plane. Covers the entire world.
## Uses a ShaderMaterial that samples a fog texture (1px per tile).
## Explored tiles are transparent; hidden tiles are dark.

var _fog_image: Image = null
var _fog_texture: ImageTexture = null
var _grid_size: int = 0

## Call once after terrain is generated.
func setup(grid_size: int, tile_size: float) -> void:
    _grid_size = grid_size
    var world_size: float = grid_size * tile_size

    # Create a plane mesh covering the entire world
    var plane := PlaneMesh.new()
    plane.size = Vector2(world_size, world_size)
    mesh = plane

    # Position the plane slightly above sea level (below camera, above terrain peaks)
    position = Vector3(world_size * 0.5, 80.0, world_size * 0.5)

    # Create fog image: all black (fully hidden) at start
    _fog_image = Image.create(grid_size, grid_size, false, Image.FORMAT_RGBA8)
    _fog_image.fill(Color(0.0, 0.0, 0.0, 0.88))
    _fog_texture = ImageTexture.create_from_image(_fog_image)

    # Apply shader material
    var mat := ShaderMaterial.new()
    mat.shader = load("res://game_rendering/world/fog_shader.gdshader") as Shader
    mat.set_shader_parameter("fog_tex", _fog_texture)
    material_override = mat


## Reveal tiles at the given positions (make transparent in fog texture).
func reveal_tiles(tiles: Array) -> void:
    if not _fog_image or tiles.is_empty():
        return
    for tile_pos in tiles:
        var tp := tile_pos as Vector2i
        if tp.x < 0 or tp.x >= _grid_size or tp.y < 0 or tp.y >= _grid_size:
            continue
        _fog_image.set_pixel(tp.x, tp.y, Color(0.0, 0.0, 0.0, 0.0))  # Fully transparent
    _fog_texture.update(_fog_image)
```

### Ny fil: `prototype/game_rendering/world/fog_shader.gdshader`

```glsl
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform sampler2D fog_tex : hint_default_black, filter_nearest;

void fragment() {
    // UV maps the plane from (0,0) to (1,1) = entire world
    vec4 fog = texture(fog_tex, UV);
    ALBEDO = vec3(0.04, 0.04, 0.06);  // Very dark blue-black fog
    ALPHA = fog.a;
}
```

### Integrasjon i `world.gd`

Legg til variabel øverst:

```gdscript
var _fog_overlay: FogOverlay = null
```

Opprett fog overlay i `_on_terrain_generated()`, etter `_create_langhus_marker()`:

```gdscript
_setup_fog_overlay()
```

```gdscript
func _setup_fog_overlay() -> void:
    if _fog_overlay and is_instance_valid(_fog_overlay):
        _fog_overlay.queue_free()
    var overlay := FogOverlay.new()
    overlay.name = "FogOverlay"
    add_child(overlay)
    overlay.setup(world_grid.grid_size, world_grid.TILE_SIZE)
    _fog_overlay = overlay
    # Connect to tiles_revealed signal
    GameState.tiles_revealed.connect(_on_tiles_revealed)
    # Reveal starting area immediately (matches what WorldDiscovery already revealed)
    if GameState.discovery:
        var center: Vector2i = world_grid.get_start_center_tile()
        var start_tiles: Array = GameState.discovery.reveal_around(
            center, WorldDiscovery.LANGHUS_SIGHT_RADIUS
        )
        overlay.reveal_tiles(start_tiles)

func _on_tiles_revealed(tiles: Array) -> void:
    if _fog_overlay and is_instance_valid(_fog_overlay):
        _fog_overlay.reveal_tiles(tiles)
```

---

## Del 7: NPC-skip fra tåken (uendret atferd)

NPC-skip (fra AI-settlements og fra kanten av kartet) skal fremdeles komme på besøk selv
om spilleren ikke har oppdaget dem. Dette er allerede implementert: `request_ship_spawn`
spawner skip på kanten av kartet uavhengig av discovery-systemet.

**Fremtidig forbedring (V2):** NPC-skip kan komme spesifikt fra oppdagede AI-settlements
(spawner nær settlement-tile i stedet for random kant-tile).

For V1: ingen endringer. Eksisterende spawn-system fungerer.

---

## Del 8: Kart-edge og verdens grenser

Med 128×128 tiles er havet rundt kanten viktig. Eksisterende kode genererer allerede
havring rundt kanten. Verifiser at:
1. `get_random_edge_deep_sea_tile()` fungerer med 128×128 (det skal den, den itererer `grid_size`)
2. Skip kan navigere fra kanten til sentrum (128 tiles = 128 steg maks, kan ta mange turer)

**Optionalt:** Øk skip-hastigheten (steg per tur) fra 1 tile til 3–5 tiles for større kart.
Dette gjøres i `ai_ship_controller.gd` ved å flytte skip flere steg per `process_ai_turn()`-kall,
eller ved å kalle `process_ai_turn()` N ganger per tur.

---

## Mappestruktur etter Plan 7

```
prototype/game_engine/
├── discovery/
│   └── world_discovery.gd          # NY: fog of war + settlement tracking
└── game_state.gd                   # Endret: discovery-instans, reveal-logikk, signals

prototype/game_rendering/world/
├── fog_overlay.gd                  # NY: 3D fog plane
└── fog_shader.gdshader             # NY: shader for fog texture
world.gd                            # Endret: setup fog, discovery events, AI markers

prototype/game_engine/game_session.gd   # Endret: grid_size=128, _place_ai_settlements()
prototype/game_engine/event/events.gd   # Endret: generate_discovery_event()
```

---

## Filer som endres/opprettes

- Ny: `prototype/game_engine/discovery/world_discovery.gd`
- Ny: `prototype/game_rendering/world/fog_overlay.gd`
- Ny: `prototype/game_rendering/world/fog_shader.gdshader`
- Endret: `prototype/game_engine/game_state.gd` – discovery-instans, `tiles_revealed`/`settlement_discovered` signaler, `_get_tile_for_node()`, advance_turn-tillegg
- Endret: `prototype/game_engine/game_session.gd` – grid_size=128, `_place_ai_settlements()`
- Endret: `prototype/game_engine/event/events.gd` – `generate_discovery_event()`
- Endret: `prototype/game_rendering/world/world.gd` – fog setup, `_on_tiles_revealed()`, `_on_settlement_discovered()`, `_create_ai_langhus_marker()`, kamera-grenser
