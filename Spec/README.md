# FJORD — Vikinglandsby-simulator

> *Millom Bakkar og Berg ut med Havet*
> *heve Nordmannen fenget sin Heim,*
> *der han sjølv heve Tufterna gravet*
> *og sett sjølv sine Hus uppaa deim.*
>
> *Han saag ut paa dei steinutte Strender;*
> *det var ingen, som der hadde bygt.*
> *«Lat oss rydja og byggja oss Grender,*
> *og so eiga me Rudningen trygt.»*
>
> *Han saag ut paa det baarutte Havet;*
> *der var ruskutt aa leggja ut paa;*
> *men der leikade Fisk ned i Kavet,*
> *og den Leiken den vilde han sjaa.*
>
> — Ivar Aasen, *Nordmannen* (1863)

---

## Konsept

FJORD er et idle/incremental spill der du styrer en nordisk landsby fra ca. år 500 til 1000 e.Kr. Som høvding leder du en liten, isolert bosetting gjennom mørketiden etter Romerrikets fall.

Spillet kjører i **realtime** — landsbyen utvikler seg uavhengig av om du har spillet åpent eller ikke. Arbeidere du har tildelt oppgaver fortsetter å jobbe, samle ressurser, og bygge — akkurat som i Age of Empires 2, bare uten konstant mikromanagement.

## Kjerneprinsipper

### 1. Idle/Tamagotchi-stil
- Spilleren setter arbeidere til oppgaver, og de fortsetter til nye ordre gis
- Spillet kjører 24/7 med periodiske game ticks
- Minimalt med direkte interaksjon nødvendig

### 2. Historisk forankring
- Basert på arkeologi og historiske kilder
- Nord-Europa: Norge, Island, Finland, Baltikum, Newfoundland
- Periode: 500–1000 e.Kr. (Vendeltid → Vikingtid)
- Realistiske teknologier og ressurser

### 3. Skipsbygging som hovedmål
- Hele landsbyens økonomi fokuserer mot skipsbygging
- Fra enkle robåter → knarr → langskip
- Teknologitre: tretyper, jernnagler, seil (ull → spinneri → veving)
- Skip åpner for multiplayer-funksjoner

### 4. Ekspedisjoner og handel
- Med skip kan du sende ekspedisjoner til fjerne steder
- Handel på markeder (indirekte multiplayer)
- Raids med risiko og belønning
- Ingen direkte spiller-mot-spiller interaksjon

## Game Tick

En **game tick** representerer en tidsperiode (konfigurerbart):
- Foreslått: 1 realtime-time = 1 spilluke
- I løpet av en tick: arbeidere samler ressurser, bygninger produserer, prosjekter fremskrider

## Mappestruktur

```
Spec/
├── README.md                    # Dette dokumentet
├── Spillmekanikk/
│   ├── KJERNE.md               # Grunnleggende spillloop
│   ├── RESSURSER.md            # Ressurssystem
│   ├── INNBYGGERE.md           # Arbeidere og befolkning
│   ├── BYGNINGER.md            # Bygninger og infrastruktur
│   ├── TEKNOLOGI.md            # Teknologitre
│   ├── SKIP.md                 # Skipsbygging
│   └── EKSPEDISJONER.md        # Raids og handel
├── Implementasjon/
│   ├── ARKITEKTUR.md           # Teknisk arkitektur
│   ├── DATAMODELL.md           # Datastrukturer
│   ├── TICK_SYSTEM.md          # Game loop og tid
│   └── MULTIPLAYER.md          # Multiplayer-arkitektur
└── Historisk/
    └── KONTEKST.md             # Historisk bakgrunn
```

## Versjon

v0.2 — Oppdatert med ny spillvisjon (idle/realtime fokus, skipsbygging, ekspedisjoner)
