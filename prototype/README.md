# FJORD Prototype - Godot 4

Prototype for Viking village simulator med fokus på å bygge Skuldelev 3.

## Krav

- **Godot 4.3+** (https://godotengine.org/download)
- Ingen andre avhengigheter for å kjøre prototypen

## Oppsett

1. Åpne Godot 4.3+
2. Velg "Import" og naviger til `prototype/`-mappen
3. Velg `project.godot`
4. Kjør med F5

## Data-kobling

Prosjektet leser JSON-data fra `../GameData/`. For at dette skal fungere:

### Windows (PowerShell som Admin)
```powershell
cd prototype
New-Item -ItemType SymbolicLink -Path "data" -Target "..\GameData"
```

### Eller: Kopier manuelt
Kopier hele `GameData`-mappen til `prototype/data/`

## Kontroller

| Tast | Handling |
|------|----------|
| WASD | Flytt kamera |
| Musehjul | Zoom inn/ut |
| Midtre musknapp + dra | Roter kamera |
| Venstreklikk | Velg tile |
| Space | Pause/resume |
| 1-5 | Tick-hastighet |

## Manglende Assets

Prototypen bruker placeholder-geometri (bokser, sylindre). 
For bedre grafikk, last ned/kjøp følgende:

### Gratis Assets

| Asset | Kilde | Link |
|-------|-------|------|
| Nature Pack | Quaternius | https://quaternius.com/packs/ultimatenature.html |
| Kenney Assets | Kenney | https://kenney.nl/assets |

### Betalte Assets (anbefalt)

| Asset | Kilde | Ca. pris |
|-------|-------|----------|
| POLYGON Vikings | Synty Studios | $50 |
| POLYGON Nature | Synty Studios | $30 |

### Plassering av assets

```
prototype/
└── assets/
    └── models/
        ├── buildings/
        │   ├── forest_camp.glb
        │   ├── bog_iron_pit.glb
        │   ├── furnace.glb
        │   ├── smithy.glb
        │   └── shipyard.glb
        ├── trees/
        │   ├── oak_tree.glb
        │   ├── pine_tree.glb
        │   └── birch_tree.glb
        └── ships/
            └── skuldelev_3.glb
```

## Prototype Scope (v0.1)

### Implementert
- [x] Prosedural landskapsgenerering (128x128)
- [x] Terreng mesh med smoothing
- [x] Placeholder vann
- [x] Placeholder foliage (trær, steiner)
- [x] Game tick system
- [x] Ressurs-produksjon
- [x] Kamera-kontroller
- [x] Grunnleggende UI

### Neste steg
- [ ] Bygg-meny (høyreklikk)
- [ ] Faktiske 3D-modeller
- [ ] Vann med refleksjon (shader)
- [ ] Seilproduksjon-kjede
- [ ] Skipsbygging
- [ ] Lagre/laste spill

## Filstruktur

```
prototype/
├── project.godot           # Godot prosjektfil
├── scenes/
│   └── main.tscn           # Hovedscene
├── scripts/
│   ├── autoload/
│   │   ├── game_data.gd    # Laster JSON
│   │   └── game_state.gd   # Global state
│   ├── world/
│   │   └── world_grid.gd   # 128x128 logisk grid
│   ├── rendering/
│   │   ├── terrain_renderer.gd
│   │   └── camera_controller.gd
│   └── systems/
│       └── tick_engine.gd
└── assets/                 # 3D modeller (må lastes ned)
```

## Feilsøking

### "GameData: File not found"
Sjekk at `data/`-mappen finnes og inneholder JSON-filene.
Se "Data-kobling" over.

### Tomt landskap
Sjekk konsollen for feilmeldinger. 
Terrenget genereres proseduralt - prøv å restarte.

### Dårlig ytelse
- Reduser `VERTICES_PER_TILE` i terrain_renderer.gd
- Reduser `foliage_density` i terrain.json
