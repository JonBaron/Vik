# Innbyggere

## Befolkning

### Startpopulasjon
- Landsbyen starter med 10-20 innbyggere
- Blanding av aldre og kjønn
- Noen med spesialkompetanse (smed, snekker)

### Befolkningssammensetning

| Kategori | Beskrivelse | Arbeidsevne |
|----------|-------------|-------------|
| **Barn** (0-12) | Kan ikke jobbe, må fôres | 0% |
| **Ungdom** (12-16) | Lett arbeid | 50% |
| **Voksen** (16-50) | Full arbeidsevne | 100% |
| **Eldre** (50+) | Redusert fysisk, erfaring | 60% |

### Befolkningsvekst

Nye innbyggere kommer fra:
1. **Fødsler** — Avhengig av voksne kvinner, mat-tilgang, bolig
2. **Innvandring** — Tiltrukket av landsbyens ry og velstand
3. **Ekspedisjoner** — Kan ta med seg folk tilbake

### Befolkningstap
- **Sult** — Langvarig matmangel
- **Sykdom** — Sprer seg ved dårlige forhold
- **Alderdom** — Naturlig død
- **Ulykker** — Farlig arbeid, jakt
- **Raids** — Tapte krigere

## Arbeidskraft

### Arbeiderpool
- Alle arbeidsføre innbyggere utgjør arbeidskraften
- Spilleren fordeler arbeidere på oppgaver
- Arbeidere forblir på oppgaven til omfordelt

### Oppgaver (jobber)

| Jobb | Produserer | Krever |
|------|------------|--------|
| **Tømmerhogger** | Tømmer | Øks |
| **Steinbryter** | Stein | Hakke |
| **Fisker** | Fisk | Båt, garn/snøre |
| **Bonde** | Korn, grønnsaker | Åker, redskap |
| **Gjeter** | Melk, ull, kjøtt | Husdyr, beite |
| **Jeger** | Kjøtt, skinn | Våpen |
| **Sanker** | Bær, urter, nøtter | — |
| **Bygger** | Bygninger | Ressurser, verktøy |
| **Smed** | Jernvarer | Smie, malm/jern |
| **Snekker** | Møbler, båter | Verktøy, tømmer |
| **Spinner** | Garn | Rokk, ull |
| **Vever** | Stoff, seil | Vevstol, garn |
| **Taumaker** | Tau | Materiale |
| **Tjærebrenner** | Tjære | Tjæremile, furu |

### Spesialisering

Noen jobber krever spesialkunnskap:
- **Smed** — Må læres, tar tid å trene
- **Skipsbygning** — Krever erfaring
- **Veving** — Tradisjonskunnskap

Erfaring bygges over tid:
```
erfaring += 1 per tick arbeidet
dyktighet = base + (erfaring / 100) × bonus_cap
```

## Moral

### Moralskala
- **0-100** der 50 er nøytralt
- Påvirker produktivitet og stabilitet

### Faktorer som øker moral
- Nok mat og varme
- Vellykkede ekspedisjoner
- Fester og blót (religiøse seremonier)
- Nye bygninger
- Rettferdig fordeling

### Faktorer som senker moral
- Sult og kulde
- Tap av folk (død, forsvunnet)
- Mislykkede ekspedisjoner
- For hardt arbeid
- Urettferdighet

### Effekt av moral

| Moral | Produktivitet | Risiko |
|-------|---------------|--------|
| 80-100 | 120% | Ingen |
| 60-79 | 100% | Ingen |
| 40-59 | 80% | Lav uro |
| 20-39 | 60% | Opprør mulig |
| 0-19 | 40% | Flukt, kollaps |

## Behov

Hver innbygger har grunnleggende behov:

| Behov | Frekvens | Konsekvens hvis uoppfylt |
|-------|----------|--------------------------|
| **Mat** | Hver tick | Sult → sykdom → død |
| **Ly** | Kontinuerlig | Sykdom, lav moral |
| **Varme** | Vinter | Sykdom → død |
| **Hvile** | Kontinuerlig | Redusert effektivitet |

## Familier og hushold

- Innbyggere organisert i hushold
- Hvert hushold bor i en bolig (langhus, hytte)
- Hushold deler ressurser internt
- Familiemedlemmer har lojalitetsbånd
