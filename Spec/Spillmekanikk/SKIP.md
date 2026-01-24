# Skipsbygging

## Oversikt

Skipsbygging er det sentrale langsiktige målet i FJORD. Hele landsbyens økonomi og teknologiutvikling peker mot dette målet. Et sjødyktig skip åpner for handel, ekspedisjoner og multiplayer-funksjoner.

**Hovedfokus:** Tier 6 — **Kysthandler (Skuldelev 3)** — det mest typiske handelsskipet.

**Se også:** `GameData/ships.json` for komplett skipsdefinisjon.

## Skuldelev 3 — Spillets hovedskip

![Skuldelev 3](https://albertofoglia.artstation.com/projects/9mkrnQ)

Skuldelev 3 er det best bevarte av de fem Skuldelev-skipene funnet i Roskilde Fjord, Danmark. Det representerer det typiske kysthandelsskipet fra vikingtiden.

### Historiske fakta

| Egenskap | Verdi |
|----------|-------|
| **Lengde** | 14 meter |
| **Bredde** | 3.3 meter |
| **Dyptgående** | 0.9 meter |
| **Deplasement** | 9.6 tonn |
| **Lastekapasitet** | 4.6 tonn |
| **Seilareal** | 45 m² |
| **Åreporter** | 5 |
| **Mannskap** | 5-8 mann |
| **Fart (snitt)** | 4-5 knop |
| **Toppfart** | 8-10 knop |
| **Datering** | ca. 1040 e.Kr. |
| **Materiale** | 100% dansk eik |
| **Bevart** | ~75% |

### Konstruksjon

- **8 strakes** (plankerekker) per side
- Klinkbygd med jernnagler
- Løse dekksplanker for og akter
- Åpent lasterom midtskips

### Materialkrav i spillet (arkeologisk korrekt)

```
hard_wood_planks: 56      (8 strakes × 2 sider × ~3.5 planker)
hard_wood_roots: 14       (spant/knær av eik)
oars: 5                   (5 åreporter)
sail: 1                   (45 m² ullseil)
rope: 12                  (rigging)
iron_nails: 1500          (faktisk antall jernnagler)
tar: 10                   (impregnering)
```

**1500 jernnagler** — dette er det faktiske antallet. Hver nagle må smis for hånd. Avstand mellom nagler: 125-180mm. Dette er en av spillets store utfordringer: å bygge opp jernproduksjonen til å kunne levere 1500 nagler.

## Skipstyper (10 tiers)

| Tier | Skip | Lengde | Jernnagler | Sjødyktighet | Merknad |
|------|------|--------|------------|--------------|---------|
| 1 | Fiskepram | 3m | 0 (trenagler) | Elv | Ingen jern |
| 2 | Elvepram | 5m | 0 (trenagler) | Elv | Ingen jern |
| 3 | Enfolding | 6m | 150 | Kyst | Første jernnagler |
| 4 | Tofolding | 7m | 300 | Kyst | |
| 5 | Femring | 9m | 500 | Kyst | |
| **6** | **Kysthandler** | **14m** | **1500** | **Åpent hav** | ⭐ **SKULDELEV 3** |
| 7 | Byrding | 12m | 1100 | Åpent hav | |
| 8 | Handelsknarr | 16m | 2000 | Hav | Skuldelev 1 |
| 9 | Leidangsskip | 17m | 1600 | Åpent hav | Skuldelev 5 |
| 10 | Langskip | 24m | 4000 | Hav | Gokstad |

### Jernnagler-progresjon

Dette er arkeologisk korrekte tall. Et langskip med 4000 nagler krever:
- 4000 nagler ÷ 20 per jernbarre = **200 jernbarrer**
- Som krever ~400 enheter myrmalm
- Og hundrevis av ticks med smedarbeid

Dette ER spillopplevelsen.

## Historisk kontekst

Vikingskip var teknologiske underverker:
- **Klinkbygging:** Overlappende planker "klinket" sammen
- **Fleksibel konstruksjon:** Tålte bølger uten å brekke
- **Grunn kjøl:** Kunne landes på strand
- **Kombinasjon av årer og seil**
- **Seil utgjorde ~50% av kostnaden** (ull var ekstremt arbeidskrevende)

## Ressurstyper for skipsbygging

### Treverk

| ID | Norsk | Kilde | Bruk |
|----|-------|-------|------|
| `soft_wood_planks` | Bartre-planker | Furu, gran | Grunnkonstruksjon |
| `hard_wood_planks` | Løvtre-planker | Eik, ask | Skrog, styrke |
| `soft_wood_roots` | Bartre-kroker | Røtter | Spant (enkle båter) |
| `hard_wood_roots` | Løvtre-kroker | Eik-røtter | Spant (havskip) |

### Naturlige kroker (roots/knees)
- Kroker = naturlig buede trestykker fra røtter eller grener
- Brukes til **spant** (ribbeina) og **knær** (forsterkninger)
- Hard wood roots er essensielle for havgående skip

### Metall og tau

| ID | Norsk | Produksjon |
|----|-------|------------|
| `iron_nails` | Jernnagler | Smed + jernbarre |
| `rope` | Tau | Tauslager + bast/hamp |
| `oars` | Årer | Snekker + tre |
| `sail` | Seil | Vever + 40 vevd stoff |

## Produksjonskjede for seil

```
Sauer → Rå ull → Spinner → Ullgarn → Vever → Vevd stoff → Seilmaker → Seil
         (1)              (0.8)            (0.5)                  (40:1)
```

Ett seil krever:
- 40 enheter vevd stoff
- = 80 enheter ullgarn
- = 100 enheter rå ull
- = Mange sesonger med sauehold og spinning

## Eksempel: Langskip-krav

```
soft_wood_planks: 40   (10 bartre-tømmer → sagbruk)
hard_wood_planks: 20   (7 løvtre-tømmer → sagbruk)
hard_wood_roots: 20    (20 eik-kroker fra skog)
oars: 20               (snekkerarbeid)
sail: 1                (40 vevd stoff)
rope: 20               (tauslager)
iron_nails: 120        (6 jernbarrer → smed)
```

**Total arbeidstid:** ~100 ticks med full bemanning

## Byggeprosess

### Faser
1. **Planlegging** — Velg skipstype, reserver ressurser
2. **Kjøllegging** — Legg kjølen (kritisk fundament)
3. **Spanting** — Sett opp spant med kroker
4. **Planking** — Legg bordene, klink sammen
5. **Dekk og innredning** — Tofter, rom
6. **Rigging** — Mast, rær, tau
7. **Seil** — Monter seil (hvis aktuelt)
8. **Sjøsetting** — Ceremoni, skipet er klart!

### Krever bygning

Skipsbygging krever **naust** eller **verft**:
- Naust: Små til mellomstore skip (tier 1-6)
- Stort naust: Alle skip (tier 1-8)
- Verft: Langskip og flåtebygging (tier 9-10)

## Skipskvalitet

Hvert skip har kvalitetsattributter basert på:

| Faktor | Påvirkning |
|--------|------------|
| Materialekvalitet | +holdbarhet, +sjødyktighet |
| Bygger-erfaring | +alle stats |
| Tid brukt | Rushing = lavere kvalitet |
| Jernnagler vs trenagler | +styrke, +holdbarhet |

### Kvalitetsformel

```
kvalitet = (material × 0.4) + (bygger_skill × 0.4) + (time_factor × 0.2)
```

## Vedlikehold

- Skip slites ved bruk (spesielt på ekspedisjoner)
- Saltsprut, bølger, sol bryter ned treverk
- Krever periodisk vedlikehold (tjære, reparasjon)
- Skip bør trekkes på land om vinteren (naust)

## Sjødyktighet

| Nivå | Beskrivelse | Kan reise til |
|------|-------------|---------------|
| `river` | Kun elv og innsjø | Lokalt |
| `coastal` | Kystfarvann | Nærliggende bosettinger |
| `open_sea` | Åpent hav (kort) | Naboland |
| `ocean` | Havkryssing | Island, England, Russland |

## Militære skip

Leidangsskip og langskip har militære attributter:
- `warriors`: Antall krigere som kan fraktes
- `combat_bonus`: Kampbonus ved raids

```json
"military": {
  "warriors": 60,
  "combat_bonus": 1.5
}
```
