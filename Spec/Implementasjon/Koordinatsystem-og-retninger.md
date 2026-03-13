# Koordinatsystem og retninger (Nord/Sør/Øst/Vest)

## Godot 3D-konvensjon

I Godot 4 bruker vi følgende retningskartlegging:
- **+X** = Øst
- **-X** = Vest
- **+Z** = Sør
- **-Z** = Nord
- **+Y** = Opp (vertikal)

Ref: `prototype/dev_tools/ship_movement_test.gd` (N, NE, E, SE, S, SW, W, NW vektorer).

## Grid til 3D-verden

WorldGrid bruker et logisk 2D-grid `(x, y)`:
- **grid.x** → verden **X** (øst-vest): øker østover
- **grid.y** → verden **Z** (nord-sør): øker sørover

Kartlegging: `world_pos = Vector3(x * TILE_SIZE, height, y * TILE_SIZE)`

- **grid (0, 0)** = Nordvest-hjørne (X=0, Z=0)
- **grid (grid_size-1, 0)** = Nordøst-hjørne
- **grid (0, grid_size-1)** = Sørvest-hjørne
- **grid (grid_size-1, grid_size-1)** = Sørøst-hjørne

## Heightmap-bilder

Når vi laster PNG-høydedata:
- **image (0, 0)** = øverst til venstre (top-left)
- **image (x, y)** → **grid (x, y)** direkte
- Standard antakelse: Nord er oppe i bildet → rad 0 = Nord

Så `grid (0, 0)` = bildets øverste venstre hjørne = Nordvest, hvis bildet har Nord oppe.

## Minimap

Minimap tegner for å samsvare med 3D-kamera:
- Kamera ser med +Z «opp» på skjermen (sør i forgrunn)
- `screen_y = (grid_size - 1 - y) * cell_h` → grid y=0 nederst, grid y=max øverst
- Dermed: minimap-topp = Sør (+Z), minimap-bunn = Nord (-Z)

## Save/Load – kanonisk format

Save-filen lagrer grid i **kanonisk rekkefølge**:
- `terrain[x][y]` og `heights[x][y]` i filen = grid `(x, y)` i minnet (direkte mapping)
- Ny lagring (heightmap-verktøy) bruker `flip_vertical=false` – ingen transformasjon
- Load leser `world.flip_vertical`: hvis true (gammel lagring), brukes invers mapping for å korrigere

Gamle lagringer (v1) fra heightmap-verktøyet brukte `flip_vertical=true` og lagret grid med nord/sør snudd. Ved lasting reverserer vi dette når `world.flip_vertical` er true (standard for filer uten feltet, for bakoverkompatibilitet).
