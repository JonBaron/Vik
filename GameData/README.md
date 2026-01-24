# GameData

Denne mappen inneholder all spillkonfigurasjon i JSON-format.

**Fokus v0.1:** Bygge Skuldelev 3 (kysthandler)

## Filer

| Fil | Innhold |
|-----|---------|
| `ships.json` | Skipstyper (fokus: Skuldelev 3) |
| `resources.json` | Råvarer, foredlede materialer, komponenter |
| `buildings.json` | Bygninger med tier-system og terrengregler |
| `terrain.json` | Landskapstyper og ressurskobling |
| `claims.json` | Roller og titler (fase 2) |
| `expeditions.json` | Ekspedisjonstyper (fase 2) |

## Terreng → Ressurs → Bygning

| Terreng | Ressurs | Tier 1 Bygning |
|---------|---------|----------------|
| `hard_wood_forest` | `hard_wood_log`, `hard_wood_roots` | `forest_camp`, `foraging_ground` |
| `soft_wood_forest` | `soft_wood_log` | `forest_camp`, `tar_kiln` |
| `bog` | `bog_iron` | `bog_iron_pit` |
| `meadow` | `wool_raw`, `flax` | `sheep_pasture`, `flax_field` |
| `beach` | — | `shipyard` |

## Bygnings-tiers

| Tier | Bygninger | Krever |
|------|-----------|--------|
| 1 | forest_camp, bog_iron_pit, sheep_pasture, flax_field | Ingenting |
| 2 | sawpit, furnace, tar_kiln, spinning_hut, ropewalk | Tier 1 ressurser |
| 3 | smithy, weaving_hut, carpentry | Tier 2 bygninger |
| 4 | sailmaker | weaving_hut |
| 5 | shipyard | Alle produksjonskjeder |

## Skuldelev 3 Produksjonskjeder

### Jernnagler (1500 stk)
```
bog_iron_pit → bog_iron (1 per worker per tick)
furnace      → iron     (1 bog_iron → 1 iron)
smithy       → nails    (1 iron → 100 iron_nails)

Totalt: 15 bog_iron → 15 iron → 1500 iron_nails
```

### Seil (1 stk)
```
sheep_pasture → wool_raw   (2 per tick, summer)
spinning_hut  → wool_yarn  (1 wool_raw → 1 wool_yarn)
weaving_hut   → cloth      (2 wool_yarn → 1 woven_cloth)
sailmaker     → sail       (40 woven_cloth → 1 sail)

Totalt: 80 wool_raw → 80 yarn → 40 cloth → 1 sail
```

### Planker (56 stk)
```
forest_camp → hard_wood_log (1 per worker per tick)
sawpit      → planks        (1 log → 4 planks)

Totalt: 14 logs → 56 planks
```

## Konvensjoner

### IDer
- Alltid **engelsk** og **snake_case**
- Eksempel: `soft_wood_planks`, `fishing_trip`, `king_claim`

### Navn
- `name`: Norsk visningsnavn
- `name_en`: Engelsk visningsnavn (for lokalisering)

### Eksempel

```json
{
  "id": "langskip",
  "name": "Langskip",
  "name_en": "Longship",
  "requirements": {
    "soft_wood_planks": 40,
    "hard_wood_planks": 20,
    "iron_nails": 120
  }
}
```

## Ressurs-IDer

### Råmaterialer
- `soft_wood_log` — Bartre-tømmer (furu/gran)
- `hard_wood_log` — Løvtre-tømmer (eik/ask)
- `soft_wood_roots` — Bartre-kroker
- `hard_wood_roots` — Løvtre-kroker
- `iron_ore` — Myrmalm
- `wool_raw` — Rå ull
- `stone` — Stein

### Foredlede materialer
- `soft_wood_planks` — Bartre-planker
- `hard_wood_planks` — Løvtre-planker
- `iron_bar` — Jernbarre
- `wool_yarn` — Ullgarn
- `woven_cloth` — Vevd stoff
- `tar` — Tjære
- `charcoal` — Trekull

### Komponenter
- `oars` — Årer
- `iron_nails` — Jernnagler
- `rope` — Tau
- `sail` — Seil

## Validering

JSON-skjemaer ligger i `schemas/`-mappen (kommer).
Bruk `$schema`-feltet for IDE-støtte.
