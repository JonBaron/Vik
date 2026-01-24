<!-- SPEC_FORFALL.md -->
# Forfall, reparasjon og “pisk” (v0.1)

## Forfallsobjekter
- Bygninger har:
  - `wear` i [0..100] (slitasje)
  - `damage` i [0..100] (skade; krever reparasjon)
- Åker har:
  - `weed` i [0..100] (ugress)
- Skip/prosjekt har:
  - `progress` i [0..100]
  - `stalled` bool

## Effekter av forfall
- `wear` reduserer effektivitet litt.
- `damage` kan låse bygningen fra å produsere før reparasjon.
- `weed` reduserer MAT-rate.
- `stalled` krever “restart” (en handling) før videre bygging.

## Reparasjon
- REPARASJON-jobben konverterer TØMMER+STEIN til redusert wear/damage.
- Reparasjon skal aldri føles umulig; i v0.1 skal spilleren alltid kunne komme tilbake.

## “Pisk”-mekanikk (humor)
Når spilleren returnerer etter fravær (nivå 1+), får spilleren en knapp:
- `PISK!` (eller “Skjerp dere!”)
Effekt:
- Umiddelbar, liten moral-boost (+5) og “vekker” innbygger-anim.
Begrensning:
- Kan bare brukes 1 gang per 5 minutter (cooldown), ellers blir det spam.

## Krav: Ikke total ruin (v0.1)
Uansett hvor lenge spilleren er borte:
- Landsbyen kan se forfallen ut,
- men den skal være recoverable uten å starte på nytt.
<!-- SPEC_DOGNRYTME.md -->
# Døgnrytme (v0.1)

## Formål
Spillet skal lede spilleren mot en stabil døgnrytme ved å speile den i landsbyen.

## Konfigurasjon (MVP)
Spilleren velger to tidsvinduer:
- `SLEEP_WINDOW` (f.eks. 23:00–07:00)
- `WORK_WINDOW` (f.eks. 09:00–16:00)

Resten er `LEISURE_WINDOW`.

## Døgnfaser
- `SLEEP`: innbyggere sover, produksjon 0, moral regenererer sakte.
- `WORK`: innbyggere jobber, produksjon +, moral stabil.
- `LEISURE`: lavere produksjon, men moral opp (fest/gilde/vedlikehold).

## phase_multiplier
- SLEEP => 0.0x
- WORK => 1.0x
- LEISURE => 0.6x

## Moral-regler per fase (mens IN_FOCUS)
- SLEEP: moral +0.2 per minutt (cap 100)
- WORK: moral +0.0 per minutt (stabil)
- LEISURE: moral +0.1 per minutt

## Moral-regler ved fravær
Ved fravær:
- Moral faller avhengig av fraværsnivå (SPEC_TILSTANDER.md).
<!-- SPEC_MORAL.md -->
# Moral (v0.1)

## Moral-skala
- `moral` i [0..100]

## Effekter
- Påvirker produksjon (se SPEC_OKONOMI.md)
- Påvirker animasjoner/atferd (humor)

## Moral tap ved fravær (ved FOCUS_GAINED)
Parametre (tunes):
- Nivå 1 (sløving): -2 moral
- Nivå 2 (lett forfall): -8 moral
- Nivå 3 (tungt forfall): -20 moral

## Moral boost
- PISK! gir +5 (cooldown).
- Full natt i SLEEP (IN_FOCUS eller uten interaksjon) kan gi ekstra +5 bonus (valgfritt senere).

## Visuelle terskler
- 80–100: “Stolt vik” (flittige animasjoner)
- 50–79: “Normal” (ok)
- 20–49: “Slapp” (drikker, sitter, krangler)
- 0–19: “Kaos” (tulling, småbråk, synlig forfall)
<!-- SPEC_MULTIPLAYER.md -->
# Klan og sosialt press (fase 2, men definert tidlig)

## Mål
Skape mildt sosialt press uten toksisitet.

## Klanfunksjoner (v1)
- Klanliste: medlemmer og “høvding-status”
- Felles prosjekt: bygg et langskip sammen (krever bidrag)
- Bidrag: spillere kan sende TØMMER/STEIN/MAT til klan-prosjekt

## Høvding-status (synlighet)
For hvert medlem vises:
- “Sist i viken” (tid siden sist IN_FOCUS i appen)
- “Bidrag siste 24t”
- “Moraltilstand” (ikon, ikke tall)

## Ingen chat (v1)
Kommunikasjon skjer via ferdige emotes/fraser:
- “Trenger mer tømmer!”
- “Bra jobba!”
- “Skipet må sjøsettes!”

## Anti-shaming-regel
Appen skal aldri sende push-varsler som “du er lat”.
Alt sosialt press skal være:
- inne i spillet,
- humoristisk,
- og uten direkte personangrep.
<!-- SPEC_UI_KRAV.md -->
# UI-krav (v0.1)

## Startskjerm / hovedscene
- Kamera viser viken, naust, langhus, arbeidssoner.
- Én “statuslinje”:
  - ressurs-ikoner + tall
  - moral-ikon (4 nivåer)
  - døgnfase-ikon (sleep/work/leisure)

## Jobbtildeling
- Liste over innbyggere (eller “arbeidere: 12” med sliders).
- Sliders: hvor mange på HOGST/BRUDD/MAT/BYGG/REPARASJON.

## Hendelser ved retur
Når `FOCUS_GAINED` etter fravær > GRACE:
- Vis et lite panel:
  - “Mens du var borte: Folkene drakk mjød. Taket lekker.”
  - Liste (maks 3) konkrete effekter (moral, slitasje, mat-svinn).
- Vis `PISK!` knapp (hvis cooldown tillater).

## Krav: “Diorama-mode”
Spillet skal kunne stå åpent uten at spilleren må trykke ofte:
- UI kan auto-minimeres etter 10 sekunder.
- Ingen masete popups.
<!-- SPEC_DATAFORMAT.md -->
# Dataformat og tunables (v0.1)

## Prinsipp
Alle tall (rates, timers, straffer) skal være i en konfig som kan endres uten å endre spillkode.

## Anbefalt struktur (plattformagnostisk)
- `config/gameplay.json` (eller tilsvarende)
  - grace-sekunder
  - forfallterskler
  - moral-endringer
  - base_rates per jobb
  - repair_costs
  - phase_multipliers

## Krav
- Implementasjon må kunne logge alle tunables ved startup.
- Endringer i tunables skal ikke kreve endring i logikk.