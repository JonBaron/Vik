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
- Ingen flip eller transformasjon – både save og load bruker samme rekkefølge

## Kamerazoom (musehjul)

`CameraController` (verden og dev-scener) zoomer prosentvis, slik at et hakk kjennes likt i nærbilde og over hele kartet:
- Ett hakk endrer målavstanden med 12 % (`WHEEL_ZOOM_STEP`); inn og ut er symmetriske. Hele området 1500 → 30 m tar om lag 35 hakk.
- Kun trykk teller: Godot sender også et slipp for hvert hakk. `InputEventMouseButton.factor` brukes, så styreflater med finere rulling gir mindre steg.
- Kameraavstanden glir mot målet i logaritmisk avstand (`ZOOM_SMOOTHING` 12/s, ca. 0,25 s per hakk), uavhengig av bildefrekvens. Farten er begrenset til `ZOOM_MAX_RATE` (ln-avstand 1,4/s, ca. 4× per sekund), så mange raske hakk glir i stedet for å rykke.
- Målet klemmes til `min_distance`/`max_distance` for scenen. R/F zoomer som før og avbryter en pågående hjulzoom. Under flyvning til et skip eller punkt endrer hjulet sluttavstanden for flyvningen.
