# Ressurser

## Oversikt

**Se også:** `GameData/resources.json` for komplett ressursdefinisjon.

## Ressurskategorier

| Kategori | Beskrivelse |
|----------|-------------|
| `raw_materials` | Ubearbeidede naturressurser |
| `processed_materials` | Bearbeidede ressurser |
| `components` | Sammensatte deler for bygging |
| `food` | Næringsmidler |

## Råmaterialer

### Treverk

| ID | Norsk | Kilde | Samletid | Bruk |
|----|-------|-------|----------|------|
| `soft_wood_log` | Bartre-tømmer | Furu, gran | 1.0 | Planker, brensel, tjære |
| `hard_wood_log` | Løvtre-tømmer | Eik, ask | 3.0 | Skip, konstruksjon |
| `soft_wood_roots` | Bartre-kroker | Røtter | 2.0 | Spant i enkle båter |
| `hard_wood_roots` | Løvtre-kroker | Eik-røtter | 4.0 | Spant i havskip |

### Tretyper

**Bartre (Soft wood):**
- Trær: Furu, gran, edelgran
- Egenskaper: Lett å arbeide, rask vekst, mindre holdbart
- Tilgjengelighet: Høy
- Best for: Planker, brensel, tjære, generell konstruksjon

**Løvtre (Hard wood):**
- Trær: Eik, ask, alm
- Egenskaper: Svært holdbart, vanskelig å arbeide
- Tilgjengelighet: Lav
- Best for: Skipsskrog, våpen, verktøy, strukturelle deler

### Metall og mineral

| ID | Norsk | Kilde |
|----|-------|-------|
| `iron_ore` | Myrmalm | Myr |
| `stone` | Stein | Steinbrudd, sanking |

### Tekstil-råvarer

| ID | Norsk | Kilde |
|----|-------|-------|
| `wool_raw` | Rå ull | Sauer |
| `flax` | Lin | Jordbruk |
| `hemp` | Hamp | Jordbruk |
| `lime_bast` | Lindebast | Lindetre |

## Foredlede materialer

### Fra treverk

| ID | Norsk | Lages av | Ratio | Krever |
|----|-------|----------|-------|--------|
| `soft_wood_planks` | Bartre-planker | `soft_wood_log` | 4:1 | Sagbruk |
| `hard_wood_planks` | Løvtre-planker | `hard_wood_log` | 3:1 | Sagbruk |
| `charcoal` | Trekull | `soft_wood_log` | 0.25:1 | Kullmile |
| `tar` | Tjære | `soft_wood_log` | 0.1:1 | Tjæremile |

### Fra metall

| ID | Norsk | Lages av | Krever |
|----|-------|----------|--------|
| `iron_bar` | Jernbarre | `iron_ore` + `charcoal` | Blesterovn |

### Fra tekstil

| ID | Norsk | Lages av | Krever |
|----|-------|----------|--------|
| `wool_yarn` | Ullgarn | `wool_raw` | Spinneri |
| `woven_cloth` | Vevd stoff | `wool_yarn` | Vevstue |

## Komponenter (skipsdeler)

| ID | Norsk | Lages av | Krever |
|----|-------|----------|--------|
| `oars` | Årer | `soft_wood_log` | Snekkerverksted |
| `iron_nails` | Jernnagler | `iron_bar` | Smie |
| `rope` | Tau | `hemp`/`flax`/`lime_bast` | Tauslager |
| `sail` | Seil | 40× `woven_cloth` | Seilmaker |

## Produksjonskjeder

### Jernnagler
```
Myr → Myrmalm → Blesterovn (+trekull) → Jernbarre → Smie → Jernnagler
                                         (1 barre = 20 nagler)
```

### Seil (mest arbeidskrevende)
```
Sauer → Rå ull → Spinneri → Ullgarn → Vevstue → Vevd stoff → Seilmaker → Seil
  ↓        ↓         ↓          ↓          ↓           ↓            ↓
(1.0)   (0.8)     (0.5)     (0.025)  = 40 stoff per seil
```

**Ett seil krever:**
- 40 enheter vevd stoff
- = 80 enheter ullgarn
- = 100 enheter rå ull
- = Mange spinner-arbeidere over mange ticks

### Planker
```
Skog → Tømmer → Sagbruk → Planker
        ↓          ↓
    (bartre 4:1, løvtre 3:1)
```

## Mat

| ID | Norsk | Kilde | Holdbarhet |
|----|-------|-------|------------|
| `fish` | Fisk | Fiske | Kort (0.1 decay) |
| `dried_fish` | Tørrfisk | Tørking av fisk | Lang (0.01 decay) |
| `grain` | Korn | Jordbruk | Medium |
| `meat` | Kjøtt | Jakt, husdyr | Svært kort |

## Lagring

| Lagringstype | Ressurser | Forfall |
|--------------|-----------|---------|
| `outdoor` | Tømmer, stein | Langsom |
| `indoor` | Planker, tekstil, jern | Minimal |
| `cold` | Fersk mat | Kreves for å forlenge holdbarhet |
| `granary` | Korn | Beskyttet mot skadedyr |

## Sesongpåvirkning

| Ressurs | Vår | Sommer | Høst | Vinter |
|---------|-----|--------|------|--------|
| Hogst | 1.0 | 1.0 | 1.2 | 0.7 |
| Fiske | 1.0 | 1.2 | 1.0 | 0.5 |
| Jordbruk | 0.5 | 0.2 | 2.0 | 0.0 |
| Ullklipping | — | 1.0 | — | — |

## Forbruk

### Per innbygger per tick
- Mat: 1 enhet
- Brensel (vinter): 0.5 enheter per husstand

### Vedlikehold
- Bygninger: Periodisk tømmer/stein
- Skip: Tjære, tau, planker etter ekspedisjoner
