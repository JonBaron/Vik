# Bygninger

## Bygningstyper

### Boliger

| Bygning | Kapasitet | Kostnad | Beskrivelse |
|---------|-----------|---------|-------------|
| **Hytte** | 4-6 | Lav | Enkel bolig, lite isolert |
| **Langhus** | 10-20 | Høy | Tradisjonell nordisk hall |
| **Storhall** | 30+ | Meget høy | Høvdingens hall, statusbygg |

### Produksjon

| Bygning | Funksjon | Krever |
|---------|----------|--------|
| **Smie** | Jernsmelting og smiing | Stein, tømmer, esse |
| **Vevstue** | Veving av stoff og seil | Vevstol |
| **Spinneri** | Spinning av ull til garn | Rokk |
| **Sagbruk** | Raskere plankeproduktion | Sag, vannkraft (valgfritt) |
| **Tjæremile** | Produksjon av tjære | — |
| **Bakeri** | Baking av brød | Ovn |
| **Bryggeri** | Øl og mjød | Kar, korn |

### Lagring

| Bygning | Lagrer | Kapasitet |
|---------|--------|-----------|
| **Matbod/Stabbur** | Mat | Medium |
| **Vedskjul** | Tømmer, ved | Stor |
| **Naust** | Skip, utstyr | Per skip |
| **Kornmagasin** | Korn | Stor |

### Infrastruktur

| Bygning | Funksjon |
|---------|----------|
| **Brygge** | Lasting/lossing av skip |
| **Kai** | Fortøyning av skip |
| **Vei/sti** | Raskere transport |
| **Bro** | Kryssing av elv |
| **Brønn** | Vannforsyning |

### Religiøse/sosiale

| Bygning | Funksjon |
|---------|----------|
| **Hov** | Blót og seremonier, moral-boost |
| **Gravhaug** | Ære til forfedre |
| **Tingplass** | Møtested, beslutninger |

### Jordbruk

| Struktur | Funksjon |
|----------|----------|
| **Åker** | Korndyrking |
| **Hage** | Grønnsaker, urter |
| **Gjerde** | Holder husdyr inne |
| **Fjøs** | Husdyr om vinteren |

## Byggeprosess

### Faser
1. **Planlegging** — Velg plassering, alloker ressurser
2. **Materialer** — Samle nødvendige ressurser
3. **Bygging** — Arbeidere bygger over tid
4. **Ferdigstillelse** — Bygning er klar til bruk

### Byggetid
```
ticks_til_ferdig = base_tid / (antall_byggere × dyktighet)
```

| Bygning | Base byggetid (ticks) |
|---------|----------------------|
| Hytte | 10 |
| Langhus | 40 |
| Smie | 25 |
| Naust | 30 |
| Storhall | 100 |

### Ressurskrav (eksempler)

| Bygning | Tømmer | Stein | Jern |
|---------|--------|-------|------|
| Hytte | 20 | 5 | 0 |
| Langhus | 80 | 20 | 5 |
| Smie | 30 | 50 | 10 |
| Naust | 60 | 10 | 5 |
| Storhall | 200 | 60 | 20 |

## Vedlikehold og forfall

### Slitasje
- Bygninger får slitasje over tid
- `wear` 0-100 (0 = ny, 100 = ruiner)
- Slitasje øker ~1 per 10 ticks (avhengig av vær, bruk)

### Effekt av slitasje

| Slitasje | Effekt |
|----------|--------|
| 0-25 | Ingen |
| 26-50 | -10% effektivitet |
| 51-75 | -30% effektivitet |
| 76-99 | -50% effektivitet, kan kollapse |
| 100 | Ubeboelig/ubrukelig |

### Reparasjon
- Tildel arbeidere til reparasjon
- Forbruker ressurser (tømmer, stein)
- Reparasjonsrate avhenger av antall arbeidere og dyktighet

## Oppgraderinger

Noen bygninger kan oppgraderes:

| Fra | Til | Fordel |
|----|-----|--------|
| Hytte | Langhus | Mer plass |
| Enkel smie | Stor smie | Raskere produksjon |
| Naust | Stort naust | Plass til større skip |
| Åker | Større åker | Mer produksjon |

## Plassering

- Bygninger krever egnet terreng
- Naust må være ved vannkanten
- Smie bør være unna boliger (brannfare)
- Åker krever flat, fruktbar jord
