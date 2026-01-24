# Ekspedisjoner

## Oversikt

Når landsbyen har skip, åpnes muligheten for ekspedisjoner. Dette er den primære måten å interagere med verden utenfor landsbyen, og den indirekte formen for multiplayer.

## Ekspedisjonstyper

### Handel

| Aspekt | Beskrivelse |
|--------|-------------|
| **Risiko** | Lav-medium |
| **Varighet** | Kort-medium |
| **Utbytte** | Forutsigbart |
| **Krav** | Handelsvarer, skip |

Handelsturer tar med varer til markeder og bytter mot ting landsbyen trenger:
- Selg: Overskudd (tømmer, fisk, jern, ull)
- Kjøp: Mangler (korn, salt, krydder, våpen, slaver?)

### Fiske/fangst-ekspedisjoner

| Aspekt | Beskrivelse |
|--------|-------------|
| **Risiko** | Lav |
| **Varighet** | Kort |
| **Utbytte** | Mat, olje, skinn |
| **Krav** | Fiskeutstyr, skip |

Lengre fisketurer enn daglig fiske:
- Skreifiske (torsk)
- Selfangst
- Hvalfangst (sen teknologi)

### Utforskning

| Aspekt | Beskrivelse |
|--------|-------------|
| **Risiko** | Medium-høy |
| **Varighet** | Lang |
| **Utbytte** | Ukjent (kan være stort) |
| **Krav** | Godt skip, proviant |

Oppdage nye steder:
- Nye øyer
- Nye handelsruter
- Ressursrike områder
- Bosetningsmuligheter

### Raids (plyndring)

| Aspekt | Beskrivelse |
|--------|-------------|
| **Risiko** | Høy |
| **Varighet** | Medium |
| **Utbytte** | Potensielt stort |
| **Krav** | Krigere, våpen, skip |

Angrip ubeskyttede steder:
- Klostre (rike, ubeskyttet i tidlig periode)
- Handelsbyer
- Landsbyer
- Fiendtlige bosettinger

**Historisk note:** Raids på klostre i England og Irland var hovedinntektskilden for tidlige vikinger.

## Mekanikk

### Planlegging

Før en ekspedisjon må spilleren:
1. **Velge skip** — Hvilket skip skal brukes
2. **Velge destinasjon** — Hvor skal de dra
3. **Bemanne** — Hvem skal være med
4. **Utruste** — Mat, vann, våpen, handelsvarer
5. **Estimere tid** — Hvor lenge vil de være borte

### Destinasjoner

Tilgjengelige destinasjoner avhenger av:
- Skip-kapasitet og sjødyktighet
- Navigasjonskunskap
- Tidligere ekspedisjoner (oppdagede ruter)

| Region | Avstand | Risiko | Muligheter |
|--------|---------|--------|------------|
| Lokal kyst | Kort | Lav | Fiske, små markeder |
| Nabo-fjord | Kort | Lav | Handel, fiske |
| Naboområde | Medium | Medium | Større markeder |
| Over havet | Lang | Høy | Raids, rik handel |
| Ukjent | Ukjent | Meget høy | Oppdagelser |

### Varighet

```
varighet_ticks = avstand + lasting + aktivitet + retur

Eksempel (handelstur til nærmarked):
- Avstand: 2 ticks
- Lasting/handel: 1 tick  
- Retur: 2 ticks
- Total: 5 ticks
```

### Risiko og utfall

Hver ekspedisjon har sjanse for ulike utfall:

| Utfall | Konsekvens |
|--------|------------|
| **Suksess** | Full last, alle tilbake |
| **Delvis suksess** | Noe last, noen tap |
| **Nøytral** | Lite utbytte, ingen tap |
| **Problemer** | Lite last, noen tap/skader |
| **Katastrofe** | Skipet tapt, folk drept/savnet |

### Risikofaktorer

| Faktor | Påvirkning |
|--------|------------|
| Skipskvalitet | Lavere risiko med bedre skip |
| Mannskapets erfaring | Erfarne sjømenn klarer seg bedre |
| Årstid | Vinter = høyere risiko |
| Destinasjon | Noen steder er farligere |
| Værlykke | Tilfeldighet |

## Utbytte

### Handelsvarer

| Kategori | Eksempler |
|----------|-----------|
| **Mat** | Salt, krydder, korn, vin |
| **Materialer** | Eksotisk tømmer, metaller |
| **Luksusvarer** | Silke, smykker, glass |
| **Teknologi** | Nye verktøy, våpen |

### Raid-bytte

| Kategori | Eksempler |
|----------|-----------|
| **Verdisaker** | Sølv, gull, juveler |
| **Relikvier** | Religiøse gjenstander |
| **Slaver/træler** | Arbeidskraft |
| **Våpen** | Sverd, rustninger |
| **Tekstiler** | Silke, fine stoffer |

### Kunnskap

Ekspedisjoner kan bringe tilbake:
- Nye teknikker (teknologi-boost)
- Kartkunnskap (nye destinasjoner)
- Handelskontakter (bedre priser)

## Multiplayer-aspekter

### Markeder (indirekte)
- Alle spillere handler på samme markeder
- Priser påvirkes av tilbud/etterspørsel
- Ingen direkte spiller-interaksjon

### Raid-mål (indirekte)
- Noen raids går mot "NPC-steder"
- Andre kan være spilleres forlattes landsbyer
- Ingen sanntids-konfrontasjon

### Leaderboards
- Rikeste landsby
- Flest ekspedisjoner
- Mest bytte
- Størst flåte

## Ekspedisjonslogg

Spilleren får rapport når ekspedisjonen returnerer:

```
EKSPEDISJONSRAPPORT
Skip: "Havørn" (knarr)
Destinasjon: Birka (handelsmarked)
Varighet: 8 ticks

UTFALL: Suksess!

Solgt:
- 50 enheter tømmer → 30 sølv
- 20 enheter ull → 25 sølv

Kjøpt:
- 10 enheter salt ← 15 sølv
- 5 enheter jern ← 20 sølv
- 2 frankiske sverd ← 20 sølv

Mannskap: Alle velberget
Skip: Lett slitasje (+5 wear)

Neste handel om 4 ticks anbefalt.
```

## Ekspedisjons-strategi

### Tidlig spill
- Korte fisketurer
- Lokal handel
- Bygg erfaring

### Mellomspill
- Lengre handelsturer
- Første raids (lave mål)
- Utforske nærområdet

### Sent spill
- Store raids til England/Irland
- Transatlantisk handel
- Kolonisering (Island, Grønland, Vinland)
