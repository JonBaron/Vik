# Prosedural landskapsgenerering

## Oversikt

Hvert nytt spill genererer et unikt 128×128 tile landskap. Det logiske gridet bruker terrengtyper, mens 3D-renderingen lager et smooth mesh med realistiske høyder.

## Genererings-pipeline

```
1. SEED
   └── Random seed per "New Game"

2. NOISE-LAG
   ├── Elevation (Simplex noise)
   ├── Moisture (Simplex noise)  
   └── Forest density (Simplex noise)

3. TERRAIN-MAPPING
   └── Kombiner noise-verdier → terrain_type per tile

4. SPESIALFEATURES
   ├── Carve fjorder
   ├── Legg til elver
   └── Plasser startområde (clearing)

5. VALIDERING
   └── Sjekk at alle nødvendige ressurser er tilgjengelige

6. MESH-GENERERING
   └── 128×128 tiles → 1280×1280 vertices (smooth)
```

## Steg 1: Noise-generering

### Elevation map
```
for x in range(128):
    for y in range(128):
        elevation[x][y] = simplex_noise(
            x * 0.02, y * 0.02,
            octaves=4
        )
# Resultat: verdier fra -1.0 til 1.0
```

### Moisture map
```
for x in range(128):
    for y in range(128):
        moisture[x][y] = simplex_noise(
            x * 0.03, y * 0.03,
            octaves=3,
            seed=seed+1  # Annen seed
        )
```

## Steg 2: Terrain-mapping

### Elevation → Base terrain

| Elevation | Terrain |
|-----------|---------|
| -1.0 to -0.6 | `deep_sea` |
| -0.6 to -0.2 | `coast` |
| -0.2 to 0.0 | `beach` |
| 0.0 to 0.3 | Lowland (se under) |
| 0.3 to 0.6 | Midland |
| 0.6 to 0.8 | Highland |
| 0.8 to 1.0 | `mountain` |

### Lowland subtyper (elevation 0.0-0.3)

| Moisture | Forest | Terrain |
|----------|--------|---------|
| > 0.7 | any | `bog` |
| 0.3-0.7 | < 0.3 | `farmland` |
| < 0.3 | < 0.3 | `meadow` |
| any | > 0.5 | `mixed_forest` |

### Midland subtyper (elevation 0.3-0.6)

| Moisture | Forest | Terrain |
|----------|--------|---------|
| any | > 0.6 | `hard_wood_forest` |
| any | 0.3-0.6 | `mixed_forest` |
| < 0.5 | < 0.3 | `meadow` |
| any | < 0.3 | `clearing` |

### Highland subtyper (elevation 0.6-0.8)

| Forest | Terrain |
|--------|---------|
| > 0.4 | `soft_wood_forest` |
| < 0.4 | `hills` |

## Steg 3: Spesialfeatures

### Fjorder

Fjorder skjærer seg inn i landskapet fra havet:

```python
def carve_fjord(grid, start_x, start_y, direction, length, width):
    """
    Start ved kysten, beveg deg innover.
    Sett tiles til coast/deep_sea.
    Naboer blir fjord_shore.
    """
    for i in range(length):
        x = start_x + direction[0] * i
        y = start_y + direction[1] * i
        
        # Sett sentrum til deep_sea/coast
        for w in range(-width//2, width//2 + 1):
            grid[x + w][y] = "coast" if w == width//2 else "deep_sea"
        
        # Naboer blir fjord_shore
        grid[x - width//2 - 1][y] = "fjord_shore"
        grid[x + width//2 + 1][y] = "fjord_shore"
```

### Elver

Elver starter i høyden og renner ned:

```python
def generate_river(grid, heightmap):
    """
    1. Finn høyt startpunkt (hills/mountain)
    2. Følg gradient nedover
    3. Sett tiles til river, naboer til river_bank
    4. Avslutt ved hav
    """
    start = find_high_point(heightmap)
    current = start
    
    while heightmap[current] > 0:
        grid[current] = "river"
        set_neighbors(grid, current, "river_bank")
        current = find_lowest_neighbor(heightmap, current)
```

### Startområde

Spilleren trenger et startsted med tilgang til ressurser:

```python
def place_starting_area(grid):
    """
    Finn beach/fjord_shore med nok land rundt.
    Lag clearing i nærheten.
    Sjekk at det finnes:
    - Skog (hard_wood, soft_wood)
    - Myr (bog_iron)
    - Eng (meadow)
    innen 20 tiles.
    """
    candidates = find_shore_tiles(grid)
    for pos in candidates:
        if validate_starting_resources(grid, pos, radius=20):
            create_clearing(grid, pos, size=5)
            return pos
```

