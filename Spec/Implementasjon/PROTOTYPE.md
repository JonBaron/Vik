# Prototype: Godot 4 + Low-Poly 3D

## Oversikt

Prototypen implementerer kjernelogikken fra spec i Godot 4 med low-poly 3D-grafikk.

## Teknologi

| Komponent | Valg |
|-----------|------|
| Engine | Godot 4.3+ |
| Språk | GDScript |
| Stil | Low-poly 3D |
| Grid | 128×128 tiles |
| Tile-størrelse | 10×10 meter |

## Arkitektur

```
┌─────────────────────────────────────────────────────────┐
│                    SPILLLOGIKK                          │
│                                                         │
│  WorldGrid (128×128)     GameState        TickEngine   │
│  ├── terrain[x][y]       ├── resources    ├── timer    │
│  ├── buildings{}         ├── population   └── process()│
│  └── can_build()         └── tick_count                │
│                                                         │
└─────────────────────────┬───────────────────────────────┘
                          │
                          ▼ Signals
┌─────────────────────────────────────────────────────────┐
│                    3D RENDERING                         │
│                                                         │
│  TerrainRenderer      BuildingPlacer      WaterSystem  │
│  ├── generate_mesh()  ├── place_model()   ├── shader   │
│  ├── apply_textures() └── update()        └── reflect  │
│  └── place_foliage()                                   │
│                                                         │
└─────────────────────────────────────────────────────────┘
```

## Mappestruktur

```
prototype/
├── project.godot
├── scenes/
│   ├── main.tscn              # Hovedscene
│   ├── game_world.tscn        # 3D verden
│   └── ui/
│       ├── hud.tscn           # Ressurser, tid
│       ├── building_menu.tscn # Byggemeny
│       └── tile_info.tscn     # Tile-informasjon
├── scripts/
│   ├── autoload/
│   │   ├── game_data.gd       # Laster JSON fra GameData/
│   │   └── game_state.gd      # Global spilltilstand
│   ├── world/
│   │   ├── world_grid.gd      # Logisk 128×128 grid
│   │   ├── terrain_generator.gd
│   │   └── building_manager.gd
│   ├── rendering/
│   │   ├── terrain_renderer.gd
│   │   ├── water_renderer.gd
│   │   └── foliage_placer.gd
│   └── systems/
│       ├── tick_engine.gd     # Game tick
│       └── production.gd      # Ressursproduksjon
├── assets/
│   ├── models/                # .glb filer
│   │   ├── buildings/
│   │   ├── trees/
│   │   ├── props/
│   │   └── ships/
│   ├── textures/
│   │   ├── terrain/
│   │   └── water/
│   └── shaders/
│       ├── water.gdshader
│       └── terrain.gdshader
├── resources/
│   └── materials/
└── data/                      # Symlink til ../GameData
```

## Kjernemoduler

### 1. GameData (Autoload)
Laster alle JSON-filer ved oppstart:
- terrain.json → terrain_types, generation rules
- buildings.json → building definitions
- resources.json → resource types
- ships.json → ship requirements

### 2. WorldGrid
Holder det logiske gridet:
- 128×128 array med terrain_type per tile
- Dictionary med buildings per posisjon
- Funksjoner: can_build(), get_terrain(), place_building()

### 3. TerrainRenderer
Genererer 3D mesh fra WorldGrid:
- Bicubic interpolation mellom tile-høyder
- Multi-texture splatmap basert på terrain_type
- Instanced foliage (trær, steiner, etc.)

### 4. TickEngine
Prosesserer game ticks:
- Timer (1 sekund = 1 tick i prototype, 1 time i prod)
- Oppdaterer alle bygninger
- Beregner ressursproduksjon
- Emitter signals for UI-oppdatering

### 5. WaterRenderer
Vann med refleksjon:
- Flat plane på y=0
- Reflective shader
- Caustics på bunnen

## Assets som trengs

### Må kjøpes/lastes ned

| Asset | Kilde | Pris | Prioritet |
|-------|-------|------|-----------|
| Viking buildings | Synty POLYGON Vikings | ~$50 | Høy |
| Nature pack | Quaternius | Gratis | Høy |
| Water shader | Godot Asset Library | Gratis | Medium |
| Terrain textures | Kenney | Gratis | Høy |

### Minimum for prototype

1. **Trær** (3 typer): pine, oak, birch
2. **Bygninger** (5): forest_camp, bog_iron_pit, furnace, smithy, shipyard
3. **Terreng** (4 teksturer): grass, sand, rock, mud
4. **Vann**: Enkel reflektiv shader

## Prototype-scope (v0.1)

### Inkludert
- [ ] Prosedural landskapsgenerering
- [ ] Terrengrendering med smooth mesh
- [ ] Vann med refleksjon
- [ ] Plassering av tier 1-bygninger
- [ ] Ressursproduksjon (bog_iron → iron → nails)
- [ ] Game tick-system
- [ ] Enkel UI for ressurser

### Ikke inkludert (senere)
- Seilproduksjon (ull → garn → stoff → seil)
- Skipsbygging
- Befolkning/arbeidere
- Ekspedisjoner
- Lagring/lasting

## Kameraoppsett

```
Isometrisk/skrå 3D-visning:
- Kameravinkel: 45-60° fra horisontal
- Rotasjon: 45° (isometrisk) eller fri
- Zoom: 50m - 500m synsfelt
- Pan: WASD eller kantscrolling
```

## Kontroller

| Input | Handling |
|-------|----------|
| Venstreklikk | Velg tile |
| Høyreklikk | Åpne byggemeny |
| WASD | Flytt kamera |
| Scroll | Zoom |
| Space | Pause/resume ticks |
| 1-5 | Tick-hastighet |
