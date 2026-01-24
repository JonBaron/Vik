# Prosedural Skipsbygger

> *«Han saag ut paa det baarutte Havet; der var ruskutt aa leggja ut paa»*

## Konsept

I stedet for faste skipsmaler, bygger spilleren skip dynamisk ved å velge antall **spant** (ribs). Alt annet - lengde, bredde, mannskap, ressurskrav - beregnes fra dette ene tallet.

## Brukergrensesnitt

```
┌─────────────────────────────────────────────────────────┐
│  SKIPSBYGGER                                            │
├─────────────────────────────────────────────────────────┤
│                                                         │
│   Spant:    [ - ]  12  [ + ]                           │
│                                                         │
│   ┌─────────────────────────────────────┐              │
│   │                                     │              │
│   │    [3D preview av skipet]           │              │
│   │                                     │              │
│   └─────────────────────────────────────┘              │
│                                                         │
│   SEKSÆRING                                             │
│   Lengde: 16.4m  |  Bredde: 2.6m  |  Mannskap: 5       │
│                                                         │
│   ☐ Seil (krever 29 vevd stoff)                        │
│   ☑ Kjøl (eik)                                         │
│   Treslag: [Blandet ▼]                                 │
│                                                         │
│   RESSURSER:                                            │
│   ├── Planker (furu):   54  ✓                          │
│   ├── Planker (eik):     6  ✓                          │
│   ├── Spant/Kroker:     12  ✓                          │
│   ├── Jernnagler:      310  ✗ (har 180)                │
│   ├── Tau:               6  ✓                          │
│   └── Tjære:             7  ✓                          │
│                                                         │
│   Byggetid: ~15 uker med 4 arbeidere                   │
│                                                         │
│   [ BYGG SKIP ]                                         │
└─────────────────────────────────────────────────────────┘
```

## Skalering

| Spant | Kategori | Lengde | Mannskap | Bruk |
|-------|----------|--------|----------|------|
| 3-5 | Pram | 4-8m | 2-3 | Fiske |
| 6-10 | Færing | 9-14m | 3-5 | Kystfart |
| 11-14 | Seksæring | 15-19m | 5-6 | Handel (kort) |
| 15-20 | Knarr | 20-26m | 6-8 | Handel (lang) |
| 20-25 | Snekkje | 26-32m | 10-15 | Raid |
| 25-30 | Langskip | 32-38m | 20-30 | Krig/Prestisje |

### Formler

```
Lengde = 2.0 + (spant × 1.2) meter
Bredde = min(0.8 + (spant × 0.15), 5.5) meter
Mannskap = 1 + (spant / 3)
Lasteevne = 50 + (spant × 80) kg
```

## Ressurskrav

### Per spant:
- 4 planker (mykt tre)
- 1 spant/krok (hardt tre)
- 25 jernnagler
- 0.5 tjære

### Fast grunnkostnad:
- 6 planker (mykt)
- 2 planker (hardt)
- 2 tau
- 1 tjære

### Valgfritt:
- **Seil** (fra 8 spant): vevd stoff basert på seilareal
- **Kjøl** (fra 10 spant): 4 eikplanker ekstra
- **Dragehode** (fra 20 spant): prestisje-bonus

## Slitasje

Skip degraderes over tid:

| Tilstand | Holdbarhet | Effekt |
|----------|------------|--------|
| Nytt | 90-100% | Full ytelse |
| God stand | 70-90% | -5% fart |
| Slitt | 50-70% | -15% fart, synlig slitasje |
| Værslitt | 30-50% | -30% fart, lappet seil |
| Falleferdig | 10-30% | -50% fart, risiko for forlis |
| Vrak | 0-10% | Kan ikke seile |

### Visuelle effekter ved slitasje:
- Falmet maling
- Rur på skroget
- Revnet seil
- Råtne planker
- Knekt mast
- Hull i skroget

## Viking-begravelse

Gamle eller ærede skip kan få en verdig avslutning:

### Skipsbrenning 🔥
- Sett skipet i brann på havet
- **Prestisje:** 15 + (spant × 3) + seilbonus
- Spektakulært ritual som hele landsbyen ser
- Skipet er tapt for alltid

### Skipsbegravelse ⚰️
- Begrav skipet med en høvding
- **Prestisje:** 10 + (spant × 2)
- Kan legge til offergaver for mer prestisje:
  - Våpen: +5
  - Smykker: +10
  - Dyr: +3

### Senking
- Ingen prestisje
- Gjenvinne 10% av ressursene
- For skip som ikke er verdt å reparere

## 3D-generering

Skipet genereres proseduralt:

1. **Kjøl** - Grunnlinjen
2. **Spant** - Ribbeina med jevne mellomrom
3. **Bordkledning** - Klinkbygd (overlappende planker)
4. **Stevner** - Kurvet for- og akterstavn
5. **Detaljer** - Årer, ror, mast, seil

### LOD-nivåer:
- **Distanse (>500m):** Enkel silhuett
- **Medium (100-500m):** Grunnform med tekstur
- **Nær (30-100m):** Planker synlige
- **Inspeksjon (<30m):** Full detalj med slitasje

## Datamodell

Se `GameData/ship_builder.json` for komplett spesifikasjon.
