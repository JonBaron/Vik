# Teknologi og forskning

## Teknologisystem

Teknologi i FJORD representerer kunnskap og teknikker som landsbyen lærer over tid. Dette er ikke "forskning" i moderne forstand, men akkumulering av praktisk erfaring og tradisjonskunnskap.

### Hvordan teknologi læres
1. **Erfaring** — Gjøre noe mange ganger gir innsikt
2. **Eksperimentering** — Tildel arbeidere til å "prøve nye ting"
3. **Handel** — Lær fra fremmede
4. **Ekspedisjoner** — Ta med kunnskap hjem

## Teknologitrær

### Tømmer og trearbeid

```
Grunnleggende hogst
    ├── Øks-forbedringer
    │   ├── Steinøks → Jernøks → Stålkant
    │   └── Spesialiserte økser (bredøks, felleøks)
    ├── Tretyper
    │   ├── Furu (tilgjengelig fra start)
    │   ├── Bjørk (lett å finne)
    │   ├── Eik (kreves for gode skip)
    │   └── Ask (fleksibelt, årer)
    └── Bearbeiding
        ├── Kløyving → Saging
        ├── Tørking/lagring
        └── Bøying (dampbøying for skip)
```

### Metallurgi

```
Myrmalm-utvinning
    └── Jernfremstilling
        ├── Enkel smie
        │   ├── Verktøy (øks, kniv, hakke)
        │   └── Enkle nagler
        ├── Avansert smie
        │   ├── Våpen (sverd, spyd, øks)
        │   ├── Skipnagler (klinket)
        │   └── Beslag og hengsler
        └── Stålproduksjon
            └── Kvalitetsvåpen, verktøy
```

### Tekstil

```
Sauehold
    └── Ullhøsting (klipping)
        └── Spinning
            ├── Håndspinning (langsom)
            └── Rokk (raskere)
                └── Veving
                    ├── Vanlig stoff (klær)
                    └── Seilstoff (tett, sterkt)
                        └── Seilproduksjon
                            ├── Små seil (robåt)
                            ├── Store seil (knarr)
                            └── Massive seil (langskip)
```

### Skipsbygging

```
Enkel robåt (stammebåt, skinntrekk)
    └── Klinkbygd båt
        ├── Furubåt (kort holdbarhet)
        │   └── Eikebåt (lang holdbarhet)
        ├── Trenagler → Jernnagler (sterkere)
        ├── Årer (enkle → lange)
        └── Kjøl
            └── Seil
                ├── Knarr (handelsskip)
                └── Langskip (krigsskip)
                    ├── Snekkje (liten)
                    ├── Skeid (medium)
                    └── Drakkar (stor)
```

### Jordbruk

```
Enkelt jordbruk
    ├── Redskaper
    │   ├── Trespade → Jernspade
    │   ├── Hakke → Plog (ardplog)
    │   └── Sigd → Ljå
    ├── Teknikker
    │   ├── Rotasjon
    │   ├── Gjødsling
    │   └── Drenering
    └── Avlinger
        ├── Bygg (fra start)
        ├── Havre
        ├── Rug
        └── Lin (for tau, stoff)
```

### Sjøfart og navigasjon

```
Kystnavigasjon
    ├── Landemerker
    ├── Strømmer og vind
    └── Åpent hav
        ├── Solstein
        ├── Stjerner
        └── Fugletrekk
```

## Teknologikostnader

Hver teknologi krever:
- **Tid** — Antall ticks med arbeid
- **Ressurser** — Materialer for eksperimentering
- **Forutsetninger** — Tidligere teknologier

### Eksempel: Jernnagler

| Krav | Verdi |
|------|-------|
| Forutsetning | Avansert smie |
| Arbeid | 50 ticks med smed |
| Ressurser | 20 jern (eksperimenter) |
| Resultat | Kan produsere jernnagler |

## Teknologi-progresjon

### Tidslinje (omtrentlig)

| Periode | Tilgjengelige teknologier |
|---------|--------------------------|
| Start (år 500) | Enkel hogst, fiske, jordbruk, stammebåt |
| Tidlig (år 550) | Jernverktøy, klinkbygd båt, spinning |
| Midt (år 600) | Eik-bearbeiding, jernnagler, veving |
| Sen (år 700) | Seilproduksjon, knarr, navigasjon |
| Vikingtid (år 800+) | Langskip, havnavigasjon, avansert våpen |

### Fremskritt-formel

```
fremskritt_per_tick = antall_arbeidere × erfaring_bonus × tilfeldighet
```

- Tilfeldighet: 0.8-1.2 (noen ticks er mer produktive)
- Erfaring_bonus: arbeidere med relevant erfaring lærer raskere