## Steg 4: Validering

Før spillet kan starte, valider at landskapet er spillbart:

```python
def validate_map(grid):
    """Sjekk at alle kritiske ressurser finnes."""
    required = {
        "hard_wood_forest": 10,  # Minst 10 tiles
        "bog": 5,
        "meadow": 10,
        "beach": 3,  # For shipyard
    }
    
    for terrain, min_count in required.items():
        if count_tiles(grid, terrain) < min_count:
            return False, f"Ikke nok {terrain}"
    
    return True, "OK"
```

## Steg 5: Mesh-generering

### Fra logisk grid til 3D mesh

```
Logisk grid: 128 × 128 tiles
Tile size: 10 meter
Vertices per tile: 11 × 11

Total mesh: 1281 × 1281 vertices
Total size: 1280 × 1280 meter
```

### Høydeberegning

For hver vertex (i, j):

```python
def calculate_vertex_height(i, j, grid, heightmap):
    # Finn hvilke tiles som påvirker denne vertexen
    tile_x = i // 10
    tile_y = j // 10
    
    # Lokal posisjon innenfor tilen (0.0 - 1.0)
    local_x = (i % 10) / 10.0
    local_y = (j % 10) / 10.0
    
    # Hent høyder fra nabo-tiles
    h00 = get_tile_height(tile_x, tile_y)
    h10 = get_tile_height(tile_x + 1, tile_y)
    h01 = get_tile_height(tile_x, tile_y + 1)
    h11 = get_tile_height(tile_x + 1, tile_y + 1)
    
    # Bicubic interpolasjon for smooth overgang
    height = bicubic_interpolate(h00, h10, h01, h11, local_x, local_y)
    
    # Legg til litt noise for naturlig variasjon
    height += noise(i * 0.1, j * 0.1) * 2.0
    
    return height

def get_tile_height(x, y):
    """Hent base-høyde fra terrain type."""
    terrain = grid[x][y]
    config = terrain_config[terrain]
    
    # Velg tilfeldig høyde innenfor range
    return random.uniform(config["height_min"], config["height_max"])
```

### Smoothing mellom terrengtyper

```python
def smooth_terrain(vertices, iterations=2):
    """
    Gjennomsnittsberegning med naboer.
    Unngå at vann-tiles endres.
    """
    for _ in range(iterations):
        new_vertices = copy(vertices)
        for i in range(1, len(vertices) - 1):
            for j in range(1, len(vertices[0]) - 1):
                if not is_water(i, j):
                    avg = (
                        vertices[i-1][j] + vertices[i+1][j] +
                        vertices[i][j-1] + vertices[i][j+1]
                    ) / 4.0
                    new_vertices[i][j] = lerp(vertices[i][j], avg, 0.5)
        vertices = new_vertices
```

## Eksempel: Generert landskap

```
            NORD
    ⛰️⛰️⛰️🌲🌲🌲🌲🌲🌲
    ⛰️🌲🌲🌲🌳🌳🌳🌲🌲
    🌲🌲🌳🌿🌿🌳🌳🌲🌲
    🌲🌳🌿🏠🌿🌳🟤🌲🌲   🟤 = bog
  V 🌲🌳🌿🌿🌿🌿🟤🌲🌲   🌿 = meadow
  E 🌲🌳🌳🌿🌿🟤🌲🌲🌲   🌳 = hard_wood
  S 🏖️🏖️🌿🌿🌿🌲🌲🌲🌲   🌲 = soft_wood
  T ⚓🏖️🏖️🌿🌿🌲🌲🌲🌲   🏖️ = beach
    🌊🌊🏖️🏖️🌳🌳🌲🌲🌲   🌊 = coast/sea
    🟦🌊🌊🌊🌊🌊🌊🌊🌊   ⛰️ = mountain
            SØR                ⚓ = shipyard (start)
```

## Høydeprofil (tverrsnitt vest-øst)

```
Høyde (m)
    ^
300 │                     ⛰️
    │                   ╱  ╲
150 │                 ╱     ╲
    │               ╱   🌲   ╲
 50 │    🌿      ╱          ╲🌲
    │  ╱    ╲ ╱               ╲
  0 ├─🏖️─────────────────────────
    │ 🌊
-20 │  🌊🌊
    └────────────────────────────> Avstand
      Vest                    Øst
```
